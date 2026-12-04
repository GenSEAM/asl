(module asl-tools/coord/tests/stuckQueuedTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/journal :a cj) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref STUCK-QUEUED-ADMIT :do "gate: an admitting unit that never launched (launched 0, no run row) while the admission cap is full is queued, not stuck: the sweep leaves it, one (:queued :on admissionCap) row names it per episode, a queue older than queueStaleMin adds one (:queueStale) row and is still not moved; an admitting unit that launched and has no live run is stuck and moves; a launch writes a (:launch :waitedS) row")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "stuckQueuedTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 0 0))

fn ! cuNow store: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! store)) (pf/cuIn id "absent" "" ""))

fn ! seedIn! root: String id: String since: Int64 launched: Int64 -> String
  (let [(u (with (pf/unitIn id (pf/gate1)) :owns (list (str id ".txt"))))
        (wt (pf/seedUnit! root u "admitting" "impl.txt"))
        (_ (cd/writeCUnit! (str root "/store") (with (pf/cuIn id "admitting" wt (str "sh/" id)) :launched launched :await "" :since since)))]
    wt)

fn ! claimed! store: String id: String -> Bool
  (let [(cl (st/claim! store id "stuckQueuedTest" 600000))
        (ep (match cl ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0)))
        (_ (cd/writeCUnit! store (with (cuNow store id) :epoch ep)))]
    true)

fn ! rowsOf store: String tag: String unit: String -> (List String)
  (filter (fn [(l String)] -> Bool (and (stringStartsWith? l tag) (stringContains? l (str ":unit \"" unit "\""))))
          (stringLines (resultOr (fileReadString (cd/journalPath store)) "")))

fn ! testLaunchRow -> Bool
  (let [(root (pf/scratch "stuckQueued" "l"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (nowM (/ (nowNs) 1000000))
        (_ (dirCreate (str store "/runs")))
        (_ (seedIn! root "QL" (- nowM 90000) 0))
        (_ (claimed! store "QL"))
        (r (cd/tick! (ctxOf store)))
        (rows (rowsOf store "(:launch " "QL"))
        (ranFile (fileExists? (cd/runPath store "QL" "admit" "run")))
        (_ (pf/cleanup root))]
    (do (assert (ok? r) "fixture: the tick runs")
        (assert (= (listLength rows) 1) (str "an admit that launches writes one launch row: " (stringJoin rows " | ")))
        (assert (stringContains? (optionOr (listHead rows) "") ":stage \"admit\" :waitedS ") "the launch row names the stage and the wait")
        true))

fn ! runTests -> Bool
  (let [(root (pf/scratch "stuckQueued" "s"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (nowM (/ (nowNs) 1000000))
        (_ (dirCreate (str store "/runs")))
        (_ (seedIn! root "CA" (- nowM 3600000) 1))
        (_ (seedIn! root "CB" (- nowM 3600000) 1))
        (_ (claimed! store "CA"))
        (_ (claimed! store "CB"))
        (_ (fileWrite (cd/runPath store "CA" "admit" "run") (str "(:run :unit \"CA\" :stage admit :pid " (stringFromInt64 (procSelf)) " :startedMs " (stringFromInt64 nowM) " :deadlineMs " (stringFromInt64 (+ nowM 3600000)) ")\n")))
        (_ (fileWrite (cd/runPath store "CB" "admit" "run") (str "(:run :unit \"CB\" :stage admit :pid " (stringFromInt64 (procSelf)) " :startedMs " (stringFromInt64 nowM) " :deadlineMs " (stringFromInt64 (+ nowM 3600000)) ")\n")))
        (_ (seedIn! root "QA" (- nowM 2400000) 0))
        (_ (seedIn! root "QZ" (- nowM 14400000) 0))
        (_ (seedIn! root "QD" (- nowM 2400000) 1))
        (_ (claimed! store "QA"))
        (_ (claimed! store "QZ"))
        (r1 (cd/tick! (ctxOf store)))
        (r2 (cd/tick! (ctxOf store)))
        (qa (cuNow store "QA"))
        (qz (cuNow store "QZ"))
        (qd (cuNow store "QD"))
        (queuedA (rowsOf store "(:queued " "QA"))
        (queuedZ (rowsOf store "(:queued " "QZ"))
        (staleA (rowsOf store "(:queueStale " "QA"))
        (staleZ (rowsOf store "(:queueStale " "QZ"))
        (stuckRows (stringJoin (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:stuck ")) (stringLines (resultOr (fileReadString (cd/journalPath store)) ""))) " | "))
        (jall (stringJoin (filter (fn [(l String)] -> Bool (stringContains? l "\"QA\"")) (stringLines (resultOr (fileReadString (cd/journalPath store)) ""))) " | "))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and (ok? r1) (ok? r2)) "fixture: both ticks run")
        (assert (= qa.st "admitting") (str "a queued admit 40 min old, cap full, is not moved: " qa.st " " jall))
        (assert (= qz.st "admitting") (str "a queued admit 4 h old is alarmed, not moved: " qz.st))
        (assert (= qd.st "ready") (str "an admit that launched and has no live run is stuck and moves: " qd.st))
        (assert (and (= (listLength queuedA) 1) (and (stringContains? (optionOr (listHead queuedA) "") ":stage \"admit\" :on admissionCap :busy ") (stringContains? (optionOr (listHead queuedA) "") " :max 2 "))) (str "one queued row per episode naming the cap: " (stringJoin queuedA " | ")))
        (assert (= (listLength queuedZ) 1) "the older queued unit has its own single queued row")
        (assert (and (= (listLength staleZ) 1) (= (listLength staleA) 0)) (str "only the 4 h queue journals queueStale: " (stringFromInt64 (listLength staleZ)) "/" (stringFromInt64 (listLength staleA))))
        (assert (and (stringContains? stuckRows "\"QD\"") (not (stringContains? stuckRows "\"QA\"")) (not (stringContains? stuckRows "\"QZ\""))) (str "the sweep journals stuck for QD only: " stuckRows))
        (assert (testLaunchRow) "launch row")
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
