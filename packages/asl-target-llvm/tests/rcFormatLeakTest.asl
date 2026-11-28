(module asl-target-llvm/tests/rcFormatLeakTest
  :x [runTests]
  :i [(asl-ir/link :a lk)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/rcVerify :a rcv)
      (asl-target-llvm/tests/rcTest :a rc)])

fn fixture -> String
  "asl/packages/asl-target-llvm/tests/fixtures/rcFormatLeak/printLoop.asl"

fn want -> String
  (str (stringJoin (map (fn [(i Int64)] -> String (str "line " i "\n")) (range 0 1000)) "") "sum 499500\n")

fn ! build! libs: rc/Libs dir: String mode: String verify: Bool -> (Result rc/Captured String)
  (match (lk/linkEntry! (fixture))
    ((err ds) (err (str "fixture links: " (rc/diagText ds))))
    ((ok m) (match (llvm/emitLlvmProgramNativeWith! m (str m.name ".main") mode)
              ((err ds) (err (str "fixture emits in mode " mode ": " (rc/diagText ds))))
              ((ok code) (match (if verify (rcv/verifyText code) (ok code))
                           ((err e) (err (str "verify pass: " e)))
                           ((ok text) (let [(tag (str mode (if verify ".verify" "")))
                                            (ll (str dir "/printLoop." tag ".ll")) (exe (str dir "/printLoop." tag))]
                                        (match (fileWrite ll text)
                                          ((err e) (err (str "cannot write " ll ": " e)))
                                          ((ok _) (let [(linked (rc/sh (rc/linkCmd libs mode ll exe)))]
                                                    (if (!= linked.exitCode 0)
                                                      (err (str tag " links: " linked.stderr))
                                                      (ok (rc/sh (rc/shellQuote exe))))))))))))))

; (:m :ref RC-FORMAT-LEAK :do "a thousand println calls, a print and an eprintln: under the verify build every formatted text is freed, so the exit walk lists no leak; before the fix each call left one string")
fn ! testVerify libs: rc/Libs dir: String -> Bool
  (match (build! libs dir "notraceStats" true)
    ((err e) (do (assert false e) false))
    ((ok run) (do (assert (= run.exitCode 0) (str "the print loop exits 0 under verify: " run.exitCode " " (stringSlice run.stderr 0 2000)))
                  (assert (= run.stdout (want)) "the print loop prints every line under verify")
                  (assert (stringContains? run.stderr "done 0\n") (str "eprintln writes to stderr: " (stringSlice run.stderr 0 400)))
                  (assert (stringContains? run.stderr "(:rcVerify :ok :cells ") (str "no formatted text is left at exit: " (stringSlice run.stderr 0 2000)))
                  (refute (stringContains? run.stderr ":leak ") (str "no leak is listed: " (stringSlice run.stderr 0 2000)))
                  true)))

fn ! testMode libs: rc/Libs dir: String mode: String -> Bool
  (match (build! libs dir mode false)
    ((err e) (do (assert false e) false))
    ((ok run) (do (assert (= run.exitCode 0) (str mode " exits 0: " run.stderr))
                  (assert (= run.stdout (want)) (str mode " prints every line"))
                  (refute (stringContains? run.stderr "Sanitizer") (str mode " reads no released text: " run.stderr))
                  true)))

fn ! clean dir: String -> Bool
  (let [(names (resultOr (dirList dir) (list)))]
    (do (fold (fn [(acc Bool) (n String)] -> Bool (and (ok? (pathRemove (str dir "/" n))) acc)) true names)
        (ok? (pathRemove dir))))

fn ! runTests -> Bool
  (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/rcFormatLeakTest." (procSelf) "." (monotonicNs)))
        (made (dirCreate dir))]
    (do (assert (ok? made) "work directory created")
        (match (rc/runtimes!)
          ((err e) (assert false (str "runtimes: " e)))
          ((ok libs) (do (assert (testVerify libs dir) "verify build frees every formatted text")
                         (assert (testMode libs dir "0") "tracing build")
                         (assert (testMode libs dir "asanNotrace") "untraced RC build under ASan"))))
        (assert (clean dir) "work directory removed")
        true))
