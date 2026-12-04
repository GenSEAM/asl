(module asl-tools/coord/tests/holdSelfLockTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref HOLD-SELF-LOCK :do "gate: held units whose hold has not changed for two hours while no merge landed raise one holdSelfLock row and are released up to the writer cap, p0 first; with a merge ten minutes old nothing is released and no row is written")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "holdSelfLockTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 0 0))

fn ! heldCount dir: String -> Int64
  (listLength (filter cd/held? (cd/readCUnits! dir)))

fn ! seed! root: String store: String since: Int64 mergedAgo: Int64 -> Bool
  (let [(_ (dirCreate store))
        (_ (fileWrite (cd/repoPath store) (pf/repoIn root)))
        (held (map (fn [(id String)] -> Bool
                     (let [(_ (st/put! store (pf/unitIn id "true")))]
                       (ok? (cd/writeCUnit! store (with (pf/cuIn id "blocked" "" "") :await "hold" :sig "hold: operator: pipeline rows first until median admit+merge < 20 min" :since since)))))
                   (list "HA" "HB" "HC")))
        (_ (fileAppend (cd/journalPath store) (str "(:t :unit \"MX\" :to merged :stage merge :at " (stringFromInt64 (- (/ (nowNs) 1000000) mergedAgo)) ")\n")))]
    (listAll? (fn [(b Bool)] -> Bool b) held))

; (:m :ref HOLD-SELF-LOCK-OPERATOR :do "gate: with no merge for 2 h one sticky defect hold and one plain wait hold are held; only the wait hold is released, the sticky one stays held, the row counts :sticky 1 and the release row names the hold reason")
fn ! seedSticky! root: String store: String -> Bool
  (let [(since (- (/ (nowNs) 1000000) 10800000))
        (_ (dirCreate store))
        (_ (fileWrite (cd/repoPath store) (pf/repoIn root)))
        (r (map (fn [(p (Pair String String))] -> Bool
                  (let [(_ (st/put! store (pf/unitIn (pairFirst p) "true")))]
                    (ok? (cd/writeCUnit! store (with (pf/cuIn (pairFirst p) "blocked" "" "") :await "hold" :sig (pairSecond p) :since since)))))
                (list (pair "HS" "hold: operator: sticky: branch commits 17 paths outside owns")
                      (pair "HW" "hold: operator: pipeline rows first until median admit+merge < 20 min"))))
        (_ (fileAppend (cd/journalPath store) (str "(:t :unit \"MX\" :to merged :stage merge :at " (stringFromInt64 (- (/ (nowNs) 1000000) 10800000)) ")\n")))]
    (listAll? (fn [(b Bool)] -> Bool b) r))

fn ! runTests -> Bool
  (let [(root (pf/scratch "holdSelfLock" "h"))
        (_ (pf/cleanup root))
        (a (str root "/a"))
        (b (str root "/b"))
        (okA (seed! root a (- (/ (nowNs) 1000000) 10800000) 10800000))
        (okB (seed! (str root "/r2") b (- (/ (nowNs) 1000000) 10800000) 600000))
        (c (str root "/c"))
        (okC (seedSticky! (str root "/r3") c))
        (_ (cd/tick! (ctxOf c)))
        (jc (resultOr (fileReadString (cd/journalPath c)) ""))
        (heldC (map (fn [(u cd/CUnit)] -> String u.id) (filter cd/held? (cd/readCUnits! c))))
        (_ (cd/tick! (ctxOf a)))
        (_ (cd/tick! (ctxOf b)))
        (ja (resultOr (fileReadString (cd/journalPath a)) ""))
        (jb (resultOr (fileReadString (cd/journalPath b)) ""))
        (heldA (heldCount a))
        (heldB (heldCount b))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and okA okB) "fixture: three held units in each store")
        (assert (stringContains? ja "(:holdSelfLock") (str "no merge for 2 h with held units raises one holdSelfLock row: " ja))
        (assert (< heldA 3) (str "units are released after the alarm: " (stringFromInt64 heldA) " still held"))
        (assert (and (= heldB 3) (not (stringContains? jb "(:holdSelfLock"))) (str "a merge ten minutes ago leaves the holds alone: " (stringFromInt64 heldB)))
        (assert okC "fixture: one sticky and one wait hold")
        (assert (= heldC (list "HS")) (str "only the sticky hold stays held: " (stringJoin heldC ",")))
        (assert (and (stringContains? jc ":sticky 1") (stringContains? jc "(:holdReleased :unit \"HW\"") (stringContains? jc ":why \"hold: operator: pipeline rows")) (str "row counts sticky and release names reason: " jc))
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
