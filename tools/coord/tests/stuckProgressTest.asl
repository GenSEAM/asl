(module asl-tools/coord/tests/stuckProgressTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/journal :a cj) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref TRAIN-PROGRESS-LOG :do "gate: an admitting unit idle three hours with no live run is left alone while its stage's progress file changed within stuckMin, and goes to ready when the file is stale or absent; the progress path comes from progressPathOf")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "stuckProgressTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 0 0))

fn ! cuNow store: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! store)) (pf/cuIn id "absent" "" ""))

fn ! seedIn! root: String id: String since: Int64 -> String
  (let [(u (with (pf/unitIn id (pf/gate1)) :owns (list (str id ".txt"))))
        (wt (pf/seedUnit! root u "admitting" "impl.txt"))
        (_ (cd/writeCUnit! (str root "/store") (with (pf/cuIn id "admitting" wt (str "sh/" id)) :launched 0 :await "" :since since)))]
    wt)

fn ! runTests -> Bool
  (let [(root (pf/scratch "stuckProgress" "s"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (old (- (/ (nowNs) 1000000) 10800000))
        (_ (seedIn! root "PF" old))
        (pfClaim (st/claim! store "PF" "stuckProgressTest" 600000))
        (pfEpoch (match pfClaim ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0)))
        (_ (cd/writeCUnit! store (with (cuNow store "PF") :epoch pfEpoch)))
        (_ (seedIn! root "PS" old))
        (_ (seedIn! root "PN" old))
        (_ (dirCreate (str store "/runs")))
        (_ (fileWrite (cd/progressPathOf store "PF" "admit") "(:p :at 1 :run 2)\n"))
        (_ (fileWrite (cd/progressPathOf store "PS" "admit") "(:p :at 1 :run 2)\n"))
        (_ (fileUtime (cd/progressPathOf store "PS" "admit") (* (- (/ (nowNs) 1000000000) 7200) 1000000000)))
        (r (cd/tick! (ctxOf store)))
        (pf (cuNow store "PF"))
        (ps (cuNow store "PS"))
        (pn (cuNow store "PN"))
        (jrn (stringJoin (filter (fn [(l String)] -> Bool (stringContains? l "\"PF\"")) (stringLines (resultOr (fileReadString (cd/journalPath store)) ""))) " | "))
        (jr (resultOr (fileReadString (cd/journalPath store)) ""))
        (nowM (/ (nowNs) 1000000))
        (_ (cj/appendRow! (cd/journalPath store) (str "(:trainStop :by node2doc-watch :unit \"PF\" :stage admit :pid 1 :ageS 3035 :why \"stage over 3000 s\" :at " (stringFromInt64 (- nowM 70000)) ")\n")))
        (_ (cj/appendRow! (cd/journalPath store) (str "(:trainStop :by node2doc :unit \"PS\" :stage admit :pid 1 :ageS 60 :why \"old stop\" :at " (stringFromInt64 (- nowM 900000)) ")\n")))
        (noteF (cd/stopNote! store "PF" nowM))
        (noteS (cd/stopNote! store "PS" nowM))
        (noteN (cd/stopNote! store "PN" nowM))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (ok? r) "fixture: the tick runs")
        (assert (= pf.st "admitting") (str "a stage whose progress file is fresh is not stuck: " pf.st " " jrn))
        (assert (= ps.st "ready") (str "a stage whose progress file is two hours old is stuck: " ps.st))
        (assert (= pn.st "ready") (str "a stage with no progress file and no run is stuck: " pn.st))
        (assert (and (stringContains? jr "(:stuck :unit \"PS\"") (stringContains? jr "(:stuck :unit \"PN\"") (not (stringContains? jr "(:stuck :unit \"PF\""))) "the sweep journals a stuck row for the stale and the absent file only")
        (assert (= noteF "stopped by node2doc-watch: stage over 3000 s") (str "a stop journalled 70 s ago is named: " noteF))
        (assert (and (stringEmpty? noteS) (stringEmpty? noteN)) (str "a stop older than 180 s and a unit with none give no note: " noteS "/" noteN))
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
