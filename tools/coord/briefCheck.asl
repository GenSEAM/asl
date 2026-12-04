(module asl-tools/coord/briefCheck
  :x [main shaOf! scan! scanChecks! settle! refsOf createdRefs missingRefs refMissing! verdictOf receiptRow gateKey gateOnBase! checkRow! checkAll! settingsOf pendingFor! Check]
  :i [(asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/vcs/vcs :a vcs)])

; (:m :ref BRIEF-PREMISE-GATE :do "queue-time premise check: 62 replans a week were premise false and two units were written for an hour before vacuousGate (the gate already passed on the merge-base). Intake does only the reference check inline (milliseconds); the gate runs on the base as one niced detached settle job, never inside the conductor tick. A unit whose gate verdict is not cached yet stays parked as briefPending until the job has run it, or for pendingCapMs at most, then proceeds unchecked so no writer slot idles. A missing premise or a gate green on the base sends the unit to needsPlan with a (:briefCheck ...) receipt")
(schema Check (:f unit String) (:f resolved Int64) (:f missing (List String)) (:f exit Int64) (:f verdict String) (:f why String))

fn pendingCapMs -> Int64
  600000

fn lockFreshMs -> Int64
  600000

fn delim? c: String -> Bool
  (stringContains? "\"`()[]{}<>,; \t\r\n" c)

fn trimTail s: String -> String
  (if (and (> (stringLength s) 0) (or (stringEndsWith? s ".") (stringEndsWith? s ":")))
    (trimTail (optionOr (stringSlice s 0 (- (stringLength s) 1)) s)) s)

fn head s: String sep: String -> String
  (optionOr (listHead (stringSplit s sep)) s)

fn plainPath? p: String -> Bool
  (and (stringContains? p "/") (and (not (stringStartsWith? p "/")) (and (not (stringContains? p "..")) (and (not (stringContains? p "~")) (and (not (stringContains? p "*"))
       (listAny? (fn [(e String)] -> Bool (stringEndsWith? p e)) (list ".asl" ".asn")))))))

fn ownedPath p: String -> String
  (head (if (stringEndsWith? p " (new)") (optionOr (stringSlice p 0 (- (stringLength p) 6)) p) p) "#")

fn tokensOf doc: String -> (List String)
  (filter (fn [(t String)] -> Bool (not (stringEmpty? t)))
          (stringSplit (stringJoin (map (fn [(c String)] -> String (if (delim? c) " " c)) (stringChars doc)) "") " "))

; (:m :ref BRIEF-PREMISE-GATE :do "a token as a reference: path or path#symbol with a :NN line suffix dropped, empty when the token is not a plain repo-relative .asl or .asn path")
fn refOfTok t: String -> String
  (let [(raw (trimTail t))
        (path (head (head raw "#") ":"))
        (sym (if (stringContains? raw "#") (trimTail (head (optionOr (listGet (stringSplit raw "#") 1) "") ":")) ""))]
    (if (plainPath? path) (if (stringEmpty? sym) path (str path "#" sym)) ""))

; (:m :ref BRIEF-PREMISE-GATE :do "the references a brief names, first-seen order without repeats; a path the unit owns (an owns entry may carry #symbol or (new)) is left out because the unit may create it")
fn refsOf doc: String owns: (List String) -> (List String)
  (let [(ownSet (map ownedPath owns))]
    (listReverse (fold (fn [(acc (List String)) (t String)] -> (List String)
                         (let [(ref (refOfTok t))]
                           (if (and (not (stringEmpty? ref)) (and (not (listContains? ownSet (head ref "#"))) (not (listContains? acc ref)))) (cons ref acc) acc)))
                       (list) (tokensOf doc))))

fn creationWord? w: String -> Bool
  (listContains? (list "add" "adds" "create" "creates" "created" "write" "writes" "make" "introduce" "introduces" "land" "extract") (stringLower w))

; (:m :ref BRIEF-PREMISE-GATE :do "the tokens of a window after its last path token, so a creation word binds to the nearest following path only")
fn sinceLastPath win: (List String) -> (List String)
  (pairFirst (fold (fn [(acc (Pair (List String) Bool)) (t String)] -> (Pair (List String) Bool)
                                  (if (or (pairSecond acc) (not (stringEmpty? (refOfTok t)))) (pair (pairFirst acc) true) (pair (cons t (pairFirst acc)) false)))
                                (pair (list) false) (listReverse win)))

