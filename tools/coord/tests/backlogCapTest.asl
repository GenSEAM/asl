(module asl-tools/coord/tests/backlogCapTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-TRACK :do "gate: with 2 writer slots (cap 4) a ready unit is claimed while the merge backlog (gating, reviewing, awaitReview or merging with a branch) is 3 and is held, hold name backlog, at 4; the 4 are 2 merging and 2 awaitReview, so a count of merging units alone stays under any cap; units held on a red base and a merge-red fix round are not held or counted; the journal gets one (:backlogCap :backlog 4 :cap 4) row per hold and the marker goes with the hold")
fn ! ctxFor dir: String slots: Int64 -> cd/Ctx
  (cd/Ctx :dir dir :holder "backlogCapTest" :ttlMs 3600000 :maxWait 50 :maxSame 3 :stageSec 30 :maxDesc 20
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace slots 8))

fn ! storeOf root: String name: String -> String
  (let [(dir (str root "/" name))
        (_ (dirCreate dir))
        (_ (dirCreate (str dir "/tasks")))]
    dir)

fn ! ready! dir: String id: String -> Bool
  (let [(u (with (pf/unitIn id "true") :owns (list (str "p/" id ".txt"))))
        (_ (st/put! dir u))]
    (ok? (cd/writeCUnit! dir (pf/cuIn id "ready" "" ""))))

fn ! merging! dir: String id: String await: String -> Bool
  (ok? (cd/writeCUnit! dir (with (pf/cuIn id "merging" "" (str "sh/" id)) :launched 1 :await await)))

fn ! parked! dir: String id: String -> Bool
  (ok? (cd/writeCUnit! dir (with (pf/cuIn id "awaitReview" "" (str "sh/" id)) :parked 1 :await "nobody")))

fn ! stOf dir: String id: String -> String
  (match (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! dir)) ((some c) c.st) ((none) "absent"))

fn ! rows dir: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:backlogCap ")) (stringLines (resultOr (fileReadString (cd/journalPath dir)) ""))))

fn countOf counts: (List (Pair String Int64)) k: String -> Int64
  (optionOr (listHead (map (fn [(p (Pair String Int64))] -> Int64 (pairSecond p)) (filter (fn [(p (Pair String Int64))] -> Bool (= (pairFirst p) k)) counts))) -1)

; (:m :do "a store with m launched merging units and p units parked after review, all with a branch, one ready unit R1")
fn ! backlogOf! root: String name: String m: Int64 p: Int64 -> String
  (let [(dir (storeOf root name))
        (_ (map (fn [(i Int64)] -> Bool (merging! dir (str "M" (stringFromInt64 i)) "")) (range 0 m)))
        (_ (map (fn [(i Int64)] -> Bool (parked! dir (str "P" (stringFromInt64 i)))) (range 0 p)))
        (_ (ready! dir "R1"))]
    dir)

fn ! runTests -> Bool
  (let [(root (pf/scratch "backlogCap" "b"))
        (_ (pf/cleanup root))
        (_ (dirCreate root))
        (dUnder (backlogOf! root "under" 2 1))
        (_ (cd/tick! (ctxFor dUnder 2)))
        (underSt (stOf dUnder "R1"))
        (dAt (backlogOf! root "at" 2 2))
        (atCounts (cd/readyHoldCounts! (ctxFor dAt 2)))
        (_ (cd/tick! (ctxFor dAt 2)))
        (_ (cd/tick! (ctxFor dAt 2)))
        (atSt (stOf dAt "R1"))
        (atRows (rows dAt))
        (atMarker (fileExists? (str dAt "/backlogHeld.asn")))
        (_ (parked! dAt "P0"))
        (dBase (backlogOf! root "base" 0 0))
        (_ (map (fn [(i Int64)] -> Bool (merging! dBase (str "H" (stringFromInt64 i)) "baseRed:abc sig")) (range 0 6)))
        (_ (cd/tick! (ctxFor dBase 2)))
        (baseSt (stOf dBase "R1"))
        (dFix (backlogOf! root "fix" 2 2))
        (fixer (with (pf/cuIn "R1" "ready" "" "") :owed 1))
        (_ (cd/writeCUnit! dFix fixer))
        (fixCounts (cd/readyHoldCounts! (ctxFor dFix 2)))
        (_ (map (fn [(d String)] -> Int64 (cd/stopAll! (ctxFor d 1))) (list dUnder dAt dBase dFix)))
        (_ (pf/cleanup root))]
    (do (assert (= underSt "writing") (str "backlog 3 under the cap of 4: the ready unit is claimed: " underSt))
        (assert (and (= atSt "ready") (= (countOf atCounts "backlog") 1)) (str "backlog 4 at the cap of 4: held under the hold name backlog: " atSt))
        (assert (= atRows 1) (str "two held ticks journal one (:backlogCap) row: " (stringFromInt64 atRows)))
        (assert atMarker "the hold leaves its marker")
        (assert (= baseSt "writing") (str "six units held on a red base are not backlog: " baseSt))
        (assert (= (countOf fixCounts "backlog") 0) "an owed merge-red fix round is never held by the backlog")
        (assert (= (cd/backlogCount (list (pf/cuIn "A" "merging" "" "sh/A") (pf/cuIn "B" "writing" "" "sh/B") (pf/cuIn "C" "gating" "" ""))) 1) "only branched units in gating..merging count")
        true))
