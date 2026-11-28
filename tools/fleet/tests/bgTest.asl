(module asl/tools/fleet/tests/bgTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a fr) (asl/tools/fleet/bg :a bg)])

; (:m :ref AGENT-BG-RUN-DEATH :do "bg.asl through its real command line, each call one child of this test run: a run that exits leaves a done row with its exit, its executed-assert count and its output in the log; a supervisor SIGKILLed mid-run is reported died by status (and stays died) and its command tree dies with it; a run over its wall is a timeout row and its tree is gone; wait returns within --max with the running row; liveness is judged by pid files and ps, never by timing alone")
fn ! psRow! pid: Int64 -> String
  (stringTrim (fr/runOneLimited (fr/job (list "ps" "-p" (stringFromInt64 pid) "-o" "stat=,command=") "/" (fr/childEnv (list))) (fr/limits 10 8)).out)

fn ! alive? pid: Int64 -> Bool
  (let [(row (psRow! pid))]
    (and (> pid 1) (and (not (stringEmpty? row)) (not (stringStartsWith? row "Z")))))

fn ! killOwn! pid: Int64 -> Int64
  (if (alive? pid) (match (procKill pid "SIGKILL") ((ok _) 1) ((err _) 0)) 0)

fn ! pidIn! path: String -> Int64
  (optionOr (stringToInt64 (stringTrim (resultOr (fileReadString path) ""))) 0)

fn ! pidBy! path: String deadlineNs: Int64 -> Int64
  (let [(p (pidIn! path))]
    (if (or (> p 1) (> (monotonicNs) deadlineNs)) p (do (sleepMs 100) (pidBy! path deadlineNs))))

fn ! goneBy! pid: Int64 deadlineNs: Int64 -> Bool
  (cond
    ((not (alive? pid)) true)
    ((> (monotonicNs) deadlineNs) false)
    (else (do (sleepMs 200) (goneBy! pid deadlineNs))))

fn ! cli root: String dir: String args: (List String) -> fr/Done
  (fr/runOneLimited (fr/job (listAppend (list "./bin/asl" "run" "asl/tools/fleet/bg.asl") args) root (fr/childEnv (list (str "ASL_FLEET_RUN_DIR=" dir "/fleet")))) (fr/limits 120 64))

fn ! rowOf! d: fr/Done -> bg/Row
  (bg/parseRow d.out)

fn ! logHas! path: String needle: String deadlineNs: Int64 -> Bool
  (cond
    ((stringContains? (resultOr (fileReadString path) "") needle) true)
    ((> (monotonicNs) deadlineNs) false)
    (else (do (sleepMs 100) (logHas! path needle deadlineNs))))

