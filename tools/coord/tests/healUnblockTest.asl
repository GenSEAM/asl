(module asl-tools/coord/tests/healUnblockTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/heal :a hl) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr)])

; (:m :ref LEON-SELF-HEAL :do "a blocked unit leaves blocked only through a verb the store confirms: the fixture parks one unit in every reason class, and one heal pass requeues the one class heal owns (a repeatCap hold with an infra cause), leaves an operator hold, a limitCycle hold, a repeatCap hold with a code cause, a mergeCheck verdict and an empty unit without a brief where they are, journals the classes once, and a doctor answer that requeues a ready unit is escalated instead of healed")
fn ! scratch name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/healUnblockTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! cleanup dir: String -> Unit
  (let [(_ (fr/runOneLimited (fr/job (list "rm" "-rf" dir) "." (fr/childEnv (list))) (fr/limits 60 0)))] ())

fn ! fixtureBinary! -> String
  (let [(d (fr/runOneLimited (fr/job (list (fr/nativeCli!) "run" "asl/tools/nativeTest.asl" "prepare" "asl/tools/coord/tests/conductorStage.asl") "." (fr/childEnv (list)))
                             (fr/limits 600 64)))
        (lines (filter (fn [(l String)] -> Bool (stringStartsWith? l "/")) (map stringTrim (stringLines d.out))))]
    (if (= d.exit 0) (optionOr (listGet lines (- (listLength lines) 1)) "") ""))

fn ! ctxFor dir: String bin: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "healUnblockTest" :ttlMs 600000 :maxWait 400 :maxSame 3 :stageSec 120 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String)
                    (if (= stage "doctor") (list bin "stage" stage u.id "--store" dir "--sleep" "5000")
                      (list bin "stage" stage u.id "--store" dir)))
          :pace (cd/fixedPace 4 4))

fn ! task id: String -> st/Task
  (st/Task :id id :owns (list (str "p/" id)) :reads (list) :gate (str (fr/stubHostPath) " test green3.asl") :channel "free" :model "fake" :base "main" :after (list) :st "queued" :epoch 0 :receipt "")

fn ! cunit id: String -> cd/CUnit
  (cd/CUnit :id id :st "queued" :lane "free" :fails 0 :sig "" :waited 0 :parked 0 :epoch 0 :branch "" :wt "" :model "" :tokens 0 :costMicro 0 :esc 0 :launched 0 :await "" :since 0 :writes 0 :fixes 0 :owed 0)

; (:m :do "write the task row, then the condition row in the state a stage would have parked it in; the move stamps :since, and :graceS 0 in the fixture ladder lets the pass act at once")
fn ! park ctx: cd/Ctx dir: String id: String to: String await: String sig: String -> String
  (let [(c (cunit id))
        (p (st/put! dir (task id)))
        (w (cd/writeCUnit! dir c))
        (m (cd/move! ctx (with c :await await :sig sig) to "write" "" 0 0 "park" 0))]
    (cond
      ((not (ok? p)) (str "put " id ": " (resultOr p "")))
      ((not (ok? w)) (str "write " id ": " (match w ((ok _) "") ((err e) e))))
      ((!= m.st to) (str "move " id " to " to " gave " m.st))
      (else "")))

fn ! readOr path: String -> String
  (resultOr (fileReadString path) "")

fn ! rowsWith path: String head: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (stringStartsWith? l head)) (stringLines (readOr path))))

fn ! stateOf dir: String id: String -> String
  (match (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) ((some c) c.st) ((none) "absent"))

fn ! casesIn dir: String -> (List hl/Case)
  (resultOr (hl/casesOf (readOr (hl/casesPath dir))) (list))

fn ! testPolicy -> Bool
  (do
    (assert (= (hl/classOf "blocked" "hold" "hold: operator: node2doc") "hold:operator") "an operator hold is its own class")
    (assert (= (hl/classOf "blocked" "hold" "hold: limitCycle: 3x train red") "hold:limitCycle") "a limitCycle hold is its own class")
    (assert (= (hl/classOf "blocked" "hold" "hold: repeatCap: 3x pool unreachable: wedged after 30 silent polls") "hold:infra") "a repeatCap hold with an infra cause is the class heal owns")
    (assert (= (hl/classOf "blocked" "hold" "hold: repeatCap: 3x ERR_TXN_ABORTED edit") "hold:infra") "a txn the deployed tree fixes is infra")
    (assert (= (hl/classOf "blocked" "hold" "hold: repeatCap: 3x train red: other/xTest.asl") "hold:repeatCap") "a repeatCap hold from a code failure is not heal's")
    (assert (= (hl/classOf "blocked" "mergeHold" "mergeCheck: hold") "mergeHold") "a mergeHold has its own wake")
    (assert (= (hl/classOf "blocked" "witness" "witness") "witness") "a review witness has its own wake")
    (assert (= (hl/classOf "blocked" "" "waitedOut: deps not merged: depBlocked X") "depWait") "a dependency wait is its own class")
    (assert (= (hl/classOf "blocked" "" "mergeCheck: (:check :id vcsDirect)") "mergeCheck") "a mergeCheck verdict is its own class")
    (assert (= (hl/classOf "blocked" "" "writeCap: 8 writes, last stop none") "needsPlan") "a write cap needs a plan")
    (assert (= (hl/classOf "blocked" "" "vacuousGate: ./bin/asl test") "needsPlan") "a vacuous gate needs a plan")
    (assert (= (hl/classOf "blocked" "" "held: parked with LL-FS-TARGET") "other") "an unmatched block has no rule")
    (assert (and (hl/autoClass? "hold:infra") (not (hl/autoClass? "hold:operator"))) "only the infra hold is auto")
    (assert (not (hl/autoClass? "needsPlan")) "a unit that needs a plan is never auto-requeued")
    true)

