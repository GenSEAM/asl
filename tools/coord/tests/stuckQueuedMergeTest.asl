(module asl-tools/coord/tests/stuckQueuedMergeTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/journal :a cj) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref STUCK-SWEEP-QUEUED-MERGE :do "gate: a merging unit that never launched is queued behind the serial merge lane, not stuck, although runs/merge.progress (shared by every train) exists and is old, and an admitting unit whose own progress file is hours old is queued too; an admitting unit that launched and has no live run still moves to ready (node2 2026-12-05: queued and trainDeadline-retry merges were swept to ready and burned re-admits)")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "stuckQueuedMergeTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 0 0))

fn ! cuNow store: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! store)) (pf/cuIn id "absent" "" ""))

fn ! seedIn! root: String id: String stateName: String since: Int64 launched: Int64 -> String
  (let [(u (with (pf/unitIn id (pf/gate1)) :owns (list (str id ".txt"))))
        (wt (pf/seedUnit! root u stateName "impl.txt"))
        (_ (cd/writeCUnit! (str root "/store") (with (pf/cuIn id stateName wt (str "sh/" id)) :launched launched :await "" :since since)))]
    wt)

fn ! claimed! store: String id: String -> Bool
  (let [(cl (st/claim! store id "stuckQueuedMergeTest" 600000))
        (ep (match cl ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0)))
        (_ (cd/writeCUnit! store (with (cuNow store id) :epoch ep)))]
    true)

fn ! oldFile! path: String -> Bool
  (stringContains? (pf/sh (str "printf '(:p :at 1 :beat)\\n' > " path " && touch -d '5 hours ago' " path " && echo touchOk")) "touchOk")

fn ! stuckFor store: String id: String -> (List String)
  (filter (fn [(l String)] -> Bool (and (stringStartsWith? l "(:stuck ") (stringContains? l (str ":unit \"" id "\""))))
          (stringLines (resultOr (fileReadString (cd/journalPath store)) "")))

fn ! runTests -> Bool
  (let [(root (pf/scratch "stuckQueuedMerge" "s"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (nowM (/ (nowNs) 1000000))
        (_ (dirCreate (str store "/runs")))
        (_ (seedIn! root "QM" "merging" (- nowM 10800000) 0))
        (_ (seedIn! root "QA" "admitting" (- nowM 10800000) 0))
        (_ (seedIn! root "QD" "admitting" (- nowM 10800000) 1))
        (_ (claimed! store "QM"))
        (_ (claimed! store "QA"))
        (_ (claimed! store "QD"))
        (mp (oldFile! (str store "/runs/merge.progress")))
        (ap (oldFile! (str store "/runs/QA-admit.progress")))
        (r (cd/tick! (ctxOf store)))
        (sm (stuckFor store "QM"))
        (sa (stuckFor store "QA"))
        (sd (stuckFor store "QD"))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and mp ap) "fixture: the old merge.progress and the old admit progress file exist")
        (assert (ok? r) "fixture: the tick runs")
        (assert (listEmpty? sm) (str "a merging unit that never launched is queued behind the merge lane, not stuck: " (stringJoin sm " | ")))
        (assert (listEmpty? sa) (str "an admitting unit that never launched with a 5 h old progress file is queued, not stuck: " (stringJoin sa " | ")))
        (assert (= (listLength sd) 1) (str "an admitting unit that launched and has no live run is stuck: " (stringJoin sd " | ")))
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