; (:m :ref BRIEF-PREMISE-GATE :do "the form new X: the token right before the path is new, or new then file, test, suite or module")
fn newBefore? w: (List String) -> Bool
  (let [(n (listLength w))
        (last (stringLower (optionOr (listGet w (- n 1)) "")))
        (prev (stringLower (optionOr (listGet w (- n 2)) "")))]
    (or (= last "new") (and (= prev "new") (listContains? (list "file" "test" "suite" "module") last))))

; (:m :ref BRIEF-PREMISE-GATE :do "the references the brief says it creates: a creation word (add, create, new, write, make...) within four tokens before the path, or the token new right after it")
fn createdRefs doc: String -> (List String)
  (let [(toks (tokensOf doc))]
    (listReverse (pairFirst (fold (fn [(acc (Pair (List String) Int64)) (t String)] -> (Pair (List String) Int64)
                                    (let [(i (pairSecond acc))
                                          (ref (refOfTok t))
                                          (before (sinceLastPath (listTake (listDrop toks (if (< i 4) 0 (- i 4))) (if (< i 4) i 4))))
                                          (after (optionOr (listGet toks (+ i 1)) ""))
                                          (made (and (not (stringEmpty? ref)) (or (listAny? creationWord? before) (or (newBefore? before) (= (stringLower after) "new")))))]
                                      (pair (if made (cons ref (pairFirst acc)) (pairFirst acc)) (+ i 1))))
                                  (pair (list) 0) toks))))

fn ancestorsOf p: String -> (List String)
  (let [(parts (stringSplit p "/"))]
    (map (fn [(n Int64)] -> String (stringJoin (listTake parts n) "/")) (range 1 (listLength parts))))

; (:m :ref BRIEF-PREMISE-GATE :do "candidate files for a reference: the path itself, then the path under each ancestor directory of each owned path (tests/x.asl under asl/packages/P/ for a unit owning asl/packages/P/src/y.asl)")
fn candidates path: String owns: (List String) -> (List String)
  (cons path (map (fn [(d String)] -> String (str d "/" path)) (fold (fn [(acc (List String)) (o String)] -> (List String) (listAppend acc (ancestorsOf o))) (list) (map ownedPath owns))))

fn ambiguousRoot? path: String -> Bool
  (listContains? (list "src" "tests" "test") (head path "/"))

fn suffixOf? full: String path: String -> Bool
  (or (= full path) (stringEndsWith? full (str "/" path)))

; (:m :ref BRIEF-PREMISE-GATE :do "a reference is missing only when the brief treats it as existing: a file found at none of its candidates is missing unless the unit owns it (by suffix), its gate command names it, the brief says it creates it, or it is package-relative (src/ tests/) and found nowhere; path#symbol is missing when the file exists and its text lacks the symbol, unless the brief says it creates it or the unit owns the file")
fn ! refMissing! wt: String owns: (List String) gate: String created: (List String) ref: String -> Bool
  (let [(path (head ref "#"))
        (sym (optionOr (listGet (stringSplit ref "#") 1) ""))
        (found (listFind (fn [(c String)] -> Bool (fileExists? (str wt "/" c))) (candidates path owns)))
        (exempt (or (listAny? (fn [(o String)] -> Bool (suffixOf? (ownedPath o) path)) owns)
                    (or (stringContains? gate path) (or (listContains? created ref) (listContains? created path)))))]
    (match found
      ((none) (and (not exempt) (and (not (ambiguousRoot? path)) (fileExists? (str wt "/" (head path "/"))))))
      ((some f) (if (stringEmpty? sym) false
                  (and (not exempt) (not (stringContains? (resultOr (fileReadString (str wt "/" f)) "") sym)))))))

fn ! missingRefs wt: String owns: (List String) gate: String doc: String refs: (List String) -> (List String)
  (let [(created (createdRefs doc))]
    (filter (fn [(r String)] -> Bool (refMissing! wt owns gate created r)) refs))

fn regressionGuard? doc: String -> Bool
  (stringContains? (stringLower doc) "regression guard")

