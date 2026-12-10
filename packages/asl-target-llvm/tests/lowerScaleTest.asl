(module asl-target-llvm/tests/lowerScaleTest
  :x [runTests main]
  :i [(asl-ir/lower :a low)
      (asl-parser/ast :a ast)
      (asl-ir/verify :a vfy)
      (asl-target-llvm :a llvm)
      (asl-tools/nativeTest :a nt)
      (asl-tools/fleet/run :a fr)])

(schema FixtureRun
  (:f failure String)
  (:f exitCode Int64)
  (:f stdout String)
  (:f removed Bool))

fn thisFile -> String
  "asl/packages/asl-target-llvm/tests/lowerScaleTest.asl"

fn listSource n: Int64 -> String
  (let [(items (stringJoin (map (fn [(i Int64)] -> String "1") (range 0 n)) " "))]
    (str "(module scale :x [main])\n(fn main [] -> Int64 (do (list " items ") 0))"))

fn straightSource n: Int64 -> String
  (let [(items (stringJoin (map (fn [(i Int64)] -> String "1") (range 0 n)) " "))]
    (str "(module straight :x [main])\n(fn main [] -> Int64 (do " items "))"))

fn sumRunSource n: Int64 -> String
  (let [(items (stringJoin (map (fn [(i Int64)] -> String "1") (range 0 n)) " "))]
    (str "(module lowerScaleRun :x [main])\n"
         "(fn main [] -> Int64\n"
         "  (let [(total (fold (fn [(acc Int64) (item Int64)] -> Int64 (+ acc item)) 0 (list " items ")))]\n"
         "    (do (println (stringFromInt64 total)) total)))"))

fn brokenRunSource -> String
  "(module lowerScaleBroken :x [main])\n(fn main [] -> Int64 (lowerScaleUnboundSymbol 1))"

fn sourceOf kind: String n: Int64 -> String
  (if (= kind "straight") (straightSource n) (listSource n))

fn ! fixtureDirectory -> String
  (str "/tmp/lowerScale_" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (monotonicNs)))

fn fixtureFailure failure: String -> FixtureRun
  (FixtureRun :failure failure :exitCode -1 :stdout "" :removed false)

fn ! buildAndRun source: String prelude: String directory: String -> FixtureRun
  (match (llvm/emitLlvmSourceWith source prelude "main")
    ((err diagnostics) (fixtureFailure (str "cannot compile runtime fixture: " diagnostics)))
    ((ok llvmText)
      (match (fileWrite (str directory "/sum.ll") llvmText)
        ((err e) (fixtureFailure (str "cannot write generated LLVM: " e)))
        ((ok written)
          (let [(linked (processRun (str "/usr/bin/clang -Wno-override-module -x ir " directory "/sum.ll -x none asl/host/out/libaslrt.a -lm -o " directory "/sum")))]
            (if (!= linked.exitCode 0)
              (fixtureFailure (str "clang failed: " linked.stderr))
              (let [(ran (processRun (str directory "/sum")))]
                (FixtureRun :failure "" :exitCode ran.exitCode :stdout ran.stdout :removed false))))))))

fn ! runFixture source: String directory: String -> FixtureRun
  (match (fileReadString "asl/prelude/prelude.asl")
    ((err e) (fixtureFailure (str "cannot read prelude: " e)))
    ((ok prelude)
      (match (dirCreate directory)
        ((err e) (fixtureFailure (str "cannot create runtime fixture: " e)))
        ((ok created)
          (let [(outcome (buildAndRun source prelude directory))
                (removed (pathRemove directory))]
            (FixtureRun :failure outcome.failure :exitCode outcome.exitCode :stdout outcome.stdout :removed (ok? removed)))))))

