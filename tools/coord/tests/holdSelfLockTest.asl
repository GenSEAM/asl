(module asl-tools/coord/tests/holdSelfLockTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "holdSelfLockTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuNow dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! dir)) (pf/cuIn id "absent" "" ""))

; (:m :do "five units held for hold text H since heldAge minutes before now (now = 1e12 ms), and one merged unit M whose merge was mergeAge minutes before now")
fn ! store! root: String name: String heldAge: Int64 mergeAge: Int64 -> String
  (let [(dir (str root "/" name))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (ids (list "H1" "H2" "H3" "H4" "H5"))
        (_ (map (fn [(id String)] -> Bool (ok? (st/put! dir (pf/unitIn id "true")))) (cons "M" ids)))
        (_ (map (fn [(id String)] -> Bool (ok? (cd/writeCUnit! dir (with (pf/cuIn id "blocked" "" "") :await "hold" :sig "hold: operator: pipeline rows first until median admit+merge under 20 min" :since (- 1000000000000 (* heldAge 60000)))))) ids))
        (_ (cd/writeCUnit! dir (with (pf/cuIn "M" "merged" "" "") :since 999999999999)))
        (_ (fileAppend (cd/journalPath dir) (str "(:t :unit \"M\" :from merging :to merged :stage merge :model \"\" :tokens 0 :costUsd 0.000000 :verdict \"x\" :ms 0 :at " (stringFromInt64 (- 1000000000000 (* mergeAge 60000))) ")\n")))]
    dir)

fn ! states dir: String -> String
  (stringJoin (map (fn [(id String)] -> String (cuNow dir id).st) (list "H1" "H2" "H3" "H4" "H5")) " ")

fn ! holdRows dir: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:holdSelfLock ")) (stringLines (resultOr (fileReadString (cd/journalPath dir)) "")))

; (:m :ref COND-TRACK :do "gate: five units held 121 min with no merge for 300 min are released up to the cap of 2 and one holdSelfLock row names hold, parked 5, ageM 121 and released 2; held 119 min they all stay held and no row is written; held 121 min but a merge 10 min ago keeps the hold")
fn ! runTests -> Bool
  (let [(root (pf/scratch "holdSelfLock" "h"))
        (_ (pf/cleanup root))
        (now 1000000000000)
        (a (store! root "a" 121 300))
        (na (cd/holdSelfLock! (ctxOf a) now 2))
        (b (store! root "b" 119 300))
        (nb (cd/holdSelfLock! (ctxOf b) now 2))
        (c (store! root "c" 121 10))
        (nc (cd/holdSelfLock! (ctxOf c) now 2))
        (ra (holdRows a))
        (row (optionOr (listHead ra) ""))
        (sa (states a))
        (sb (states b))
        (sc (states c))
        (rb (holdRows b))
        (d (store! root "d" 121 300))
        (_ (map (fn [(id String)] -> Bool (ok? (cd/writeCUnit! d (with (cuNow d id) :await "" :sig "held: legacy raw signature")))) (list "H1" "H2" "H3" "H4" "H5")))
        (nd (cd/holdSelfLock! (ctxOf d) now 2))
        (e (store! root "e" 10 10))
        (_ (map (fn [(id String)] -> Bool (ok? (cd/writeCUnit! e (with (cuNow e id) :await "" :sig "held: legacy raw signature")))) (list "H1" "H2" "H3" "H4" "H5")))
        (_ (cd/requestRelease! e (list "H1")))
        (_ (cd/holdDrain! (ctxOf e)))
        (h1 (cuNow e "H1"))
        (sd (states d))
        (_ (pf/cleanup root))]
    (do (assert (and (= nd 2) (= (listLength (filter (fn [(w String)] -> Bool (= w "ready")) (stringSplit sd " "))) 2)) (str "raw held: signatures are held too: " sd))
        (assert (and (= h1.st "ready") (= h1.sig "")) (str "the release verb clears a raw held: signature: " h1.st " " h1.sig))
        (assert (= na 2) (str "two released up to the cap: " (stringFromInt64 na)))
        (assert (= (listLength (filter (fn [(w String)] -> Bool (= w "ready")) (stringSplit sa " "))) 2) (str "two units are ready, three still held: " sa))
        (assert (and (= (listLength ra) 1) (and (stringContains? row " :parked 5 :ageM 121 :released 2 ") (stringContains? row "pipeline rows first"))) (str "one row names the hold, parked, age and released: " (stringJoin ra "|")))
        (assert (and (= nb 0) (listEmpty? rb) (= sb "blocked blocked blocked blocked blocked")) (str "at 119 min the hold stands: " sb))
        (assert (and (= nc 0) (= sc "blocked blocked blocked blocked blocked")) (str "a merge within the window keeps the hold: " sc))
        true))
