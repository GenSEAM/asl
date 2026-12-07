(module asl-checker/tests/exhaustiveMatchTest
  :x [runTests RunTests]
  :i [(asl-checker/match :a m) (asl-tools/fleet/run :a fr)])

fn host -> String
  "bin/asl"

fn ! run argv: (List String) cwd: String -> fr/Done
  (fr/runOneLimited (fr/job argv cwd (fr/childEnv (list))) (fr/limits 120 16))

fn ! testTwoVariantMissingRejected -> Bool
  (let [(made (run (list "mktemp" "-d") "."))
        (work (stringReplace made.stdout "\n" ""))
        (src (str work "/missing.asl"))
        (written (fileWrite src (m/missingVariantSource "missing")))
        (r (run (list (host) "check" src) "."))
        (out (str r.stdout r.stderr))]
    (do
      (assert (= made.exit 0) "mktemp -d makes a work directory")
      (assert (ok? written) "missing-variant source written")
      (assert (!= r.exit 0) (str "non-exhaustive 2-variant match is rejected; got exit " (stringFromInt64 r.exit) " out " out))
      (assert (m/reportsMissing? out "beta") (str "diagnostic names the missing variant beta; got " out))
      (assert (= (run (list "rm" "-rf" work) "/").exit 0) "work directory removed")
      true))

fn ! testTwoVariantCompleteAccepted -> Bool
  (let [(made (run (list "mktemp" "-d") "."))
        (work (stringReplace made.stdout "\n" ""))
        (src (str work "/complete.asl"))
        (written (fileWrite src (m/completeVariantSource "complete")))
        (r (run (list (host) "check" src) "."))
        (out (str r.stdout r.stderr))]
    (do
      (assert (= made.exit 0) "mktemp -d makes a work directory")
      (assert (ok? written) "complete-variant source written")
      (assert (= r.exit 0) (str "exhaustive 2-variant match is accepted; got exit " (stringFromInt64 r.exit) " out " out))
      (assert (= (run (list "rm" "-rf" work) "/").exit 0) "work directory removed")
      true))

fn ! runTests -> Bool
  (do
    (assert (testTwoVariantMissingRejected) "testTwoVariantMissingRejected passed")
    (assert (testTwoVariantCompleteAccepted) "testTwoVariantCompleteAccepted passed")
    true)

fn ! RunTests -> Bool
  (runTests)
