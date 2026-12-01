(module asl-target-llvm/tests/strEqTest
  :x [runTests]
  :i [(asl-ir/link :a lk)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/tests/rcTest :a rc)
      (asl-tools/fleet/perf :a pf)])

fn fixture -> String
  "asl/packages/asl-target-llvm/tests/fixtures/strEq/strEq.asl"

fn lockPath -> String
  "asl/packages/asl-target-llvm/tests/fixtures/strEq/strEq.lock.asn"

fn ! build! libs: rc/Libs dir: String mode: String -> (Result String String)
  (match (lk/linkEntry! (fixture))
    ((err ds) (err (str "fixture links: " (rc/diagText ds))))
    ((ok m) (match (llvm/emitLlvmProgramNativeWith! m (str m.name ".main") mode)
              ((err ds) (err (str "fixture emits in mode " mode ": " (rc/diagText ds))))
              ((ok code)
                (let [(ll (str dir "/strEq." mode ".ll")) (exe (str dir "/strEq." mode))]
                  (match (fileWrite ll code)
                    ((err e) (err (str "cannot write " ll ": " e)))
                    ((ok _) (let [(linked (rc/sh (rc/linkCmd libs mode ll exe)))]
                              (if (!= linked.exitCode 0) (err (str "fixture " mode " links: " linked.stderr)) (ok exe))))))))))

; (:m :ref TYPED-STR-EQ :do "oracle computed outside ASL (python over the same lists): the 7x7 equality matrix of short strings and fresh copies as bits, a literal against a built copy, != on literals, and the sum of the literal-chain classes of the 43 probe names")
fn want -> String
  "282579874152705 eq ne 820\n"

fn ! testCheck libs: rc/Libs dir: String mode: String -> Bool
  (match (build! libs dir mode)
    ((err e) (do (assert false e) false))
    ((ok exe) (let [(run (rc/sh (str "env -u ASL_RC_STATS " (rc/shellQuote exe) " check")))]
                (do (assert (= run.exitCode 0) (str mode " exits 0: " run.stderr))
                    (assert (= run.stdout (want)) (str mode " gives the String equality oracle: " run.stdout))
                    (refute (stringContains? run.stderr "Sanitizer") (str mode " reads no freed or foreign bytes: " run.stderr))
                    true))))

; (:m :ref TYPED-STR-EQ :do "= and != with two String operands stay in opsrt.eq and opsrt.ne: same object, then length, then memcmp, without the call into the generic valEq and its depth and tag dispatch; 1e5 sweeps of the literal chain retire 6.46e9 instructions before and 3.77e9 after (lock); linux /usr/bin/time -v has no instruction count, so the assertion holds on Darwin only")
fn ! testInstr libs: rc/Libs dir: String -> Bool
  (match (build! libs dir "notrace")
    ((err e) (do (assert false e) false))
    ((ok exe) (let [(run (rc/sh (str "/usr/bin/time " (pf/timeFlag) " env -u ASL_RC_STATS " (rc/shellQuote exe) " sweep 100000")))
                    (instr (let [(m (pf/parseTime run.stderr))] m.instr))
                    (maxInstr (rc/statOf (resultOr (fileReadString (lockPath)) "") "maxInstr1e5"))
                    (linux (= (pf/timeFlag) "-v"))]
                (do (assert (= run.exitCode 0) (str "sweep exits 0: " run.stderr))
                    (assert (= run.stdout "82000000\n") (str "1e5 sweeps sum the classes: " run.stdout))
                    (assert (> maxInstr 0) "the lock carries :maxInstr1e5")
                    (assert (or linux (and (> instr 0) (<= instr maxInstr))) (str "1e5 sweeps retire at most " maxInstr " instructions, retired " instr))
                    true))))

fn ! clean dir: String -> Bool
  (let [(names (resultOr (dirList dir) (list)))]
    (do (fold (fn [(acc Bool) (n String)] -> Bool (and (ok? (pathRemove (str dir "/" n))) acc)) true names)
        (ok? (pathRemove dir))))

fn ! runTests -> Bool
  (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/strEqTest." (procSelf) "." (monotonicNs)))
        (made (dirCreate dir))]
    (do (assert (ok? made) "work directory created")
        (match (rc/runtimes!)
          ((err e) (assert false (str "runtimes: " e)))
          ((ok libs) (do (assert (testCheck libs dir "notrace") "untraced build")
                         (assert (testCheck libs dir "asanNotrace") "untraced build under ASan")
                         (assert (testCheck libs dir "1") "traced RC build")
                         (assert (testInstr libs dir) "String equality skips valEq"))))
        (assert (clean dir) "work directory removed")
        true))