; (:m :ref BRIEF-PREMISE-GATE :do "the verdict: missing references first, then a gate that exits 0 on the base (the gate proves nothing), unless the brief names it a regression guard; a timeout or any other nonzero exit is a red base")
fn verdictOf doc: String missing: (List String) exit: Int64 -> (Pair String String)
  (cond
    ((not (listEmpty? missing)) (pair "needsPlan" (str "missing: " (stringJoin missing " "))))
    ((and (= exit 0) (not (regressionGuard? doc))) (pair "needsPlan" "gateGreenOnBase"))
    (else (pair "ok" "")))

fn receiptRow c: Check -> String
  (str "(:briefCheck :unit " (st/q c.unit) " :resolved " (stringFromInt64 c.resolved) " :missing " (st/qList c.missing)
       " :gateOnBase :exit " (if (< c.exit 0) "unchecked" (stringFromInt64 c.exit)) " :verdict " c.verdict
       (if (stringEmpty? c.why) "" (str " :why " (st/q c.why))) ")")

fn gateKey gate: String sha: String -> String
  (stringFromInt64 (fnv1a64 (str gate "\n" sha)))

fn ! cacheGet! cache: String key: String -> Int64
  (match (listFind (fn [(l String)] -> Bool (stringStartsWith? l (str key " "))) (stringLines (resultOr (fileReadString cache) "")))
    ((none) -9999)
    ((some l) (optionOr (stringToInt64 (optionOr (listGet (stringSplit l " ") 1) "")) -9999)))

; (:m :ref BRIEF-PREMISE-GATE :do "the gate exit on the base checkout wt at sha, cached by (gate, sha) so a moved dev head refreshes it; runs the gate (bounded by sec, class writer) only when not cached. Called by the settle job and the census, never by intake")
fn ! gateOnBase! gate: String wt: String sha: String cache: String sec: Int64 -> Int64
  (let [(key (gateKey gate sha))
        (hit (cacheGet! cache key))]
    (if (!= hit -9999) hit
      (let [(d (fr/runShell! gate wt (fr/childEnv (list)) (fr/heavy (fr/limits sec 200) "writer" "")))
            (_ (fileAppend cache (str key " " (stringFromInt64 d.exit) "\n")))]
        d.exit)))

fn ! gateCached! gate: String sha: String cache: String -> Int64
  (cacheGet! cache (gateKey gate sha))

; (:m :ref BRIEF-PREMISE-GATE :do "one row, gate exit given by the caller: references resolved on wt, -1 means unchecked")
fn ! checkRow! id: String doc: String owns: (List String) gate: String wt: String exit: Int64 -> Check
  (let [(refs (refsOf doc owns))
        (missing (missingRefs wt owns gate doc refs))
        (e (if (listEmpty? missing) exit -1))
        (v (verdictOf doc missing e))]
    (Check :unit id :resolved (- (listLength refs) (listLength missing)) :missing missing :exit e :verdict (pairFirst v) :why (pairSecond v)))

(schema Settings (:f wt String) (:f sha String) (:f cache String))

fn ! shaOf! wt: String -> String
  (head (stringTrim (fr/runShell! "git rev-parse HEAD" wt (fr/childEnv (list)) (fr/limits 30 50)).out) "\n")

; (:m :ref BRIEF-PREMISE-GATE :do "opt-in by a file: <store>/briefcheck.path holds a checkout path, or the word devRepo for the checkout the conductor keeps at the dev head (<store>/devRepo.path); its HEAD is the base and keys the cache. Without the file intake runs no check")
fn ! settingsOf store: String -> (Option Settings)
  (match (fileReadString (str store "/briefcheck.path"))
    ((err _) (none))
    ((ok t)
      (let [(w (stringTrim t))
            (wt (if (= w "devRepo") (stringTrim (resultOr (fileReadString (str store "/devRepo.path")) "")) w))
            (sha (if (stringEmpty? wt) "" (shaOf! wt)))]
        (if (or (stringEmpty? wt) (stringEmpty? sha)) (none)
          (some (Settings :wt wt :sha sha :cache (str store "/briefcheck.cache")))))))

fn ! nowMs -> Int64
  (/ (nowNs) 1000000)

