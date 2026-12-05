(module asl-tools/coord/tests/admitRefusalViolationTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd)])

; (:m :do "an admission refusal whose red entry's :ev starts with a long refs-skipped note and then carries one violation")
fn longOut -> String
  (str "(:admission :verdict refused :branch \"b\" :onto \"o\" :red ((\"audit consistency\" :ev \"(:meta :refs :skipped :reason \\\"" (stringRepeat "no ledger row for the cited ref so it was not resolved " 8) "\\\") (:violation :file \\\"asl/tools/audit/verify.asl\\\" :line 5 :kind :definitionMissing :ev \\\"blank line\\\")\")) :assertLoss () :baseRed ())")

; (:m :ref VERDICT-ESCAPE-NEST :do "the same refusal with the violation escaped three layers deep (\\\\\\\" for each quote)")
fn nestedOut -> String
  (str "(:admission :verdict refused :branch \"b\" :onto \"o\" :red ((\"audit consistency\" :ev \"(:meta :refs :skipped :reason \\\\\\\"" (stringRepeat "no ledger row for the cited ref so it was not resolved " 8) "\\\\\\\") (:violation :file \\\\\\\"asl/packages/asl-utils/src/words.asl\\\\\\\" :line 5 :kind :definitionMissing :ev \\\\\\\"blank line\\\\\\\")\")) :assertLoss () :baseRed ())")

; (:m :ref COND-TRACK :do "gate: the admitRed signature (what the fix-round brief carries) holds the violation's file, line and kind even behind a refs note longer than the clip; a refusal without a violation keeps its plain signature")
fn ! runTests -> Bool
  (let [(r (cd/admitResOf 1 (longOut) 9))
        (nested (cd/admitResOf 1 (nestedOut) 9))
        (plain (cd/admitResOf 1 "(:admission :verdict refused :branch \"b\" :onto \"o\" :red ((\"suiteA\")) :assertLoss () :baseRed ())" 9))]
    (do (assert (stringStartsWith? r.sig "admitRed: (:violation ") (str "violations come first: " r.sig))
        (assert (and (stringContains? r.sig "verify.asl") (stringContains? r.sig ":line 5") (stringContains? r.sig ":kind :definitionMissing")) (str "file, line and kind survive: " r.sig))
        (assert (stringContains? nested.sig ":file \"asl/packages/asl-utils/src/words.asl\"") (str "a 3-layer escaped violation keeps its file name: " nested.sig))
        (assert (= plain.sig "admitRed: (\"suiteA\")") (str "no violation keeps the plain signature: " plain.sig))
        true))
