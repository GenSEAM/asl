(module asl-tools/coord/tests/limitCycleTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-ESC-SIG-CAP :do "gate: a ready unit with an escalation row whose journal ends in 3 equal failure signatures (ids and numbers differ), one a move to blocked, is held by limitCycle with one witness row and is not claimed by the tick; 2 equal, 3 different, or 3 equal with no block in them leave it ready; a head move does not return it; an applied rebrief row or a holdReleased row starts a new run")
fn ctxFor dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "limitCycleTest" :ttlMs 3600000 :maxWait 50 :maxSame 3 :stageSec 30 :maxDesc 20
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 4 4))

fn failRow id: String to: String verdict: String -> String
  (str "(:t :unit \"" id "\" :from writing :to " to " :stage write :model \"m\" :tokens 0 :costUsd 0 :verdict \"" verdict "\" :ms 1 :at 1)\n")

; (:m :do "a store with ready unit L1, an escalation row for it and the journal rows given")
fn ! storeOf! root: String name: String rows: String -> String
  (let [(dir (str root "/" name))
        (_ (dirCreate dir))
        (_ (dirCreate (str dir "/tasks")))
        (_ (st/put! dir (with (pf/unitIn "L1" "true") :owns (list "p/L1.txt"))))
        (_ (cd/writeCUnit! dir (pf/cuIn "L1" "ready" "" "")))
        (_ (fileWrite (str dir "/escalations.asn") "(:escalate :unit \"L1\" :seen \"boom\" :tried \"x\")\n"))
        (_ (fileWrite (str dir "/journal.asn") rows))]
    dir)

fn ! unitOf! dir: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id "L1")) (cd/readCUnits! dir)) (pf/cuIn "none" "absent" "" ""))

fn ! witnesses dir: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (stringContains? l ":kind limitCycle")) (stringLines (resultOr (fileReadString (cd/journalPath dir)) ""))))

fn threeEqual -> String
  (str (failRow "L1" "ready" "fail: boom run123456 end") (failRow "L1" "ready" "tierHop free->paid: boom run777777 end") (failRow "L1" "blocked" "escalated: boom run900900 end"))

fn ! runTests -> Bool
  (let [(root (pf/scratch "limitCycle" "l"))
        (_ (pf/cleanup root))
        (_ (dirCreate root))
        (dHit (storeOf! root "hit" (str (threeEqual) "(:t :unit \"L1\" :from blocked :to ready :stage requeue :model \"\" :tokens 0 :costUsd 0 :verdict \"requeue\" :ms 0 :at 2)\n")))
        (swept (cd/limitCycleSweep! (ctxFor dHit)))
        (hit (unitOf! dHit))
        (again (cd/limitCycleSweep! (ctxFor dHit)))
        (back (cd/repeatCapReturn! (ctxFor dHit) (st/Task :id "L1" :owns (list "own/x.asl") :reads (list) :gate "true" :channel "free" :model "" :base "main" :after (list) :st "queued" :epoch 0 :receipt "") hit (stringLines (resultOr (fileReadString (cd/journalPath dHit)) "")) "otherHead"))
        (dTick (storeOf! root "tick" (threeEqual)))
        (_ (cd/tick! (ctxFor dTick)))
        (tickSt (unitOf! dTick))
        (wit (witnesses dHit))
        (tickClaims (listLength (filter (fn [(l String)] -> Bool (stringContains? l " :stage claim ")) (stringLines (resultOr (fileReadString (cd/journalPath dTick)) "")))))
        (dTwo (storeOf! root "two" (str (failRow "L1" "ready" "fail: boom run111111") (failRow "L1" "blocked" "escalated: boom run222222"))))
        (two (cd/limitCycleSweep! (ctxFor dTwo)))
        (dMix (storeOf! root "mix" (str (failRow "L1" "ready" "fail: boom run111111") (failRow "L1" "ready" "fail: other run222222") (failRow "L1" "blocked" "escalated: boom run333333"))))
        (mix (cd/limitCycleSweep! (ctxFor dMix)))
        (dNoBlock (storeOf! root "noBlock" (str (failRow "L1" "ready" "fail: boom run111111") (failRow "L1" "ready" "fail: boom run222222") (failRow "L1" "ready" "fail: boom run333333"))))
        (noBlock (cd/limitCycleSweep! (ctxFor dNoBlock)))
        (dRebrief (storeOf! root "rebrief" (str (threeEqual) "(:rebrief :unit \"L1\" :old \"a\" :new \"b\" :at 3)\n")))
        (rebrief (cd/limitCycleSweep! (ctxFor dRebrief)))
        (dRefused (storeOf! root "refused" (str (threeEqual) "(:rebrief :unit \"L1\" :refused \"noRow\" :at 3)\n")))
        (refused (cd/limitCycleSweep! (ctxFor dRefused)))
        (dRelease (storeOf! root "release" (str (threeEqual) "(:holdReleased :unit \"L1\" :by \"operator\" :at 3)\n")))
        (release (cd/limitCycleSweep! (ctxFor dRelease)))
        (_ (map (fn [(d String)] -> Int64 (cd/stopAll! (ctxFor d))) (list dHit dTick dTwo dMix dNoBlock dRebrief dRefused dRelease)))
        (_ (pf/cleanup root))]
    (do (assert (= swept 1) (str "3 equal failure signatures with a block, then a requeue: one unit held: " (stringFromInt64 swept)))
        (assert (and (cd/held? hit) (stringStartsWith? hit.sig "hold: limitCycle: 3x boom")) (str "blocked by hold with the signature: " hit.st " " hit.sig))
        (assert (= wit 1) (str "one witness row of kind limitCycle: " (stringFromInt64 wit)))
        (assert (= again 0) "a held unit is not swept again")
        (assert (not back) "the head of the repository moving does not return a limitCycle hold")
        (assert (and (cd/held? tickSt) (= tickClaims 0)) (str "the tick holds it before any claim: " tickSt.st))
        (assert (= two 0) "2 equal signatures leave it ready")
        (assert (= mix 0) "3 failures with 2 equal keys leave it ready")
        (assert (= noBlock 0) "3 equal failures that never blocked (the first ladder pass) leave it ready")
        (assert (= rebrief 0) "an applied rebrief row starts a new run")
        (assert (= refused 1) "a refused rebrief row does not")
        (assert (= release 0) "a holdReleased row starts a new run")
        (assert (= (cd/failSigOf (failRow "L1" "ready" "tierHop free->paid: a: b")) "a: b") "the signature of a tierHop row is the text after its first colon")
        true))
