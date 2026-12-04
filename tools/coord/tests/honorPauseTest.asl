(module asl-tools/coord/tests/honorPauseTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-HONOR-PAUSE :do "gate through tick!: with pause.asn in the store no stage starts and no ready unit is claimed across ticks, a finished stage is still collected, one paused row opens the span and one resumed row closes it; with the marker gone the ready unit launches")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "honorPauseTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (do (fileAppend (str dir "/launches.txt") (str stage " " u.id "\n")) (list "/usr/bin/true"))) :pace (cd/fixedPace 4 4))

fn ! cuNow store: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! store)) (pf/cuIn id "absent" "" ""))

fn ! launches store: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (not (stringEmpty? (stringTrim l)))) (stringLines (resultOr (fileReadString (str store "/launches.txt")) ""))))

fn ! runTests -> Bool
  (let [(root (pf/scratch "honorPause" "h"))
        (_ (pf/cleanup root))
        (store (str root "/store"))
        (_ (dirCreate root))
        (_ (dirCreate store))
        (repo (pf/repoIn root))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (st/put! store (with (pf/unitIn "RD1" "true") :owns (list "RD1.txt"))))
        (_ (st/put! store (with (pf/unitIn "RD2" "true") :owns (list "RD2.txt"))))
        (_ (cd/writeCUnit! store (pf/cuIn "RD1" "ready" "" "")))
        (_ (cd/writeCUnit! store (pf/cuIn "RD2" "ready" "" "")))
        (_ (st/put! store (with (pf/unitIn "GT" "true") :owns (list "GT.txt"))))
        (_ (cd/writeCUnit! store (with (pf/cuIn "GT" "gating" "" "") :launched 1)))
        (_ (cd/writeRes! store "GT" "gates" (cd/Res :ok 0 :wt "" :branch "" :model "" :tokens 0 :costMicro 0 :claimedGreen 0 :sig "gateRed: x" :ms 0 :exit 1 :asserts 0 :verdict "fail" :tiers "")))
        (_ (fileWrite (str store "/pause.asn") "(:pause :paused true :by \"op\" :why \"package gate\" :at 1)\n"))
        (t1 (cd/tick! (ctxOf store)))
        (t2 (cd/tick! (ctxOf store)))
        (heldN (launches store))
        (gt (cuNow store "GT"))
        (rd1 (cuNow store "RD1"))
        (rd2 (cuNow store "RD2"))
        (j1 (resultOr (fileReadString (cd/journalPath store)) ""))
        (_ (pathRemove (str store "/pause.asn")))
        (t3 (cd/tick! (ctxOf store)))
        (j2 (resultOr (fileReadString (cd/journalPath store)) ""))
        (openN (launches store))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and (ok? t1) (ok? t2)) "fixture: the paused ticks run")
        (assert (= heldN 0) (str "no launch across two paused ticks: " (stringFromInt64 heldN)))
        (assert (and (= rd1.st "ready") (= rd2.st "ready")) (str "ready units stay put while paused: " rd1.st " " rd2.st))
        (assert (!= gt.st "gating") (str "a finished stage is still collected while paused: " gt.st))
        (assert (stringContains? j1 "(:paused :since ") (str "one paused row opens the span: " j1))
        (assert (stringContains? j1 ":by \"op\" :why \"package gate\")") (str "the row names by and why: " j1))
        (assert (= 1 (- (listLength (stringSplit j1 "(:paused :since ")) 1)) (str "one paused row per span, not per tick: " j1))
        (assert (and (ok? t3) (stringContains? j2 "(:resumed :since ")) (str "one resumed row when the marker goes: " j2))
        (assert (> openN 0) (str "launches resume when the marker is removed: " (stringFromInt64 openN)))
        (assert stubGone "the stand-in host dir is removed")
        true))