fn ! runTests -> Bool
  (let [(root (resultOr (realPath ".") "."))
        (dir (str (optionOr (envGet "TMPDIR") "/tmp") "/bgTest-" (stringFromInt64 (procSelf))))
        (_ (dirCreate dir))
        (tag (stringFromInt64 (+ 100 (mod (procSelf) 800))))
        (sh (fn [(id String) (wall String) (script String)] -> fr/Done (cli root dir (list "start" "--id" id "--dir" dir "--wall" wall "--" "sh" "-c" script))))
        (st (fn [(id String)] -> fr/Done (cli root dir (list "status" "--id" id "--dir" dir))))
        (wt (fn [(id String) (max String)] -> fr/Done (cli root dir (list "wait" "--id" id "--dir" dir "--max" max))))
        (aStart (sh "a" "60" "echo hello-a; echo 'x.asl: 5 assertion(s) executed (5 passed)'; exit 3"))
        (aWait (wt "a" "60"))
        (aRow (rowOf! aWait))
        (aLog (resultOr (fileReadString (str dir "/a.log")) ""))
        (aAgain (st "a"))
        (bStart (sh "b" "120" (str "echo $$ > " dir "/shB; sleep 1" tag " & echo $! > " dir "/slB; wait")))
        (bRow0 (rowOf! bStart))
        (shB (pidBy! (str dir "/shB") (+ (monotonicNs) 30000000000)))
        (slB (pidBy! (str dir "/slB") (+ (monotonicNs) 30000000000)))
        (bRun (st "b"))
        (_ (procKill bRow0.pid "SIGKILL"))
        (bDied (st "b"))
        (bRowD (rowOf! bDied))
        (bDied2 (st "b"))
        (goneB (and (goneBy! shB (+ (monotonicNs) 30000000000)) (goneBy! slB (+ (monotonicNs) 30000000000))))
        (cStart (sh "c" "2" (str "echo $$ > " dir "/shC; sleep 2" tag " & echo $! > " dir "/slC; wait")))
        (cWait (wt "c" "60"))
        (cRow (rowOf! cWait))
        (shC (pidIn! (str dir "/shC")))
        (slC (pidIn! (str dir "/slC")))
        (goneC (and (goneBy! shC (+ (monotonicNs) 20000000000)) (goneBy! slC (+ (monotonicNs) 20000000000))))
        (dStart (sh "d" "120" (str "echo $$ > " dir "/shD; sleep 3" tag " & echo $! > " dir "/slD; wait")))
        (dRow0 (rowOf! dStart))
        (t0 (monotonicNs))
        (dWait (wt "d" "2"))
        (dMs (/ (- (monotonicNs) t0) 1000000))
        (dRow (rowOf! dWait))
        (fStart (sh "f" "120" (str "echo early-f; echo $$ > " dir "/shF; sleep 4" tag " & echo $! > " dir "/slF; wait")))
        (fRow0 (rowOf! fStart))
        (fEarly (logHas! (str dir "/f.log") "early-f" (+ (monotonicNs) 20000000000)))
        (fRun (st "f"))
        (_ (killOwn! fRow0.pid))
        (_ (killOwn! (pidBy! (str dir "/shF") (+ (monotonicNs) 5000000000))))
        (_ (killOwn! (pidBy! (str dir "/slF") (+ (monotonicNs) 5000000000))))
        (eDup (sh "a" "60" "true"))
        (eNone (st "nope"))
        (eBadId (cli root dir (list "status" "--id" "../x" "--dir" dir)))
        (cleaned (+ (killOwn! bRow0.pid) (+ (killOwn! shB) (+ (killOwn! slB) (+ (killOwn! shC) (killOwn! slC))))))
        (_ (killOwn! dRow0.pid))
        (_ (killOwn! (pidIn! (str dir "/shD"))))
        (_ (killOwn! (pidIn! (str dir "/slD"))))
        (_ (pathRemove dir))]
    (do (assert (and (= aStart.exit 0) (stringContains? aStart.out ":state :running")) (str "start prints the running row and exits 0: " aStart.out))
        (assert (and (= aWait.exit 0) (= aRow.state "done") (= aRow.exit 3)) (str "a run that exits 3 is a done row with exit 3: " aWait.out))
        (assert (= aRow.executed 5) (str "the done row carries the executed-assert count from the output: " aWait.out))
        (assert (stringContains? aLog "hello-a") (str "the output is in the log file: " aLog))
        (assert (and (= aAgain.exit 0) (= (rowOf! aAgain).state "done")) "status after the end reads the same done row")
        (assert (and (> bRow0.pid 1) (> shB 1) (> slB 1)) (str "the run started and its tree wrote pids: " bStart.out))
        (assert (and (= bRun.exit 3) (= (rowOf! bRun).state "running")) (str "status of a live run is running, exit 3: " bRun.out))
        (assert (and (= bDied.exit 0) (= bRowD.state "died") (= bRowD.exit -1)) (str "a SIGKILLed supervisor is reported died by status: " bDied.out))
        (assert (= (rowOf! bDied2).state "died") "the died row is persisted: a later status says died again")
        (assert goneB "the command tree of a killed supervisor dies with it")
        (assert (and (= cWait.exit 0) (= cRow.state "timeout")) (str "a run over its wall is a timeout row: " cWait.out))
        (assert (and (> shC 1) (> slC 1) goneC) "the tree of a timed-out run is gone")
        (assert (and (= dWait.exit 3) (= dRow.state "running") (< dMs 60000)) (str "wait --max 2 returns the running row, exit 3, within bound: " dWait.out " after " (stringFromInt64 dMs) " ms"))
        (assert (= eDup.exit 2) (str "a reused id is refused: " (stringFromInt64 eDup.exit)))
        (assert (and fEarly (= (rowOf! fRun).state "running")) "the log holds a line the command wrote while the run is still going")
        (assert (= eNone.exit 2) "status of an unknown id is exit 2")
        (assert (= eBadId.exit 2) "an id that is not a plain name is refused")
        (assert (= (bg/stateEnded? (bg/parseRow "(:bg :id \"z\" :pid 1 :bornS 2 :state :running :exit -1 :executed -1 :wallMs 0 :startMs 3 :log \"/x/z.log\")")) false) "a running row is not ended")
        (assert (= (bg/parseRow (bg/rowText (bg/Row :id "q" :pid 7 :bornS 8 :state "done" :exit 1 :executed 9 :wallMs 10 :startMs 11 :log "/x/q.log"))).executed 9) "a row survives its text form")
        (assert (= cleaned 0) (str "nothing was left to clean: " (stringFromInt64 cleaned)))
        true))
