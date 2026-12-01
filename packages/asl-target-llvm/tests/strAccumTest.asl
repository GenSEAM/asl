(module asl-target-llvm/tests/strAccumTest
  :x [runTests]
  :i [(asl-ir/link :a lk)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/tests/rcTest :a rc)
      (asl-tools/fleet/perf :a pf)])

fn fixture -> String
  "asl/packages/asl-target-llvm/tests/fixtures/strAccum/strAccum.asl"

fn lockPath -> String
  "asl/packages/asl-target-llvm/tests/fixtures/strAccum/strAccum.lock.asn"

; (:m :ref STR-CONCAT-FAST :do "oracle from the String semantics, taken from the copying build before the change: a shared first argument keeps its text, a grown accumulator still held elsewhere is copied, non-String arguments format as before, and a literal used as the first argument is never changed")
fn want -> String
  (stringJoin (list "base|basex|basey" "41 42 789 89!" "30 9+" "01242 true 1.5" "5a01" "01230123" "<0><1><2><3>" "true 7 100" "1000 6789" "190 9899" "0.."
                    "litx lity lit012 lit012 lit" "")
              "\n")

fn ownCall -> String
  "call %Val @aslStr.own("

fn ownDefine -> String
  "define internal %Val @aslStr.own(ptr %args, i64 %count)"

fn ! build! libs: rc/Libs dir: String mode: String -> (Result (Pair String String) String)
  (match (lk/linkEntry! (fixture))
    ((err ds) (err (str "fixture links: " (rc/diagText ds))))
    ((ok m) (match (llvm/emitLlvmProgramNativeWith! m (str m.name ".main") mode)
              ((err ds) (err (str "fixture emits in mode " mode ": " (rc/diagText ds))))
              ((ok code)
                (let [(ll (str dir "/strAccum." mode ".ll")) (exe (str dir "/strAccum." mode))]
                  (match (fileWrite ll code)
                    ((err e) (err (str "cannot write " ll ": " e)))
                    ((ok _) (let [(linked (rc/sh (rc/linkCmd libs mode ll exe)))]
                              (if (!= linked.exitCode 0)
                                (err (str "fixture " mode " links: " linked.stderr))
                                (ok (pair code exe)))))))))))

fn ! testCheck libs: rc/Libs dir: String mode: String -> Bool
  (match (build! libs dir mode)
    ((err e) (do (assert false e) false))
    ((ok built)
      (let [(code (pairFirst built)) (run (rc/sh (str (rc/shellQuote (pairSecond built)) " check")))]
        (do (assert (= run.exitCode 0) (str mode " exits 0: " run.stderr))
            (assert (= run.stdout (want)) (str mode " prints what the String semantics give: " run.stdout))
            (refute (stringContains? run.stderr "Sanitizer") (str mode " reads no released cell and changes no shared one: " run.stderr))
            (assert (stringContains? code (ownCall)) (str mode " routes str with a first argument to aslStr.own"))
            (assert (stringContains? code (ownDefine)) (str mode " defines aslStr.own once it is called"))
            true))))

