(module asl-tools/coord/tests/batchPlanDropTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref BATCHPLAN-DROP-REASON :do "node2 2026-12-05: FABLE-WEB-05 (17 suites, 1079 s planned, :estimateS 1588) launched a solo train while FOREIGN-HANDLE-FLAKE (14 suites, 571 s planned, :estimateS 1443), sharing only grades.asn, waited; width is judged by the planned seconds, so the two form one pack, and the journal row of the launch names every passed-over candidate with its reason")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "batchPlanDropTest" :ttlMs 600000 :maxWait 0 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuOf dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) (pf/cuIn id "gone" "" ""))

fn estimateRow suites: Int64 estS: Int64 rawS: Int64 -> String
  (str "(:trainPlan :suites " (stringFromInt64 suites) " :planS " (stringFromInt64 rawS) ")\n"
       "(:trainEstimate :tier (:estimateS " (stringFromInt64 estS) " :heavyS 120 :split false :light (:n " (stringFromInt64 suites) " :estimateS " (stringFromInt64 rawS) " :deadlineS 3000) :heavy (:n 0 :estimateS 0 :deadlineS 3000) :rawEstimateS " (stringFromInt64 rawS) " :passedS " (stringFromInt64 (- estS (+ rawS 300))) " :reserveS 300))\n")

fn ! gradeRow! wt: String id: String -> Bool
  (stringContains? (pf/sh (str "cd " wt " && mkdir -p .asl/mem && printf '(:g " id ")\\n' >> .asl/mem/grades.asn && git add -A && git -c user.email=t@example.invalid -c user.name=t commit -qm grade && echo gradeOk")) "gradeOk")

fn ! planRows dir: String leader: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringStartsWith? l (str "(:batchPlan :leader " (st/q leader) " "))) (pf/journalLines dir))

fn ! testPlan root: String -> Bool
  (let [(repo (pf/repoIn root))
        (store (str root "/store"))
        (uL (pf/unitIn "LEAD" "true")) (uP (pf/unitIn "PASS" "true")) (uC (pf/unitIn "CLASH" "true")) (uW (pf/unitIn "WIDE" "true"))
        (wL (pf/seedUnit! root uL "merging" "web.txt"))
        (wP (pf/seedUnit! root uP "merging" "foreign.txt"))
        (wC (pf/seedUnit! root uC "merging" "web.txt"))
        (wW (pf/seedUnit! root uW "merging" "wide.txt"))
        (graded (and (gradeRow! wL "LEAD") (gradeRow! wP "PASS")))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (dirCreate (cd/runsDir store)))
        (_ (fileWrite (cd/admitLogPath store "LEAD") (estimateRow 17 1588 1079)))
        (_ (fileWrite (cd/admitLogPath store "PASS") (estimateRow 14 1443 571)))
        (_ (fileWrite (cd/admitLogPath store "CLASH") (estimateRow 10 600 229)))
        (_ (fileWrite (cd/admitLogPath store "WIDE") (estimateRow 30 3500 2900)))
        (_ (fileWrite (str store "/ladder.asn") "(:train :jobs 5 :batch 6 :mergeWip 16 :batchAdditive 6 :soloSuites 60 :soloEstS 1200)\n"))
        (wideL (cd/wideUnit! store "LEAD"))
        (wideP (cd/wideUnit! store "PASS"))
        (wideW (cd/wideUnit! store "WIDE"))
        (ctx (ctxOf store))
        (lead (cuOf store "LEAD"))
        (pack (cd/batchPlan! ctx uL (with lead :launched 1)))
        (rows (planRows store "LEAD"))
        (row (optionOr (listLast rows) ""))
        (_ (fileWrite (str store "/ladder.asn") "(:train :batch 1)\n"))
        (off (cd/batchPlan! ctx uL (with lead :launched 1)))
        (offRow (optionOr (listLast (planRows store "LEAD")) ""))]
    (do (assert (and (not (stringEmpty? wL)) (and (not (stringEmpty? wP)) (and (not (stringEmpty? wC)) (not (stringEmpty? wW))))) "fixture: four unit branches")
        (assert graded "fixture: leader and passenger both add a grades.asn row")
        (assert (not wideL) "a 1079 s planned leader is not wide under :soloEstS 1200 although its :estimateS is 1588")
        (assert (not wideP) "a 571 s planned unit is not wide although its :estimateS is 1443")
        (assert wideW "a 2900 s planned unit stays wide")
        (assert (= pack (list "PASS")) (str "the clean unit sharing only grades.asn rides with the leader: " (stringJoin pack ",")))
        (assert (= (listLength rows) 1) (str "one batchPlan journal row per launch: " (stringFromInt64 (listLength rows))))
        (assert (stringContains? row ":k 6 ") (str "the row names the pack size: " row))
        (assert (stringContains? row ":rides (\"PASS\")") (str "the row names the passenger: " row))
        (assert (stringContains? row "(:id \"CLASH\" :drop clash)") (str "a unit sharing web.txt is dropped as clash: " row))
        (assert (stringContains? row "(:id \"WIDE\" :drop wide)") (str "the wide unit is dropped as wide: " row))
        (assert (not (stringContains? row "(:id \"PASS\"")) (str "the passenger is no dropped candidate: " row))
        (assert (listEmpty? off) "batch 1: no pack")
        (assert (stringContains? offRow ":solo batchOff") (str "a solo launch says why: " offRow))
        true))

