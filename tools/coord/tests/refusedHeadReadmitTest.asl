(module asl-tools/coord/tests/refusedHeadReadmitTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref REFUSED-HEAD-READMIT :do "gate: an admit never launches for a branch head that already carries a refused admission (failHead stage admit, admitRed signature): the unit goes back to ready as a fix round with one readmitRefused row, no run row and no launch row; a unit whose head carries no such debt launches as before")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "refusedHeadReadmitTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuNow store: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! store)) (pf/cuIn id "absent" "" ""))

fn ! taskNow store: String id: String -> st/Task
  (optionOr (listFind (fn [(x st/Task)] -> Bool (= x.id id)) (resultOr (st/readUnits! store) (list))) (pf/unitIn "absent" ""))

fn ! seedAdmit! root: String id: String -> String
  (let [(u (with (pf/unitIn id (pf/gate1)) :owns (list (str id ".txt"))))
        (wt (pf/seedUnit! root u "admitting" "impl.txt"))
        (_ (cd/writeCUnit! (str root "/store") (with (pf/cuIn id "admitting" wt (str "sh/" id)) :launched 0 :await "" :since (/ (nowNs) 1000000))))
        (cl (st/claim! (str root "/store") id "refusedHeadReadmitTest" 600000))
        (ep (match cl ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0)))
        (_ (cd/writeCUnit! (str root "/store") (with (cuNow (str root "/store") id) :epoch ep)))]
    wt)

fn ! rearm! store: String id: String st0: String -> Unit
  (let [(cl (st/claim! store id "refusedHeadReadmitTest" 600000))
        (ep (match cl ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0)))
        (_ (cd/writeCUnit! store (with (cuNow store id) :st st0 :launched 0 :await "" :epoch ep :since (/ (nowNs) 1000000))))]
    ())

fn ! rowsOf store: String head: String id: String -> (List String)
  (filter (fn [(l String)] -> Bool (and (stringStartsWith? l head) (stringContains? l (str ":unit \"" id "\""))))
          (stringLines (resultOr (fileReadString (cd/journalPath store)) "")))

fn ! runTests -> Bool
  (let [(root (pf/scratch "refusedHead" "r"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (dirCreate (str store "/runs")))
        (wtR (seedAdmit! root "RH"))
        (wtN (seedAdmit! root "RN"))
        (wtM (seedAdmit! root "RM"))
        (wtQ (seedAdmit! root "RQ"))
        (_ (cd/failHeadSave! store "RM" wtM "admit" "admitRed: suite m.asl"))
        (_ (fileWrite (cd/devRepoPath store) wtN))
        (_ (cd/failHeadSave! store "RH" wtR "admit" "admitRed: (:violation :file \"a.asl\" :line 3 :kind refUnresolved) suite a.asl"))
        (_ (cd/failHeadSave! store "RQ" wtQ "admit" "admitRed: suite q.asl"))
        (debt (cd/failDebt! store "RH" wtR))
        (_ (cd/launch! (ctxOf store) (taskNow store "RH") (cuNow store "RH")))
        (_ (cd/launch! (ctxOf store) (taskNow store "RN") (cuNow store "RN")))
        (_ (cd/launch! (ctxOf store) (taskNow store "RM") (cuNow store "RM")))
        (rm (cuNow store "RM"))
        (ranM (fileExists? (cd/runPath store "RM" "admit" "run")))
        (rn (cuNow store "RN"))
        (ranN (fileExists? (cd/runPath store "RN" "admit" "run")))
        (_ (cd/writeCUnit! store (with rn :launched 0)))
        (_ (cd/writeCUnit! store (with rm :launched 0)))
        (_ (cd/writeCUnit! store (with (cuNow store "RQ") :st "blocked" :launched 0)))
        (_ (cd/requeueOne! (ctxOf store) (resultOr (st/readUnits! store) (list)) "RQ"))
        (debtQ (cd/failDebt! store "RQ" wtQ))
        (_ (rearm! store "RQ" "admitting"))
        (_ (cd/launch! (ctxOf store) (taskNow store "RQ") (cuNow store "RQ")))
        (rq (cuNow store "RQ"))
        (ranQ (fileExists? (cd/runPath store "RQ" "admit" "run")))
        (rh (cuNow store "RH"))
        (readmit (filter (fn [(l String)] -> Bool (stringContains? l ":action readmitRefused")) (rowsOf store "(:admission " "RH")))
        (ranR (fileExists? (cd/runPath store "RH" "admit" "run")))
        (launchR (rowsOf store "(:launch " "RH"))
        (brief (cd/admitRedNote! store "RH"))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (= (pairFirst debt) "admit") (str "fixture: the head carries an admit debt: " (pairFirst debt)))
        (assert (and (= rh.st "ready") (= rh.launched 0)) (str "the refused head goes back to the writer: " rh.st " " (stringFromInt64 rh.launched)))
        (assert (and (= (listLength readmit) 1) (stringContains? (optionOr (listHead readmit) "") ":action readmitRefused :head ")) (str "one readmitRefused row: " (stringJoin readmit " | ")))
        (assert (and (not ranR) (listEmpty? launchR)) "no run row and no launch row for the refused head")
        (assert (stringContains? rh.sig "refUnresolved") (str "the stored violation travels with the unit to the writer: " rh.sig))
        (assert (and (= rn.st "admitting") (and (= rn.launched 1) ranN)) (str "a head without a debt launches: " rn.st " " (stringFromInt64 rn.launched)))
        (assert (and (= rm.st "admitting") (and (= rm.launched 1) (and ranM (listEmpty? (rowsOf store "(:admission " "RM"))))) (str "same branch, moved base: the admit launches: " rm.st " " (stringFromInt64 rm.launched)))
        (assert (= (pairFirst debtQ) "") (str "an operator requeue pays the admit debt: " (pairFirst debtQ)))
        (assert (and (= rq.st "admitting") (and (= rq.launched 1) (and ranQ (listEmpty? (rowsOf store "(:admission " "RQ"))))) (str "after a requeue the admit launches: " rq.st " " (stringFromInt64 rq.launched)))
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
