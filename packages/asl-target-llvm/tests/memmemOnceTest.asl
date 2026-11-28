(module asl-target-llvm/tests/memmemOnceTest
  :x [runTests]
  :i [(asl-ir/link :a lk)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/tests/rcTest :a rc)])

fn fixture -> String
  "asl/packages/asl-target-llvm/tests/fixtures/memmemOnce/memmemOnce.asl"

; (:m :ref MEMMEM-ONCE :do "a whole-program module carries one @memmem declaration: a program using stringSplit (its native front calls memmem) and stringContains? (the contains runtime does too) once linked with two declare lines, 'invalid redefinition of function memmem'")
fn memmemLines text: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (and (stringContains? l "@memmem(") (or (stringStartsWith? l "declare ") (stringStartsWith? l "define ")))) (stringLines text)))

fn ! testMode libs: rc/Libs dir: String mode: String -> Bool
  (match (lk/linkEntry! (fixture))
    ((err ds) (do (assert false (str "fixture links: " (rc/diagText ds))) false))
    ((ok m) (match (llvm/emitLlvmProgramNativeWith! m (str m.name ".main") mode)
              ((err ds) (do (assert false (str mode " emits: " (rc/diagText ds))) false))
              ((ok code)
                (let [(ll (str dir "/memmemOnce." mode ".ll")) (exe (str dir "/memmemOnce." mode))]
                  (match (fileWrite ll code)
                    ((err e) (do (assert false (str "cannot write " ll ": " e)) false))
                    ((ok _) (let [(linked (rc/sh (rc/linkCmd libs mode ll exe)))]
                              (do (assert (= (memmemLines code) 1) (str mode " one memmem declaration or definition, found " (memmemLines code)))
                                  (assert (= linked.exitCode 0) (str mode " links: " linked.stderr))
                                  (if (= linked.exitCode 0)
                                    (let [(run (rc/sh (rc/shellQuote exe)))]
                                      (do (assert (= run.exitCode 0) (str mode " runs: " run.stderr))
                                          (assert (= run.stdout "3 true false\n") (str mode " prints the oracle: " run.stdout))
                                          true))
                                    false))))))))))

fn ! clean dir: String -> Bool
  (let [(names (resultOr (dirList dir) (list)))]
    (do (fold (fn [(acc Bool) (n String)] -> Bool (and (ok? (pathRemove (str dir "/" n))) acc)) true names)
        (ok? (pathRemove dir))))

fn ! runTests -> Bool
  (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/memmemOnceTest." (procSelf) "." (monotonicNs)))
        (made (dirCreate dir))]
    (do (assert (ok? made) "work directory created")
        (match (rc/runtimes!)
          ((err e) (assert false (str "runtimes: " e)))
          ((ok libs) (do (assert (testMode libs dir "notrace") "untraced RC build")
                         (assert (testMode libs dir "notraceStats") "untraced counted RC build"))))
        (assert (clean dir) "work directory removed")
        true))
