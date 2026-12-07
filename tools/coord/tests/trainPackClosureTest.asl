(module asl-tools/coord/tests/trainPackClosureTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref TRAIN-PACK-BY-CLOSURE :do "planning with two cheap units and one wide one (433-suite closure in its admit log): a cheap leader packs the other cheap unit and never the wide one, the wide leader packs nothing, and the step order puts the cheapest train first and the wide unit last; the bound comes from the (:train :soloSuites N :soloEstS S) row: no key packs the wide unit too, a higher bound leaves it a normal unit, :soloEstS alone catches it by its estimate")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "trainPackClosureTest" :ttlMs 600000 :maxWait 0 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuOf dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) (pf/cuIn id "gone" "" ""))

fn estimateRow suites: Int64 estS: Int64 -> String
  (str "(:trainEstimate :tier (:estimateS " (stringFromInt64 estS) " :split false :light (:n 2 :estimateS 5 :deadlineS 3000) :heavy (:n " (stringFromInt64 suites) " :estimateS " (stringFromInt64 estS) " :deadlineS 3000)))\n")

fn ! testRows -> Bool
  (do (assert (listEmpty? (cd/trainErrors "(:train :batch 3 :soloSuites 60 :soloEstS 1200)")) "the solo keys are valid")
      (assert (listEmpty? (cd/trainErrors "(:train :soloSuites 60)")) "a row naming a solo key alone is valid")
      (assert (not (listEmpty? (cd/trainErrors "(:train :batch 3 :soloSuites x)"))) "a solo bound that is no number is rejected")
      (assert (not (listEmpty? (cd/trainErrors "(:train :batch 3 :soloEstS -1)"))) "a negative solo bound is rejected")
      true)

fn ! testPlan root: String -> Bool
  (let [(repo (pf/repoIn root))
        (store (str root "/store"))
        (uC1 (pf/unitIn "C1" "true")) (uC2 (pf/unitIn "C2" "true")) (uW (pf/unitIn "W" "true"))
        (w1 (pf/seedUnit! root uC1 "merging" "c1.txt"))
        (w2 (pf/seedUnit! root uC2 "merging" "c2.txt"))
        (w3 (pf/seedUnit! root uW "merging" "w.txt"))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (dirCreate (cd/runsDir store)))
        (_ (fileWrite (cd/admitLogPath store "W") (estimateRow 433 3000)))
        (_ (fileWrite (cd/admitLogPath store "C1") (estimateRow 8 90)))
        (_ (fileWrite (cd/admitLogPath store "C2") (estimateRow 5 60)))
        (ctx (ctxOf store))
        (plan (fn [(u st/Task)] -> (List String) (cd/batchPlan! ctx u (cuOf store u.id))))
        (order (fn [] -> String (stringJoin (map (fn [(u st/Task)] -> String u.id) (cd/mergeFair! ctx (list uW uC1 uC2))) " ")))
        (_ (fileWrite (str store "/ladder.asn") "(:train :batch 3 :soloSuites 60 :soloEstS 1200)\n"))
        (cheap (plan uC1))
        (wide (plan uW))
        (ordered (order))
        (_ (fileWrite (str store "/ladder.asn") "(:train :batch 3 :soloEstS 1200)\n"))
        (byEst (plan uW))
        (byEstCheap (plan uC1))
        (_ (fileWrite (str store "/ladder.asn") "(:train :batch 3 :soloSuites 500)\n"))
        (high (plan uC1))
        (_ (fileWrite (str store "/ladder.asn") "(:train :batch 3)\n"))
        (off (plan uC1))
        (offOrder (order))]
    (do (assert (and (not (stringEmpty? w1)) (and (not (stringEmpty? w2)) (not (stringEmpty? w3)))) "fixture: three unit branches")
        (assert (= cheap (list "C2")) (str "a cheap leader packs the other cheap unit and not the wide one: " (stringJoin cheap ",")))
        (assert (listEmpty? wide) (str "the wide leader rides alone: " (stringJoin wide ",")))
        (assert (= ordered "C2 C1 W") (str "the cheapest train steps first and the wide unit last: " ordered))
        (assert (and (listEmpty? byEst) (= byEstCheap (list "C2"))) (str ":soloEstS alone makes the 3000 s unit wide: " (stringJoin byEst ",") " / " (stringJoin byEstCheap ",")))
        (assert (= high (list "C2" "W")) (str "a bound above its closure leaves it a normal unit: " (stringJoin high ",")))
        (assert (= off (list "C2" "W")) (str "no solo key: the mixed pack: " (stringJoin off ",")))
        (assert (= offOrder "C2 C1 W") (str "no solo key: the shortest train still steps first: " offOrder))
        true))

fn ! runTests -> Bool
  (let [(root (pf/scratch "trainPackClosure" "w"))
        (_ (pf/cleanup root))
        (_ (dirCreate root))
        (plan (testPlan (str root "/plan")))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (testRows) "solo keys accepted and range-checked")
        (assert plan "two cheap units and one wide: cheap pack first, wide alone, bound from config")
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
