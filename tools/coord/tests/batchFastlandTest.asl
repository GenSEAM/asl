(module asl-tools/coord/tests/batchFastlandTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "batchFastlandTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuNow dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! dir)) (pf/cuIn id "absent" "" ""))

fn ! store! root: String name: String -> String
  (let [(dir (str root "/" name))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (_ (map (fn [(id String)] -> Bool (ok? (st/put! dir (with (pf/unitIn id "true") :owns (list (str id ".txt")))))) (list "A" "B" "C")))
        (_ (map (fn [(id String)] -> Bool (ok? (cd/writeCUnit! dir (pf/cuIn id "merging" "" "")))) (list "A" "B" "C")))]
    dir)

fn ! logOf dir: String name: String -> (List String)
  (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines (resultOr (fileReadString (str dir "/" name)) "")))

; (:m :do "check: red whenever the tried members hold the unit named bad (signature red:ID), every call is logged; ff: logs the landed ids and answers true")
fn ! run! dir: String bad: String -> Int64
  (cd/fastlandRun! (ctxOf dir) (list "A" "B" "C")
    (fn [(landed (List String)) (members (List String))] -> (Pair Bool String)
      (let [(_ (fileAppend (str dir "/checks.log") (str (stringJoin landed ",") "|" (stringJoin members ",") "\n")))]
        (if (listContains? members bad) (pair false (str "red:" bad)) (pair true ""))))
    (fn [(landed (List String))] -> Bool
      (let [(_ (fileAppend (str dir "/ff.log") (str (stringJoin landed ",") "\n")))] true)))

; (:m :ref COND-TRACK :do "gate: 3 merging units, B red: A and C merge, B returns to ready with the signature of its red and fails 1, dev is fast-forwarded once with A,C; an all-green batch is one check and one ff of A,B,C; the bisect needs 5 checks for one red of 3 (not one refusal of the whole batch); a unit not waiting for a merge is refused")
fn ! runTests -> Bool
  (let [(root (pf/scratch "batchFastland" "b"))
        (_ (pf/cleanup root))
        (d1 (store! root "red"))
        (n1 (run! d1 "B"))
        (d2 (store! root "green"))
        (n2 (run! d2 "none"))
        (d3 (store! root "refuse"))
        (_ (cd/writeCUnit! d3 (pf/cuIn "C" "writing" "" "")))
        (n3 (run! d3 "none"))
        (j1 (resultOr (fileReadString (cd/journalPath d1)) ""))
        (j3 (resultOr (fileReadString (cd/journalPath d3)) ""))
        (a (cuNow d1 "A").st)
        (b (cuNow d1 "B"))
        (c (cuNow d1 "C").st)
        (ff1 (logOf d1 "ff.log"))
        (ck1 (logOf d1 "checks.log"))
        (ff2 (logOf d2 "ff.log"))
        (ck2 (logOf d2 "checks.log"))
        (d4 (store! root "tick"))
        (req (cd/requestBatchLand! d4 (list "A" "B")))
        (_ (cd/tickRepo! (ctxOf d4)))
        (j4 (resultOr (fileReadString (cd/journalPath d4)) ""))
        (_ (pf/cleanup root))]
    (do (assert (and req (and (stringContains? j4 "(:batchLand :unit \"A\" :verdict \"refused\" :sig \"no dev repo\"") (not (fileExists? (cd/batchLandPath d4))))) (str "the tick drains a batchLand row (no dev repo here, so both are refused loudly): " j4))
        (assert (= n1 2) (str "two land: " (stringFromInt64 n1)))
        (assert (and (= a "merged") (= c "merged")) (str "A and C merged: " a " " c))
        (assert (and (= b.st "ready") (and (= b.fails 1) (stringContains? b.sig "red:B"))) (str "B returns to its writer with its signature: " b.st " " b.sig))
        (assert (= ff1 (list "A,C")) (str "dev fast-forwards once with A,C: " (stringJoin ff1 "|")))
        (assert (= (listLength ck1) 5) (str "bisect: A,B,C then A then B,C then B then C is 5 checks: " (stringJoin ck1 "|")))
        (assert (and (stringContains? j1 "(:batchLand :unit \"B\" :verdict \"back\"") (stringContains? j1 "(:batchLand :unit \"A\" :verdict \"landed\"")) "one journal row per unit")
        (assert (and (= n2 3) (= ff2 (list "A,B,C")) (= (listLength ck2) 1)) (str "all green: one check, one ff: " (stringJoin ff2 "|") " " (stringFromInt64 (listLength ck2))))
        (assert (and (= n3 2) (stringContains? j3 "(:batchLand :unit \"C\" :verdict \"refused\"")) (str "a writing unit is refused, the other two land: " j3))
        true))
