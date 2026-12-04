(module asl-cli/tests/coldWaitTest
  :x [runTests]
  :i [(asl/packages/asl-cli/src/system :a sys) (asl-tools/fleet/run :a fr)])

; (:m :ref COLDSTART-WAIT-LIVE-HOLDER :do "gate for asl/host/build.sh --cold (a pid with another recorded start time and a SIGKILLed real holder read as gone; a real holder whose progress dirs stay still stops itself with exit 75 and releases the lock): a fake holder of CACHE/build.lockd that is alive and keeps writing files under its out dir past the waiter's window does not make the waiter give up, and the waiter takes the lock once the holder ends; an alive holder that writes nothing makes it give up after the window with the lock left alone; a dead holder is taken over at once. Every holder is a fr/spawnSep child in its own group, killed and reaped at the end; the waiter runs as fr/runGuarded of build.sh --cold-probe, which takes the lock and exits without building")

fn ! removeAll! path: String -> (Result Unit String)
  (if (sys/isFile? path) (pathRemove path)
    (do (map (fn [(n String)] -> (Result Unit String) (removeAll! (str path "/" n))) (resultOr (dirList path) (list)))
        (pathRemove path)))

; (:m :ref COLD-LOCK-MERGE-FIRST :do "the lock dir of a build is keyed by its OUT (build.sh --cold-name OUT prints the key); every fixture pins ASL_HOST_OUT to CACHE/out so the key is the same for the holder it writes and the waiter it starts")
fn ! outEnv! out: String -> (List String)
  (fr/childEnv (list (str "ASL_HOST_OUT=" out)))

fn ! envOut cache: String -> (List String)
  (outEnv! (str cache "/out"))

fn ! lockAtOut! cache: String out: String -> String
  (let [(r (fr/runGuarded (list "/bin/sh" (buildSh!) "--cold-name" out) "." (fr/childEnv (list)) (fr/limits 30 4)))]
    (str cache "/build.lockd." (stringTrim r.stdout)))

fn ! lockAt! cache: String -> String
  (lockAtOut! cache (str cache "/out"))

fn ! holderLockAt! cache: String pid: Int64 out: String start: String -> Bool
  (and (ok? (dirCreate (lockAt! cache)))
       (ok? (fileWrite (str (lockAt! cache) "/holder") (str pid "\n" out "\n" start "\n"))))

fn ! holderLock! cache: String pid: Int64 out: String -> Bool
  (holderLockAt! cache pid out "")

fn ! holderLines! cache: String t0: Int64 -> Int64
  (let [(n (listLength (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines (resultOr (fileReadString (str (lockAt! cache) "/holder")) "")))))]
    (if (or (>= n 4) (> (/ (- (monotonicNs) t0) 1000000) 15000)) n (do (sleepMs 100) (holderLines! cache t0))))

; (:m :do "the mutant gate points COLD_WAIT_BUILD_SH at a mu/mutantRun! copy's build.sh, so the tree under test is never edited")
fn ! buildSh! -> String
  (optionOr (envGet "COLD_WAIT_BUILD_SH") "asl/host/build.sh")

fn ! probe! cache: String window: String -> fr/ProcOut
  (fr/runGuarded (list "/bin/sh" (buildSh!) "--cold-probe" cache window) "." (envOut cache) (fr/limits 60 16))

fn ! stopHolder! pid: Int64 -> Bool
  (do (procKill (- 0 pid) "SIGKILL") (procWaitPid pid false) true)

fn ! fresh! tag: String -> String
  (let [(root (resultOr (realPath ".") "."))
        (cache (str root "/.asl/cache/coldWaitTest." (procSelf) "." tag))
        (_ (dirCreate (str root "/.asl/cache")))
        (_ (dirCreate cache))
        (_ (dirCreate (str cache "/out")))]
    cache)

