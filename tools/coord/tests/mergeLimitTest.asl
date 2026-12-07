(module asl-tools/coord/tests/mergeLimitTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd)])

; (:m :ref MERGE-TRAIN-LIMIT :do "gate: a merge train argv carries --limit-s from (:train :mergeLimitS N), 2700 without the key or with a rejected row, and a mergeLimitS outside 60..21600 is a train row error")
fn ! runTests -> Bool
  (let [(none (cd/trainArgvAll "/d" (list "sh/A") ""))
        (set (cd/trainArgvAll "/d" (list "sh/A" "sh/B") "(:train :jobs 2 :mergeLimitS 1800)"))
        (bad (cd/trainArgvAll "/d" (list "sh/A") "(:train :mergeLimitS 5)"))]
    (do (assert (listContains? none "/d/.asl/mem/work") (str "META-STORE-IN-ADMIT: the merge train gets the dev ledger store as --store, so its mergeChecks resolve meta refs: " (stringJoin none " ")))
        (assert (listContains? none "--limit-s") (str "a merge train argv carries --limit-s: " (stringJoin none " ")))
        (assert (= (optionOr (listLast none) "") "2700") (str "default limit 2700: " (stringJoin none " ")))
        (assert (and (listContains? set "--limit-s") (= (optionOr (listLast set) "") "1800")) (str "the configured limit is passed: " (stringJoin set " ")))
        (assert (and (not (listEmpty? (cd/trainErrors "(:train :mergeLimitS 5)"))) (= (optionOr (listLast bad) "") "2700")) (str "a rejected row means the default: " (stringJoin bad " ")))
        (assert (stringContains? (stringJoin none " ") "--class merge") (str "MERGE-TOKEN-RESERVE: the merge train takes its tokens as class merge: " (stringJoin none " ")))
        true))