; (:m :ref BRIEF-PREMISE-GATE :do "briefPending.asn rows (:pending :unit U :gate G :at MS); the time a unit was first seen pending, 0 when new")
fn ! pendingAt! store: String id: String gate: String -> Int64
  (match (listFind (fn [(l String)] -> Bool (and (stringContains? l (str ":unit " (st/q id) " ")) (stringContains? l (str ":gate " (st/q gate) " ")))) (stringLines (resultOr (fileReadString (str store "/briefPending.asn")) "")))
    ((none) 0)
    ((some l) (optionOr (stringToInt64 (head (optionOr (listGet (stringSplit l ":at ") 1) "0") ")")) 0)))

fn ! pendingFor! store: String id: String gate: String dry: Bool -> Int64
  (let [(t (pendingAt! store id gate))]
    (if (> t 0) t
      (let [(n (nowMs))
            (_ (if dry (ok ()) (fileAppend (str store "/briefPending.asn") (str "(:pending :unit " (st/q id) " :gate " (st/q gate) " :at " (stringFromInt64 n) ")\n"))))]
        n)))

; (:m :ref BRIEF-PREMISE-GATE :do "briefcheck.lock holds PID MS: the settle job rewrites it before every gate, the launcher writes 0 MS until the job has started. A lock is held while its time is fresh and its pid is alive (pid 0: fresh within 120 s); a dead pid or a stale time is taken over, so any exit of the job, including the bounded runner killing it, frees the lock")
fn ! lockParts! store: String -> (Pair Int64 Int64)
  (let [(ws (stringSplit (stringTrim (resultOr (fileReadString (str store "/briefcheck.lock")) "")) " "))]
    (pair (optionOr (stringToInt64 (optionOr (listGet ws 0) "")) -1) (optionOr (stringToInt64 (optionOr (listGet ws 1) "")) 0)))

fn ! alive? pid: Int64 -> Bool
  (= (fr/runShell! (str "kill -0 " (stringFromInt64 pid)) "/" (fr/childEnv (list)) (fr/limits 10 20)).exit 0)

fn ! lockHeld! store: String self: Int64 -> Bool
  (let [(p (lockParts! store))
        (pid (pairFirst p))
        (age (- (nowMs) (pairSecond p)))]
    (cond
      ((< pid 0) false)
      ((= pid self) false)
      ((= pid 0) (< age 120000))
      (else (and (< age (lockFreshMs)) (alive? pid)))))

; (:m :ref BRIEF-PREMISE-GATE :do "start the settle job detached and return at once: the command is the content of <store>/briefcheck.launch (empty file: no launch, for tests), default setsid -f nice -n 10 bin/asl run asl/tools/coord/briefCheck.asl settle in the store's repo; at most one job at a time through the lock")
fn ! launchSettle! store: String pending: Int64 -> Bool
  (if (lockHeld! store -2) false
    (let [(repo (stringTrim (resultOr (fileReadString (str store "/repo.path")) "")))
          (secs (stringFromInt64 (min 3600 (+ 120 (* 300 pending)))))
          (custom (resultOr (fileReadString (str store "/briefcheck.launch")) "\x01"))
          (cmd (if (= custom "\x01") (str "setsid -f nice -n 10 ./bin/asl run asl/tools/fleet/bounded.asl " secs " --max-desc 64 -- ./bin/asl run asl/tools/coord/briefCheck.asl settle --store " store " >/dev/null 2>&1 </dev/null") (stringTrim custom)))]
      (if (or (stringEmpty? cmd) (stringEmpty? repo)) false
        (let [(_ (fileWrite (str store "/briefcheck.lock") (str "0 " (stringFromInt64 (nowMs)))))
              (d (fr/runShell! cmd repo (fr/childEnv (list)) (fr/limits 30 50)))]
          (= d.exit 0)))))

