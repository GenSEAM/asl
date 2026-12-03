(module asl-tools/coord/tests/writeNotGatedTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

fn ctxWith dir: String tokens: Int64 allow: Int64 -> cd/Ctx
  (cd/Ctx :dir dir :holder "writeNotGatedTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace tokens allow))

fn unitOwn id: String -> st/Task
  (with (pf/unitIn id "true") :owns (list (str id ".txt")))

fn ! cuNow dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! dir)) (pf/cuIn id "absent" "" ""))

; (:m :do "10 units in a stage that is not a write (6 admitting, 4 merging, all launched) and 2 ready units; the ready units are stepped with the slots the scheduler leaves (tokens minus the slot holders) under the given lane allowance; returns the states of the two")
fn ! case! root: String name: String tokens: Int64 allow: Int64 -> String
  (let [(dir (str root "/" name))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (ids (list "A1" "A2" "A3" "A4" "A5" "A6" "M1" "M2" "M3" "M4" "R1" "R2"))
        (_ (map (fn [(id String)] -> Bool (ok? (st/put! dir (unitOwn id)))) ids))
        (_ (map (fn [(id String)] -> Bool (ok? (cd/writeCUnit! dir (with (pf/cuIn id "admitting" "" "") :launched 1)))) (list "A1" "A2" "A3" "A4" "A5" "A6")))
        (_ (map (fn [(id String)] -> Bool (ok? (cd/writeCUnit! dir (with (pf/cuIn id "merging" "" "") :launched 1)))) (list "M1" "M2" "M3" "M4")))
        (_ (map (fn [(id String)] -> Bool (ok? (cd/writeCUnit! dir (pf/cuIn id "ready" "" "")))) (list "R1" "R2")))
        (cap (- tokens (listLength (filter cd/slotHolder? (cd/readCUnits! dir)))))
        (_ (cd/stepAll! (ctxWith dir tokens allow) (list (unitOwn "R1") (unitOwn "R2")) cap))]
    (str (cuNow dir "R1").st " " (cuNow dir "R2").st))

; (:m :ref COND-TRACK :do "gate: with 6 admitting and 4 merging units against 4 slots, two ready units both start writing (red on base: none does); the lane allowance still bounds the writers (allowance 1 starts one)")
fn ! runTests -> Bool
  (let [(root (pf/scratch "writeNotGated" "w"))
        (_ (pf/cleanup root))
        (open (case! root "open" 4 4))
        (one (case! root "one" 4 1))
        (_ (pf/cleanup root))]
    (do (assert (= open "writing writing") (str "both ready units start under 10 admits and merges: " open))
        (assert (= one "writing ready") (str "the lane allowance still bounds the writers: " one))
        true))
