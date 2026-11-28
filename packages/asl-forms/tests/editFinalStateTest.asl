(module asl-forms/tests/editFinalStateTest :x [runTests] :i [(asl-forms/kernel :a k) (asl-forms/tests/formsDriver :a fd) (asl-tools/fleet/run :a fr)])

fn scratchDir! tag: String -> String
  (str (optionOr (envGet "TMPDIR") "/tmp/") tag "_" (stringFromInt64 (mod (nowNs) 1000000000)))

fn formsRun! root: String payload: String -> fr/Done
  (let [(repo (resultOr (realPath ".") ""))
        (host (fd/formsBin! repo))
        (env (listAppend (list (str "PATH=" (optionOr (envGet "PATH") "")) (str "HOME=" root) (str "ASL_VFS_DIR=" (k/joinPath root ".asl/vfs"))) (fr/cacheEnv!)))]
    (fr/runOneLimited (fr/job (list host "--root" root payload) repo env) (fr/limits 240 16)))

fn diskText root: String file: String -> String
  (resultOr (fileReadString (k/joinPath root file)) "<unreadable>")

fn put! root: String file: String text: String -> Bool
  (ok? (fileWrite (k/joinPath root file) text))

fn setup! tag: String -> String
  (let [(root (scratchDir! tag))]
    (if (and (ok? (dirCreate root)) (ok? (dirCreate (k/joinPath root ".asl"))) (ok? (dirCreate (k/joinPath root ".asl/vfs")))) root ""))

fn rowsBefore -> String
  "(:row :id a\n  :v (:calc 1))\n(:row :id b)\n"

fn editA -> String
  "(:edit :file \"t.asn\" :old \"(:row :id a\\n  :v (:calc 1))\" :new \"(:row :id a\\n  :v (:calc\\n    1)\")"

fn editBGood -> String
  "(:edit :file \"t.asn\" :old \"(:row :id b)\" :new \"  :w 2)\\n(:row :id b)\")"

fn editBBad -> String
  "(:edit :file \"t.asn\" :old \"(:row :id b)\" :new \"  :w 2\\n(:row :id b)\")"

; (:m :ref EDIT-FINAL-STATE :do "two multi-line edits that balance only together land as typed: the first is unbalanced alone and takes no repair of its own, so the disk file is exactly the text the pair spells and the receipt names no repair")
fn testBatchLandsAsTyped! -> Bool
  (let [(root (setup! "aslFormsEfsPair"))
        (_w (put! root "t.asn" (rowsBefore)))
        (out (formsRun! root (str (editA) " " (editBGood) " (:flush)")))
        (after (diskText root "t.asn"))
        (_ (pathRemove root))]
    (do
      (assert (stringContains? out.out ":persisted true") (str "the flush persists: " out.out))
      (assert (not (stringContains? out.out ":repaired")) (str "no intermediate edit was repaired: " out.out))
      (assert (= after "(:row :id a\n  :v (:calc\n    1)\n  :w 2)\n(:row :id b)\n") (str "the file is the text the pair spells: " after))
      true))

; (:m :ref EDIT-FINAL-STATE :do "a batch whose final text of a file is unbalanced is refused with the file and the line, stages nothing and leaves the disk file as it was")
fn testBadFinalRefused! -> Bool
  (let [(root (setup! "aslFormsEfsBad"))
        (_w (put! root "t.asn" (rowsBefore)))
        (out (formsRun! root (str (editA) " " (editBBad))))
        (diff (formsRun! root "(:diff)"))
        (after (diskText root "t.asn"))
        (_ (pathRemove root))]
    (do
      (assert (stringContains? out.out "ERR_BATCH_CHECK_FAILED") (str "the batch is refused: " out.out))
      (assert (stringContains? out.out ":file \"t.asn\"") (str "the refusal names the file: " out.out))
      (assert (stringContains? (optionOr (listGet (stringSplit out.out "ERR_BATCH_CHECK_FAILED") 1) "") " :line ") (str "the refusal names the line: " out.out))
      (assert (stringContains? diff.out ":clean true") (str "nothing stays staged: " diff.out))
      (assert (= after (rowsBefore)) (str "the disk file is unchanged: " after))
      true))