; (:m :ref BRIEF-PREMISE-GATE :do "all rows of one intake in order, no gate run: references inline; a cached gate verdict decides; otherwise verdict pending (exit -1) until pendingCapMs after first sight, then ok unchecked. Receipts for final verdicts go to <store>/briefChecks.asn unless dry or unchanged; one settle launch per call when anything is pending")
fn ! checkAll! store: String rows: (List (Pair String (Pair String (Pair (List String) String)))) dry: Bool -> (List Check)
  (match (settingsOf store)
    ((none) (list))
    ((some s)
      (let [(checks (map (fn [(r (Pair String (Pair String (Pair (List String) String))))] -> Check
                           (let [(id (pairFirst r))
                                 (doc (pairFirst (pairSecond r)))
                                 (owns (pairFirst (pairSecond (pairSecond r))))
                                 (gate (pairSecond (pairSecond (pairSecond r))))
                                 (base (checkRow! id doc owns gate s.wt -1))
                                 (hit (if (or (!= base.verdict "ok") (stringEmpty? gate)) -9999 (gateCached! gate s.sha s.cache)))]
                             (cond
                               ((!= base.verdict "ok") base)
                               ((stringEmpty? gate) base)
                               ((!= hit -9999) (checkRow! id doc owns gate s.wt hit))
                               (else (let [(at (pendingFor! store id gate dry))]
                                       (if (> (- (nowMs) at) (pendingCapMs)) base (with base :verdict "pending" :why "briefPending")))))))
                         rows))
            (path (str store "/briefChecks.asn"))
            (old (resultOr (fileReadString path) ""))
            (_ (if dry (list) (map (fn [(c Check)] -> Bool (if (or (= c.verdict "pending") (stringContains? old (str (receiptRow c) "\n"))) false (ok? (fileAppend path (str (receiptRow c) "\n"))))) checks)))
            (_ (if (and (not dry) (listAny? (fn [(c Check)] -> Bool (= c.verdict "pending")) checks)) (launchSettle! store (listLength (filter (fn [(c Check)] -> Bool (= c.verdict "pending")) checks))) false))]
        checks)))

; (:m :ref BRIEF-PREMISE-GATE :do "the settle job: runs every pending gate whose verdict is not cached for the current base, one at a time under <store>/briefcheck.lock (rewritten before each gate), 300 s each, then drops the settled rows; prints nothing")
; (:m :ref BRIEF-PREMISE-GATE :do "the dedicated detached worktree the gates run in, <store>/briefcheck/tree: created from the dev checkout with git worktree add --detach with its warm host copied once, and moved to the dev head with checkout --detach when dev moved; the dev checkout itself never runs a gate, so merges, rebases and its index are not disturbed. Returns the tree path, empty when it cannot be made")
fn ! treeFor! store: String s: Settings -> String
  (let [(tree (str store "/briefcheck/tree"))
        (_ (dirCreate (str store "/briefcheck")))
        (env (fr/childEnv (list)))
        (made (if (fileExists? (str tree "/.git")) 0
                (let [(a (vcs/worktreeAdd! s.wt tree s.sha))
                      (b (fr/runShell! (str "if [ -d " s.wt "/asl/host/out ]; then mkdir -p " tree "/asl/host/out && cp -Rp " s.wt "/asl/host/out/. " tree "/asl/host/out/; fi") "/" env (fr/limits 300 50)))]
                  a.code)))
        (cur (head (stringTrim (fr/runShell! "git rev-parse HEAD" tree env (fr/limits 30 50)).out) "\n"))
        (moved (if (= cur s.sha) 0 (let [(_ (vcs/worktreeRemove! s.wt tree)) (a (vcs/worktreeAdd! s.wt tree s.sha)) (b (fr/runShell! (str "if [ -d " s.wt "/asl/host/out ]; then mkdir -p " tree "/asl/host/out && cp -Rp " s.wt "/asl/host/out/. " tree "/asl/host/out/; fi") "/" env (fr/limits 600 50)))] a.code)))]
    (if (and (= made 0) (= moved 0)) tree ""))

