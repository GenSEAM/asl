(module asl-tools/coord/tests/requeueArgsTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref CONDUCTOR-REQUEUE-ARGS :do "conductor requeue A B C takes positional ids like --ids A,B,C, an option value is never an id, and no id refuses with exit 1 and writes no request file")
fn ! runTests -> Bool
  (let [(dir (pf/scratch "requeueArgs" "w"))
        (_ (pf/cleanup dir))
        (_ (dirCreate dir))
        (pos (cd/requeueIdsOf (list "requeue" "A" "B" "C" "--store" "/x/y")))
        (mixed (cd/requeueIdsOf (list "requeue" "--store" "/x/y" "A" "--ids" "B,C" "D")))
        (none (cd/requeueIdsOf (list "requeue" "--store" "/x/y")))
        (r1 (cd/requeueCmd! dir (list "requeue" "A" "B" "C" "--store" dir) (list)))
        (written (resultOr (fileReadString (cd/requeuePath dir)) ""))
        (_ (pathRemove (cd/requeuePath dir)))
        (r2 (cd/requeueCmd! dir (list "requeue" "--store" dir) (list)))
        (noFile (not (fileExists? (cd/requeuePath dir))))
        (r3 (cd/requeueCmd! dir (list "requeue" "--all-blocked" "--store" dir) (list "Z1" "Z2")))
        (_ (pf/cleanup dir))]
    (do (assert (= pos (list "A" "B" "C")) (str "positional ids: " (stringJoin pos ",")))
        (assert (= mixed (list "B" "C" "A" "D")) (str "option values are not ids, --ids and positionals combine: " (stringJoin mixed ",")))
        (assert (listEmpty? none) "no ids")
        (assert (and (= (pairFirst r1) 0) (stringContains? (pairSecond r1) ":requested true :units (\"A\" \"B\" \"C\")") (= (count written) 3)) (str "positional request is written: " (pairSecond r1) " " written))
        (assert (and (= (pairFirst r2) 1) (stringContains? (pairSecond r2) ":requested false :why noIds") noFile) (str "no ids refuses and writes nothing: " (pairSecond r2)))
        (assert (and (= (pairFirst r3) 0) (stringContains? (pairSecond r3) "\"Z1\" \"Z2\"")) (str "--all-blocked takes the blocked ids: " (pairSecond r3)))
        true))

fn count text: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines text)))
