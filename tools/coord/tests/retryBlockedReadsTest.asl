(module asl-tools/coord/tests/retryBlockedReadsTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref TICK-RETRYBLOCKED-COST :do "retryBlocked! reads the unit directory once per sweep, not once per unit and cause: with N blocked units whose signature and head did not change the sweep leaves every one blocked and reads the cunit rows (the @cu counter of tickTiming.tmp, one per readCUnits! call) a constant number of times, at most 2, not N or more; node2 2026-12-05 made the tick 200-290 s with 4 full reads per blocked unit")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "retryBlockedReadsTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 7200 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! readOr path: String -> String
  (resultOr (fileReadString path) "")

fn ! seed! dir: String id: String -> Bool
  (let [(_ (st/put! dir (pf/unitIn id "true")))]
    (ok? (cd/writeCUnit! dir (with (pf/cuIn id "blocked" "" "") :sig "waitedOut: (:refused :why held)"))))

fn ! readsOf dir: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (stringStartsWith? l "@cu ")) (stringLines (readOr (cd/timingTmp dir)))))

fn ! runTests -> Bool
  (let [(root (pf/scratch "retryBlockedReads" "t"))
        (_ (pf/cleanup root))
        (_ (dirCreate root))
        (dir (str root "/store"))
        (_ (dirCreate dir))
        (ctx (ctxOf dir))
        (ids (map (fn [(i Int64)] -> String (str "RB" (stringFromInt64 i))) (range 0 12)))
        (_ (map (fn [(id String)] -> Bool (seed! dir id)) ids))
        (units (resultOr (st/readUnits! dir) (list)))
        (_ (fileWrite (cd/timingTmp dir) ""))
        (woken (cd/retryBlocked! ctx units))
        (reads (readsOf dir))
        (_ (pf/cleanup root))]
    (assert (= (listLength units) 12) (str "twelve units seeded: " (stringFromInt64 (listLength units))))
    (assert (= woken 0) (str "unchanged blocked units stay blocked: " (stringFromInt64 woken)))
    (assert (<= reads 2) (str "the sweep reads the unit rows at most twice for 12 blocked units, got " (stringFromInt64 reads)))
    true)
