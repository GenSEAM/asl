(module asl-target-llvm/tests/strConstLenTest
  :x [runTests]
  :i [(asl-ir/link :a lk)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/tests/rcTest :a rc)])

fn fixture -> String
  "asl/packages/asl-target-llvm/tests/fixtures/strConstLen/strConstLen.asl"

; (:m :ref STRCONST-LEN :do "a string constant that holds the text of a region, append or reverse call (this compiler compiling its own tests) keeps its bytes under the untraced build: the call renames run on code lines only, else the declared array length no longer matches and clang rejects the module")
fn oracle -> String
  "  %r = call tailcc %Val @prelude$2EarenaRun(%Val %f)\n  %r = call tailcc %Val @prelude$2ElistAppend(%Val %a, %Val %b)\n  %r = call tailcc %Val @prelude$2ElistReverse(%Val %a)\n"


fn ! testMode libs: rc/Libs dir: String mode: String -> Bool
  (match (lk/linkEntry! (fixture))
    ((err ds) (do (assert false (str "fixture links: " (rc/diagText ds))) false))
    ((ok m) (match (llvm/emitLlvmProgramNativeWith! m (str m.name ".main") mode)
              ((err ds) (do (assert false (str mode " emits: " (rc/diagText ds))) false))
              ((ok code)
                (let [(ll (str dir "/strConstLen." mode ".ll")) (exe (str dir "/strConstLen." mode))]
                  (match (fileWrite ll code)
                    ((err e) (do (assert false (str "cannot write " ll ": " e)) false))
                    ((ok _) (let [(linked (rc/sh (rc/linkCmd libs mode ll exe)))]
                              (do                                   (assert (= linked.exitCode 0) (str mode " links: " linked.stderr))
                                  (if (= linked.exitCode 0)
                                    (let [(run (rc/sh (rc/shellQuote exe)))]
                                      (do (assert (= run.exitCode 0) (str mode " runs: " run.stderr))
                                          (assert (= run.stdout (oracle)) (str mode " prints the constants unchanged: " run.stdout))
                                          true))
                                    false))))))))))

fn ! clean dir: String -> Bool
  (let [(names (resultOr (dirList dir) (list)))]
    (do (fold (fn [(acc Bool) (n String)] -> Bool (and (ok? (pathRemove (str dir "/" n))) acc)) true names)
        (ok? (pathRemove dir))))

fn ! runTests -> Bool
  (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/strConstLenTest." (procSelf) "." (monotonicNs)))
        (made (dirCreate dir))]
    (do (assert (ok? made) "work directory created")
        (match (rc/runtimes!)
          ((err e) (assert false (str "runtimes: " e)))
          ((ok libs) (do (assert (testMode libs dir "notrace") "untraced RC build")
                         (assert (testMode libs dir "notraceStats") "untraced counted RC build"))))
        (assert (clean dir) "work directory removed")
        true))
