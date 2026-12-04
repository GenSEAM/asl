(module asl-tools/coord/tests/closeOutcomeTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

fn ! readOr p: String -> String
  (resultOr (fileReadString p) "")

fn ctxIn dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "closeOutcomeTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 300 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "none"))
          :pace (cd/fixedPace 0 0))

fn ! cur ctx: cd/Ctx id: String -> cd/CUnit
  (optionOr (cd/cuOf (cd/readCUnits! ctx.dir) id) (pf/cuIn id "absent" "" ""))

; (:m :ref COND-TRACK :do "gate CLOSE-NOT-MERGED: a close without --outcome records closedUnmerged, never merged, and the dependant of such a unit is not released by the store claim and escalates as depClosedUnmerged at the next tick; --outcome merged still releases it, superseded behaves as closedUnmerged, an unknown outcome is refused by the verb")
fn ! runTests -> Bool
  (let [(root (pf/scratch "closeOutcome" "w"))
        (_ (pf/cleanup root))
        (store (str root "/store"))
        (_ (dirCreate store))
        (ctx (ctxIn store))
        (_ (st/put! store (pf/unitIn "A" "true")))
        (_ (st/put! store (with (pf/unitIn "B" "true") :after (list "A") :owns (list "b.txt"))))
        (_ (st/put! store (pf/unitIn "C" "true")))
        (_ (st/put! store (with (pf/unitIn "D" "true") :after (list "C") :owns (list "d.txt"))))
        (_ (st/put! store (pf/unitIn "E" "true")))
        (_ (cd/writeCUnit! store (pf/cuIn "A" "blocked" "" "")))
        (_ (cd/writeCUnit! store (pf/cuIn "B" "queued" "" "")))
        (_ (cd/writeCUnit! store (pf/cuIn "C" "blocked" "" "")))
        (_ (cd/writeCUnit! store (pf/cuIn "D" "queued" "" "")))
        (_ (cd/writeCUnit! store (pf/cuIn "E" "blocked" "" "")))
        (_ (cd/requestClose! store (list "A")))
        (_ (cd/requestCloseAs! store (list "C") "merged"))
        (_ (cd/requestCloseAs! store (list "E") "superseded"))
        (_ (cd/closeDrain! ctx))
        (a (cur ctx "A"))
        (c (cur ctx "C"))
        (e (cur ctx "E"))
        (claimB (st/claim! store "B" "closeOutcomeTest" 60000))
        (claimD (st/claim! store "D" "closeOutcomeTest" 60000))
        (_ (cd/tick! ctx))
        (b (cur ctx "B"))
        (esc (readOr (cd/escalationsPath store)))
        (depsB (cd/depsMerged? (with (pf/unitIn "B" "true") :after (list "A")) (cd/readCUnits! store)))
        (depsD (cd/depsMerged? (with (pf/unitIn "D" "true") :after (list "C")) (cd/readCUnits! store)))
        (_ (cd/requestRequeue! store (list "A" "C")))
        (_ (cd/requeueDrain! ctx (resultOr (st/readUnits! store) (list))))
        (a2 (cur ctx "A"))
        (c2 (cur ctx "C"))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and (= a2.st "queued") (= c2.st "merged")) (str "a closedUnmerged unit is requeued, a merged one is refused: " a2.st " " c2.st))
        (assert (and (= a.st "closedUnmerged") (= c.st "merged") (= e.st "superseded")) (str "close records its outcome, default closedUnmerged: " a.st " " c.st " " e.st))
        (assert (and (not depsB) depsD) "only a merged dependency releases a dependant")
        (assert (and (not (ok? claimB)) (ok? claimD)) (str "the store claim refuses the dependant of an unmerged close and grants the merged one: " (if (ok? claimB) "B granted" "B refused") " " (if (ok? claimD) "D granted" "D refused")))
        (assert (and (= b.st "blocked") (stringContains? b.sig "depClosedUnmerged") (stringContains? esc "\"B\"")) (str "the dependant of an unmerged close escalates: " b.st " " b.sig))
        true))
