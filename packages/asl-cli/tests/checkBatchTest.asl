(module asl-cli/tests/checkBatchTest
  :x [runTests]
  :i [(asl-tools/nativeTest :a nt) (asl-tools/fleet/run :a run)])

; (:m :ref CHECK-BATCH :do "asl check --files LISTFILE checks all listed files in one process: each file's row verdict equals the exit of asl check on that file alone, an unreadable listed file is a failing row, and the summary counts the failures; the exit is nonzero exactly when a row failed")
fn ! scratchBase! -> String
  (str (optionOr (envGet "TMPDIR") "/tmp") "/checkBatchTest-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (nowNs)))

fn goodSource -> String
  "(module checkBatchFixture/good :x [runTests] :i [])\n\nfn runTests -> Bool\n  true\n"

fn badSource -> String
  "(module checkBatchFixture/bad :x [runTests] :i [])\n\nfn runTests -> Bool\n  (true\n"

fn typeSource -> String
  "(module checkBatchFixture/typ :x [runTests] :i [])\n\nfn runTests -> Bool\n  (nameThatDoesNotExist 1)\n"

fn ! envFor! home: String -> (List String)
  (listAppend (list "PATH=/usr/bin:/bin" (str "HOME=" home) "TMPDIR=/tmp" (str "ASL_ROOT=" home) (str "ASL_CLI_ROOT=" (resultOr (realPath ".") "."))) (run/cacheEnv!))

fn ! runIn binary: String dir: String args: (List String) -> run/Done
  (run/runOneLimited (run/job (cons binary args) dir (envFor! dir)) (run/limits 120 16))

fn ! rowOk? out: String path: String -> Bool
  (stringContains? out (str "(:checkRow :path \"" path "\" :status :ok"))

fn ! rowFailed? out: String path: String -> Bool
  (stringContains? out (str "(:checkRow :path \"" path "\" :status :failed"))

fn ! agrees! binary: String dir: String out: String path: String -> Bool
  (let [(one (runIn binary dir (list "check" path)))]
    (do (assert (= one.verdict "exit") (str path ": per-file check ended on its own"))
        (if (= one.exit 0) (rowOk? out path) (rowFailed? out path))))

fn ! runTests -> Bool
  (let [(base (scratchBase!))
        (built (nt/prepareRun "asl/packages/asl-cli/src/native.asl" (nt/fingerprint)))
        (made (dirCreate base))
        (w1 (fileWrite (str base "/g1.asl") (goodSource)))
        (w2 (fileWrite (str base "/g2.asl") (goodSource)))
        (w3 (fileWrite (str base "/bad.asl") (badSource)))
        (w4 (fileWrite (str base "/typ.asl") (typeSource)))
        (w5 (fileWrite (str base "/list.txt") "g1.asl\nbad.asl\ng2.asl\ngone.asl\ntyp.asl\n"))
        (w6 (fileWrite (str base "/good.txt") "g1.asl\n"))]
    (do
      (assert (some? built.binary) (str "native CLI builds: " built.reason))
      (assert (and (ok? made) (and (ok? w1) (and (ok? w2) (and (ok? w3) (and (ok? w4) (and (ok? w5) (ok? w6))))))) "fixtures written")
      (let [(binary (optionOr built.binary ""))
            (batch (runIn binary base (list "check" "--files" "list.txt")))
            (out batch.out)]
        (do
          (assert (= batch.verdict "exit") (str "batch ended on its own: " out))
          (assert (= batch.exit 1) (str "batch exits nonzero when a row failed: " out))
          (assert (rowOk? out "g1.asl") (str "good file row is ok: " out))
          (assert (rowFailed? out "bad.asl") (str "unbalanced file row failed: " out))
          (assert (rowFailed? out "gone.asl") (str "an unreadable listed file is a failing row, not skipped: " out))
          (assert (stringContains? out "(:checkBatch :files 5 :failed 3 :status :failed)") (str "summary row counts every file: " out))
          (assert (agrees! binary base out "g1.asl") "g1 row equals its per-file verdict")
          (assert (agrees! binary base out "g2.asl") "g2 row equals its per-file verdict")
          (assert (agrees! binary base out "bad.asl") "bad row equals its per-file verdict")
          (assert (agrees! binary base out "gone.asl") "gone row equals its per-file verdict")
          (assert (agrees! binary base out "typ.asl") "typ row equals its per-file verdict")
          (let [(allGood (runIn binary base (list "check" "--files" "good.txt" "g2.asl")))
                (noList (runIn binary base (list "check" "--files" "absent.txt")))]
            (do
              (assert (= noList.exit 2) (str "a missing list file is refused with exit 2: " noList.out))
              (assert (stringContains? noList.out "ERR_NO_FILE") (str "a missing list file is named: " noList.out))
              (assert (and (= allGood.exit 0) (stringContains? allGood.out "(:checkBatch :files 2 :failed 0 :status :passed)")) (str "list plus extra path, all good, exits 0: " allGood.out))
              (assert (ok? (pathRemove base)) "scratch removed")
              true))))))