; (:m :ref BRIEF-PREMISE-GATE :do "the settle job, started by intake through bounded.asl (overall timeout, descendant limit, own session): runs every pending gate whose verdict is not cached for the current base in the dedicated tree, one at a time under briefcheck.lock (pid and time rewritten before each gate), 300 s each, then drops the lock; a tree that cannot be made is reported on stderr and no gate runs, so the pending units proceed unchecked after the cap; prints nothing otherwise")
fn ! settle! store: String -> Int64
  (match (settingsOf store)
    ((none) 0)
    ((some s)
      (if (lockHeld! store (procSelf)) 0
        (let [(_ (fileWrite (str store "/briefcheck.lock") (str (stringFromInt64 (procSelf)) " " (stringFromInt64 (nowMs)))))
              (tree (treeFor! store s))
              (rows (stringLines (resultOr (fileReadString (str store "/briefPending.asn")) "")))
              (gates (fold (fn [(acc (List String)) (l String)] -> (List String)
                             (let [(g (head (optionOr (listGet (stringSplit l " :gate \"") 1) "") "\" :at"))] (if (or (stringEmpty? g) (listContains? acc g)) acc (listAppend acc (list g)))))
                           (list) rows))
              (ran (if (stringEmpty? tree)
                     (do (eprintln "briefCheck: the base tree could not be made; no gate ran") 0)
                     (fold (fn [(acc Int64) (g String)] -> Int64
                           (let [(gate (stringReplace (stringReplace g "\\\"" "\"") "\\\\" "\\"))]
                               (if (!= (gateCached! gate s.sha s.cache) -9999) acc
                                 (let [(_ (fileWrite (str store "/briefcheck.lock") (str (stringFromInt64 (procSelf)) " " (stringFromInt64 (nowMs)))))
                                       (_ (gateOnBase! gate tree s.sha s.cache 300))]
                                   (+ acc 1)))))
                           0 gates)))
              (_ (pathRemove (str store "/briefcheck.lock")))]
          ran))))

fn ! cuState! store: String id: String -> String
  (match (st/rowFields (resultOr (fileReadString (str store "/cond/" id ".asn")) "") "cu")
    ((err _) "queued")
    ((ok fs) (st/textField fs "st")))

; (:m :ref BRIEF-PREMISE-GATE :do "census rows for the units of a store whose conductor state is queued or ready, brief from tasks/ID.txt; the gate runs on the base only when run is true")
fn ! scanChecks! store: String wt: String sha: String cache: String run: Bool -> (List Check)
  (match (st/readUnits! store)
    ((err _) (list))
    ((ok us)
      (map (fn [(u st/Task)] -> Check
             (let [(doc (resultOr (fileReadString (str store "/tasks/" u.id ".txt")) ""))
                   (base (checkRow! u.id doc u.owns u.gate wt -1))]
               (if (and run (and (= base.verdict "ok") (not (stringEmpty? u.gate)))) (checkRow! u.id doc u.owns u.gate wt (gateOnBase! u.gate wt sha cache 900)) base)))
           (filter (fn [(u st/Task)] -> Bool (listContains? (list "queued" "ready") (cuState! store u.id))) us))))

; (:m :ref BRIEF-PREMISE-GATE :do "read-only census: scan --store DIR [--wt CHECKOUT] [--cache FILE] [--run] [--top N]; the base is the store's devRepo.path unless --wt is given, nothing is written to the store, prints the needsPlan rows and a footer with total, needsPlan, shown, gate run and unchecked counts. settle --store DIR runs the pending gates")
fn ! scan! args: (List String) -> Int64
  (let [(store (st/opt args "store" ""))
        (wt (st/opt args "wt" (stringTrim (resultOr (fileReadString (str store "/devRepo.path")) ""))))
        (top (optionOr (stringToInt64 (st/opt args "top" "50")) 50))
        (run (listContains? args "--run"))
        (sha (if (stringEmpty? wt) "" (shaOf! wt)))
        (cache (st/opt args "cache" (str store "/briefcheck.cache")))]
    (if (or (stringEmpty? store) (or (stringEmpty? wt) (stringEmpty? sha)))
      (do (eprintln "usage: briefCheck scan --store DIR [--wt CHECKOUT] [--cache FILE] [--run] [--top N] | settle --store DIR") 2)
      (let [(cs (scanChecks! store wt sha cache run))
            (bad (filter (fn [(c Check)] -> Bool (= c.verdict "needsPlan")) cs))
            (shown (listTake bad top))
            (_ (map (fn [(c Check)] -> Bool (do (println (receiptRow c)) true)) shown))]
        (do (println (str "(:briefScan :base " (st/q sha) " :total " (stringFromInt64 (listLength cs)) " :needsPlan " (stringFromInt64 (listLength bad)) " :shown " (stringFromInt64 (listLength shown)) " :gateRun " (if run "true" "false") " :unchecked " (stringFromInt64 (listLength (filter (fn [(c Check)] -> Bool (< c.exit 0)) cs))) ")"))
            0))))

fn ! main args: (List String) -> (Result Int64 String)
  (if (= (optionOr (listHead args) "") "settle")
    (ok (settle! (st/opt args "store" "")))
    (ok (scan! (listDrop args 1))))