fn ! testProgressingHolder -> Bool
  (let [(cache (fresh! "progress"))
        (out (str cache "/out"))]
    (match (fr/spawnSep (list "/bin/sh" "-c" "i=0; while [ $i -lt 7 ]; do : > \"$0/p$i\"; sleep 1; i=$((i+1)); done" out) "." (fr/childEnv (list)))
      ((err d) (do (assert false (str "holder spawn failed: " d.stderr)) false))
      ((ok h)
        (let [(_ (fdClose h.outFd))
              (_ (fdClose h.errFd))
              (locked (holderLock! cache h.pid out))
              (r (probe! cache "3"))
              (written (listLength (resultOr (dirList out) (list))))
              (_ (stopHolder! h.pid))
              (released (not (fileExists? (lockAt! cache))))
              (gone (removeAll! cache))]
          (do (assert locked "fixture: the holder's lock is written")
              (assert (stringContains? r.stdout "(:coldLock :got") (str "a waiter behind an alive holder that keeps writing past the window gets the lock once the holder ends: " r.exitCode " " r.stderr))
              (assert (> written 3) (str "the holder wrote files for longer than the 3 s window: " written))
              (assert released "the waiter releases the lock when it exits")
              (assert (ok? gone) "the fixture dir is removed")
              true)))))

fn ! testStalledHolder -> Bool
  (let [(cache (fresh! "stall"))]
    (match (fr/spawnSep (list "/bin/sh" "-c" "exec sleep 37") "." (fr/childEnv (list)))
      ((err d) (do (assert false (str "holder spawn failed: " d.stderr)) false))
      ((ok h)
        (let [(_ (fdClose h.outFd))
              (_ (fdClose h.errFd))
              (locked (holderLock! cache h.pid (str cache "/out")))
              (r (probe! cache "2"))
              (kept (resultOr (fileReadString (str (lockAt! cache) "/holder")) ""))
              (_ (stopHolder! h.pid))
              (gone (removeAll! cache))]
          (do (assert locked "fixture: the holder's lock is written")
              (assert (= r.exitCode 1) (str "a waiter behind an alive holder that writes nothing gives up: " r.exitCode " " r.stdout))
              (assert (stringContains? r.stderr "made no progress") (str "and says why: " r.stderr))
              (assert (stringContains? r.stderr (str "held by pid " h.pid " building " cache "/out")) (str "and names the holder it waits on, its pid and out dir, before giving up: " r.stderr))
              (assert (stringStartsWith? kept (str h.pid "\n")) (str "the live holder's lock is left alone: " kept))
              (assert (ok? gone) "the fixture dir is removed")
              true)))))

; (:m :ref COLDLOCK-PARTIAL-HOLDER :do "a holder file read before its line 2 is written names the holder as building unknown, and the waiter names the out dir once line 2 appears: the lock holds only the pid line, a helper writes the full file three seconds into a probe that gives up after 6 s without resetting its window")
fn ! testPartialHolder -> Bool
  (let [(cache (fresh! "partial"))
        (out (str cache "/out"))]
    (match (fr/spawnSep (list "/bin/sh" "-c" "exec sleep 37") "." (fr/childEnv (list)))
      ((err d) (do (assert false (str "holder spawn failed: " d.stderr)) false))
      ((ok h)
        (let [(_ (fdClose h.outFd))
              (_ (fdClose h.errFd))
              (made (and (ok? (dirCreate (lockAt! cache))) (ok? (fileWrite (str (lockAt! cache) "/holder") (str h.pid "\n")))))
              (t0 (/ (monotonicNs) 1000000))
              (r (fr/runGuarded (list "/bin/sh" "-c" "( sleep 3; printf '%s\\n%s\\n\\n' \"$1\" \"$2\" > \"$5/holder.new\" && mv \"$5/holder.new\" \"$5/holder\" ) & exec /bin/sh \"$4\" --cold-probe \"$3\" 6" "sh" (stringFromInt64 h.pid) out cache (buildSh!) (lockAt! cache)) "." (envOut cache) (fr/limits 60 16)))
              (ms (- (/ (monotonicNs) 1000000) t0))
              (_ (stopHolder! h.pid))
              (gone (removeAll! cache))]
          (do (assert made "fixture: the lock holds only the pid line")
              (assert (and (= r.exitCode 1) (stringContains? r.stderr "made no progress")) (str "the waiter still gives up on a holder that makes no progress: " (stringFromInt64 r.exitCode) " " r.stderr))
              (assert (< ms 8500) (str "line 2 arriving at 3 s does not restart the 6 s no-progress window (give up before 8.5 s): " (stringFromInt64 ms) " ms"))
              (assert (stringContains? r.stderr (str "held by pid " h.pid " building unknown")) (str "the first announcement says unknown while line 2 is missing: " r.stderr))
              (assert (stringContains? r.stderr (str "held by pid " h.pid " building " out)) (str "and the out dir is announced once line 2 appears: " r.stderr))
              (assert (ok? gone) "the fixture dir is removed")
              true)))))

