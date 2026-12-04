(module asl-tools/coord/tests/stuckStateTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-STUCK-STATE :do "gate: an active unit with no run file idle past thirty minutes goes to blocked STUCK_BASE_HELD when its await names a base red and to ready otherwise, a fresh unit is untouched, each journalled as a stuck row")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "stuckStateTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 0 0))

fn ! cuNow store: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! store)) (pf/cuIn id "absent" "" ""))

fn ! seedIn! root: String id: String stateName: String awaitText: String since: Int64 -> String
  (let [(u (with (pf/unitIn id (pf/gate1)) :owns (list (str id ".txt"))))
        (wt (pf/seedUnit! root u stateName "impl.txt"))
        (_ (cd/writeCUnit! (str root "/store") (with (pf/cuIn id stateName wt (str "sh/" id)) :launched 0 :await awaitText :since since)))]
    wt)

fn ! runTests -> Bool
  (let [(root (pf/scratch "stuckState" "s"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (old (- (/ (nowNs) 1000000) 10800000))
        (head (stringTrim (fr/runOne (fr/job (list "git" "-C" repo "rev-parse" "--short=9" "HEAD") "." (fr/childEnv (list)))).out))
        (_ (seedIn! root "SB" "merging" (str "baseRed:" head " suiteTest") old))
        (_ (seedIn! root "SR" "gating" "" old))
        (_ (seedIn! root "SF" "merging" (str "baseRed:" head " suiteTest") (/ (nowNs) 1000000)))
        (_ (seedIn! root "SP" "gating" "" old))
        (spLaunched (cd/writeCUnit! store (with (cuNow store "SP") :launched 1)))
        (spRes (cd/writeRes! store "SP" "gates" (cd/Res :ok 0 :wt "" :branch "" :model "" :tokens 0 :costMicro 0 :claimedGreen 0 :sig "gateRed: x" :ms 0 :exit 1 :asserts 0 :verdict "fail" :tiers "")))
        (sfClaim (st/claim! store "SF" "stuckStateTest" 600000))
        (sfEpoch (match sfClaim ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0)))
        (_ (cd/writeCUnit! store (with (cuNow store "SF") :epoch sfEpoch)))
        (sbClaim (st/claim! store "SB" "stuckStateTest" 600000))
        (sbEpoch (match sbClaim ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0)))
        (_ (cd/writeCUnit! store (with (cuNow store "SB") :epoch sbEpoch)))
        (r (cd/tick! (ctxOf store)))
        (r2 (cd/tick! (ctxOf store)))
        (sb (cuNow store "SB"))
        (sr (cuNow store "SR"))
        (sf (cuNow store "SF"))
        (jr (resultOr (fileReadString (cd/journalPath store)) ""))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and (ok? r) (ok? sfClaim)) "fixture: the tick runs, the fresh unit holds a live lease")
        (assert (and (= sb.st "merging") (stringStartsWith? sb.await (str "baseRed:" head))) (str "held unit keeps waiting: " sb.st " " sb.await))
        (assert (not (stringContains? jr "(:stuck :unit \"SB\"")) (str "a base-held unit raises no stuck row: " jr))
        (assert (stringContains? jr (str "(:alarm :class baseRedHeld :dev \"" head "\" :suites \"suiteTest\" :unit \"SB\"")) (str "the base red raises an alarm row naming dev sha and suite: " jr))
        (assert (= 2 (listLength (stringSplit jr "(:alarm :class baseRedHeld"))) (str "two ticks, one alarm per episode: " jr))
        (assert (= sr.st "ready") (str "a gating unit idle 3 h with no run goes to ready: " sr.st))
        (assert (= sf.st "merging") (str "a fresh unit is untouched: " sf.st))
        (assert (and (ok? spRes) (not (stringContains? jr "(:stuck :unit \"SP\""))) (str "a stage that wrote its result and is not yet polled is not swept as stuck, however old the unit's state: " jr))
        (assert (stringContains? jr "(:stuck :unit \"SR\"") (str "the move is journalled as a stuck row: " jr))
        (assert (stringContains? jr ":to \"ready\" :resultFile false :at ") (str "each stuck row carries :resultFile, false here because a written result keeps a unit out of the sweep: " jr))
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
