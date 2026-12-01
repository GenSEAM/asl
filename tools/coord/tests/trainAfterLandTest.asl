(module asl-tools/coord/tests/trainAfterLandTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/vcs/vcs :a vcs) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

fn ctxOf store: String -> cd/Ctx
  (cd/Ctx :dir store :holder "trainAfterLandTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuNow store: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! store)) (pf/cuIn id "absent" "" ""))

fn ! seedMerging! root: String id: String -> String
  (let [(u (with (pf/unitIn id (pf/gate1)) :owns (list (str id ".txt"))))
        (wt (pf/seedUnit! root u "merging" "impl.txt"))
        (_ (cd/writeCUnit! (str root "/store") (with (pf/cuIn id "merging" wt (str "sh/" id)) :launched 0)))]
    wt)

; (:m :ref COND-TRACK :do "gate: a unit in merging with no train whose branch is an ancestor of the dev head is merged at the next sweep and never trained; a merging unit whose branch is not on dev is left in merging")
fn ! runTests -> Bool
  (let [(root (pf/scratch "trainAfterLand" "t"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (seedMerging! root "LAND"))
        (_ (seedMerging! root "OPEN"))
        (before (cd/landedSweep! (ctxOf store)))
        (stBefore (cuNow store "LAND"))
        (ff (vcs/mergeFf! repo "sh/LAND"))
        (swept (cd/landedSweep! (ctxOf store)))
        (land (cuNow store "LAND"))
        (open (cuNow store "OPEN"))
        (rows (filter (fn [(l String)] -> Bool (stringContains? l "(:t :unit \"LAND\" ")) (stringLines (resultOr (fileReadString (cd/journalPath store)) ""))))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and (= before 0) (= stBefore.st "merging")) (str "a branch not on dev is left in merging: " (stringFromInt64 before) " " stBefore.st))
        (assert (= ff.code 0) (str "the fixture lands LAND on the dev head: " ff.text))
        (assert (and (= swept 1) (= land.st "merged") (= land.launched 0)) (str "the landed unit is merged, no train launched: " (stringFromInt64 swept) " " land.st))
        (assert (and (= open.st "merging") (stringContains? (optionOr (listLast rows) "") ":to merged :stage close")) (str "the other unit stays, one close row for LAND: " open.st " " (stringJoin rows " | ")))
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