fn ! testDeadHolder -> Bool
  (let [(cache (fresh! "dead"))]
    (match (fr/spawnSep (list "/bin/sh" "-c" "true") "." (fr/childEnv (list)))
      ((err d) (do (assert false (str "holder spawn failed: " d.stderr)) false))
      ((ok h)
        (let [(_ (fdClose h.outFd))
              (_ (fdClose h.errFd))
              (_ (procWaitPid h.pid false))
              (locked (holderLock! cache h.pid (str cache "/out")))
              (r (probe! cache "20"))
              (released (not (fileExists? (lockAt! cache))))
              (gone (removeAll! cache))]
          (do (assert locked "fixture: the dead holder's lock is written")
              (assert (stringContains? r.stdout "(:coldLock :got") (str "a lock whose holder is gone is taken over: " r.exitCode " " r.stderr))
              (assert released "and released again on exit")
              (assert (ok? gone) "the fixture dir is removed")
              true)))))

fn ! runTests -> Bool
  (do (assert (testLockPerOut) "a build of another OUT is not held up by a holder of OUT A, the same OUT still waits")
      (assert (testProgressingHolder) "an alive, progressing holder is waited on past the window")
      (assert (testStalledHolder) "an alive holder with no progress makes the waiter give up")
      (assert (testPartialHolder) "a holder whose line 2 arrives late is announced again with its out dir")
      (assert (testDeadHolder) "a gone holder is taken over")
      (assert (testBusyHolder) "an alive holder that only burns CPU is waited on past the window")
      (assert (testReusedPid) "a reused holder pid with another start time is taken over")
      (assert (testKilledHolder) "a SIGKILLed real holder's lock is taken over")
      (assert (testHolderStopsItself) "a holder with no progress stops itself and releases the lock")
      (assert (testClosedOutputHolder) "a holder with closed stdout and stderr keeps the lock")
      (assert (testClosedOutputStops) "a holder with closed output and no progress is still stopped")
      true)

fn ! testBusyHolder -> Bool
  (let [(cache (fresh! "busy"))]
    (match (fr/spawnSep (list "/bin/sh" "-c" "end=$(( $(date +%s) + 8 )); while :; do i=0; while [ $i -lt 20000 ]; do i=$((i+1)); done; [ $(date +%s) -ge $end ] && break; done") "." (fr/childEnv (list)))
      ((err d) (do (assert false (str "holder spawn failed: " d.stderr)) false))
      ((ok h)
        (let [(_ (fdClose h.outFd))
              (_ (fdClose h.errFd))
              (locked (holderLock! cache h.pid (str cache "/out")))
              (r (probe! cache "3"))
              (written (listLength (resultOr (dirList (str cache "/out")) (list))))
              (_ (stopHolder! h.pid))
              (gone (removeAll! cache))]
          (do (assert locked "fixture: the busy holder's lock is written")
              (assert (= written 0) (str "the busy holder writes no file: " written))
              (assert (stringContains? r.stdout "(:coldLock :got") (str "a waiter behind an alive holder whose CPU time grows past the window gets the lock once the holder ends: " r.exitCode " " r.stderr))
              (assert (ok? gone) "the fixture dir is removed")
              true)))))

