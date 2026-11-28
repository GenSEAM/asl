(module asl-forms/tests/fixApplyStagesTest :x [runTests] :i [(asl-forms/kernel :a k) (asl-forms/tests/formsDriver :a fd) (asl-tools/fleet/run :a fr) (asl-forms/tests/parinferCorpus :a pc)])

; (:m :ref FIX-APPLY-NOWRITE :do "(:fix :file F :apply true :by indent) on an over-closed fn body said :staged true but staged nothing, so the flush wrote nothing; driven through the forms binary, the repaired text must reach the session buffer and the disk")
fn scratchDir! tag: String -> String
  (str (optionOr (envGet "TMPDIR") "/tmp/") tag "_" (stringFromInt64 (mod (nowNs) 1000000000)))

fn formsRun! root: String payload: String -> fr/Done
  (let [(repo (resultOr (realPath ".") ""))
        (host (fd/formsBin! repo))
        (env (listAppend (list (str "PATH=" (optionOr (envGet "PATH") "")) (str "HOME=" root) (str "ASL_VFS_DIR=" (k/joinPath root ".asl/vfs"))) (fr/cacheEnv!)))]
    (fr/runOneLimited (fr/job (list host "--root" root payload) repo env) (fr/limits 60 16)))

fn testFixApplyFlushes! -> Bool
  (let [(root (scratchDir! "aslFixApply"))
        (made (dirCreate root))
        (seeded (ok? (fileWrite (k/joinPath root "t.asl") (pc/breakAt (pc/p1) "(- z 1)))" "(- z 1))))"))))
        (out (formsRun! root "(:fix :file \"t.asl\" :apply true :by indent) (:diff) (:flush)"))
        (disk (resultOr (fileReadString (k/joinPath root "t.asl")) ""))
        (_ (pathRemove root))]
    (do
      (assert seeded "the over-closed file is seeded")
      (assert (stringContains? out.out ":staged true") (str "the fix reports the repair staged: " out.out))
      (assert (stringContains? out.out ":staged true :pendingFlush true") (str "and says a flush is needed, as (:write) and (:edit) do: " out.out))
      (assert (stringContains? out.out ":stagedCount 1") (str "and the session buffer holds it: " out.out))
      (assert (stringContains? out.out ":persisted true") (str "so the flush writes it: " out.out))
      (assert (= disk (pc/p1)) (str "the file on disk is the repaired program: " disk))
      true))

fn runTests -> Bool
  (testFixApplyFlushes!)
