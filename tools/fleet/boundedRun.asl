(module asl/tools/fleet/boundedRun
  :x [Parsed parseArgs verdictOf verdictLine runBounded! detach! cFork cSetsid cExit redirectTo! main]
  :i [(asl-tools/fleet/run :a fr) (asl/tools/fleet/bounded :a bd)])

; (:m :ref BOUNDED-RUN-CLI :do "asl run-bounded --wall S [--max-desc N] [--detach] [--log F] -- ARGV: the command runs as one fleet/run.asl child in its own process group, the whole tree is killed at the wall or past the descendant cap, one (:bounded :exit N :verdict V :wallMs N) line is printed and the exit is the child's (124 timeout, 125 runaway); --detach forks a supervisor into its own session first, so the run survives the caller's process group and still dies at its deadline")
(schema Parsed
  (:f wallS Int64)
  (:f maxDesc Int64)
  (:f detach Bool)
  (:f log String)
  (:f argv (List String))
  (:f error String))

fn usage -> String
  "usage: asl run-bounded --wall S [--max-desc N] [--detach] [--log F] -- CMD ARGV..."

fn parseFlags rest: (List String) p: Parsed -> Parsed
  (let [(flag (optionOr (listHead rest) ""))
        (value (optionOr (listGet rest 1) ""))
        (hasValue (and (>= (listLength rest) 2) (!= value "--")))]
    (cond
      ((= flag "--") (with p :argv (optionOr (listTail rest) (list))))
      ((= flag "--detach") (parseFlags (listDrop rest 1) (with p :detach true)))
      ((and (= flag "--wall") hasValue) (parseFlags (listDrop rest 2) (with p :wallS (optionOr (stringToInt64 value) 0))))
      ((and (= flag "--max-desc") hasValue) (parseFlags (listDrop rest 2) (with p :maxDesc (optionOr (stringToInt64 value) 0))))
      ((and (= flag "--log") hasValue) (parseFlags (listDrop rest 2) (with p :log value)))
      ((listEmpty? rest) (with p :error "the command must follow --"))
      (else (with p :error (str "unknown flag or flag without value: " flag)))))

fn parseArgs args: (List String) -> Parsed
  (let [(p (parseFlags args (Parsed :wallS 0 :maxDesc 64 :detach false :log "" :argv (list) :error "")))]
    (cond
      ((not (stringEmpty? p.error)) p)
      ((<= p.wallS 0) (with p :error "--wall S must be a positive integer"))
      ((<= p.maxDesc 0) (with p :error "--max-desc must be a positive integer"))
      ((listEmpty? p.argv) (with p :error "the command is empty"))
      (else p)))

fn verdictOf d: fr/Done -> String
  (if (= d.verdict "exit") "ok" d.verdict)

fn verdictLine d: fr/Done -> String
  (str "(:bounded :exit " (stringFromInt64 d.exit) " :verdict :" (verdictOf d) " :wallMs " (stringFromInt64 d.ms) ")")

; (:m :ref BOUNDED-RUN-CLI :do "one runner: the launcher-kill sentinel is bounded.asl's, so a SIGKILL of this process still ends the command group, and bounded.asl and run-bounded kill the same way")
fn ! runBounded! p: Parsed -> fr/Done
  (let [(guard (bd/sentinel! (procSelf) p.wallS))
        (d (fr/runOneLimited (fr/job p.argv (resultOr (realPath ".") ".") (fr/childEnv (list))) (fr/limits p.wallS p.maxDesc)))
        (_ (match guard ((ok f) (do (fr/forkKill! f "done") true)) ((err _) false)))]
    d)

fn ! cFork -> (Result Int64 String)
  (foreign "c" "fork" "-> i32 !neg")

fn ! cSetsid -> Int64
  (foreign "c" "setsid" "-> i32")

fn ! cExit code: Int64 -> Int64
  (foreign "c" "_exit" "i32 -> i64")

fn ! cOpen path: String mode: String -> (Result Handle String)
  (foreign "c" "fopen" "cstr cstr -> handle:fclose !null")

fn ! cFileno f: Handle -> Int64
  (foreign "c" "fileno" "handle:fclose -> i32")

fn ! cDup2 from: Int64 to: Int64 -> (Result Int64 String)
  (foreign "c" "dup2" "i32 i32 -> i32 !neg")

fn ! redirectTo! log: String -> Bool
  (match (cOpen log "w")
    ((err _) false)
    ((ok h) (let [(fd (cFileno h))] (and (ok? (cDup2 fd 1)) (ok? (cDup2 fd 2))))))

fn ! supervise! p: Parsed -> Int64
  (let [(d (runBounded! p))]
    (do (print d.out)
        (println (verdictLine d))
        d.exit))

; (:m :ref BOUNDED-RUN-CLI :do "the detached supervisor is a forked child that leaves the caller's session (setsid) and sends its stdio to the log, /dev/null without one; the caller gets the supervisor pid back at once and the supervisor ends with the child's verdict line in the log")
fn ! detach! p: Parsed -> (Result Int64 String)
  (match (cFork)
    ((ok 0) (ok (cExit (if (and (>= (cSetsid) 0) (redirectTo! (if (stringEmpty? p.log) "/dev/null" p.log))) (supervise! p) 125))))
    ((ok pid) (ok pid))
    ((err e) (err e)))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(p (parseArgs args))]
    (cond
      ((not (stringEmpty? p.error)) (do (eprintln (str "run-bounded: " p.error)) (eprintln (usage)) (ok 2)))
      (p.detach
        (match (detach! p)
          ((ok pid) (do (println (str "(:bounded :detached true :pid " (stringFromInt64 pid) " :wall " (stringFromInt64 p.wallS) " :log \"" p.log "\")")) (ok 0)))
          ((err e) (do (eprintln (str "run-bounded: fork failed: " e)) (ok 2)))))
      (else
        (let [(d (runBounded! p))
              (_ (if (stringEmpty? p.log) (eprintln d.out) (resultOr (fileWrite p.log (stringToBytes d.out)) ())))]
          (do (println (verdictLine d))
              (ok d.exit))))))
