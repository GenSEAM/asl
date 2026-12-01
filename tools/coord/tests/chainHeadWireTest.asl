(module asl-tools/coord/tests/chainHeadWireTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

fn ctxWith dir: String tokens: Int64 -> cd/Ctx
  (cd/Ctx :dir dir :holder "chainHeadWireTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace tokens tokens))

fn unitOwn id: String after: (List String) -> st/Task
  (with (pf/unitIn id "true") :owns (list (str id ".txt")) :after after)

fn ! cuNow dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! dir)) (pf/cuIn id "absent" "" ""))

fn ! unitsOf! dir: String -> (List st/Task)
  (resultOr (st/readUnits! dir) (list))

; (:m :do "A1 and B1 are ready leaves that sort first; Z1 is a ready head that D1 and D2 wait on (queued after Z1); F1 is a ready unit that failed twice with nobody waiting; with one slot the tick must start Z1")
fn ! chainStore! root: String name: String -> String
  (let [(dir (str root "/" name))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (_ (map (fn [(u st/Task)] -> Bool (ok? (st/put! dir u)))
                (list (unitOwn "A1" (list)) (unitOwn "B1" (list)) (unitOwn "F0" (list)) (unitOwn "Z1" (list)) (unitOwn "D1" (list "Z1")) (unitOwn "D2" (list "Z1")))))
        (_ (map (fn [(id String)] -> Bool (ok? (cd/writeCUnit! dir (pf/cuIn id "ready" "" "")))) (list "A1" "B1" "Z1")))
        (_ (cd/writeCUnit! dir (with (pf/cuIn "F0" "ready" "" "") :fails 2)))
        (_ (map (fn [(id String)] -> Bool (ok? (cd/writeCUnit! dir (pf/cuIn id "queued" "" "")))) (list "D1" "D2")))]
    dir)

fn ids us: (List st/Task) -> String
  (stringJoin (map (fn [(u st/Task)] -> String u.id) us) " ")

; (:m :ref COND-TRACK :do "gate: the order puts the head with two dependents first and the twice-failed unit with none last; a one-slot tick starts the head Z1 and leaves the leaf A1 ready")
fn ! runTests -> Bool
  (let [(root (pf/scratch "chainHeadWire" "w"))
        (_ (pf/cleanup root))
        (dir (chainStore! root "t"))
        (order (ids (cd/headFirst (unitsOf! dir) (cd/readCUnits! dir))))
        (_ (cd/tickRepo! (ctxWith dir 1)))
        (z (cuNow dir "Z1").st)
        (a (cuNow dir "A1").st)
        (_ (pf/cleanup root))]
    (do (assert (= order "Z1 A1 B1 D1 D2 F0") (str "head first, twice-failed leaf last: " order))
        (assert (= z "writing") (str "the one slot goes to the head: " z))
        (assert (= a "ready") (str "the leaf waits: " a))
        true))
