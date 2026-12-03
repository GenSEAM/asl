(module asl-tools/coord/tests/operatorLandClosesTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/vcs/vcs :a vcs) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref OPERATOR-LAND-CLOSES :do "gate: a unit in admitting, gating or ready whose branch was landed on dev by hand is closed as merged by the next sweep and starts no stage, a unit whose branch is not on dev is untouched")
fn ctxOf store: String -> cd/Ctx
  (cd/Ctx :dir store :holder "operatorLandClosesTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuNow store: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! store)) (pf/cuIn id "absent" "" ""))

fn ! seedIn! root: String id: String stateName: String -> String
  (let [(u (with (pf/unitIn id (pf/gate1)) :owns (list (str id ".txt"))))
        (wt (pf/seedUnit! root u stateName (str id ".txt")))
        (_ (cd/writeCUnit! (str root "/store") (with (pf/cuIn id stateName wt (str "sh/" id)) :launched 0)))]
    wt)

fn ! runTests -> Bool
  (let [(root (pf/scratch "operatorLandCloses" "t"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (seedIn! root "ADM" "admitting"))
        (ffA (vcs/mergeFf! repo "sh/ADM"))
        (_ (seedIn! root "GAT" "gating"))
        (_ (seedIn! root "OPEN" "admitting"))
        (ffG (vcs/mergeFf! repo "sh/GAT"))
        (swept (cd/landedSweep! (ctxOf store)))
        (adm (cuNow store "ADM"))
        (gat (cuNow store "GAT"))
        (open (cuNow store "OPEN"))
        (rows (stringLines (resultOr (fileReadString (cd/journalPath store)) "")))
        (landedRows (filter (fn [(l String)] -> Bool (stringContains? l "(:landedOutOfBand :unit \"ADM\"")) rows))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and (= ffA.code 0) (= ffG.code 0)) "fixture: both branches are landed on dev by hand")
        (assert (and (= adm.st "merged") (= adm.launched 0)) (str "an admitting unit landed by hand is merged, no stage launched: " adm.st))
        (assert (= gat.st "merged") (str "a gating unit landed by hand is merged: " gat.st))
        (assert (and (= open.st "admitting") (= swept 2)) (str "a branch not on dev is untouched, two closes: " open.st " " (stringFromInt64 swept)))
        (assert (not (listEmpty? landedRows)) (str "the close is journalled as landedOutOfBand: " (stringJoin rows " | ")))
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