fn ! testUnblock bin: String -> Bool
  (let [(dir (scratch "unblock"))
        (_ (cleanup dir))
        (_ (dirCreate dir))
        (_ (fileWrite (str dir "/ladder.asn") "(:heal :attempts 2 :doctorS 120 :graceS 0)\n"))
        (ctx (ctxFor dir bin))
        (p1 (park ctx dir "INFRA-HOLD" "blocked" "hold" "hold: repeatCap: 3x pool unreachable: wedged after 30 silent polls"))
        (p2 (park ctx dir "OP-HOLD" "blocked" "hold" "hold: operator: node2doc triage"))
        (p3 (park ctx dir "LC-HOLD" "blocked" "hold" "hold: limitCycle: 3x train red: other/xTest.asl"))
        (p4 (park ctx dir "CAP-HOLD" "blocked" "hold" "hold: repeatCap: 3x train red: other/xTest.asl"))
        (p5 (park ctx dir "MERGE-CHECK" "blocked" "" "mergeCheck: (:check :id vcsDirect :ev exit 1)"))
        (p6 (park ctx dir "EMPTY" "blocked" "" "other: no next action"))
        (_ (pathRemove (st/unitPath dir "EMPTY")))
        (p7 (park ctx dir "READY" "ready" "" ""))
        (units (resultOr (st/readUnits! dir) (list)))
        (n1 (cd/healSweep! ctx units))
        (after1 (list (stateOf dir "INFRA-HOLD") (stateOf dir "OP-HOLD") (stateOf dir "LC-HOLD")
                      (stateOf dir "CAP-HOLD") (stateOf dir "MERGE-CHECK") (stateOf dir "EMPTY") (stateOf dir "READY")))
        (blocks1 (rowsWith (cd/journalPath dir) "(:healBlocked "))
        (unblocks1 (rowsWith (str dir "/unblock.asn") "(:unblock "))
        (log1 (readOr (hl/logPath dir)))
        (units2 (resultOr (st/readUnits! dir) (list)))
        (n2 (cd/healSweep! ctx units2))
        (blocks2 (rowsWith (cd/journalPath dir) "(:healBlocked "))
        (unblocks2 (rowsWith (str dir "/unblock.asn") "(:unblock "))
        (journal (readOr (cd/journalPath dir)))
        (key "noMerge-test")
        (case (str "(:case :key " (st/q key) " :kind \"noMerge\" :sig \"no merge for 200 min while 1 units wait ready: READY\" :units \"READY\" :attempts 1 :st \"open\" :fix \"\" :tried \"\" :at 1)\n"))
        (_ (dirCreate (str (hl/casePath dir key) "/wt")))
        (_ (fileWrite (hl/casesPath dir) case))
        (_ (fileWrite (hl/dxPath dir key) (str "(:dx :key " (st/q key) " :class state :fix requeue :units \"READY\" :why \"the unit waits ready\")\n")))
        (units3 (resultOr (st/readUnits! dir) (list)))
        (n3 (cd/healSweep! ctx units3))
        (blocks3 (rowsWith (cd/journalPath dir) "(:healBlocked "))
        (k (optionOr (hl/caseOf (casesIn dir) key) (hl/Case :key "none" :kind "" :sig "" :units (list) :attempts 0 :st "" :fix "" :tried "")))
        (log3 (readOr (hl/logPath dir)))
        (esc (readOr (cd/escalationsPath dir)))
        (readyAfter (stateOf dir "READY"))
        (_ (park ctx dir "WRITING" "writing" "" ""))
        (wKey "noMove-test")
        (wCase (str "(:case :key " (st/q wKey) " :kind \"noMove\" :sig \"no move for WRITING\" :units \"WRITING\" :attempts 1 :st \"open\" :fix \"\" :tried \"\" :at 1)\n"))
        (_ (fileAppend (hl/casesPath dir) wCase))
        (_ (dirCreate (str (hl/casePath dir wKey) "/wt")))
        (_ (fileWrite (hl/dxPath dir wKey) (str "(:dx :key " (st/q wKey) " :class state :fix requeue :units \"WRITING\" :why \"the unit is mid-stage\")\n")))
        (units4 (resultOr (st/readUnits! dir) (list)))
        (_ (cd/healSweep! ctx units4))
        (writingAfter (stateOf dir "WRITING"))
        (log4 (readOr (hl/logPath dir)))
        (wk (optionOr (hl/caseOf (casesIn dir) wKey) (hl/Case :key "none" :kind "" :sig "" :units (list) :attempts 0 :st "" :fix "" :tried "" :at 0)))
        (esc4 (readOr (cd/escalationsPath dir)))
        (_ (cleanup dir))]
    (do
      (assert (and (stringEmpty? p1) (and (stringEmpty? p2) (and (stringEmpty? p3) (and (stringEmpty? p4) (and (stringEmpty? p5) (and (stringEmpty? p6) (stringEmpty? p7))))))) (str "fixture: every unit parks in its class: " p1 p2 p3 p4 p5 p6 p7))
      (assert (= (optionOr (listGet after1 0) "") "queued") (str "an infra repeatCap hold is requeued for real: " (optionOr (listGet after1 0) "absent")))
      (assert (= (optionOr (listGet after1 1) "") "blocked") "an operator hold stays blocked")
      (assert (= (optionOr (listGet after1 2) "") "blocked") "a limitCycle hold stays blocked")
      (assert (= (optionOr (listGet after1 3) "") "blocked") "a repeatCap hold from a code failure stays blocked")
      (assert (= (optionOr (listGet after1 4) "") "blocked") "a mergeCheck verdict stays blocked")
      (assert (= (optionOr (listGet after1 5) "") "blocked") "an empty unit without a brief stays blocked")
      (assert (= (optionOr (listGet after1 6) "") "ready") "a ready unit is not touched")
      (assert (stringContains? log1 (str "(:unblock :unit \"INFRA-HOLD\" :class \"hold:infra\"")) "the ledger records the unit, its class and the verb result")
      (assert (stringContains? log1 ":ok true") "the requeue is recorded as done only when the store moved")
      (assert (and (stringContains? journal "(:healBlocked :class \"hold:infra\" :n 1 :act true") (stringContains? journal ":why \"heal requeues it")) "the class healed is journalled with its count and action")
      (assert (stringContains? journal "(:healBlocked :class \"hold:operator\" :n 1 :act false") "an operator hold is journalled as skipped")
      (assert (stringContains? journal "an operator hold is freed only by conductor release") "the skip names the release verb")
      (assert (stringContains? journal "(:healBlocked :class \"noBrief\" :n 1 :act false") "an empty unit without a brief is journalled as its own class")
      (assert (>= n1 1) (str "the pass reports the unblock: " (stringFromInt64 n1)))
      (assert (= blocks2 blocks1) "an unchanged store writes no second class row")
      (assert (= unblocks2 unblocks1) "an unblocked unit is not requeued again")
      (assert (= n2 0) "the second pass unblocks nothing")
      (assert (= k.st "escalated") (str "a requeue that cannot move a ready unit is escalated, not healed: " k.st))
      (assert (and (stringContains? log3 ":requeued ()") (stringContains? log3 ":stuck \"no state change for READY")) "the run row says the requeue did not move the unit")
      (assert (not (stringContains? log3 (str "(:healed :key " (st/q key)))) "no healed row is written for work that did not happen")
      (assert (stringContains? esc (str ":heal " (st/q key))) "the escalated case is in the escalations")
      (assert (= readyAfter "ready") "the case units keep their state")
      (assert (= blocks3 blocks2) "the class sweep is quiet around the case")
      (assert (= writingAfter "writing") "a unit in writing is not moved by a requeue")
      (assert (and (stringContains? log4 ":requeued ()") (stringContains? log4 (str ":stuck \"no state change for WRITING"))) (str "a requeue that returned without moving a writing unit is reported stuck, not healed: log " log4 " esc " esc4))
      (assert (= wk.st "escalated") "the case is escalated when the store does not show the move")
      (assert (not (stringContains? log4 (str "(:healed :key " (st/q wKey)))) "no healed row is written for the writing unit")
      (assert (stringContains? esc4 (str ":heal " (st/q wKey))) "the no-move case reaches the escalations")
      true))

fn ! runTests -> Bool
  (let [(bin (fixtureBinary!))
        (stub (fr/stubHost!))]
    (do
      (assert (not (stringEmpty? stub)) "the stand-in host is written")
      (assert (not (stringEmpty? bin)) "the fixture stage binary is prepared")
      (assert (testPolicy) "the blocked class policy")
      (assert (testUnblock bin) "one pass unblocks only the class heal owns")
      (assert (and (fr/stubRemove!) (listEmpty? (fr/stubDirsOwnedBy (procSelf)))) "the stand-in host dir of this run is removed")
      true))
