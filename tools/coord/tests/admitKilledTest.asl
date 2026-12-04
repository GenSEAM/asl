(module asl-tools/coord/tests/admitKilledTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "admitKilledTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuOf! dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) (pf/cuIn id "missing" "" ""))

fn ! taskOf! dir: String -> st/Task
  (optionOr (listFind (fn [(x st/Task)] -> Bool (= x.id "A1")) (resultOr (st/readUnits! dir) (list))) (pf/unitIn "missing" ""))

fn ! seed! root: String name: String -> String
  (let [(dir (str root "/" name))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (_ (st/put! dir (pf/unitIn "A1" "true")))
        (_ (cd/writeCUnit! dir (with (pf/cuIn "A1" "admitting" "" "sh/A1") :launched 1)))]
    dir)

fn ! rowsOf dir: String head: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (stringStartsWith? l head)) (stringLines (resultOr (fileReadString (cd/journalPath dir)) ""))))

fn ! end! dir: String res: cd/Res -> String
  (let [(_ (cd/admitFinish! (ctxOf dir) (taskOf! dir) (cuOf! dir "A1") res))
        (c (cuOf! dir "A1"))]
    (str c.st " " (stringFromInt64 c.launched)))

; (:m :ref COND-TRACK :do "gate: an admit stage that ends without a result (verdict fail from the poll: died, row lost, timeout) leaves the unit admitting with launched 0 and one admitRetry row each time, twice; the third end blocks it as admitDied with one escalation; at no point is it merging. An admission that returned a result, unverified included, still goes on to merging")
fn ! runTests -> Bool
  (let [(root (pf/scratch "admitKilled" "a"))
        (_ (pf/cleanup root))
        (dir (seed! root "died"))
        (e1 (end! dir (cd/failRes "stage died without a result")))
        (e2 (end! dir (cd/failRes "stage timeout after 60 s")))
        (retries (rowsOf dir "(:admitRetry :unit \"A1\" "))
        (merging (rowsOf dir "(:t :unit \"A1\" :from admitting :to merging "))
        (e3 (end! dir (cd/failRes "stage died without a result")))
        (blocked (cuOf! dir "A1"))
        (esc (resultOr (fileReadString (cd/escalationsPath dir)) ""))
        (mergingAfter (rowsOf dir "(:t :unit \"A1\" :from admitting :to merging "))
        (dUnv (seed! root "unverified"))
        (u1 (end! dUnv (with (cd/failRes "judge unavailable") :verdict "unverified")))
        (dLease (seed! root "lease"))
        (l1 (end! dLease (cd/failRes "stage killed at 5400 s")))
        (afterRetry (cuOf! dLease "A1"))
        (tickR (cd/tick! (ctxOf dLease)))
        (afterTick (cuOf! dLease "A1"))
        (leaseLost (rowsOf dLease "(:t :unit \"A1\" :from admitting :to ready :stage lease"))
        (_ (pf/cleanup root))]
    (do (assert (and (= e1 "admitting 0") (= e2 "admitting 0")) (str "two ends without a result keep it admitting, launched 0: " e1 " " e2))
        (assert (= retries 2) (str "one admitRetry row per end: " (stringFromInt64 retries)))
        (assert (= merging 0) "no move to merging after the ends without a result")
        (assert (and (= blocked.st "blocked") (stringStartsWith? blocked.sig "admitDied: stage died without a result 3 times")) (str "the third end blocks it: " e3 " " blocked.sig))
        (assert (stringContains? esc "(:escalate :unit \"A1\" :seen \"admitDied: ") (str "one escalation: " esc))
        (assert (= mergingAfter 0) "and the block is no merge either")
        (assert (stringStartsWith? u1 "merging") (str "a result that is unverified still goes on: " u1))
        (assert (and (= l1 "admitting 0") (> afterRetry.epoch 0)) (str "an admitRetry move carries a lease epoch: " l1 " " (stringFromInt64 afterRetry.epoch)))
        (assert (and (ok? tickR) (= leaseLost 0) (= afterTick.st "admitting")) (str "the retried admit survives the lease sweep of the next tick: " afterTick.st " " (stringFromInt64 leaseLost)))
        true))
