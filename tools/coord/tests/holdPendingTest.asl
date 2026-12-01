(module asl-tools/coord/tests/holdPendingTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/stall :a stl) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-TRACK :do "gate HOLD-SURVIVES-STALL: an operator hold on a unit whose write stage is in flight stays pending instead of refused, a stalled-dead requeue of that unit holds it instead of returning it to ready, a pending hold on a unit that reaches ready is applied by the next drain, and a release drops a pending hold")
fn ! readOr p: String -> String
  (resultOr (fileReadString p) "")

fn ctxIn dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "holdPendingTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 300 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "none"))
          :pace (cd/fixedPace 0 0))

fn unitOn id: String state: String -> cd/CUnit
  (cd/CUnit :id id :st state :lane "paid" :fails 0 :sig "" :waited 0 :parked 0 :epoch 0 :branch "" :wt "" :model "" :tokens 0 :costMicro 0 :esc 0 :launched 1 :await "")

fn ! cur ctx: cd/Ctx id: String -> cd/CUnit
  (optionOr (cd/cuOf (cd/readCUnits! ctx.dir) id) (unitOn id "absent"))

fn ! runTests -> Bool
  (let [(root (pf/scratch "holdPending" "w"))
        (_ (pf/cleanup root))
        (dir (str root "/store"))
        (_ (dirCreate dir))
        (ctx (ctxIn dir))
        (_ (cd/writeCUnit! dir (unitOn "H1" "writing")))
        (_ (cd/writeCUnit! dir (unitOn "H2" "writing")))
        (_ (cd/requestHold! dir (list "H1" "H2") "operator stop"))
        (_ (cd/holdDrain! ctx))
        (h1a (cur ctx "H1"))
        (pend (readOr (cd/holdPendingPath dir)))
        (jr (readOr (cd/journalPath dir)))
        (hk (cd/stallHooks ctx))
        (rq hk.requeue)
        (_ (rq "H1" "paid" "stalled: dead"))
        (h1b (cur ctx "H1"))
        (pendAfter (readOr (cd/holdPendingPath dir)))
        (_ (cd/writeCUnit! dir (unitOn "H2" "ready")))
        (n2 (cd/holdDrain! ctx))
        (h2 (cur ctx "H2"))
        (_ (cd/writeCUnit! dir (unitOn "H3" "writing")))
        (_ (cd/requestHold! dir (list "H3") "later"))
        (_ (cd/holdDrain! ctx))
        (_ (cd/requestRelease! dir (list "H3")))
        (_ (cd/holdDrain! ctx))
        (pend3 (readOr (cd/holdPendingPath dir)))
        (h3 (cur ctx "H3"))
        (_ (pf/cleanup root))]
    (do (assert (and (= h1a.st "writing") (stringContains? pend "\"H1\"") (stringContains? pend "\"H2\"") (not (stringContains? jr "holdRefused")) (stringContains? jr "(:holdPending :unit \"H1\"")) (str "a hold on a writing unit is pending, not refused: " h1a.st " " pend))
        (assert (and (cd/held? h1b) (not (stringContains? pendAfter "\"H1\""))) (str "a stalled-dead requeue holds the unit with a pending hold: " h1b.st " " h1b.await " " h1b.sig))
        (assert (and (cd/held? h2) (>= n2 1)) (str "a pending hold on a unit that reached ready is applied by the next drain: " h2.st " " h2.await))
        (assert (and (not (stringContains? pend3 "\"H3\"")) (= h3.st "writing")) (str "a release drops a pending hold: " h3.st " " pend3))
        true))
