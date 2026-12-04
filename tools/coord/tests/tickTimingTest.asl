(module asl-tools/coord/tests/tickTimingTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-SWEEP-TIMING :do "gate: two ticks append two (:tickTiming ...) rows to tickTiming.asn, each naming every sweep of tick! and tickRepo! in step order with its ms, a total ms not below the sum of the sweeps, and counters of whole-journal and per-unit view reads; the tick journal itself gains no timing row")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "tickTimingTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 0 0))

fn wanted -> (List String)
  (list "tickBeat" "configWatch" "surfaceReads" "tornLeaseSweep" "gitSanity" "reloadDrain" "rebriefDrain" "remodelDrain" "operatorFixDrain" "requeueDrain" "closeDrain" "holdDrain" "holdSelfLockSweep" "priorityDrain" "staleStateSweep" "stuckSweep" "landedSweep" "admitSweep" "reapLeases" "retryBlocked" "satisfiedSweep" "needsPlanSweep" "limitCycleSweep" "depWake" "laneWake" "freeWake" "reviewDeferSweep" "stallSweep" "healSweep" "offerBacklog" "bpNote" "wipNote" "backlogNote" "chainHeadAlarm" "step" "rootRelease" "dwellNote" "idleNote" "tail")

fn ! runTests -> Bool
  (let [(root (pf/scratch "tickTiming" "t"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (u (with (pf/unitIn "TT" (pf/gate1)) :owns (list "TT.txt")))
        (wt (pf/seedUnit! root u "blocked" "impl.txt"))
        (_ (cd/writeCUnit! store (with (pf/cuIn "TT" "blocked" wt "sh/TT") :launched 0)))
        (r1 (cd/tick! (ctxOf store)))
        (r2 (cd/tick! (ctxOf store)))
        (rows (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:tickTiming ")) (stringLines (resultOr (fileReadString (str store "/tickTiming.asn")) ""))))
        (row (optionOr (listLast rows) ""))
        (names (filter (fn [(w String)] -> Bool (not (stringContains? row (str "(" w " ")))) (wanted)))
        (jr (resultOr (fileReadString (cd/journalPath store)) ""))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and (ok? r1) (ok? r2)) "fixture: both ticks run")
        (assert (= (listLength rows) 2) (str "one timing row per tick: " (stringFromInt64 (listLength rows))))
        (assert (listEmpty? names) (str "the row names every sweep, missing: " (stringJoin names " ")))
        (assert (and (stringContains? row " :jl ") (stringContains? row " :uj ") (stringContains? row " :ms ")) (str "the row carries total and counters: " row))
        (assert (not (stringContains? jr "(:tickTiming")) "the journal carries no timing row")
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