; (:m :ref STR-CONCAT-FAST :do "under notraceStats the large cells (over 512 bytes) the runtime hands out for 1e5 one-digit appends: past the first few hundred appends each copying str takes one (about 1e5), a unique accumulator growing in place takes a few dozen (25, 2026-12-01); the one-digit pieces themselves are pooled and not counted here; live cells at exit do not grow with the number of appends or of rounds of the shared and aliased cases, so neither the in-place path nor the copy leaks the old accumulator")
fn ! testCounts libs: rc/Libs dir: String -> Bool
  (match (build! libs dir "notraceStats")
    ((err e) (do (assert false e) false))
    ((ok built)
      (let [(exe (rc/shellQuote (pairSecond built)))
            (big (rc/sh (str exe " accum 100000")))
            (small (rc/sh (str exe " accum 1000")))
            (once (rc/sh (str exe " repeat 1")))
            (many (rc/sh (str exe " repeat 20")))
            (cells (rc/statOf big.stderr "large"))
            (line (- (stringLength (want)) 1))]
        (do (assert (= big.exitCode 0) (str "accum 1e5 exits 0: " big.stderr))
            (assert (= big.stdout "100000 869740\n") (str "accum 1e5 prints its length and checksum: " big.stdout))
            (assert (and (> cells 0) (< cells 2000)) (str "1e5 appends to a unique accumulator take fewer than 2000 large cells, took " cells ": " big.stderr))
            (assert (= (rc/liveOf big.stderr) (rc/liveOf small.stderr)) (str "live cells at exit do not grow from 1e3 to 1e5 appends: " small.stderr " / " big.stderr))
            (assert (= many.stdout (str (* 20 line) "\n")) (str "20 rounds of the shared, aliased and non-String cases print 20 times the oracle length: " many.stdout))
            (assert (= (rc/liveOf many.stderr) (rc/liveOf once.stderr)) (str "live cells at exit do not grow from 1 to 20 rounds of those cases: " once.stderr " / " many.stderr))
            true))))

fn ! lockText -> String
  (resultOr (fileReadString (lockPath)) "")

; (:m :ref STR-CONCAT-FAST :do "instructions retired for 1e4 and 1e5 appends under the untraced build (the CLI default) against the adopted bounds of the lock row: copying costs 72.6e6 and 3450e6, 47x for 10x n; linux /usr/bin/time -v reports no instruction count (-1), so there the allocation gate above carries the claim")
fn ! instrOf exe: String n: Int64 -> Int64
  (let [(run (rc/sh (str "/usr/bin/time " (pf/timeFlag) " " exe " accum " n)))]
    (if (= run.exitCode 0) (let [(m (pf/parseTime run.stderr))] m.instr) -2))

fn ! testInstr libs: rc/Libs dir: String -> Bool
  (match (build! libs dir "notrace")
    ((err e) (do (assert false e) false))
    ((ok built)
      (let [(exe (rc/shellQuote (pairSecond built)))
            (lock (lockText))
            (maxInstr (rc/statOf lock "maxInstr1e5"))
            (maxRatio (rc/statOf lock "maxRatio"))
            (small (instrOf exe 10000))
            (big (instrOf exe 100000))
            (linux (= (pf/timeFlag) "-v"))]
        (do (assert (and (> maxInstr 0) (> maxRatio 0)) (str "the lock row carries :maxInstr1e5 and :maxRatio: " lock))
            (assert (or linux (and (> small 0) (<= big maxInstr))) (str "1e5 appends retire at most " maxInstr " instructions, retired " big " (1e4: " small ")"))
            (assert (or linux (<= big (* small maxRatio))) (str "10x the appends cost at most " maxRatio "x the instructions: 1e4 " small ", 1e5 " big))
            true))))

fn ! clean dir: String -> Bool
  (let [(names (resultOr (dirList dir) (list)))]
    (do (fold (fn [(acc Bool) (n String)] -> Bool (and (ok? (pathRemove (str dir "/" n))) acc)) true names)
        (ok? (pathRemove dir))))

fn ! runTests -> Bool
  (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/strAccumTest." (procSelf) "." (monotonicNs)))
        (made (dirCreate dir))]
    (do (assert (ok? made) "work directory created")
        (match (rc/runtimes!)
          ((err e) (assert false (str "runtimes: " e)))
          ((ok libs) (do (assert (testCheck libs dir "notrace") "untraced RC build")
                         (assert (testCheck libs dir "asanNotrace") "untraced RC build under ASan")
                         (assert (testCheck libs dir "1") "traced RC build")
                         (assert (testCounts libs dir) "a unique accumulator grows in place")
                         (assert (testInstr libs dir) "appends cost linear instructions"))))
        (assert (clean dir) "work directory removed")
        true))
