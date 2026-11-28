(module asl/tools/fleet/tests/boundedRunTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a fr) (asl/tools/fleet/boundedRun :a rb)])

; (:m :ref BOUNDED-RUN-CLI :do "boundedRun.asl through its real command line, each case one child of this test run through fleet/run.asl: a sleeping tree is killed at the wall with verdict timeout and exit 124, a plain exit passes its code through, a detached run returns at once, lives in its own session and still dies at its deadline; liveness is judged by pid files, never by timing")
fn ! psRow! pid: Int64 -> String
  (stringTrim (fr/runOneLimited (fr/job (list "ps" "-p" (stringFromInt64 pid) "-o" "stat=,command=") "/" (fr/childEnv (list))) (fr/limits 10 8)).out)

fn ! sessRow! pid: Int64 -> String
  (stringTrim (fr/runOneLimited (fr/job (list "ps" "-p" (stringFromInt64 pid) "-o" "sess=,pgid=") "/" (fr/childEnv (list))) (fr/limits 10 8)).out)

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

; (:m :ref BOUNDED-RUN-CLI :do "gone by kill 0 alone: no fleet/run.asl call in the window, because every spawn there reaps stale leases and would kill a dead launcher's group itself, hiding whether the sentinel did")
fn ! goneRaw! pid: Int64 deadlineNs: Int64 -> Bool
  (cond
    ((not (resultOr (procAlive? pid) false)) true)
    ((> (monotonicNs) deadlineNs) false)
    (else (do (sleepMs 200) (goneRaw! pid deadlineNs))))

fn cliJob root: String argv: (List String) -> fr/Job
  (fr/job (listAppend (list "./bin/asl" "run" "asl/tools/fleet/boundedRun.asl") argv) root (fr/childEnv (list)))

; (:m :ref BOUNDED-RUN-CLI :do "run-bounded itself is SIGKILLed 2 s after its command started (the sentinel learns the command from ps snapshots with 1 s age steps): the wrapper and sleeper pids it wrote come back so the caller can judge that the command group died with it")
fn ! killedLauncher! root: String dir: String tag: String -> (List Int64)
  (match (fr/spawnSep (list "./bin/asl" "run" "asl/tools/fleet/boundedRun.asl" "--wall" "60" "--" "sh" "-c" (str "echo $$ > " dir "/shK; sleep 3" tag " & echo $! > " dir "/slK; wait")) root (fr/childEnv (list (str "ASL_FLEET_RUN_DIR=" dir "/fleet"))))
    ((err _) (list 0 0))
    ((ok r)
      (let [(sl (pidBy! (str dir "/slK") (+ (monotonicNs) 60000000000)))
            (sh (pidIn! (str dir "/shK")))
            (_ (sleepMs 2500))
            (_ (procKill r.pid "SIGKILL"))
            (_ (procWaitPid r.pid false))
            (_ (fdClose r.outFd))
            (_ (fdClose r.errFd))]
        (list sh sl))))

