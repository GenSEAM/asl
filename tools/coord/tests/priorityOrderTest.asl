(module asl-tools/coord/tests/priorityOrderTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-PRIORITY :do "gate: a unit carries a priority p (default 0) in its cond row and the claim order puts the higher p first, then the store order; the field survives a write and read of the row")
fn ids us: (List st/Task) -> String
  (stringJoin (map (fn [(u st/Task)] -> String u.id) us) ",")

fn ! runTests -> Bool
  (let [(root (pf/scratch "priorityOrder" "p"))
        (_ (pf/cleanup root))
        (dir (str root "/store"))
        (_ (dirCreate dir))
        (a1 (pf/unitIn "A1" "true"))
        (a2 (pf/unitIn "A2" "true"))
        (a3 (pf/unitIn "A3" "true"))
        (units (list a1 a2 a3))
        (flat (list (pf/cuIn "A1" "ready" "" "") (pf/cuIn "A2" "ready" "" "") (pf/cuIn "A3" "ready" "" "")))
        (raised (list (pf/cuIn "A1" "ready" "" "") (with (pf/cuIn "A2" "ready" "" "") :p 5) (with (pf/cuIn "A3" "ready" "" "") :p 2)))
        (_ (cd/writeCUnit! dir (with (pf/cuIn "A2" "ready" "" "") :p 5)))
        (back (optionOr (listFind (fn [(c cd/CUnit)] -> Bool (= c.id "A2")) (cd/readCUnits! dir)) (pf/cuIn "A2" "absent" "" "")))
        (orderFlat (ids (cd/headFirst units flat)))
        (orderRaised (ids (cd/headFirst units raised)))
        (_ (pf/cleanup root))]
    (do (assert (= back.p 5) (str "the priority survives a write and read of the cond row: " (stringFromInt64 back.p)))
        (assert (= orderFlat "A1,A2,A3") (str "equal priorities keep the store order: " orderFlat))
        (assert (= orderRaised "A2,A3,A1") (str "the higher p is claimed first, then the store order: " orderRaised))
        true))