; (:m :ref TRAIN-RED-SUITES :do "one measured phase of the lowering pipeline, run in a native child under ASL_GC_STATS=1 so its allocations are counted, not timed: lowerScaleTest red 6 times in node2 trains 2026-11-17..20 on 4000->8000 at most 2.6x because the CPU-time ratio of the two sizes moved with cache contention and allocator state (measured 2.53x serial, 2.84x under a fleet batch); bytes allocated are the same number on an idle or a loaded machine")
fn ! childMain args: (List String) -> (Result Int64 String)
  (let [(kind (optionOr (listGet args 0) ""))
        (n (optionOr (stringToInt64 (optionOr (listGet args 1) "")) -1))]
    (if (< n 0)
      (err "usage: lowerScaleTest KIND N")
      (let [(source (sourceOf kind n))]
        (match (ast/parse source)
          ((err e) (do (println "lowerScale child parse failed:" e) (err "child parse failed")))
          ((ok forms)
            (match (low/lowerModule forms (low/declPositions source))
              ((err ds) (do (println "lowerScale child lower diagnostics:" ds) (err "child lowering failed")))
              ((ok m) (match (vfy/verifySsa m)
                        ((err ds) (do (println "lowerScale child SSA diagnostics:" ds) (err "child SSA verification failed")))
                        ((ok _) (do (println (str "lowerScaleChild " kind " " n " lowered")) (ok 0)))))))))))

fn ! main args: (List String) -> (Result Int64 String)
  (childMain args)

fn statsLine text: String -> String
  (optionOr (listHead (filter (fn [(line String)] -> Bool (stringStartsWith? line "(:gcStats ")) (stringSplit text "\n"))) "")

fn bytesAllocated line: String -> Int64
  (let [(tokens (filter (fn [(t String)] -> Bool (not (stringEmpty? t))) (stringSplit line " ")))]
    (match (listIndexOf tokens ":bytesAllocated")
      ((some i) (optionOr (stringToInt64 (stringReplace (optionOr (listGet tokens (+ i 1)) "") ")" "")) -1))
      ((none) -1)))

; (:m :ref TRAIN-RED-SUITES :do "bytes the native child allocates to parse, lower and verify a source of n items, read from its one gcStats line; the child is built by nativeTest in run mode, so both sizes execute the same compiled code in a fresh process and load cannot move the figure")
fn ! runBytes kind: String n: Int64 -> Int64
  (let [(built (nt/prepareRun (thisFile) (nt/fingerprint)))]
    (match built.binary
      ((none) (do (assert false (str "lowerScaleTest builds natively: " built.reason)) -1))
      ((some bin)
       (let [(done (fr/runOneLimited (fr/job (list bin kind (stringFromInt64 n)) "." (fr/childEnv (list "ASL_GC_STATS=1"))) (fr/limits 300 4)))
             (bytes (bytesAllocated (statsLine done.out)))]
         (do (assert (= done.exit 0) (str kind " " n " run exits 0 (" done.verdict "): " done.out))
             (assert (stringContains? done.out (str "lowerScaleChild " kind " " (stringFromInt64 n) " lowered")) (str kind " " n " child lowered and verified the whole body: " done.out))
             (assert (> bytes 0) (str kind " " n " reports bytesAllocated: " done.out))
             bytes)))))

fn ratio b: Int64 a: Int64 -> Int64
  (/ (* 1000 b) (max 1 a))

fn measured source: String -> Bool
  (match (low/lowerSource source)
    ((err ds) false)
    ((ok m) (match (llvm/emitLlvmProgram m "main")
             ((err ds) false)
             ((ok text) true))))

