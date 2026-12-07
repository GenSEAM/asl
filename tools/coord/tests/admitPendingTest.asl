(module asl-tools/coord/tests/admitPendingTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref ADMIT-PENDING-UNMAPPED :do "gate: an admission receipt with verdict pending (exit 1, unrun and infra suites) is its own outcome, never admitInfra: its signature names the unrun and infra counts and the deadline rows, the unit goes back to admitting with launched 0 and one admitPending row each time and never to merging, and the seventh end blocks it as admitPending with one escalation")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "admitPendingTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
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

fn pendingOut -> String
  (str "(:trainDeadline :phase \"admit\" :deadlineS 600 :elapsedS 601 :nextSuite \"c.asl\" :unstarted 2)\n"
       "(:admission :verdict pending :branch \"sh/A1\" :onto \"abc\" :merged \"def\" :red () :assertLoss () :baseRed () :flaky () :unrun (\"a.asl\" \"b.asl\") :infra (\"c.asl\") :deferred () :cached 0 :phasesMs (:run 5))\n")

fn ! runTests -> Bool
  (let [(res (cd/admitResOf 1 (pendingOut) 5))
        (killed (cd/admitResOf 2 "boom" 5))
        (root (pf/scratch "admitPending" "a"))
        (_ (pf/cleanup root))
        (dir (seed! root "p"))
        (e1 (end! dir res))
        (pend1 (rowsOf dir "(:admitPending :unit \"A1\" "))
        (merging1 (rowsOf dir "(:t :unit \"A1\" :from admitting :to merging "))
        (e2 (end! dir res))
        (e3 (end! dir res))
        (e4 (end! dir res))
        (e5 (end! dir res))
        (e6 (end! dir res))
        (e7 (end! dir res))
        (blocked (cuOf! dir "A1"))
        (pendN (rowsOf dir "(:admitPending :unit \"A1\" "))
        (esc (resultOr (fileReadString (cd/escalationsPath dir)) ""))
        (mergingN (rowsOf dir "(:t :unit \"A1\" :from admitting :to merging "))
        (_ (pf/cleanup root))]
    (do (assert (= res.verdict "pending") (str "a pending receipt is the verdict pending: " res.verdict " " res.sig))
        (assert (stringStartsWith? res.sig "admitPending: unrun 2 infra 1 deadlineRows 1") (str "the signature names the counts: " res.sig))
        (assert (not (stringContains? res.sig "admitInfra")) "never admitInfra")
        (assert (and (= killed.verdict "unverified") (stringStartsWith? killed.sig "admitInfra: exit 2")) (str "an unmapped exit is still admitInfra: " killed.sig))
        (assert (and (= e1 "admitting 0") (= pend1 1) (= merging1 0)) (str "a pending end re-admits, one row, no merging: " e1 " " (stringFromInt64 pend1)))
        (assert (and (= e2 "admitting 0") (and (= e3 "admitting 0") (and (= e4 "admitting 0") (and (= e5 "admitting 0") (= e6 "admitting 0"))))) "six pending ends keep it admitting")
        (assert (and (= blocked.st "blocked") (stringStartsWith? blocked.sig "admitPending: unrun 2 infra 1 deadlineRows 1 7 times")) (str "the seventh blocks it: " e7 " " blocked.sig))
        (assert (= pendN 6) (str "six admitPending rows: " (stringFromInt64 pendN)))
        (assert (stringContains? esc "(:escalate :unit \"A1\" :seen \"admitPending: ") (str "one escalation: " esc))
        (assert (= mergingN 0) "never merging")
        true))
