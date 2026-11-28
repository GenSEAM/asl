(module asl-forms/tests/editBatchJointTest :x [runTests] :i [(asl-forms/kernel :a k) (asl-forms/tests/formsDriver :a fd) (asl-tools/fleet/run :a fr)])

; (:m :ref EDIT-STAGE-SEMANTICS :do "each edit of a batch was type-checked alone, so a signature change plus its call sites needed :force per edit; driven through the forms binary, the batch must land as a whole or stage nothing and name the failing edit")
fn scratchDir! tag: String -> String
  (str (optionOr (envGet "TMPDIR") "/tmp/") tag "_" (stringFromInt64 (mod (nowNs) 1000000000)))

fn formsRun! root: String payload: String -> fr/Done
  (let [(repo (resultOr (realPath ".") ""))
        (host (fd/formsBin! repo))
        (env (listAppend (list (str "PATH=" (optionOr (envGet "PATH") "")) (str "HOME=" root) (str "ASL_VFS_DIR=" (k/joinPath root ".asl/vfs"))) (fr/cacheEnv!)))]
    (fr/runOneLimited (fr/job (list host "--root" root payload) repo env) (fr/limits 90 16)))

fn prog -> String
  "fn add a: Int64 -> Int64\n  (+ a 1)\n\nfn useA -> Int64\n  (add 1)\n\nfn useB -> Int64\n  (add 2)\n"

fn landed -> String
  "fn add a: Int64 b: Int64 -> Int64\n  (+ a b)\n\nfn useA -> Int64\n  (add 1 2)\n\nfn useB -> Int64\n  (add 2 3)\n"

fn sigEdit -> String
  "(:edit :file \"t.asl\" :old \"fn add a: Int64 -> Int64\\n  (+ a 1)\" :new \"fn add a: Int64 b: Int64 -> Int64\\n  (+ a b)\")"

fn seed! tag: String -> String
  (let [(root (scratchDir! tag))
        (made (dirCreate root))
        (w (fileWrite (k/joinPath root "t.asl") (prog)))
        (w2 (fileWrite (k/joinPath root "u.asl") "fn one -> Int64\n  1\n"))]
    root)

fn testSignatureBatchLands! -> Bool
  (let [(root (seed! "aslBatchSig"))
        (out (formsRun! root (str (sigEdit) " (:edit :file \"t.asl\" :old \"(add 1)\" :new \"(add 1 2)\") (:edit :file \"t.asl\" :old \"(add 2)\" :new \"(add 2 3)\") (:flush)")))
        (disk (resultOr (fileReadString (k/joinPath root "t.asl")) ""))
        (_ (pathRemove root))]
    (do
      (assert (stringContains? out.out ":checkDeferred true") (str "the edits before the last defer their type check: " out.out))
      (assert (not (stringContains? out.out "ERR_")) (str "a signature change and its 2 call sites land without :force: " out.out))
      (assert (stringContains? out.out ":persisted true") (str "and the flush writes them: " out.out))
      (assert (= disk (landed)) (str "the file holds all three edits: " disk))
      true))

fn testTypeErrorStagesNothing! -> Bool
  (let [(root (seed! "aslBatchBad"))
        (out (formsRun! root (str (sigEdit) " (:edit :file \"t.asl\" :old \"(add 1)\" :new \"(add 1 2)\") (:edit :file \"t.asl\" :old \"(add 2)\" :new \"(add \\\"x\\\" 3)\") (:flush)")))
        (after (formsRun! root "(:diff)"))
        (disk (resultOr (fileReadString (k/joinPath root "t.asl")) ""))
        (_ (pathRemove root))]
    (do
      (assert (stringContains? out.out "ERR_BATCH_CHECK_FAILED :edit 3 :file \"t.asl\"") (str "the joint check refuses the batch and names the edit: " out.out))
      (assert (stringContains? out.out ":rolledBack (1 2)") (str "and names the earlier edits it undid: " out.out))
      (assert (not (stringContains? after.out ":stagedCount 1")) (str "nothing of the batch stays staged: " after.out))
      (assert (= disk (prog)) (str "the file on disk is untouched: " disk))
      true))

fn testDeferredFileNamed! -> Bool
  (let [(root (seed! "aslBatchNamed"))
        (out (formsRun! root "(:edit :file \"t.asl\" :old \"(add 1)\" :new \"(add \\\"x\\\")\") (:edit :file \"u.asl\" :old \"  1\" :new \"  2\") (:flush)"))
        (after (formsRun! root "(:diff)"))
        (_ (pathRemove root))]
    (do
      (assert (stringContains? out.out "ERR_BATCH_CHECK_FAILED") (str "a deferred file failing the joint check refuses the batch: " out.out))
      (assert (stringContains? out.out ":edit 1 :file \"t.asl\"") (str "naming the edit and file: " out.out))
      (assert (not (stringContains? after.out "u.asl")) (str "the valid last edit is rolled back too: " after.out))
      true))

fn testRestoresPriorStage! -> Bool
  (let [(root (seed! "aslBatchPrior"))
        (first (formsRun! root "(:edit :file \"u.asl\" :old \"  1\" :new \"  7\")"))
        (out (formsRun! root "(:edit :file \"u.asl\" :old \"  7\" :new \"  8\") (:edit :file \"t.asl\" :old \"(add 2)\" :new \"(add \\\"x\\\")\")"))
        (after (formsRun! root "(:diff)"))
        (_ (pathRemove root))]
    (do
      (assert (stringContains? first.out ":staged true") (str "an earlier run stages u.asl: " first.out))
      (assert (stringContains? out.out "ERR_BATCH_ROLLED_BACK") (str "the later batch is refused: " out.out))
      (assert (stringContains? after.out "+  7") (str "u.asl keeps the content staged before the batch: " after.out))
      (assert (not (stringContains? after.out "+  8")) (str "not the refused batch's: " after.out))
      true))

fn runTests -> Bool
  (and (testSignatureBatchLands!) (and (testTypeErrorStagesNothing!) (and (testDeferredFileNamed!) (testRestoresPriorStage!))))