fn replacement -> String
  (str ":v (:calc \"two words\"" "\n" "  2)")

; (:m :ref EDIT-TEXT-FILE :do ":oldFile and :newFile carry texts with quotes, newlines and parens byte for byte, :contentFile stages a whole file, an unreadable or doubled text source is refused with ERR_TEXT_FILE")
fn testTextFiles! -> Bool
  (let [(root (setup! "aslFormsEfsFile"))
        (_a (put! root "t.asn" "(:row :id a :v (:calc 1))\n"))
        (_b (put! root "o.txt" ":v (:calc 1)"))
        (_c (put! root "n.txt" (replacement)))
        (out (formsRun! root "(:edit :file \"t.asn\" :oldFile \"o.txt\" :newFile \"n.txt\") (:write :file \"w.asn\" :contentFile \"n.txt\") (:flush)"))
        (after (diskText root "t.asn"))
        (written (diskText root "w.asn"))
        (missing (formsRun! root "(:edit :file \"t.asn\" :oldFile \"none.txt\" :newFile \"n.txt\")"))
        (both (formsRun! root "(:edit :file \"t.asn\" :old \"a\" :oldFile \"o.txt\" :new \"b\")"))
        (_ (pathRemove root))]
    (do
      (assert (stringContains? out.out ":persisted true") (str "the flush persists: " out.out))
      (assert (= after (str "(:row :id a " (replacement) ")\n")) (str "the edit landed byte for byte: " after))
      (assert (= written (replacement)) (str "the write landed byte for byte: " written))
      (assert (stringContains? missing.out "ERR_TEXT_FILE") (str "an unreadable source is refused: " missing.out))
      (assert (stringContains? both.out "ERR_TEXT_FILE") (str "a doubled source is refused: " both.out))
      true))

fn mText -> String
  "alpha\r\n\tbeta  \ngamma\n"

; (:m :ref MUTANT-OP :do "(:mutant) applies the mutant while the command runs, reports its exit code and executed asserts, and restores the original bytes (CRLF, tab, trailing blanks) whether the command passes or fails")
fn testMutantRestores! -> Bool
  (let [(root (setup! "aslFormsEfsMut"))
        (_a (put! root "m.txt" (mText)))
        (seen (formsRun! root "(:mutant :file \"m.txt\" :old \"beta\" :new \"BETA\" :run \"/usr/bin/grep -q BETA m.txt\" :wall 60)"))
        (afterSeen (diskText root "m.txt"))
        (red (formsRun! root "(:mutant :file \"m.txt\" :old \"beta\" :new \"BETA\" :run \"/usr/bin/grep -q nomatch m.txt\" :wall 60)"))
        (afterRed (diskText root "m.txt"))
        (counted (formsRun! root "(:mutant :file \"m.txt\" :old \"beta\" :new \"BETA\" :run \"/bin/echo 5 assertion(s) executed (4 passed)\" :wall 60)"))
        (miss (formsRun! root "(:mutant :file \"m.txt\" :old \"delta\" :new \"x\" :run \"/usr/bin/true\" :wall 60)"))
        (afterAll (diskText root "m.txt"))
        (_ (pathRemove root))]
    (do
      (assert (stringContains? seen.out ":exitCode 0") (str "the mutant was on disk while the command ran: " seen.out))
      (assert (stringContains? seen.out ":reverted true") (str "the receipt says reverted: " seen.out))
      (assert (= afterSeen (mText)) (str "bytes restored after a green run: " afterSeen))
      (assert (stringContains? red.out ":exitCode 1") (str "a red run reports its exit code: " red.out))
      (assert (not (stringContains? red.out "rejected")) (str "a red mutant is an ok step: " red.out))
      (assert (= afterRed (mText)) (str "bytes restored after a red run: " afterRed))
      (assert (stringContains? counted.out ":executed 5 :passed 4") (str "executed asserts are parsed from the output: " counted.out))
      (assert (stringContains? miss.out "ERR_NO_MATCH") (str "a mutant that matches nothing runs nothing: " miss.out))
      (assert (= afterAll (mText)) (str "bytes unchanged at the end: " afterAll))
      true))

