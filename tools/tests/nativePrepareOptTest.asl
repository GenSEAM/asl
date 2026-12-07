(module asl-tools/tests/nativePrepareOptTest
  :x [runTests]
  :i [(asl-tools/nativeTest :a nt) (asl-ir/link :a lk)])

; (:m :ref NATIVETEST-SHARE :do "prepare builds a fixture at the opt level of a suite build, so its module objects carry the suite build key and are reused, not compiled again at -O2: conductorTest, healTest and storeTest each compiled conductor a second time (393 s clang on node2, 2026-12-05)")
fn unitAt -> lk/LinkUnit
  (lk/LinkUnit :path "/r/m/a.asl" :name "m/a" :forms (list) :positions (mapEmpty) :imports (list))

fn ! testPrepareSharesSuiteKey -> Bool
  (let [(u (unitAt))
        (suiteOpt (nt/optLevelFor "test"))
        (prepOpt (nt/optLevelFor (nt/prepareCommandMode)))
        (kSuite (nt/unitKeyIn "/r" "fp1" suiteOpt u (mapEmpty) false (list)))
        (kPrep (nt/unitKeyIn "/r" "fp1" prepOpt u (mapEmpty) false (list)))
        (kRun (nt/unitKeyIn "/r" "fp1" (nt/optLevelFor "run") u (mapEmpty) false (list)))
        (envFree (not (some? (envGet "ASL_NATIVE_OPT"))))]
    (do
      (assert (= prepOpt suiteOpt) "prepare compiles at the suite build opt level")
      (assert (= kPrep kSuite) "a fixture module has the key of the suite module, so the object is reused: no new object is compiled")
      (assert (or (not envFree) (!= kRun kSuite)) "a plain run build keeps its own opt level and key")
      true))

; (:m :ref NATIVETEST-PREPARE-OPT :do "a fixture runs its main as a run does: its entry is run when main is exported, none otherwise, and a main with args gets them forwarded")
fn ! testFixtureEntryIsRun -> Bool
  (let [(withMain "(module a/c :x [main other] :i [])\n\nfn ! main args: (List String) -> (Result Int64 String)\n  (ok 0)\n")
        (noMain "(module a/b :x [helper runTests] :i [])\n\nfn helper -> Int64\n  1\n")]
    (do
      (assert (nt/modeRunsMain? "fixture") "a fixture runs its main")
      (assert (nt/modeRunsMain? "run") "a run runs its main")
      (refute (nt/modeRunsMain? "test") "a test does not run main")
      (refute (nt/modeRunsMain? "eval") "eval has its own entry")
      (assert (= (nt/entryFor "fixture" withMain) (some "run")) "a fixture with main enters at run, as a run does")
      (assert (= (nt/entryFor "fixture" withMain) (nt/entryFor "run" withMain)) "fixture and run share the entry")
      (assert (= (nt/entryFor "test" withMain) (some "main")) "a test build keeps entryOf")
      (assert (none? (nt/entryFor "fixture" noMain)) "a fixture without main has no entry, even with runTests exported")
      (assert (nt/mainTakesArgs withMain) "the fixture main takes arguments")
      (assert (!= (nt/wrapperSource "a/c" "run" true) (nt/wrapperSource "a/c" "run" false)) "a fixture main with args gets them forwarded by its wrapper")
      true))

fn ! runTests -> Bool
  (and (testPrepareSharesSuiteKey) (testFixtureEntryIsRun))
