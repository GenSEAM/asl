(module asl-tools/coord/tests/unitHoldTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-UNIT-HOLD :do "gate: an operator hold is cond state, so the requeue drain and the blocked retry leave a held unit blocked with its hold, a refused requeue is journalled as (:requeueRefused with reason held), and the release verb returns it to ready")
fn ! readOr p: String -> String
  (resultOr (fileReadString p) "")

fn ctxIn dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "unitHoldTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 300 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "none"))
          :pace (cd/fixedPace 0 0))

fn unitOn id: String state: String -> cd/CUnit
  (cd/CUnit :id id :st state :lane "paid" :fails 0 :sig "" :waited 0 :parked 0 :epoch 0 :branch "" :wt "" :model "" :tokens 0 :costMicro 0 :esc 0 :launched 1 :await "")

fn ! cur ctx: cd/Ctx id: String -> cd/CUnit
  (optionOr (cd/cuOf (cd/readCUnits! ctx.dir) id) (unitOn id "absent"))

fn ! runTests -> Bool
  (let [(root (pf/scratch "unitHold" "w"))
        (_ (pf/cleanup root))
        (dir (str root "/store"))
        (_ (dirCreate dir))
        (ctx (ctxIn dir))
        (_ (cd/writeCUnit! dir (unitOn "U1" "blocked")))
        (_ (cd/holdUnit! ctx (cur ctx "U1") "operator" "waits for a fix"))
        (before (cur ctx "U1"))
        (r1 (cd/requeueOne! ctx (list) "U1"))
        (afterRq (cur ctx "U1"))
        (_ (cd/releaseUnit! ctx afterRq "operator"))
        (r2 (cd/requeueOne! ctx (list) "U1"))
        (afterRel (cur ctx "U1"))
        (jr (readOr (cd/journalPath dir)))
        (_ (pf/cleanup root))]
    (do (assert (cd/held? before) (str "the fixture unit is held: " before.st " " before.await))
        (assert (and (not r1) (cd/held? afterRq) (= afterRq.st "blocked")) (str "a requeue of a held unit changes nothing: " r1 " " afterRq.st " " afterRq.await))
        (assert (stringContains? jr "(:requeueRefused :unit \"U1\" :why held") (str "the refused requeue is journalled: " jr))
        (assert (and (not r2) (= afterRel.st "ready") (not (cd/held? afterRel))) (str "the release verb makes the unit ready again: " r2 " " afterRel.st))
        true))
