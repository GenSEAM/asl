(module asl-target-llvm/tests/rcHashKeyLeakTest
  :x [runTests]
  :i [(asl-ir/link :a lk)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/rcVerify :a rcv)
      (asl-target-llvm/tests/rcTest :a rc)])

(schema Built
  (:f code String)
  (:f run rc/Captured))

fn fixture -> String
  "asl/packages/asl-target-llvm/tests/fixtures/rcHashKeyLeak/keyLoop.asl"

fn want -> String
  "keys 111 hits 760 joined 1518\n"

fn ! build! libs: rc/Libs dir: String mode: String verify: Bool -> (Result Built String)
  (match (lk/linkEntry! (fixture))
    ((err ds) (err (str "fixture links: " (rc/diagText ds))))
    ((ok m) (match (llvm/emitLlvmProgramNativeWith! m (str m.name ".main") mode)
              ((err ds) (err (str "fixture emits in mode " mode ": " (rc/diagText ds))))
              ((ok code) (match (if verify (rcv/verifyText code) (ok code))
                           ((err e) (err (str "verify pass: " e)))
                           ((ok text) (let [(tag (str mode (if verify ".verify" "")))
                                            (ll (str dir "/keyLoop." tag ".ll")) (exe (str dir "/keyLoop." tag))]
                                        (match (fileWrite ll text)
                                          ((err e) (err (str "cannot write " ll ": " e)))
                                          ((ok _) (let [(linked (rc/sh (rc/linkCmd libs mode ll exe)))]
                                                    (if (!= linked.exitCode 0)
                                                      (err (str tag " links: " linked.stderr))
                                                      (ok (Built :code code :run (rc/sh (rc/shellQuote exe)))))))))))))))

fn hashKeyBody code: String -> String
  (match (stringIndexOf code "define tailcc i64 @prelude$2EpreludeHashKey(")
    ((none) "")
    ((some at) (let [(rest (optionOr (stringSlice code at (stringLength code)) ""))]
                 (optionOr (listHead (stringSplit rest "\n}")) ""))))

; (:m :ref NOTRACE-LEAK-SLICEOR :do "sliced String keys go through hashMapHas?, hashMapSet and hashMapGetOr in loops: under the verify build no key is left at exit; before the fix the native preludeHashKey kept one reference of every String key it hashed")
fn ! testVerify libs: rc/Libs dir: String -> Bool
  (match (build! libs dir "notraceStats" true)
    ((err e) (do (assert false e) false))
    ((ok b) (do (assert (= b.run.exitCode 0) (str "the key loop exits 0 under verify: " b.run.exitCode " " (optionOr (stringSlice b.run.stderr 0 2000) b.run.stderr)))
                (assert (= b.run.stdout (want)) (str "the key loop counts keys, hits and joined bytes: " b.run.stdout))
                (assert (stringContains? b.run.stderr "(:rcVerify :ok :cells ") (str "no key string is left at exit: " (optionOr (stringSlice b.run.stderr 0 2000) b.run.stderr)))
                (refute (stringContains? b.run.stderr ":leak") (str "no leak is listed: " (optionOr (stringSlice b.run.stderr 0 2000) b.run.stderr)))
                (assert (= (- (listLength (stringSplit (hashKeyBody b.code) "@aslRcDrop(%Val %hashArg0)")) 1) 1) (str "the native preludeHashKey, whose key flag is owned, drops it exactly once: " (hashKeyBody b.code)))
                true)))

fn ! testMode libs: rc/Libs dir: String mode: String -> Bool
  (match (build! libs dir mode false)
    ((err e) (do (assert false e) false))
    ((ok b) (do (assert (= b.run.exitCode 0) (str mode " exits 0: " b.run.stderr))
                (assert (= b.run.stdout (want)) (str mode " counts keys, hits and joined bytes: " b.run.stdout))
                (refute (stringContains? b.run.stderr "Sanitizer") (str mode " reads no released key: " b.run.stderr))
                true)))

fn ! clean dir: String -> Bool
  (let [(names (resultOr (dirList dir) (list)))]
    (do (fold (fn [(acc Bool) (n String)] -> Bool (and (ok? (pathRemove (str dir "/" n))) acc)) true names)
        (ok? (pathRemove dir))))

fn ! runTests -> Bool
  (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/rcHashKeyLeakTest." (procSelf) "." (monotonicNs)))
        (made (dirCreate dir))]
    (do (assert (ok? made) "work directory created")
        (match (rc/runtimes!)
          ((err e) (assert false (str "runtimes: " e)))
          ((ok libs) (do (assert (testVerify libs dir) "verify build frees every hashed key")
                         (assert (testMode libs dir "0") "tracing build")
                         (assert (testMode libs dir "asanNotrace") "untraced RC build under ASan"))))
        (assert (clean dir) "work directory removed")
        true))
