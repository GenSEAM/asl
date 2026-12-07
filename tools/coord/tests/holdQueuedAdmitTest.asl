(module asl-tools/coord/tests/holdQueuedAdmitTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref HOLD-QUEUED-ADMIT :do "gate: a hold or a rebrief on an admit that never launched (queued) takes effect at once: the unit is blocked held, or rebriefed to queued, in the same drain, with no holdPending row; the same hold on an admit that launched stays pending until the stage ends")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "holdQueuedAdmitTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! readOr path: String -> String
  (resultOr (fileReadString path) "")

fn ! cuOf! dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) (pf/cuIn id "missing" "" ""))

fn ! seed! dir: String id: String launched: Int64 -> Bool
  (let [(_ (st/put! dir (pf/unitIn id "true")))
        (_ (dirCreate (str dir "/tasks")))
        (_ (fileWrite (str dir "/tasks/" id ".txt") (str "old task of " id)))]
    (ok? (cd/writeCUnit! dir (with (pf/cuIn id "admitting" "" (str "sh/" id)) :launched launched :since (/ (nowNs) 1000000)))))

fn ! runTests -> Bool
  (let [(root (pf/scratch "holdQueued" "h"))
        (_ (pf/cleanup root))
        (dir (str root "/s"))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (_ (dirCreate (str dir "/runs")))
        (_ (seed! dir "Q1" 0))
        (_ (seed! dir "Q2" 0))
        (_ (seed! dir "Q3" 0))
        (_ (cd/holdPendingAdd! dir "Q3" "pending first"))
        (_ (seed! dir "L1" 1))
        (_ (fileWrite (cd/runPath dir "L1" "admit" "run") (str "(:run :unit \"L1\" :stage admit :pid " (stringFromInt64 (procSelf)) " :startedMs " (stringFromInt64 (/ (nowNs) 1000000)) " :deadlineMs " (stringFromInt64 (+ (/ (nowNs) 1000000) 3600000)) ")\n")))
        (rows (str root "/new.asn"))
        (_ (fileWrite rows "(:u :id Q2 :auto true :do \"new task of Q2\" :owns (\"b.txt\") :gate \"true\")\n"))
        (asked (cd/requestHold! dir (list "Q1" "L1") "operator test"))
        (done (cd/holdDrain! (ctxOf dir)))
        (q1 (cuOf! dir "Q1"))
        (q3 (cuOf! dir "Q3"))
        (l1 (cuOf! dir "L1"))
        (j (readOr (cd/journalPath dir)))
        (pend (readOr (cd/holdPendingPath dir)))
        (askedR (cd/requestRebrief! dir (list "Q2") rows))
        (doneR (cd/rebriefDrain! (ctxOf dir)))
        (q2 (cuOf! dir "Q2"))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and asked askedR) "the requests are written")
        (assert (and (= q1.st "blocked") (= q1.await "hold")) (str "a hold on a queued admit parks it at once: " q1.st " " q1.await))
        (assert (not (stringContains? pend "\"Q1\"")) (str "and leaves no pending hold behind: " pend))
        (assert (and (= l1.st "admitting") (stringContains? pend "\"L1\"")) (str "a launched admit keeps its hold pending: " l1.st " " pend))
        (assert (not (stringContains? j "(:holdPending :unit \"Q1\"")) (str "no holdPending row for the queued admit: " j))
        (assert (and (= q3.st "blocked") (= q3.await "hold")) (str "a hold pending from before is applied to a queued admit: " q3.st))
        (assert (= done 2) (str "two holds applied in the drain: " (stringFromInt64 done)))
        (assert (and (= doneR 1) (= q2.st "queued")) (str "a rebrief takes a queued admit at once: " q2.st " " (stringFromInt64 doneR)))
        (assert (not (stringContains? j "(:rebrief :unit \"Q2\" :refused")) (str "and is not refused as in flight: " j))
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
