(module asl-tools/coord/tests/operatorStopTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/journal :a cj) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref OPERATOR-STOP-UNCHARGED :do "gate: a stage stopped through stopStage! (its run row killed, the operator row journalled) comes back to its state with :fails unchanged and no admitRetry or failure row; the same dead stage with no operator row is charged (admitRetry for admit, fails+1 for gates)")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "operatorStopTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 0 0))

fn ! cuNow store: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! store)) (pf/cuIn id "absent" "" ""))

fn ! seedIn! root: String id: String state: String stage: String -> Bool
  (let [(store (str root "/store"))
        (u (with (pf/unitIn id (pf/gate1)) :owns (list (str id ".txt"))))
        (wt (pf/seedUnit! root u state "impl.txt"))
        (claim (st/claim! store id "operatorStopTest" 600000))
        (epoch (match claim ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0)))
        (_ (cd/writeCUnit! store (with (pf/cuIn id state wt (str "sh/" id)) :launched 1 :await "" :epoch epoch :fails 1 :sig "stage died without a result" :since (/ (nowNs) 1000000))))
        (_ (dirCreate (str store "/runs")))]
    (ok? (fileWrite (cd/runPath store id stage "run") "(:run :pid 2147483000 :deadlineMs 1)\n")))

fn ! runTests -> Bool
  (let [(root (pf/scratch "operatorStop" "s"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (seedIn! root "OA" "admitting" "admit"))
        (_ (seedIn! root "OB" "admitting" "admit"))
        (_ (seedIn! root "OG" "gating" "gates"))
        (_ (seedIn! root "OH" "gating" "gates"))
        (_ (seedIn! root "OW" "writing" "write"))
        (_ (seedIn! root "OX" "admitting" "admit"))
        (_ (cj/appendRow! (cd/journalPath store) "(:stopped :unit \"OX\" :by operator :stage \"admit\" :pid 2147483000 :why \"stopped long ago\" :at 1)\n"))
        (stopA (cd/stopStage! store "OA" "hand stop for a fix"))
        (stopG (cd/stopStage! store "OG" "hand stop for a fix"))
        (stopW (cd/stopStage! store "OW" "hand stop for a fix"))
        (stopNone (cd/stopStage! store "NOPE" "no such unit"))
        (judged (cd/operatorStopped? store "OA" 2147483000))
        (judgedB (cd/operatorStopped? store "OB" 2147483000))
        (r (cd/tick! (ctxOf store)))
        (oa (cuNow store "OA"))
        (ob (cuNow store "OB"))
        (og (cuNow store "OG"))
        (oh (cuNow store "OH"))
        (ow (cuNow store "OW"))
        (ox (cuNow store "OX"))
        (jr (resultOr (fileReadString (cd/journalPath store)) ""))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (ok? r) "fixture: the tick runs")
        (assert (and stopA (and stopG (and stopW (not stopNone)))) "stopStage! stops a unit with a run row and refuses an unknown unit")
        (assert (and judged (not judgedB)) "the operator row names the stopped unit only")
        (assert (and (= oa.st "admitting") (= oa.fails 1)) (str "operator-stopped admit keeps state and fails: " oa.st " " (stringFromInt64 oa.fails)))
        (assert (not (stringContains? jr "(:admitRetry :unit \"OA\"")) "operator-stopped admit journals no admitRetry round")
        (assert (stringContains? jr "(:admitRetry :unit \"OB\"") "control: the same dead admit with no operator row is an admitRetry")
        (assert (and (= og.st "gating") (= og.fails 1)) (str "operator-stopped gates keeps state and fails: " og.st " " (stringFromInt64 og.fails)))
        (assert (> oh.fails 1) (str "control: the same dead gates with no operator row adds a failure: " (stringFromInt64 oh.fails)))
        (assert (and (= ow.st "ready") (= ow.fails 1)) (str "operator-stopped write goes to ready with fails unchanged: " ow.st " " (stringFromInt64 ow.fails)))
        (assert (and (= ox.st "admitting") (= ox.fails 1) (not (stringContains? jr "(:admitRetry :unit \"OX\""))) (str "a stop journalled long before the tick (:at 1, no clock window) still uncharges, keyed by the run pid: " ox.st " " (stringFromInt64 ox.fails)))
        (assert (stringContains? jr "(:operatorStop :unit \"OA\"") "an operatorStop row is journalled")
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