fn ! testReusedPid -> Bool
  (let [(cache (fresh! "reused"))]
    (match (fr/spawnSep (list "/bin/sh" "-c" "exec sleep 38") "." (fr/childEnv (list)))
      ((err d) (do (assert false (str "stranger spawn failed: " d.stderr)) false))
      ((ok h)
        (let [(_ (fdClose h.outFd))
              (_ (fdClose h.errFd))
              (locked (holderLockAt! cache h.pid (str cache "/out") "Mon Jan  1 00:00:00 2001"))
              (r (probe! cache "20"))
              (_ (stopHolder! h.pid))
              (gone (removeAll! cache))]
          (do (assert locked "fixture: a lock whose recorded start time is not the live pid's")
              (assert (stringContains? r.stdout "(:coldLock :got") (str "a holder pid now held by a process with another start time reads as gone and is taken over: " r.exitCode " " r.stderr))
              (assert (ok? gone) "the fixture dir is removed")
              true)))))

; (:m :do "close the pipes only after the kill: the holder prints (:coldLock :holding) once it holds the lock, and on Darwin a closed read end fails that write and the holder exits, releasing the lock")
fn ! testKilledHolder -> Bool
  (let [(cache (fresh! "killed"))]
    (match (fr/spawnSep (list "/bin/sh" (buildSh!) "--cold-hold" cache "60") "." (envOut cache))
      ((err d) (do (assert false (str "holder spawn failed: " d.stderr)) false))
      ((ok h)
        (let [(lines (holderLines! cache (monotonicNs)))
              (_ (stopHolder! h.pid))
              (_ (fdClose h.outFd))
              (_ (fdClose h.errFd))
              (left (fileExists? (lockAt! cache)))
              (r (probe! cache "20"))
              (gone (removeAll! cache))]
          (do (assert (= lines 4) (str "the real holder records pid, out dir, start time and watcher pid: " lines))
              (assert left "a SIGKILLed holder leaves its lock dir behind")
              (assert (stringContains? r.stdout "(:coldLock :got") (str "a waiter takes the lock of a SIGKILLed holder over: " r.exitCode " " r.stderr))
              (assert (ok? gone) "the fixture dir is removed")
              true)))))

; (:m :do "a caller that runs build.sh with stdout and stderr closed (asl ... >&- 2>&-, or a reader that went away) must not lose the cold lock: the holder's status echo fails (EBADF) and is non-fatal, so it still records four lines and holds")
fn ! testClosedOutputHolder -> Bool
  (let [(cache (fresh! "closed"))]
    (match (fr/spawnSep (list "/bin/sh" "-c" "exec /bin/sh \"$0\" --cold-hold \"$1\" 60 >&- 2>&-" (buildSh!) cache) "." (envOut cache))
      ((err d) (do (assert false (str "holder spawn failed: " d.stderr)) false))
      ((ok h)
        (let [(_ (fdClose h.outFd))
              (_ (fdClose h.errFd))
              (lines (holderLines! cache (monotonicNs)))
              (_ (sleepMs 1500))
              (held (fileExists? (lockAt! cache)))
              (named (optionOr (listHead (stringLines (resultOr (fileReadString (str (lockAt! cache) "/holder")) ""))) ""))
              (_ (stopHolder! h.pid))
              (gone (removeAll! cache))]
          (do (assert (= lines 4) (str "a holder with stdout and stderr closed still records four lines: " lines))
              (assert held "and still holds the lock after its status echo failed")
              (assert (= named (str h.pid)) (str "and the lock names it: " named " " h.pid))
              (assert (ok? gone) "the fixture dir is removed")
              true)))))