; (:m :ref MUTANT-OP :do "a mutant left on disk by a dead process is restored by the next forms call of any kind, and the call says so")
fn testMutantCrashRecovery! -> Bool
  (let [(root (setup! "aslFormsEfsCrash"))
        (vfs (k/joinPath root ".asl/vfs"))
        (_a (put! root "m.txt" "alpha MUTATED\n"))
        (_b (put! root ".asl/vfs/mutant.orig" "alpha\nbeta\n"))
        (_c (put! root ".asl/vfs/mutant.journal" (str "2000000000\n" (k/joinPath root "m.txt") "\n")))
        (out (formsRun! root "(:ping)"))
        (after (diskText root "m.txt"))
        (gone (not (fileExists? (k/joinPath vfs "mutant.journal"))))
        (_ (pathRemove root))]
    (do
      (assert (stringContains? out.out "mutantRecover") (str "the call reports the recovery: " out.out))
      (assert (= after "alpha\nbeta\n") (str "the original bytes are back: " after))
      (assert gone "the journal is removed")
      true))

; (:m :ref EDIT-FINAL-STATE :do "a file that is red on disk can be repaired by an edit whose final text passes, and the receipt says it was red before")
fn testRedFileRepair! -> Bool
  (let [(root (setup! "aslFormsEfsRed"))
        (_a (put! root "r.asn" "(:row :id a\n(:row :id b)\n"))
        (out (formsRun! root "(:edit :file \"r.asn\" :old \"(:row :id b)\" :new \"(:row :id b))\") (:flush)"))
        (after (diskText root "r.asn"))
        (_ (pathRemove root))]
    (do
      (assert (stringContains? out.out ":redBefore true") (str "the receipt says the file was red before: " out.out))
      (assert (stringContains? out.out ":persisted true") (str "the repair flushes: " out.out))
      (assert (= after "(:row :id a\n(:row :id b))\n") (str "the repaired file is on disk: " after))
      true))

; (:m :ref FIX-APPLY-NOWRITE :do "(:fix ... :apply true) stages the repair and says that a (:flush) is still to come, for both the structural and the indentation repair")
fn testFixApplyHint! -> Bool
  (let [(root (setup! "aslFormsEfsFix"))
        (_a (put! root "u.asn" "(:row :id a\n  :v 1\n"))
        (_b (put! root "v.asn" "(:b 1)\n)\n"))
        (indent (formsRun! root "(:fix :file \"u.asn\" :by :indent :apply true)"))
        (plain (formsRun! root "(:fix :file \"v.asn\" :apply indentation)"))
        (_ (pathRemove root))]
    (do
      (assert (stringContains? indent.out ":pendingFlush true :hint \"send (:flush)\"") (str "indent repair names the flush: " indent.out))
      (assert (stringContains? plain.out ":pendingFlush true :hint \"send (:flush)\"") (str "structural repair names the flush: " plain.out))
      true))

; (:m :ref EDIT-FINAL-STATE :do "an ASL file that is unbalanced on disk takes an edit whose final text passes the ASL check, and the receipt says it was red before")
fn testRedAslRepair! -> Bool
  (let [(root (setup! "aslFormsEfsRedAsl"))
        (_a (put! root "r.asl" "fn a -> Int64\n  (+ 1 2\n"))
        (out (formsRun! root "(:edit :file \"r.asl\" :old \"(+ 1 2\" :new \"(+ 1 2)\") (:flush)"))
        (after (diskText root "r.asl"))
        (_ (pathRemove root))]
    (do
      (assert (stringContains? out.out ":syntax :ok :checker \"asl-checker\" :redBefore true") (str "the ASL receipt says the file was red before: " out.out))
      (assert (= after "fn a -> Int64\n  (+ 1 2)\n") (str "the repaired file is on disk: " after))
      true))

fn runTests -> Bool
  (do (testBatchLandsAsTyped!) (testBadFinalRefused!) (testTextFiles!) (testMutantRestores!) (testMutantCrashRecovery!) (testRedFileRepair!) (testRedAslRepair!) (testFixApplyHint!) true)
