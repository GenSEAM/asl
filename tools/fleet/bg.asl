(module asl/tools/fleet/bg
  :x [main parseArgs Parsed Row rowText parseRow stateEnded? startRun! statusOf! waitFor!]
  :i [(asl-tools/fleet/run :a fr) (asl/tools/fleet/boundedRun :a rb) (asl/tools/fleet/bounded :a bd)])

; (:m :ref AGENT-BG-RUN-DEATH :do "long gates for agent writers: bin/asl run asl/tools/fleet/bg.asl start --id ID [--wall S] [--max-desc N] [--dir D] -- CMD..., status --id ID, wait --id ID --max S; start forks a detached supervisor (own session, bounded by boundedRun's runner so the tree dies at the wall and when the supervisor is SIGKILLed) that appends the command's output to DIR/ID.log as it is written and keeps one row (:bg :id :pid :state running|done|died|timeout|runaway :exit :executed :wallMs :log) in DIR/ID.asn, rewritten atomically when the run ends; a supervisor that vanished without writing the ended row is found by status (pid gone or reused) and recorded as died, so a writer reads one row on its next turn instead of waiting for a notice that never comes; DIR defaults to ~/.asl/run/bg")
(schema Parsed
  (:f verb String)
  (:f id String)
  (:f dir String)
  (:f wall Int64)
  (:f maxDesc Int64)
  (:f max Int64)
  (:f argv (List String))
  (:f error String))

(schema Row
  (:f id String)
  (:f pid Int64)
  (:f bornS Int64)
  (:f state String)
  (:f exit Int64)
  (:f executed Int64)
  (:f wallMs Int64)
  (:f startMs Int64)
  (:f log String))

fn usage -> String
  "usage: bg.asl start --id ID [--wall S] [--max-desc N] [--dir D] -- CMD... | status --id ID [--dir D] | wait --id ID --max S [--dir D]"

fn defaultDir -> String
  (str (optionOr (envGet "HOME") "/tmp") "/.asl/run/bg")

fn idChar? c: String -> Bool
  (stringContains? "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.-" c)

; (:m :do "an id is a file name: letters, digits, _ . - only, not empty and not starting with a dot, so it can never name a path outside DIR")
fn idOk? id: String -> Bool
  (and (not (stringEmpty? id)) (and (not (stringStartsWith? id ".")) (listAll? idChar? (stringChars id))))

fn dirOk? dir: String -> Bool
  (and (not (stringContains? dir " ")) (not (stringContains? dir "\"")))

fn parseFlags rest: (List String) p: Parsed -> Parsed
  (let [(flag (optionOr (listHead rest) ""))
        (value (optionOr (listGet rest 1) ""))
        (hasValue (and (>= (listLength rest) 2) (!= value "--")))
        (num (optionOr (stringToInt64 value) 0))]
    (cond
      ((= flag "--") (with p :argv (optionOr (listTail rest) (list))))
      ((and (= flag "--id") hasValue) (parseFlags (listDrop rest 2) (with p :id value)))
      ((and (= flag "--dir") hasValue) (parseFlags (listDrop rest 2) (with p :dir value)))
      ((and (= flag "--wall") hasValue) (parseFlags (listDrop rest 2) (with p :wall num)))
      ((and (= flag "--max-desc") hasValue) (parseFlags (listDrop rest 2) (with p :maxDesc num)))
      ((and (= flag "--max") hasValue) (parseFlags (listDrop rest 2) (with p :max num)))
      ((listEmpty? rest) p)
      (else (with p :error (str "unknown flag or flag without value: " flag)))))

fn parseArgs args: (List String) -> Parsed
  (let [(p (parseFlags (optionOr (listTail args) (list)) (Parsed :verb (optionOr (listHead args) "") :id "" :dir (defaultDir) :wall 1800 :maxDesc 64 :max 0 :argv (list) :error "")))]
    (cond
      ((not (stringEmpty? p.error)) p)
      ((not (listContains? (list "start" "status" "wait") p.verb)) (with p :error "the verb is start, status or wait"))
      ((not (idOk? p.id)) (with p :error "--id ID is required: letters, digits, _ . - only"))
      ((not (dirOk? p.dir)) (with p :error "--dir must hold no space or quote"))
      ((and (= p.verb "start") (<= p.wall 0)) (with p :error "--wall S must be a positive integer"))
      ((and (= p.verb "start") (<= p.maxDesc 0)) (with p :error "--max-desc must be a positive integer"))
      ((and (= p.verb "start") (listEmpty? p.argv)) (with p :error "the command must follow --"))
      ((and (= p.verb "wait") (<= p.max 0)) (with p :error "--max S must be a positive integer"))
      (else p)))

fn rowPath dir: String id: String -> String
  (str dir "/" id ".asn")

fn logPath dir: String id: String -> String
  (str dir "/" id ".log")

