(module asl-tools/coord/tests/stuckWaiterTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref PAUSE-NO-STUCK :do "gate: an admitted merging unit idle 3 h whose train is gone (launched, no run row, no result) stays merging with one stuckRelaunch row and no stuck row, so the next tick launches a train for it instead of re-running its admission; the same unit without the admission row in its journal still goes to ready as a stuck row")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "stuckWaiterTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 0 0))

fn ! cuNow store: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! store)) (pf/cuIn id "absent" "" ""))

fn ! readOr path: String -> String
  (resultOr (fileReadString path) "")

; (:m :do "one store with one merging unit idle 3 h, launched 1, no run row; withRow adds the admission move to its journal, prior > 0 appends 2 stuckRelaunch rows after it; returns journal text and unit state after one tick")
fn ! caseOf root: String name: String withRow: Bool prior: Int64 -> (Pair String String)
  (let [(id (str "W" name))
        (base (str root "/" name))
        (_ (dirCreate base))
        (repo (pf/repoIn base))
        (store (str base "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (old (- (/ (nowNs) 1000000) 10800000))
        (u (with (pf/unitIn id (pf/gate1)) :owns (list (str id ".txt"))))
        (wt (pf/seedUnit! base u "merging" "impl.txt"))
        (claim (st/claim! store id "stuckWaiterTest" 600000))
        (epoch (match claim ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0)))
        (_ (cd/writeCUnit! store (with (pf/cuIn id "merging" wt (str "sh/" id)) :launched 1 :await "" :since old :epoch epoch)))
        (_ (if withRow (fileWrite (cd/journalPath store) (str "(:t :unit \"" id "\" :from admitting :to merging :stage admit :model \"\" :tokens 0 :costUsd 0.000000 :verdict \"admitted\" :ms 5 :at " (stringFromInt64 old) ")\n")) (ok ())))
        (_ (if (> prior 0) (fileAppend (cd/journalPath store) (str "(:stuckRelaunch :unit \"" id "\" :st \"merging\" :idleS 10800 :at " (stringFromInt64 old) ")\n(:stuckRelaunch :unit \"" id "\" :st \"merging\" :idleS 10800 :at " (stringFromInt64 old) ")\n")) (ok ())))
        (r (cd/tick! (ctxOf store)))
        (c (cuNow store id))]
    (pair (readOr (cd/journalPath store)) c.st))

fn ! runTests -> Bool
  (let [(root (pf/scratch "stuckWaiter" "s"))
        (_ (pf/cleanup root))
        (_ (dirCreate root))
        (w (caseOf root "A" true 0))
        (x (caseOf root "B" false 0))
        (y (caseOf root "C" true 2))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (= (pairSecond w) "merging") (str "an admitted waiter whose train is gone stays merging: " (pairSecond w) (pairFirst w)))
        (assert (not (stringContains? (pairFirst w) "(:stuck :unit \"WA\"")) (str "no stuck row for the admitted waiter: " (pairFirst w)))
        (assert (stringContains? (pairFirst w) "(:stuckRelaunch :unit \"WA\"") (str "one stuckRelaunch row: " (pairFirst w)))
        (assert (stringContains? (pairFirst x) "(:stuck :unit \"WB\"") (str "a waiter that was never admitted is still stuck: " (pairFirst x)))
        (assert (stringContains? (pairFirst y) "(:stuck :unit \"WC\"") (str "after 2 stuckRelaunch rows the admitted waiter is stuck: " (pairFirst y)))
        (assert (= (pairSecond y) "ready") (str "and goes to ready: " (pairSecond y)))
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
