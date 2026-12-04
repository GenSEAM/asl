(module asl-tools/coord/tests/orphanStageBoundTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf) (asl-tools/fleet/run :a fr)])

; (:m :ref ORPHAN-STAGE-BOUND :do "a stage argv carries its own wall: wrapped, a child that outlives its deadline dies with no conductor loop to poll it; launchNow! really spawns the stage under timeout -k 30 with the run-row deadline, seen from the child's parent process args")
fn ctxFor dir: String out: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "orphanStageBoundTest" :ttlMs 3600000 :maxWait 5 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/bin/sh" "-c" (str "ps -o args= -p $PPID > " out)))
          :pace (cd/fixedPace 8 8))

fn ! wiring -> String
  (let [(root (pf/scratch "orphanStage" "w"))
        (_ (pf/cleanup root))
        (dir (str root "/store"))
        (out (str root "/parent.txt"))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (ctx (ctxFor dir out))
        (u (pf/unitIn "O1" "true"))
        (c (pf/cuIn "O1" "writing" "" ""))
        (_ (cd/launchNow! ctx u c))
        (seen (fn [(i Int64)] -> String (resultOr (fileReadString out) "")))
        (text (fold (fn [(acc String) (i Int64)] -> String (if (stringEmpty? (stringTrim acc)) (let [(_ (fr/runOneLimited (fr/job (list "sleep" "1") "/" (fr/childEnv (list))) (fr/limits 10 0)))] (seen i)) acc)) "" (list 1 2 3 4 5 6 7 8 9 10)))
        (_ (pf/cleanup root))]
    text)

fn ! runTests -> Bool
  (let [(wrapped (cd/hardWall 90 (list "x" "y")))
        (plain (cd/hardWall 0 (list "x" "y")))
        (t0 (/ (nowNs) 1000000))
        (r (fr/runOneLimited (fr/job (cd/hardWall 2 (list "sleep" "60")) "/" (fr/childEnv (list))) (fr/limits 90 0)))
        (took (- (/ (nowNs) 1000000) t0))
        (parent (wiring))]
    (do (assert (= wrapped (list "timeout" "-k" "30" "90s" "x" "y")) (str "the argv is wrapped in the stage wall: " (stringJoin wrapped " ")))
        (assert (= plain (list "x" "y")) "no deadline, no wall")
        (assert (and (!= r.exit 0) (< took 20000)) (str "a child past its wall is killed without a loop: exit " (stringFromInt64 r.exit) " after " (stringFromInt64 took) " ms"))
        (assert (stringContains? parent "timeout -k 30 60s") (str "launchNow! spawns the stage under the run-row deadline wall, parent: " parent))
        true))