fn ! runTests -> Bool
  (let [(root (resultOr (realPath ".") "."))
        (dir (str (optionOr (envGet "TMPDIR") "/tmp") "/boundedRunTest-" (stringFromInt64 (procSelf))))
        (_ (dirCreate dir))
        (tag (stringFromInt64 (+ 100 (mod (procSelf) 800))))
        (tree (str "echo $$ > " dir "/shA; sleep 1" tag " & echo $! > " dir "/slA; wait"))
        (a (fr/runOneLimited (cliJob root (list "--wall" "2" "--" "sh" "-c" tree)) (fr/limits 120 64)))
        (shA (pidIn! (str dir "/shA")))
        (slA (pidIn! (str dir "/slA")))
        (goneA (and (goneBy! shA (+ (monotonicNs) 10000000000)) (goneBy! slA (+ (monotonicNs) 10000000000))))
        (b (fr/runOneLimited (cliJob root (list "--wall" "30" "--" "sh" "-c" "exit 7")) (fr/limits 120 64)))
        (c (fr/runOneLimited (cliJob root (list "--wall" "30" "--")) (fr/limits 120 64)))
        (d (fr/runOneLimited (cliJob root (list "--wall" "0" "--" "true")) (fr/limits 120 64)))
        (log (str dir "/detached.log"))
        (treeD (str "echo $$ > " dir "/shD; sleep 2" tag " & echo $! > " dir "/slD; wait"))
        (e (fr/runOneLimited (cliJob root (list "--wall" "4" "--detach" "--log" log "--" "sh" "-c" treeD)) (fr/limits 120 64)))
        (slD (pidBy! (str dir "/slD") (+ (monotonicNs) 30000000000)))
        (shD (pidIn! (str dir "/shD")))
        (aliveAtReturn (alive? slD))
        (supPid (optionOr (stringToInt64 (optionOr (listHead (stringSplit (optionOr (listGet (stringSplit e.out ":pid ") 1) "") " ")) "")) 0))
        (supRow (sessRow! supPid))
        (supPgid (optionOr (stringToInt64 (optionOr (listGet (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit supRow " ")) 1) "")) 0))
        (myPgid (optionOr (stringToInt64 (optionOr (listGet (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit (sessRow! (procSelf)) " ")) 1) "")) 0))
        (goneD (and (goneBy! slD (+ (monotonicNs) 60000000000)) (goneBy! shD (+ (monotonicNs) 10000000000))))
        (k (killedLauncher! root dir tag))
        (goneK (and (goneRaw! (optionOr (listGet k 0) 0) (+ (monotonicNs) 30000000000)) (goneRaw! (optionOr (listGet k 1) 0) (+ (monotonicNs) 30000000000))))
        (logText (resultOr (fileReadString log) ""))
        (cleaned (+ (killOwn! shA) (+ (killOwn! slA) (+ (killOwn! shD) (+ (killOwn! slD) (+ (killOwn! (optionOr (listGet k 0) 0)) (killOwn! (optionOr (listGet k 1) 0))))))))
        (_ (pathRemove dir))]
    (do (assert (and (> shA 1) (> slA 1)) "the sleeping tree wrote its wrapper and sleeper pids")
        (assert (= a.exit 124) (str "a tree past the wall exits 124: " (stringFromInt64 a.exit)))
        (assert (stringContains? a.out ":verdict :timeout") (str "the timeout verdict line is printed: " a.out))
        (assert goneA "no process of the killed tree survives")
        (assert (and (= b.exit 7) (stringContains? b.out "(:bounded :exit 7 :verdict :ok")) (str "a plain exit passes its code through with verdict ok: " b.out))
        (assert (= c.exit 2) "an empty command is a usage error, exit 2")
        (assert (= d.exit 2) "a non-positive wall is a usage error, exit 2")
        (assert (and (= e.exit 0) (stringContains? e.out "(:bounded :detached true :pid ")) (str "a detached run returns at once with its supervisor pid: " e.out))
        (assert aliveAtReturn "the detached child outlives the caller that started it")
        (assert (and (> supPid 1) (and (= supPgid supPid) (!= supPgid myPgid))) (str "the detached supervisor leads its own group, not the caller's: " supRow " vs " (stringFromInt64 myPgid)))
        (assert goneD "the detached run still kills its tree at its deadline")
        (assert (stringContains? logText ":verdict :timeout") (str "the detached log holds the verdict line: " logText))
        (assert (and (> (optionOr (listGet k 1) 0) 1) goneK) "a SIGKILL of run-bounded itself leaves no wrapper or sleeper: the sentinel kills the command group (the run uses its own lease dir, so no stale-lease reap by another process can do it)")
        (assert (= (rb/verdictOf (fr/Done :idx 0 :exit 0 :out "" :ms 1 :verdict "exit")) "ok") "an ended child is verdict ok")
        (assert (= (rb/verdictOf (fr/Done :idx 0 :exit 125 :out "" :ms 1 :verdict "runaway")) "runaway") "a runaway verdict is kept")
        (assert (= cleaned 0) (str "nothing was left to clean: " (stringFromInt64 cleaned)))
        true))