fn rowText r: Row -> String
  (str "(:bg :id \"" r.id "\" :pid " (stringFromInt64 r.pid) " :bornS " (stringFromInt64 r.bornS) " :state :" r.state
       " :exit " (stringFromInt64 r.exit) " :executed " (stringFromInt64 r.executed) " :wallMs " (stringFromInt64 r.wallMs)
       " :startMs " (stringFromInt64 r.startMs) " :log \"" r.log "\")")

; (:m :do "the text after ' :key ' up to the next space, quotes stripped; empty when the key is absent")
fn tokenAfter text: String key: String -> String
  (let [(parts (stringSplit text (str " :" key " ")))]
    (if (< (listLength parts) 2) ""
      (stringReplace (optionOr (listHead (stringSplit (optionOr (listGet parts 1) "") " ")) "") "\"" "")))

fn intAfter text: String key: String -> Int64
  (optionOr (stringToInt64 (stringReplace (tokenAfter text key) ")" "")) -1)

fn parseRow text: String -> Row
  (Row :id (tokenAfter text "id") :pid (intAfter text "pid") :bornS (intAfter text "bornS")
       :state (stringReplace (stringReplace (tokenAfter text "state") ":" "") ")" "")
       :exit (intAfter text "exit") :executed (intAfter text "executed") :wallMs (intAfter text "wallMs")
       :startMs (intAfter text "startMs") :log (stringReplace (tokenAfter text "log") ")" ""))

fn stateEnded? r: Row -> Bool
  (!= r.state "running")

fn ! nowMs! -> Int64
  (/ (nowNs) 1000000)

; (:m :do "the row goes to a temp name in DIR and is renamed over the real one, so a reader sees the old row or the new row, never half of one")
fn ! writeRow! dir: String r: Row -> Bool
  (let [(path (rowPath dir r.id))
        (tmp (str path ".tmp" (stringFromInt64 (procSelf))))]
    (match (fileWrite tmp (str (rowText r) "\n"))
      ((err e) (do (eprintln (str "bg: " e)) false))
      ((ok _) (match (pathRename tmp path)
                ((ok _) true)
                ((err e) (do (eprintln (str "bg: " e)) false))))))

fn ! readRow! dir: String id: String -> (Result Row String)
  (match (fileReadString (rowPath dir id))
    ((ok text) (if (stringEmpty? (stringTrim text)) (err (str "row of " id " is not written yet")) (ok (parseRow (stringTrim text)))))
    ((err e) (err e)))

; (:m :do "the start second of pid (wall clock less ps age), -1 when it is not in the snapshot")
fn ! bornOf! pid: Int64 -> Int64
  (let [(wall (/ (nowNs) 1000000000))]
    (optionOr (optionMap (fn [(p fr/Proc)] -> Int64 (- wall p.age)) (listHead (filter (fn [(p fr/Proc)] -> Bool (and (= p.pid pid) (>= p.age 0))) (fr/procSnapshot)))) -1))

fn absI n: Int64 -> Int64
  (if (< n 0) (- 0 n) n)

; (:m :do "the supervisor lives when its pid is in a ps snapshot with the start second the row recorded (3 s slack for 1 s ps steps), so a pid the kernel reused is not mistaken for it; an empty snapshot (ps failed) proves nothing and counts as alive")
fn ! live? r: Row -> Bool
  (let [(wall (/ (nowNs) 1000000000))
        (snap (fr/procSnapshot))
        (hit (listHead (filter (fn [(p fr/Proc)] -> Bool (= p.pid r.pid)) snap)))]
    (cond
      ((listEmpty? snap) true)
      (else (match hit
              ((none) false)
              ((some p) (<= (absI (- (- wall p.age) r.bornS)) 3))))))

fn diedOf r: Row wallMs: Int64 -> Row
  (Row :id r.id :pid r.pid :bornS r.bornS :state "died" :exit -1 :executed r.executed :wallMs wallMs :startMs r.startMs :log r.log)

; (:m :do "a running row whose supervisor is gone is re-read once (the supervisor may have written the ended row between the first read and the snapshot) and only then recorded as died, exit -1; the died row is persisted so every later status agrees")
fn ! statusOf! dir: String id: String -> (Result Row String)
  (match (readRow! dir id)
    ((err e) (err e))
    ((ok r) (if (or (stateEnded? r) (live? r)) (ok r)
              (match (readRow! dir id)
                ((err e) (err e))
                ((ok r2) (if (stateEnded? r2) (ok r2)
                           (let [(d (diedOf r2 (- (nowMs!) r2.startMs)))
                                 (_ (writeRow! dir d))]
                             (ok d))))))))

; (:m :do "the wait is a foreground poll of the row, one ps snapshot a second while it runs; it returns the ended row, or the still running row once max seconds are over")
fn ! waitFor! dir: String id: String deadlineNs: Int64 -> (Result Row String)
  (match (statusOf! dir id)
    ((err e) (err e))
    ((ok r) (if (or (stateEnded? r) (> (monotonicNs) deadlineNs)) (ok r)
              (do (sleepMs 1000) (waitFor! dir id deadlineNs)))))