fn ! fileRow! wt: String rel: String -> Bool
  (stringContains? (pf/sh (str "cd " wt " && mkdir -p $(dirname " rel ") && printf x > " rel " && git add -A && git -c user.email=t@example.invalid -c user.name=t commit -qm cand && echo fileOk")) "fileOk")

fn ! withBranch! store: String id: String wt: String branch: String await: String -> Bool
  (ok? (cd/writeCUnit! store (with (pf/cuIn id "merging" wt branch) :await await)))

; (:m :ref BATCHPLAN-DROP-REASON :do "gate: every reason the journal row names: a wide leader and a leader whose files cannot be read go solo with their reason, and a passed-over candidate is named with await, filesUnknown, deps or class")
fn ! testReasons root: String -> Bool
  (let [(repo (pf/repoIn root))
        (store (str root "/store"))
        (uR (pf/unitIn "REASON" "true")) (uLW (pf/unitIn "LW" "true")) (uLU (pf/unitIn "LU" "true"))
        (uAW (pf/unitIn "AW" "true")) (uFU (pf/unitIn "FU" "true")) (uCL (pf/unitIn "CL" "true"))
        (uDP (with (pf/unitIn "DP" "true") :after (list "ZZZ")))
        (wR (pf/seedUnit! root uR "merging" "r.txt"))
        (wLW (pf/seedUnit! root uLW "merging" "lw.txt"))
        (wLU (pf/seedUnit! root uLU "merging" "lu.txt"))
        (wAW (pf/seedUnit! root uAW "merging" "aw.txt"))
        (wFU (pf/seedUnit! root uFU "merging" "fu.txt"))
        (wDP (pf/seedUnit! root uDP "merging" "dp.txt"))
        (wCL (pf/seedUnit! root uCL "merging" ""))
        (cand (fileRow! wCL "asl/packages/newpkg/x.asl"))
        (_ (withBranch! store "LU" wLU "sh/NOPE" ""))
        (_ (withBranch! store "AW" wAW "sh/AW" "hold"))
        (_ (withBranch! store "FU" wFU "sh/NOPE" ""))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (dirCreate (cd/runsDir store)))
        (_ (map (fn [(id String)] -> Bool (ok? (fileWrite (cd/admitLogPath store id) (estimateRow 3 100 60)))) (list "REASON" "LU" "AW" "FU" "DP" "CL")))
        (_ (fileWrite (cd/admitLogPath store "LW") (estimateRow 30 3500 2900)))
        (_ (fileWrite (str store "/ladder.asn") "(:train :jobs 5 :batch 6 :mergeWip 16 :batchAdditive 6 :soloSuites 60 :soloEstS 1200)\n"))
        (ctx (ctxOf store))
        (packR (cd/batchPlan! ctx uR (with (cuOf store "REASON") :launched 1)))
        (rowR (optionOr (listLast (planRows store "REASON")) ""))
        (packLW (cd/batchPlan! ctx uLW (with (cuOf store "LW") :launched 1)))
        (rowLW (optionOr (listLast (planRows store "LW")) ""))
        (packLU (cd/batchPlan! ctx uLU (with (cuOf store "LU") :launched 1)))
        (rowLU (optionOr (listLast (planRows store "LU")) ""))]
    (do (assert (and cand (not (stringEmpty? wDP))) "fixture: the candidate branches exist")
        (assert (listEmpty? packR) (str "nothing of the four passed-over units rides: " (stringJoin packR ",")))
        (assert (stringContains? rowR "(:id \"AW\" :drop await)") (str "a candidate with another await is dropped as await: " rowR))
        (assert (stringContains? rowR "(:id \"FU\" :drop filesUnknown)") (str "a candidate whose files cannot be read is dropped as filesUnknown: " rowR))
        (assert (stringContains? rowR "(:id \"DP\" :drop deps)") (str "a candidate behind an unmerged dependency is dropped as deps: " rowR))
        (assert (stringContains? rowR "(:id \"CL\" :drop class)") (str "an additive candidate behind a shared leader is dropped as class: " rowR))
        (assert (and (listEmpty? packLW) (stringContains? rowLW ":solo leaderWide")) (str "a wide leader goes solo with its reason: " rowLW))
        (assert (and (listEmpty? packLU) (stringContains? rowLU ":solo leaderFilesUnknown")) (str "a leader whose files cannot be read goes solo with its reason: " rowLU))
        true))

fn ! runTests -> Bool
  (let [(root (pf/scratch "batchPlanDrop" "w"))
        (_ (pf/cleanup root))
        (_ (dirCreate root))
        (plan (testPlan (str root "/plan")))
        (reasons (testReasons (str root "/reasons")))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert plan "a FABLE-WEB-05 shaped leader packs the clean passenger and journals every drop")
        (assert reasons "every drop reason and both solo reasons are journalled")
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
