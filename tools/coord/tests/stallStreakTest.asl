(module asl-tools/coord/tests/stallStreakTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

fn ! readOr p: String -> String
  (resultOr (fileReadString p) "")

fn ctxIn dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "stallStreakTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 300 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "none"))
          :pace (cd/fixedPace 0 0))

fn ! writing id: String -> cd/CUnit
  (with (pf/cuIn id "writing" "" (str "sh/" id)) :launched 1 :lane "free")

fn ! cur ctx: cd/Ctx id: String -> cd/CUnit
  (optionOr (cd/cuOf (cd/readCUnits! ctx.dir) id) (pf/cuIn id "absent" "" ""))

fn ! stallOnce! ctx: cd/Ctx id: String -> cd/CUnit
  (let [(c (writing id))
        (_ (cd/writeCUnit! ctx.dir c))
        (_ (cd/stallRequeue! ctx c "free" "(:stall :class stalled)"))]
    (cur ctx id))

; (:m :ref COND-TRACK :do "gate LIMITCYCLE-COUNTS-STALLS: the third consecutive stalled write end of one unit parks it blocked with an escalation, the first two requeue it; a real write end between them restarts the count")
fn ! runTests -> Bool
  (let [(root (pf/scratch "stallStreak" "w"))
        (_ (pf/cleanup root))
        (store (str root "/store"))
        (_ (dirCreate store))
        (ctx (ctxIn store))
        (_ (st/put! store (pf/unitIn "T1" "true")))
        (_ (st/put! store (pf/unitIn "T2" "true")))
        (a1 (stallOnce! ctx "T1"))
        (a2 (stallOnce! ctx "T1"))
        (a3 (stallOnce! ctx "T1"))
        (esc (readOr (cd/escalationsPath store)))
        (b1 (stallOnce! ctx "T2"))
        (_ (cd/writeCUnit! store (writing "T2")))
        (_ (cd/failT! ctx (writing "T2") "write" "m" "fail: exit 1" 0 0 0))
        (b2 (stallOnce! ctx "T2"))
        (b3 (stallOnce! ctx "T2"))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and (= a1.st "ready") (= a2.st "ready")) (str "the first two stalls requeue: " a1.st " " a2.st))
        (assert (and (= a3.st "blocked") (stringStartsWith? a3.sig "stalled: 3x") (stringContains? esc "\"T1\"")) (str "the third consecutive stall parks and escalates: " a3.st " " a3.sig))
        (assert (and (= b1.st "ready") (= b2.st "ready") (= b3.st "ready")) (str "a real write end in between restarts the count: " b1.st " " b2.st " " b3.st))
        true))
