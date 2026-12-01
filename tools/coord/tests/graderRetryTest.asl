(module asl-tools/coord/tests/graderRetryTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-TRACK :do "gate: a review that ends with a ladder error (no grader answered) sends the unit back to awaitReview with no fail count, no fix debt and no writer round, waits a backoff before the next grade, blocks as an infrastructure escalation only past blockedRetryMax tries, and a review verdict clears the run; a real fail still counts")
fn ctxIn dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "graderRetryTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 300 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "none"))
          :pace (cd/fixedPace 0 0))

fn ! readOr p: String -> String
  (resultOr (fileReadString p) "")

fn ! cur ctx: cd/Ctx id: String -> cd/CUnit
  (optionOr (cd/cuOf (cd/readCUnits! ctx.dir) id) (pf/cuIn id "absent" "" ""))

fn ! round! ctx: cd/Ctx u: st/Task v: String sig: String -> cd/CUnit
  (let [(epoch (match (st/claim! ctx.dir u.id "graderRetryTest" 600000) ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0)))
        (c0 (cur ctx u.id))
        (c (with (pf/cuIn u.id "reviewing" "" (str "sh/" u.id)) :epoch epoch :launched 1 :fails c0.fails :sig c0.sig))
        (_ (cd/writeCUnit! ctx.dir c))
        (_ (cd/finish! ctx u c (cd/Res :tiers "" :ok 0 :wt "" :branch "" :model "m" :tokens 0 :costMicro 0 :claimedGreen 0 :sig sig :ms 0 :exit 0 :asserts 0 :verdict v)))]
    (cur ctx u.id))

; (:m :ref COND-TRACK :do "GRADER-UNAVAILABLE-RECEIPT: a write that ends needsReview with green gates and an unavailable spec check carries the ladder: signature, so finish! on a writing unit goes to the grader retry, not to a writer failure")
fn ! writeRound! ctx: cd/Ctx u: st/Task sig: String -> cd/CUnit
  (let [(epoch (match (st/claim! ctx.dir u.id "graderRetryTest" 600000) ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0)))
        (c (with (pf/cuIn u.id "writing" "" (str "sh/" u.id)) :epoch epoch :launched 1))
        (_ (cd/writeCUnit! ctx.dir c))
        (_ (cd/finish! ctx u c (cd/Res :tiers "" :ok 0 :wt "" :branch "" :model "m" :tokens 0 :costMicro 0 :claimedGreen 0 :sig sig :ms 0 :exit 1 :asserts 0 :verdict "")))]
    (cur ctx u.id))

fn ! runTests -> Bool
  (let [(root (pf/scratch "graderRetry" "w"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (ctx (ctxIn store))
        (u (pf/unitIn "G1" "true"))
        (_ (st/put! store u))
        (g1 (round! ctx u "fail" "ladder: gateway unreachable"))
        (wait1 (cd/graderWaiting? ctx g1))
        (_ (fileWrite (cd/graderRetriesPath store) "(:retry :unit \"G1\" :why \"graderRetry\" :n 1 :at 1)\n"))
        (wait2 (cd/graderWaiting? ctx g1))
        (g2 (round! ctx u "fail" "ladder: gateway unreachable"))
        (g3 (round! ctx u "fail" "ladder: gateway unreachable"))
        (journal (readOr (cd/journalPath store)))
        (retries (readOr (cd/graderRetriesPath store)))
        (f1 (round! ctx u "fail" "reviewer asks for the missing bound check"))
        (afterFail (cd/graderRetries store "G1"))
        (uW (pf/unitIn "G2" "true"))
        (_ (st/put! store uW))
        (w1 (writeRound! ctx uW (cd/graderUnavailableWriteSig)))
        (wJournal (readOr (cd/journalPath store)))
        (wRetries (readOr (cd/graderRetriesPath store)))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and (= g1.st "awaitReview") (= g1.fails 0) (= g1.owed 0) (= g1.parked 0)) (str "a ladder error is no review failure: " g1.st " fails " (stringFromInt64 g1.fails)))
        (assert (not (stringContains? journal ":verdict \"fail: ladder")) "and no fail row is journalled for it")
        (assert wait1 "the next grade waits a backoff after a try")
        (assert (not wait2) "and starts once the backoff has passed")
        (assert (= g2.st "awaitReview") (str "the second try goes back too: " g2.st))
        (assert (and (= g3.st "blocked") (stringStartsWith? g3.sig "ladder:") (= g3.fails 0)) (str "past blockedRetryMax tries it blocks as an infrastructure escalation: " g3.st " " g3.sig))
        (assert (stringContains? retries "graderRetry") "each try is a graderRetries row")
        (assert (and (= f1.fails 1) (= (pairFirst afterFail) 0)) (str "a real refusal counts a rung and clears the run: " (stringFromInt64 f1.fails)))
        (assert (and (= w1.st "awaitReview") (= w1.fails 0) (stringContains? wRetries "\"G2\"") (not (stringContains? wJournal ":unit \"G2\" :from writing :to ready"))) (str "a writer stop that is only a grader outage goes to the grader retry: " w1.st " fails " (stringFromInt64 w1.fails)))
        true))
