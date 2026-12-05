(module asl-tools/coord/tests/stepIdleReadsTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :do "step! decides a unit in an idle state (merged, closed, superseded, blocked, needsPlan) from its own row and never reads the unit directory: with 12 such units the stepAll! pass reads the cunit rows (the @cu counter of tickTiming.tmp) 0 times, not once per unit; node2 2026-12-05: step took 38-86 s of a tick over 650 units, 340 of them merged")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "stepIdleReadsTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 7200 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! readOr path: String -> String
  (resultOr (fileReadString path) "")

fn ! seed! dir: String id: String state: String -> Bool
  (let [(_ (st/put! dir (pf/unitIn id "true")))]
    (ok? (cd/writeCUnit! dir (pf/cuIn id state "" ""))))

fn ! readsOf dir: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (stringStartsWith? l "@cu ")) (stringLines (readOr (cd/timingTmp dir)))))

fn ! runTests -> Bool
  (let [(root (pf/scratch "stepIdleReads" "t"))
        (_ (pf/cleanup root))
        (_ (dirCreate root))
        (dir (str root "/store"))
        (_ (dirCreate dir))
        (ctx (ctxOf dir))
        (ids (map (fn [(i Int64)] -> String (str "SI" (stringFromInt64 i))) (range 0 12)))
        (_ (map (fn [(id String)] -> Bool (seed! dir id (if (listContains? (list "SI1" "SI3" "SI5") id) "blocked" "merged"))) ids))
        (units (resultOr (st/readUnits! dir) (list)))
        (_ (fileWrite (cd/timingTmp dir) ""))
        (_ (cd/stepAll! ctx units 4))
        (reads (readsOf dir))
        (states (map (fn [(c cd/CUnit)] -> String c.st) (cd/readCUnits! dir)))
        (_ (pf/cleanup root))]
    (assert (= (listLength units) 12) (str "twelve units seeded: " (stringFromInt64 (listLength units))))
    (assert (listAll? (fn [(x String)] -> Bool (or (= x "merged") (= x "blocked"))) states) "idle units keep their state")
    (assert (= reads 0) (str "stepAll! reads the unit directory 0 times for 12 idle units, got " (stringFromInt64 reads)))
    true)