fn ! testLiteralScales -> Bool
  (let [(listSmall (runBytes "list" 4000))
        (listLarge (runBytes "list" 8000))
        (straightSmall (runBytes "straight" 4000))
        (straightLarge (runBytes "straight" 8000))
        (listRatio (ratio listLarge listSmall))
        (straightRatio (ratio straightLarge straightSmall))]
    (do
      (println "lowerScale bytes list 4000/8000:" listSmall listLarge "straight 4000/8000:" straightSmall straightLarge "ratios" listRatio straightRatio)
      (assert (measured (straightSource 8000)) "8000-expression straight-line source lowers and emits")
      (assert (measured (listSource 8000)) "8000-element list literal source lowers and emits")
      (assert (and (> listSmall 0) (> listLarge 0)) "both list-literal lowering allocations are measured")
      (assert (and (> straightSmall 0) (> straightLarge 0)) "both straight-line lowering allocations are measured")
      (assert (> listLarge listSmall) "the 8000 list literal allocates more than the 4000 one")
      (assert (> straightLarge straightSmall) "the 8000 straight-line body allocates more than the 4000 one")
      (assert (> listRatio 1000) (str "the 8000 list literal allocates more than the 4000 one: " (stringFromInt64 listRatio)))
      (assert (> straightRatio 1000) (str "the 8000 straight-line body allocates more than the 4000 one: " (stringFromInt64 straightRatio)))
      (assert (<= listRatio 2300) (str "lowering 4000->8000 list literal allocates at most 2.3x, got " (stringFromInt64 listRatio)))
      (assert (<= straightRatio 2300) (str "lowering 4000->8000 straight-line body allocates at most 2.3x, got " (stringFromInt64 straightRatio)))
      true))

; (:m :ref TRAIN-RED-SUITES :do "the deterministic gate is not vacuous: each measured ratio is above 1x and the same byte counts judged against a limit 5% below the measured ratio are red, so a superlinear regression (or a fixed allocator figure) fails the gate instead of passing it")
fn ! testGateSensitivity -> Bool
  (let [(small (runBytes "straight" 4000))
        (large (runBytes "straight" 8000))
        (measuredRatio (ratio large small))
        (tightened (- measuredRatio 50))]
    (do
      (println "lowerScale gate sensitivity: small" small "large" large "measured" measuredRatio "tightened" tightened)
      (assert (and (> small 0) (> large 0)) "both sensitivity allocations are measured")
      (assert (> measuredRatio 1000) (str "the 8000 body allocates more than the 4000 body: " (stringFromInt64 measuredRatio)))
      (assert (not (<= (* large 1000) (* small tightened))) (str "a limit 5% under the measured ratio is red: " (stringFromInt64 tightened)))
      (assert (<= (* large 1000) (* small (+ measuredRatio 1))) (str "the measured ratio passes its own limit: " (stringFromInt64 measuredRatio)))
      true))

fn ! testSumRuns -> Bool
  (let [(directory (fixtureDirectory))
        (outcome (runFixture (sumRunSource 6000) directory))]
    (do
      (assert (= outcome.failure "") (str "6000-element runtime fixture failed: " outcome.failure))
      (assert (= outcome.exitCode (mod 6000 256)) (str "runtime exit was " outcome.exitCode))
      (assert (= outcome.stdout "6000\n") (str "runtime sum output was " outcome.stdout))
      (assert outcome.removed "runtime fixture directory removal succeeded")
      (assert (not (fileExists? directory)) (str "runtime fixture directory remains: " directory))
      true))

fn ! testFailedFixtureRemoved -> Bool
  (let [(directory (fixtureDirectory))
        (outcome (runFixture (brokenRunSource) directory))]
    (do
      (assert (!= outcome.failure "") "an unbound symbol fails the runtime fixture compile")
      (assert (= outcome.exitCode -1) "a fixture that failed to compile does not run")
      (assert outcome.removed "failed runtime fixture directory removal succeeded")
      (assert (not (fileExists? directory)) (str "failed runtime fixture directory remains: " directory))
      true))

fn ! runTests -> Bool
  (do
    (assert (testFailedFixtureRemoved) "runtime fixture is removed after a failed compile")
    (assert (testLiteralScales) "list literal and straight-line lowering/verification scaling")
    (assert (testGateSensitivity) "the allocation gate is sensitive and not vacuous")
    (assert (testSumRuns) "6000-element all-ones list compiles, runs, and prints its sum")
    true)
