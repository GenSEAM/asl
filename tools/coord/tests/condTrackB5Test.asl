(module asl-tools/coord/tests/condTrackB5Test
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf) (asl-tools/coord/mergeCheck :a mc)])

; (:m :ref ARBITER-REMOVED-LANE :do "an arbiter rung whose tier has no lane with allowance in the lane file is skipped at once to the rung above with a journal row, and blocked with its own reason when none is left; without a lane file nothing is skipped")
fn ctxFor dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "condTrackB5Test" :ttlMs 3600000 :maxWait 5 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuNow dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! dir)) (pf/cuIn id "absent" "" ""))

fn ! deferred! dir: String id: String rung: String -> Bool
  (let [(u (pf/unitIn id "true"))
        (_ (st/put! dir u))
        (epoch (match (st/claim! dir id "t" 3600000) ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0)))
        (c (with (pf/cuIn id "reviewing" "" (str "sh/" id)) :epoch epoch :launched 1 :parked 0))
        (_ (cd/writeCUnit! dir c))
        (_ (fileAppend (cd/journalPath dir) (str "(:await :unit " id " :rung " rung " :lane laneX :why \"split\")\n")))
        (_ (cd/finish! (ctxFor dir) u c (cd/Res :ok 0 :wt "" :branch "" :model "" :tokens 0 :costMicro 0 :claimedGreen 0 :sig "laneX" :ms 0 :exit 0 :asserts 0 :verdict "defer" :tiers "")))
        (_ (fileWrite (cd/deferMarkPath dir id) "1000\n"))]
    true)

fn ! runTests -> Bool
  (let [(paidOnly "(:reviewLanes :v 1 :lanes ((:lane :alias a :tier paid :quality 6 :allowance 6)))")
        (strongOnly "(:reviewLanes :v 1 :lanes ((:lane :alias g :tier strong :quality 10 :allowance 6) (:lane :alias z :tier paid :quality 1 :allowance 0)))")
        (none "(:reviewLanes :v 1 :lanes ((:lane :alias f :tier free :quality 6 :allowance 6)))")
        (root (pf/scratch "arbiterLaneAbsent" "w"))
        (_ (pf/cleanup root))
        (dir (str root "/store"))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (_ (dirCreate (str dir "/tasks")))
        (_ (fileWrite (str dir "/ladder.asn") "(:reviewDefer :waitS 60 :arbiter next)\n"))
        (_ (fileWrite (str dir "/lanes.asn") strongOnly))
        (_ (deferred! dir "A1" "R1"))
        (_ (cd/reviewDeferSweep! (ctxFor dir)))
        (a1 (cuNow dir "A1"))
        (skipRow (listAny? (fn [(l String)] -> Bool (stringContains? l "(:arbiterSkip :unit \"A1\" :rung R2 :to \"R3\"")) (pf/journalLines dir)))
        (offer (resultOr (fileReadString (cd/offerPath dir "A1")) ""))
        (_ (fileWrite (str dir "/lanes.asn") none))
        (_ (deferred! dir "A2" "R1"))
        (_ (cd/reviewDeferSweep! (ctxFor dir)))
        (a2 (cuNow dir "A2"))]
    (do (assert (= (cd/arbiterRungLive "next" "R1" paidOnly) "R2") "a live paid lane keeps R2")
        (assert (= (cd/arbiterRungLive "next" "R1" strongOnly) "R3") "paid with no allowance is absent: R2 is skipped to R3")
        (assert (= (cd/arbiterRungLive "R2" "R1" none) "") "no paid or strong lane: no arbiter rung")
        (assert (and (= (cd/impossibleActOf "ownsDirMissing x" false) "depWait") (= (cd/impossibleActOf "ownsDirMissing x" true) "refuse") (= (cd/impossibleActOf "" false) "none")) "IMPOSSIBLE-BEFORE-DEPS: impossible with an unmerged dep waits, with all merged refuses")
        (assert (and (mc/infraEv? "exit 127") (mc/infraEv? "bash: x: command not found") (mc/infraEv? "(:meta :refs :skipped no ledger store)") (not (mc/infraEv? "(:meta :refs :skipped x) (:violation :file a)")) (not (mc/infraEv? "exit 1 assert failed"))) "INFRA-AS-REGRESSION: an environment fault row is infra, a real failure is not")
        (assert (= (cd/verdictSig (str (cd/utf8HeadTail "x" 400) "")) "x") "verdictSig unchanged for short text")
        (assert (and (= (cd/utf8HeadTail "short" 400) "short") (let [(x "HHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHH") (long (str x x x x x x x x x x "ERROR-TAIL-LINE a/b.asl:9"))] (let [(c (cd/utf8HeadTail long 400))] (and (<= (stringLength c) 400) (stringStartsWith? c "HHHH") (stringEndsWith? c "ERROR-TAIL-LINE a/b.asl:9"))))) "ESC-TEXT-CLIP: head and tail kept within the cap")
        (assert (= (cd/arbiterRungLive "next" "R1" "") "R2") "no lane file skips nothing")
        (assert (stringContains? offer ":to arbiter :rung R3 ") (str "the arbiter offer goes to the live rung: " offer))
        (assert (and (= a1.st "awaitReview") (= a1.parked 0) skipRow) (str "skip journalled and the unit unparked: " a1.st))
        (assert (and (= a2.st "blocked") (stringContains? a2.sig "no arbiter rung has a lane with allowance")) (str "none left: blocked with its reason: " a2.st " " a2.sig))
        true))

; (:m :do "conductor B5 track gate")
fn ! marker -> Bool
  true
