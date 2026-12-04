(module asl-tools/coord/tests/readyAgeingTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref READY-AGEING :do "gate through tick!: one writer slot, one old low-priority ready unit and a stream of new high-priority ones; the old unit takes the slot once it waited past ageBoundMin, or when its aged priority passes theirs, and a fresh low-priority unit does not")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "readyAgeingTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 1 1))

fn ! cuNow store: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! store)) (pf/cuIn id "absent" "" ""))

fn ! stateOf store: String id: String -> String
  (str id "=" (cuNow store id).st)

; (:m :do "HI1..HI3 (p 9, waited 1 min) come first in store order, OLD (p 0) last and waited oldMin minutes; one tick with one slot; returns the states")
fn ! case! root: String name: String oldMin: Int64 -> String
  (let [(base (str root "/" name))
        (store (str base "/store"))
        (_ (dirCreate root))
        (_ (dirCreate base))
        (_ (dirCreate store))
        (repo (pf/repoIn base))
        (_ (fileWrite (cd/repoPath store) repo))
        (now (/ (nowNs) 1000000))
        (ids (list "HI1" "HI2" "HI3" "OLD"))
        (_ (map (fn [(id String)] -> Bool (ok? (st/put! store (with (pf/unitIn id "true") :owns (list (str id ".txt")))))) ids))
        (_ (map (fn [(id String)] -> Bool (ok? (cd/writeCUnit! store (with (with (pf/cuIn id "ready" "" "") :p 9) :since (- now 60000))))) (list "HI1" "HI2" "HI3")))
        (_ (cd/writeCUnit! store (with (pf/cuIn "OLD" "ready" "" "") :since (- now (* oldMin 60000)))))
        (_ (cd/tick! (ctxOf store)))]
    (stringJoin (map (fn [(id String)] -> String (stateOf store id)) ids) " "))

fn ! runTests -> Bool
  (let [(root (pf/scratch "readyAgeing" "a"))
        (_ (pf/cleanup root))
        (bound (case! root "bound" 300))
        (aged (case! root "aged" 100))
        (fresh (case! root "fresh" 1))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (stringContains? bound "OLD=writing") (str "a ready unit past the wait bound takes the one slot ahead of newer p9 units: " bound))
        (assert (stringContains? bound "HI1=ready") (str "and the newer high-priority unit waits: " bound))
        (assert (stringContains? aged "OLD=writing") (str "ageing alone (10 steps of 10 min) lifts p0 over p9: " aged))
        (assert (stringContains? fresh "HI1=writing") (str "a fresh low-priority unit does not jump the queue: " fresh))
        (assert (stringContains? fresh "OLD=ready") (str "it keeps waiting: " fresh))
        (assert stubGone "the stand-in host dir is removed")
        true))