; (:m :do "the watcher's status echo is non-fatal too: with stdout and stderr closed a holder with no progress is still stopped (exit 75) and its lock released")
fn ! testClosedOutputStops -> Bool
  (let [(cache (fresh! "closedSelf"))
        (r (fr/runGuarded (list "/bin/sh" "-c" "exec /bin/sh \"$0\" --cold-hold \"$1\" 2 >&- 2>&-" (buildSh!) cache) "." (envOut cache) (fr/limits 60 16)))
        (released (not (fileExists? (lockAt! cache))))
        (gone (removeAll! cache))]
    (do (assert (= r.exitCode 75) (str "a holder with closed output and no progress is still stopped with exit 75: " r.exitCode))
        (assert released "and releases the lock")
        (assert (ok? gone) "the fixture dir is removed")
        true))

fn ! testHolderStopsItself -> Bool
  (let [(cache (fresh! "self"))
        (r (fr/runGuarded (list "/bin/sh" (buildSh!) "--cold-hold" cache "2") "." (envOut cache) (fr/limits 60 16)))
        (released (not (fileExists? (lockAt! cache))))
        (gone (removeAll! cache))]
    (do (assert (stringContains? r.stdout "(:coldLock :holding") (str "the holder took the lock: " r.stdout))
        (assert (= r.exitCode 75) (str "a holder whose out dir makes no progress for the window stops itself with exit 75: " r.exitCode " " r.stderr))
        (assert (stringContains? r.stderr "made no progress") (str "and says why: " r.stderr))
        (assert released "and releases the lock")
        (assert (ok? gone) "the fixture dir is removed")
        true))

; (:m :ref COLD-LOCK-MERGE-FIRST :do "a cold build of another OUT takes its lock at once while a live holder of OUT A sits on its own, and a second build of the same OUT A still waits and gives up: the lock serialises one tree, never the node (a 40 min cold build of a writer once made a merge train's cold build wait 1800 s)")
fn ! testLockPerOut -> Bool
  (let [(cache (fresh! "perOut"))
        (outA (str cache "/outA"))
        (outB (str cache "/outB"))
        (lockA (lockAtOut! cache outA))
        (lockB (lockAtOut! cache outB))]
    (match (fr/spawnSep (list "/bin/sh" "-c" "exec sleep 37") "." (fr/childEnv (list)))
      ((err d) (do (assert false (str "holder spawn failed: " d.stderr)) false))
      ((ok h)
        (let [(_ (fdClose h.outFd))
              (_ (fdClose h.errFd))
              (made (and (ok? (dirCreate lockA)) (ok? (fileWrite (str lockA "/holder") (str h.pid "\n" outA "\n\n")))))
              (t0 (/ (monotonicNs) 1000000))
              (other (fr/runGuarded (list "/bin/sh" (buildSh!) "--cold-probe" cache "20") "." (outEnv! outB) (fr/limits 60 16)))
              (msOther (- (/ (monotonicNs) 1000000) t0))
              (same (fr/runGuarded (list "/bin/sh" (buildSh!) "--cold-probe" cache "2") "." (outEnv! outA) (fr/limits 60 16)))
              (kept (resultOr (fileReadString (str lockA "/holder")) ""))
              (_ (stopHolder! h.pid))
              (gone (removeAll! cache))]
          (do (assert made "fixture: the live holder of OUT A holds its lock")
              (assert (not (= lockA lockB)) (str "two OUT dirs have two lock dirs: " lockA " " lockB))
              (assert (stringContains? other.stdout "(:coldLock :got") (str "a build of another OUT gets its lock while OUT A is held: " (stringFromInt64 other.exitCode) " " other.stderr))
              (assert (< msOther 8000) (str "and does not wait for the holder of OUT A (under 8 s): " (stringFromInt64 msOther) " ms"))
              (assert (= same.exitCode 1) (str "a second build of the same OUT A waits and gives up: " (stringFromInt64 same.exitCode) " " same.stdout))
              (assert (stringContains? same.stderr (str "held by pid " h.pid)) (str "naming the holder: " same.stderr))
              (assert (stringStartsWith? kept (str h.pid "\n")) (str "the holder's lock is left alone: " kept))
              (assert (ok? gone) "the fixture dir is removed")
              true)))))
