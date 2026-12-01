(module asl-tools/coord/tests/writeCycleCapTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "writeCycleCapTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuOf! dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) (pf/cuIn id "missing" "" ""))

fn ! taskOf! dir: String -> st/Task
  (optionOr (listFind (fn [(x st/Task)] -> Bool (= x.id "W1")) (resultOr (st/readUnits! dir) (list))) (pf/unitIn "missing" ""))

fn stopSig stop: String -> String
  (str "writer stopped :stop " stop " :lastStep (:turn 3 :op read)")

fn stopOf i: Int64 -> String
  (cond ((= i 1) "readStreak") ((= i 2) "wallBudget") ((= i 3) "repeatFailure") (else "tierHop"))

; (:m :ref COND-TRACK :do "one cycle on W1: a tick step admits the ready unit to writing, then the write ends (k 0: the conductor's dead-stage stall requeue, else a writer stop); returns the state and write count afterwards")
fn ! cycle! dir: String k: Int64 -> String
  (let [(ctx (ctxOf dir))
        (_ (cd/step! ctx (taskOf! dir) 8))
        (c (cuOf! dir "W1"))
        (_ (if (> c.epoch 0) (st/release! dir "W1" c.epoch) (ok "")))
        (_ (if (!= c.st "writing") ()
             (if (= k 0) (cd/stallInfra! ctx c "stage dead" 1)
               (let [(_ (cd/fail! ctx c "write" "m" (stopSig (stopOf k)) 1))] ()))))
        (a (cuOf! dir "W1"))]
    (str a.st " " (stringFromInt64 a.writes)))

fn ! seed! root: String name: String ladder: String c: cd/CUnit -> String
  (let [(dir (str root "/" name))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (_ (st/put! dir (pf/unitIn "W1" "true")))
        (_ (cd/writeCUnit! dir c))
        (_ (fileWrite (str dir "/ladder.asn") (str ladder "\n")))]
    dir)

; (:m :ref COND-TRACK :do "gate: a unit whose write ends 9 times with mixed stops (a dead-stage stall first, readStreak, wallBudget, repeatFailure, tierHop) is admitted 8 times, counted each time through the stall, and parked at the 9th claim as writeCap: 8 writes, last stop S with one escalation; an operator requeue resets the count; a unit past :maxTokens parks as tokenCap before any claim and one under it is admitted")
fn ! runTests -> Bool
  (let [(root (pf/scratch "writeCycleCap" "w"))
        (_ (pf/cleanup root))
        (dir (seed! root "cap" "(:attempts :maxWrites 8)" (pf/cuIn "W1" "ready" "" "")))
        (rows (map (fn [(k Int64)] -> String (cycle! dir (% k 5))) (list 0 1 2 3 4 5 6 7 8 9)))
        (capped (cuOf! dir "W1"))
        (esc (resultOr (fileReadString (cd/escalationsPath dir)) ""))
        (_ (cd/requeueOne! (ctxOf dir) (resultOr (st/readUnits! dir) (list)) "W1"))
        (afterRequeue (cuOf! dir "W1"))
        (dTok (seed! root "tok" "(:attempts :maxWrites 8 :maxTokens 50000)" (with (pf/cuIn "W1" "ready" "" "") :tokens 60000 :sig (stopSig "wallBudget"))))
        (_ (cd/step! (ctxOf dTok) (taskOf! dTok) 8))
        (tok (cuOf! dTok "W1"))
        (dUnder (seed! root "under" "(:attempts :maxWrites 8 :maxTokens 50000)" (with (pf/cuIn "W1" "ready" "" "") :tokens 40000)))
        (_ (cd/step! (ctxOf dUnder) (taskOf! dUnder) 8))
        (under (cuOf! dUnder "W1"))
        (_ (pf/cleanup root))]
    (do (assert (= (listTake rows 8) (list "ready 1" "ready 2" "ready 3" "ready 4" "ready 5" "ready 6" "ready 7" "ready 8")) (str "8 admissions, each counted, the dead-stage stall keeping the count: " (stringJoin rows "|")))
        (assert (= (optionOr (listGet rows 8) "") "blocked 8") (str "the 9th claim is a park, not a write: " (stringJoin rows "|")))
        (assert (= capped.sig "writeCap: 8 writes, last stop wallBudget") (str "the signature names the writes and the last stop: " capped.sig))
        (assert (stringContains? esc "(:escalate :unit \"W1\" :seen \"writeCap: 8 writes, last stop wallBudget\"") (str "one escalation: " esc))
        (assert (and (= afterRequeue.writes 0) (!= afterRequeue.st "blocked")) (str "an operator requeue resets the count: " afterRequeue.st " " (stringFromInt64 afterRequeue.writes)))
        (assert (and (= tok.st "blocked") (= tok.sig "tokenCap: 60000 tokens, last stop wallBudget")) (str "past :maxTokens it parks before a claim: " tok.st " " tok.sig))
        (assert (= under.st "writing") (str "under :maxTokens it is admitted: " under.st))
        (assert (not (listEmpty? (cd/attemptsErrors "(:attempts :maxWrites 8 :maxTokens 5)"))) "a token cap below 10000 is rejected")
        true))
