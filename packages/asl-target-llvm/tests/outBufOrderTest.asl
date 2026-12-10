(module asl-target-llvm/tests/outBufOrderTest
  :x [runTests]
  :i [(asl-tools/nativeTest :a nt) (asl-tools/fleet/run :a run)])

; (:m :ref PRINT-BUFFERED :do "stdout of print and println is buffered, so the buffer must be one object per program, not one per module: a two-module fixture where the imported module prints A1/A2 and the entry module prints B1/B2 between them is right only when both write the same buffer; run mode builds each module as its own object (asl/tools/nativeTest), the shape every suite and the CLI take, while a single-module whole-program build hides the defect")
fn entry -> String
  "asl/packages/asl-target-llvm/tests/fixtures/outBufOrder/beta.asl"

fn want -> String
  "A1\nB1\nA2\nB2\n"

fn ! runFixture! root: String -> run/Done
  (let [(built (nt/prepareRun (entry) (nt/fingerprint)))]
    (match built.binary
      ((none) (run/Done :idx 0 :exit 127 :out (str "asl/tools/nativeTest cannot build the fixture: " built.reason) :ms 0 :verdict "buildFailed"))
      ((some bin) (run/runOneLimited (run/job (list bin) root (list)) (run/limits 300 8)))))

fn ! runTests -> Bool
  (let [(root (resultOr (realPath ".") "."))
        (d (runFixture! root))]
    (do
      (assert (= d.verdict "exit") (str "the two-module fixture ends on its own: " d.verdict " " d.out))
      (assert (= d.exit 0) (str "the two-module fixture exits 0: " (stringFromInt64 d.exit) " " d.out))
      (assert (= d.out (want)) (str "stdout keeps program order across modules: module alpha's A1 before beta's B1 and A2 before B2; got " d.out))
      true))
