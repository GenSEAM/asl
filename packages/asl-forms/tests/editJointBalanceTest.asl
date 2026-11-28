(module asl-forms/tests/editJointBalanceTest :x [runTests] :i [(asl-forms/kernel :a k) (asl-forms/tests/formsDriver :a fd) (asl-tools/fleet/run :a fr)])

fn scratchDir! tag: String -> String
  (str (optionOr (envGet "TMPDIR") "/tmp/") tag "_" (stringFromInt64 (mod (nowNs) 1000000000)))

fn formsRun! root: String payload: String -> fr/Done
  (let [(repo (resultOr (realPath ".") ""))
        (host (fd/formsBin! repo))
        (env (listAppend (list (str "PATH=" (optionOr (envGet "PATH") "")) (str "HOME=" root) (str "ASL_VFS_DIR=" (k/joinPath root ".asl/vfs"))) (fr/cacheEnv!)))]
    (fr/runOneLimited (fr/job (list host "--root" root payload) repo env) (fr/limits 60 16)))

fn diskText root: String file: String -> String
  (resultOr (fileReadString (k/joinPath root file)) "<unreadable>")

fn before -> String
  "(:row :id a :v (if (> x 1) y z))\n(:row :id b)\n(:row :id c :text \"keep\")\n"

fn edit1 -> String
  "(:edit :file \"t.asn\" :old \"(if (> x 1) y z)\" :new \"(cond ((> x 1) y) (else z)\")"

fn edit2 -> String
  "(:edit :file \"t.asn\" :old \"(:row :id b)\" :new \"(:row :id b))\")"

fn setup! tag: String -> String
  (let [(root (scratchDir! tag))]
    (if (and (ok? (dirCreate root)) (ok? (fileWrite (k/joinPath root "t.asn") (before)))) root ""))

; (:m :ref EDIT-JOINT-BALANCE :do "two edits that balance only together stage and flush as one: the first is short a closer, the second adds one elsewhere, and the file on disk parses")
fn testJointPairLands! -> Bool
  (let [(root (setup! "aslFormsEjbPair"))
        (out (formsRun! root (str (edit1) " " (edit2) " (:flush)")))
        (after (diskText root "t.asn"))
        (_ (pathRemove root))]
    (do
      (assert (not (stringEmpty? root)) "scratch file written")
      (assert (not (stringContains? out.out "ERR_UNREPAIRABLE")) (str "no per-form refusal: " out.out))
      (assert (stringContains? out.out ":persisted true") (str "the flush persists: " out.out))
      (assert (= after "(:row :id a :v (cond ((> x 1) y) (else z))\n(:row :id b))\n(:row :id c :text \"keep\")\n") (str "both edits landed byte for byte: " after))
      true))

; (:m :ref EDIT-JOINT-BALANCE :do "a lone unbalanced edit that no other staged edit completes is refused with its location and leaves the file unchanged")
fn testLoneRefused! -> Bool
  (let [(root (setup! "aslFormsEjbLone"))
        (out (formsRun! root (str (edit1) " (:flush)")))
        (after (diskText root "t.asn"))
        (_ (pathRemove root))]
    (do
      (assert (not (stringContains? out.out ":persisted true")) (str "nothing persists: " out.out))
      (assert (stringContains? out.out "ERR_") (str "a refusal code is reported: " out.out))
      (assert (= after (before)) (str "the file is unchanged: " after))
      true))

; (:m :ref EDIT-JOINT-BALANCE :do "a repair offered for an unbalanced edit sits inside the replaced span: the extra closer of a bare edit is trimmed there and nowhere else")
fn testRepairInsideSpan! -> Bool
  (let [(root (setup! "aslFormsEjbSpan"))
        (out (formsRun! root "(:edit :file \"t.asn\" :old \"(:row :id b)\" :new \"(:row :id b))\") (:flush)"))
        (after (diskText root "t.asn"))
        (_ (pathRemove root))]
    (do
      (assert (stringContains? after "(:row :id a :v (if (> x 1) y z))\n") (str "text before the span is untouched: " after))
      (assert (stringContains? after "\n(:row :id c :text \"keep\")\n") (str "text after the span is untouched: " after))
      true))

; (:m :ref EDIT-JOINT-BALANCE :do "an unbalanced edit followed by a later edit that does not complete it is staged with a warning; since EDIT-STAGE-SEMANTICS the batch check at the end of the run refuses the combined file, naming the edit and the item lines, before any flush, leaving the disk as it was")
fn testIncompleteRefusedAtFlush! -> Bool
  (let [(root (setup! "aslFormsEjbInc"))
        (out (formsRun! root (str (edit1) " (:edit :file \"t.asn\" :old \"keep\" :new \"kept\") (:flush)")))
        (after (diskText root "t.asn"))
        (_ (pathRemove root))]
    (do
      (assert (stringContains? out.out ":pendingBalance true") (str "the first edit is staged with a warning: " out.out))
      (assert (stringContains? out.out "ERR_BATCH_CHECK_FAILED :edit 2 :file \"t.asn\" :code \":ERR_UNBALANCED\"") (str "the batch check refuses the combined file: " out.out))
      (assert (stringContains? out.out " :lines (") (str "the refusal names the lines: " out.out))
      (assert (= after (before)) (str "the disk file is unchanged: " after))
      true))

fn runTests -> Bool
  (do (testJointPairLands!) (testLoneRefused!) (testRepairInsideSpan!) (testIncompleteRefusedAtFlush!) true)
