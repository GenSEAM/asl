(module asl-compiler/tests/checkVerdictGivenPathTest
  :x [runTests]
  :i [(asl-tools/nativeTest :a nt)])

fn ! asl1Bin! -> String
  (let [(built (nt/prepareRun "asl/packages/asl-compiler/src/asl1.asl" (nt/fingerprint)))]
    (match built.binary
      ((some bin) bin)
      ((none) (do (assert false (str "asl1.asl builds natively: " built.reason)) ""))))

fn ! tempDir! -> String
  (let [(o (processRun "mktemp -d"))] (stringTrim o.stdout))

; (:m :ref CHECK-VERDICT-GIVEN-PATH :do "the second check of the same content from another mktemp dir is a verdict replay; it must name the second dir as given, never the first dir or the real /private path; the first dir's name is the nonce so every run starts with a miss")
fn ! runTests -> Bool
  (let [(bin (asl1Bin!))
        (one (tempDir!))
        (two (tempDir!))
        (src (str "(module bad :x [f nonce] :i [])\n\nfn f -> Int64\n  (undefinedThing 1)\n\nfn nonce -> String\n  \"" one "\"\n"))
        (w1 (fileWrite (str one "/bad.asl") src))
        (w2 (fileWrite (str two "/bad.asl") src))
        (first (processRun (str bin " check " one "/bad.asl")))
        (second (processRun (str bin " check " two "/bad.asl")))
        (diag ":4:4: [ERR_UNKNOWN_SYMBOL] unbound symbol: undefinedThing\n")
        (cleaned (processRun (str "rm -rf '" one "' '" two "'")))]
    (do (assert (and (ok? w1) (ok? w2)) "both fixtures written")
        (assert (stringStartsWith? one "/") (str "mktemp gives an absolute dir: " one))
        (assert (= first.exitCode 1) (str "first check exits 1, got " first.exitCode))
        (assert (= second.exitCode 1) (str "second check exits 1, got " second.exitCode))
        (assert (stringContains? first.stderr (str one "/bad.asl" diag)) (str "first check names its own given path: " first.stderr))
        (assert (stringContains? second.stderr (str two "/bad.asl" diag)) (str "replayed check names its own given path: " second.stderr))
        (assert (not (stringContains? second.stderr one)) (str "replayed check never names the first dir: " second.stderr))
        (assert (= cleaned.exitCode 0) "temp dirs removed")
        true))