fn stateOfRun o: fr/ProcOut -> String
  (cond (o.timedOut "timeout") ((= o.exitCode 125) "runaway") (else "done"))

fn ! appendPart! log: String text: String seen: Int64 -> Int64
  (let [(n (stringLength text))]
    (if (<= n seen) seen
      (do (fileAppend log (optionOr (stringSlice text seen n) "")) n)))

; (:m :do "the run is stepped here instead of through runOneLimited so that what the command wrote since the last step is appended to the log at once, whole run or not; the guard still judges the wall and the descendant cap on every step, and exit 125 without a timeout reads as runaway (a command that itself exits 125 is reported runaway, the one ambiguity of the runner's own exit codes)")
fn ! stream! g: fr/Guarded log: String outSeen: Int64 errSeen: Int64 -> fr/ProcOut
  (let [(s (fr/guardAdvance! g))
        (outNow (match s.out ((some o) o.stdout) ((none) s.guard.run.outText)))
        (errNow (match s.out ((some o) o.stderr) ((none) s.guard.run.errText)))
        (outSeen2 (appendPart! log outNow outSeen))
        (errSeen2 (appendPart! log errNow errSeen))]
    (match s.out
      ((some o) o)
      ((none) (do (if s.progress (ok (list)) (fdPoll (fr/guardFds s.guard) 50))
                  (stream! s.guard log outSeen2 errSeen2)))))

fn ! supervise! p: Parsed -> Int64
  (let [(log (logPath p.dir p.id))
        (self (procSelf))
        (r0 (Row :id p.id :pid self :bornS (bornOf! self) :state "running" :exit -1 :executed -1 :wallMs 0 :startMs (nowMs!) :log log))
        (_ (fileWrite log ""))]
    (if (not (writeRow! p.dir r0)) 125
      (let [(guard (bd/sentinel! self p.wall))
            (started (fr/guardStart! p.argv (resultOr (realPath ".") ".") (fr/childEnv (list)) (fr/limits p.wall p.maxDesc)))
            (o (match started
                 ((err d) d)
                 ((ok g) (stream! g log 0 0))))
            (_ (match guard ((ok f) (do (fr/forkKill! f "done") true)) ((err _) false)))
            (text (resultOr (fileReadString log) ""))
            (done (Row :id p.id :pid self :bornS r0.bornS :state (stateOfRun o) :exit o.exitCode
                       :executed (optionOr (fr/executedOf text) -1) :wallMs (- (nowMs!) r0.startMs) :startMs r0.startMs :log log))]
        (if (writeRow! p.dir done) 0 125))))

fn ! rowAppears! dir: String id: String deadlineNs: Int64 -> Bool
  (cond
    ((ok? (readRow! dir id)) true)
    ((> (monotonicNs) deadlineNs) false)
    (else (do (sleepMs 100) (rowAppears! dir id deadlineNs))))

fn ! forkSupervisor! p: Parsed -> (Result Int64 String)
  (match (rb/cFork)
    ((ok 0) (ok (rb/cExit (if (and (>= (rb/cSetsid) 0) (rb/redirectTo! "/dev/null")) (supervise! p) 125))))
    ((ok pid) (ok pid))
    ((err e) (err e)))

; (:m :do "start claims the id with an exclusive create of its row file (a reused id is refused, never overwritten; the empty claim reads as no row until the supervisor renames its running row over it), forks the supervisor into its own session with stdio on /dev/null, and returns once the running row exists; a supervisor that wrote none in 15 s drops the claim and is an error")
fn ! startRun! p: Parsed -> (Result Row String)
  (match (dirCreate p.dir)
    ((err e) (err e))
    ((ok _) (match (fileCreateExclusive (rowPath p.dir p.id) "")
              ((err e) (err (str "id " p.id " is already used in " p.dir ": " e)))
              ((ok _) (match (forkSupervisor! p)
                        ((err e) (do (pathRemove (rowPath p.dir p.id)) (err e)))
                        ((ok _) (if (rowAppears! p.dir p.id (+ (monotonicNs) 15000000000)) (readRow! p.dir p.id)
                                  (do (pathRemove (rowPath p.dir p.id)) (err "the supervisor wrote no row within 15 s")))))))))

fn exitOfRow r: Row -> Int64
  (if (stateEnded? r) 0 3)

fn ! show! res: (Result Row String) -> Int64
  (match res
    ((ok r) (do (println (rowText r)) (exitOfRow r)))
    ((err e) (do (eprintln (str "bg: " e)) 2)))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(p (parseArgs args))]
    (cond
      ((not (stringEmpty? p.error)) (do (eprintln (str "bg: " p.error)) (eprintln (usage)) (ok 2)))
      ((= p.verb "start") (ok (match (startRun! p) ((ok r) (do (println (rowText r)) 0)) ((err e) (do (eprintln (str "bg: " e)) 2)))))
      ((= p.verb "status") (ok (show! (statusOf! p.dir p.id))))
      (else (ok (show! (waitFor! p.dir p.id (+ (monotonicNs) (* p.max 1000000000))))))))
