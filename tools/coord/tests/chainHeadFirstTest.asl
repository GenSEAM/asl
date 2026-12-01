(module asl-tools/coord/tests/chainHeadFirstTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

fn ctxOf store: String -> cd/Ctx
  (cd/Ctx :dir store :holder "chainHeadFirstTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn unitAfter id: String after: (List String) -> st/Task
  (with (pf/unitIn id "true") :after after)

; (:m :do "a chain: H blocked on a review defect at fails 2 for ageMin minutes, D1 and D2 queued after H, D3 after D1; X blocked at fails 2 with nobody waiting; Y blocked at fails 0 with one unit E1 after it")
fn ! chainStore! root: String name: String ageMin: Int64 -> String
  (let [(dir (str root "/" name))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (now (/ (nowNs) 1000000))
        (since (- now (* ageMin 60000)))
        (_ (map (fn [(u st/Task)] -> Bool (ok? (st/put! dir u)))
                (list (unitAfter "H" (list)) (unitAfter "D1" (list "H")) (unitAfter "D2" (list "H")) (unitAfter "D3" (list "D1")) (unitAfter "X" (list)) (unitAfter "Y" (list)) (unitAfter "E1" (list "Y")))))
        (_ (cd/writeCUnit! dir (with (pf/cuIn "H" "blocked" "" "") :fails 2 :sig "review: a real defect" :since since)))
        (_ (cd/writeCUnit! dir (with (pf/cuIn "X" "blocked" "" "") :fails 2 :sig "review: other" :since since)))
        (_ (cd/writeCUnit! dir (with (pf/cuIn "Y" "blocked" "" "") :fails 0 :sig "gates: red" :since since)))
        (_ (map (fn [(id String)] -> Bool (ok? (cd/writeCUnit! dir (pf/cuIn id "queued" "" "")))) (list "D1" "D2" "D3" "E1")))]
    dir)

fn ! unitsOf! dir: String -> (List st/Task)
  (resultOr (st/readUnits! dir) (list))

fn ! alarmRows dir: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:chainHeadAlarm ")) (stringLines (resultOr (fileReadString (cd/journalPath dir)) "")))

; (:m :ref COND-TRACK :do "gate: a blocked head with dependents ranks first and is never skipped by its fail count, a blocked unit with no dependents at fails 2 is; an alarm row (unit, dependents, ageM) fires for a unit with 2 or more dependents blocked past 60 minutes (61 fires, 59 does not) and once per blocking episode")
fn ! runTests -> Bool
  (let [(root (pf/scratch "chainHeadFirst" "c"))
        (_ (pf/cleanup root))
        (d61 (chainStore! root "m61" 61))
        (d59 (chainStore! root "m59" 59))
        (order (cd/triageOrder (unitsOf! d61) (cd/readCUnits! d61)))
        (cus (cd/readCUnits! d61))
        (h (optionOr (listFind (fn [(c cd/CUnit)] -> Bool (= c.id "H")) cus) (pf/cuIn "H" "absent" "" "")))
        (x (optionOr (listFind (fn [(c cd/CUnit)] -> Bool (= c.id "X")) cus) (pf/cuIn "X" "absent" "" "")))
        (fired61 (cd/chainHeadAlarm! (ctxOf d61) (unitsOf! d61)))
        (again61 (cd/chainHeadAlarm! (ctxOf d61) (unitsOf! d61)))
        (fired59 (cd/chainHeadAlarm! (ctxOf d59) (unitsOf! d59)))
        (rows61 (alarmRows d61))
        (rows59 (alarmRows d59))
        (_ (pf/cleanup root))]
    (do (assert (= (map (fn [(p (Pair String Int64))] -> String (str (pairFirst p) ":" (stringFromInt64 (pairSecond p)))) order) (list "H:3" "Y:1" "X:0")) (str "triage picks the head with 3 dependents first, then 1, then 0: " (stringJoin (map (fn [(p (Pair String Int64))] -> String (str (pairFirst p) ":" (stringFromInt64 (pairSecond p)))) order) " ")))
        (assert (not (cd/triageSkips? h 3)) "a head with dependents is not skipped at fails 2")
        (assert (cd/triageSkips? x 0) "a unit nobody waits on is skipped at fails 2")
        (assert (and (= fired61 1) (= again61 0) (= (listLength rows61) 1)) (str "one alarm at 61 minutes, none again: " (stringFromInt64 fired61) " " (stringFromInt64 again61)))
        (assert (and (stringContains? (optionOr (listHead rows61) "") "(:chainHeadAlarm :unit \"H\" ") (stringContains? (optionOr (listHead rows61) "") " :dependents 3 :ageM 61 ")) (str "the row names unit, dependents and age: " (stringJoin rows61 " | ")))
        (assert (and (= fired59 0) (listEmpty? rows59)) (str "no alarm at 59 minutes: " (stringFromInt64 fired59)))
        true))
