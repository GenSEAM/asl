(module asl-tools/coord/heal
  :x [Cfg Event Case Effect Dx cfgOf cfgErrors healRowOf fixes keyOf caseOf putCase decide onDx onLost onRunFail onFixMerged onFixFailed classOf autoClass? infraSig?
      renderCase parseCase casesText casesOf dxOf dxErrors staleWhy briefText healDir casePath casesPath logPath dxPath briefPath fixIdOf splitIds joinIds]
  :i [(asl-tools/coord/store :a st)])

; (:m :ref LEON-SELF-HEAL :do "the conductor's own repair loop, kept as a pure policy so it is testable without processes: a stall event (same signature x3, a stage past its deadline, a review loop, no merge while units wait) opens one case per signature; the case starts a doctor (Leon with asl read tools) whose one (:dx ...) answer is either a state fix from a closed enum the conductor executes or a code fix filed as a normal unit; a case is deduped by signature, bounded by :attempts, and ends (:healed ...) or in one loud (:escalate ... :tried ...)")
; (:m :ref LEON-SELF-HEAL :do "the (:heal ...) row of <store>/ladder.asn turns the loop on; adopted defaults: attempts 2 per signature (1..10), doctorS 1800 for one doctor run (60..14400), noMergeMin 120 (10..1440) the window of the no-merge trigger, graceS 600 (0..7200) past a stage deadline before overdue; no row or a rejected row is off, the behaviour before the loop")
(schema Cfg
  (:f on Bool) (:f attempts Int64) (:f doctorS Int64) (:f noMergeMin Int64) (:f graceS Int64))

; (:m :do "kind is sameSig, overdue, reviewLoop or noMerge; norm is the signature with run-specific words masked, the dedupe text")
(schema Event
  (:f kind String) (:f unit String) (:f sig String) (:f norm String) (:f at Int64 :default 0))

; (:m :do "st: open (a doctor is out), code (a fix unit is queued), healed, escalated; tried is every attempt with what ran, joined by ; ")
(schema Case
  (:f key String) (:f kind String) (:f sig String) (:f units (List String)) (:f attempts Int64) (:f st String) (:f fix String) (:f tried String) (:f at Int64 :default 0))

; (:m :do "op: doctor dedupe requeue killStage clearStale fileCode healed escalate; arg and arg2 carry the op's operand (stage, path and sha, task and gate, reason)")
(schema Effect
  (:f op String) (:f key String) (:f units (List String)) (:f arg String) (:f arg2 String) (:f owns (List String)))

(schema Dx
  (:f key String) (:f cls String) (:f fix String) (:f path String) (:f sha String) (:f stage String) (:f units (List String)) (:f todo String) (:f owns (List String)) (:f gate String) (:f why String))

fn healRowOf text: String -> String
  (optionOr (listFind (fn [(l String)] -> Bool (stringStartsWith? (stringTrim l) "(:heal")) (stringLines text)) "")

fn intAfter row: String key: String dflt: Int64 -> Int64
  (match (listGet (stringSplit row (str key " ")) 1)
    ((none) dflt)
    ((some rest) (optionOr (stringToInt64 (stringReplace (optionOr (listHead (stringSplit (stringTrim rest) " ")) "") ")" "")) dflt)))

fn cfgErrors row: String -> (List String)
  (let [(keys (filter (fn [(t String)] -> Bool (and (stringStartsWith? t ":") (!= t ":heal"))) (map (fn [(t String)] -> String (stringReplace (stringReplace t "(" "") ")" "")) (stringSplit (stringTrim row) " "))))
        (bad (filter (fn [(k String)] -> Bool (not (listContains? (list ":attempts" ":doctorS" ":noMergeMin" ":graceS") k))) keys))
        (ranged (fn [(key String) (dflt Int64) (lo Int64) (hi Int64)] -> (List String)
                  (let [(v (intAfter row key dflt))]
                    (if (or (< v lo) (> v hi)) (list (str key " " (stringFromInt64 v) " outside " (stringFromInt64 lo) ".." (stringFromInt64 hi))) (list)))))]
    (listAppend (map (fn [(k String)] -> String (str "unknown key " k)) bad)
                (listAppend (ranged ":attempts" 2 1 10) (listAppend (ranged ":doctorS" 1800 60 14400) (listAppend (ranged ":noMergeMin" 120 10 1440) (ranged ":graceS" 600 0 7200))))))

fn cfgOf row: String -> Cfg
  (if (or (stringEmpty? row) (not (listEmpty? (cfgErrors row))))
    (Cfg :on false :attempts 2 :doctorS 1800 :noMergeMin 120 :graceS 600)
    (Cfg :on true :attempts (intAfter row ":attempts" 2) :doctorS (intAfter row ":doctorS" 1800) :noMergeMin (intAfter row ":noMergeMin" 120) :graceS (intAfter row ":graceS" 600)))

; (:m :do "the closed enum of state fixes the conductor executes; any other :fix is refused; reseedHostOut is the first recipe (node2 2026-11-28 knowCards derivedFailed: the train scratch lost asl/host/out/libaslrt.a)")
fn fixes -> (List String)
  (list "requeue" "reseedHostOut" "killStage" "clearStale")

; (:m :ref LEON-SELF-HEAL :do "an environment failure a rerun or a restart clears without a person: the pool went unreachable or restarted, a stage died or timed out, the lease was lost, the writer stalled, or a txn the deployed tree already fixes aborted; a repeatCap hold with one of these is the only held class heal owns, every other hold is a person's")
fn infraSig? sig: String -> Bool
  (listAny? (fn [(w String)] -> Bool (stringContains? sig w))
            (list "pool unreachable" "pool restarted, task lost" "stage died without a result" "stage timeout" "leaseLost" "stage run row lost" "lease ended before" "stalled: " "ERR_TXN_ABORTED" "ERR_WRITE_WHOLE_FILE"))

; (:m :ref LEON-SELF-HEAL :do "the reason class of a blocked unit by what owns it: an operator or limitCycle hold is a person's, a repeatCap hold is heal's only when its cause is infra (hold:infra), any other hold and a review witness wait on a person, mergeHold wakes on its lead-stream cause, depWait on its :after chain, mergeCheck needs a rebase, needsPlan a plan, other has no rule")
fn classOf st: String await: String sig: String -> String
  (cond
    ((and (= st "blocked") (= await "hold"))
      (cond
        ((stringStartsWith? sig "hold: operator") "hold:operator")
        ((stringStartsWith? sig "hold: limitCycle") "hold:limitCycle")
        ((stringStartsWith? sig "hold: repeatCap") (if (infraSig? sig) "hold:infra" "hold:repeatCap"))
        (else "hold:other")))
    ((= await "mergeHold") "mergeHold")
    ((= await "witness") "witness")
    ((and (= st "blocked") (stringStartsWith? sig "waitedOut: deps")) "depWait")
    ((and (= st "blocked") (stringStartsWith? sig "mergeCheck")) "mergeCheck")
    ((and (= st "blocked")
          (or (or (stringStartsWith? sig "writeCap") (stringStartsWith? sig "docRows"))
              (or (stringStartsWith? sig "vacuous") (or (stringStartsWith? sig "noEdit") (stringStartsWith? sig "modelEscalated"))))) "needsPlan")
    ((= st "blocked") "other")
    (else ""))

; (:m :ref LEON-SELF-HEAL :do "the one blocked class heal unblocks by itself: a repeatCap hold whose cause is infra, because a rerun or a restart is the fix; an operator hold, a limitCycle hold, a dependency whose root is blocked, a mergeCheck verdict and a unit that needs a plan stay where they are and are journalled")
fn autoClass? cls: String -> Bool
  (= cls "hold:infra")

; (:m :do "one key per kind and masked signature, safe as a file name")
fn keyOf kind: String norm: String -> String
  (str kind "-" (stringReplace (stringFromInt64 (fnv1a64 (str kind "|" norm))) "-" "m"))

fn fixIdOf key: String -> String
  (str "HEAL-" key)

fn splitIds s: String -> (List String)
  (filter (fn [(x String)] -> Bool (not (stringEmpty? x))) (map stringTrim (stringSplit s ",")))

fn joinIds xs: (List String) -> String
  (stringJoin xs ",")

fn union a: (List String) b: (List String) -> (List String)
  (fold (fn [(acc (List String)) (x String)] -> (List String) (if (or (stringEmpty? x) (listContains? acc x)) acc (listAppend acc (list x)))) a b)

fn caseOf cases: (List Case) key: String -> (Option Case)
  (listFind (fn [(k Case)] -> Bool (= k.key key)) cases)

fn putCase cases: (List Case) k: Case -> (List Case)
  (if (some? (caseOf cases k.key))
    (map (fn [(x Case)] -> Case (if (= x.key k.key) k x)) cases)
    (listAppend cases (list k)))

fn eff op: String k: Case arg: String arg2: String -> Effect
  (Effect :op op :key k.key :units k.units :arg arg :arg2 arg2 :owns (list))

fn tried k: Case line: String -> String
  (if (stringEmpty? k.tried) line (str k.tried "; " line))

fn attemptText k: Case -> String
  (str "attempt " (stringFromInt64 k.attempts))

fn escalated k: Case why: String -> (Pair Case (List Effect))
  (let [(k2 (with k :st "escalated" :tried (tried k why)))]
    (pair k2 (list (eff "escalate" k2 why k2.tried))))

; (:m :ref LEON-SELF-HEAL :do "an event: no case for its key opens one and starts a doctor; an open or code case adds a new unit once (one dedupe effect) and starts nothing; a healed noMerge case stays quiet for one noMergeMin window after its heal, so the window restarts; a healed case whose signature came back starts the next attempt while attempts last, else escalates once; an escalated case stays silent, its row was written")
fn decide cfg: Cfg cases: (List Case) ev: Event -> (Pair (List Case) (List Effect))
  (let [(key (keyOf ev.kind ev.norm))
        (one (if (stringEmpty? ev.unit) (list) (list ev.unit)))]
    (match (caseOf cases key)
      ((none)
        (let [(k (Case :key key :kind ev.kind :sig ev.sig :units one :attempts 1 :st "open" :fix "" :tried "" :at ev.at))]
          (pair (putCase cases k) (list (eff "doctor" k "" "")))))
      ((some found)
        (let [(k Case found)]
        (cond
          ((or (= k.st "open") (= k.st "code"))
            (if (or (stringEmpty? ev.unit) (listContains? k.units ev.unit)) (pair cases (list))
              (let [(k2 (with k :units (union k.units one)))]
                (pair (putCase cases k2) (list (eff "dedupe" k2 ev.unit ""))))))
          ((and (= k.st "healed") (and (= ev.kind "noMerge") (< (- ev.at k.at) (* cfg.noMergeMin 60000)))) (pair cases (list)))
          ((= k.st "healed")
            (if (>= k.attempts cfg.attempts)
              (let [(r (escalated (with k :units (union k.units one) :sig ev.sig) (str "signature back after " (stringFromInt64 k.attempts) " healed attempts")))]
                (pair (putCase cases (pairFirst r)) (pairSecond r)))
              (let [(k2 (with k :units (union k.units one) :sig ev.sig :attempts (+ k.attempts 1) :st "open" :fix ""))]
                (pair (putCase cases k2) (list (eff "doctor" k2 "" ""))))))
          (else (pair cases (list))))))))

fn dxErrors d: Dx -> (List String)
  (cond
    ((= d.cls "state")
      (cond
        ((not (listContains? (fixes) d.fix)) (list (str "fix " (if (stringEmpty? d.fix) "missing" d.fix) " is not one of " (stringJoin (fixes) " "))))
        ((and (= d.fix "clearStale") (or (stringEmpty? d.path) (stringEmpty? d.sha))) (list "clearStale needs :path and :sha"))
        ((and (= d.fix "killStage") (stringEmpty? d.stage)) (list "killStage needs :stage"))
        ((and (= d.fix "reseedHostOut") (stringEmpty? d.path)) (list "reseedHostOut needs :path, the scratch worktree"))
        (else (list))))
    ((= d.cls "code")
      (if (or (stringEmpty? d.todo) (listEmpty? d.owns)) (list "a code fix needs :do and :owns") (list)))
    (else (list (str "class " (if (stringEmpty? d.cls) "missing" d.cls) " is not state or code"))))

; (:m :ref LEON-SELF-HEAL :do "the doctor's answer: a state fix runs its enum op: requeue restarts the units from write, reseedHostOut, killStage and clearStale run and then resume them where they blocked (a merge block goes back to merging, the written branch kept) over the case units plus the units the answer names and the case is healed; a code fix files one unit HEAL-KEY with the answer's :do, :owns and gate (the failing unit's when the answer names none) and waits for it; a refused answer escalates at once with the reason")
fn onDx k: Case d: Dx -> (Pair Case (List Effect))
  (let [(errs (dxErrors d))
        (us (union k.units d.units))]
    (if (not (listEmpty? errs)) (escalated k (str (attemptText k) " doctor answer refused: " (stringJoin errs "; ")))
      (if (= d.cls "code")
        (let [(k2 (with k :units us :st "code" :fix (fixIdOf k.key) :tried (tried k (str (attemptText k) " code " (fixIdOf k.key) ": " d.todo))))]
          (pair k2 (list (with (eff "fileCode" k2 d.todo d.gate) :owns d.owns))))
        (let [(head (cond ((= d.fix "clearStale") (list (eff "clearStale" k d.path d.sha)))
                          ((= d.fix "killStage") (list (with (eff "killStage" k d.stage "") :units us)))
                          ((= d.fix "reseedHostOut") (list (eff "reseedHostOut" k d.path "")))
                          (else (list))))
              (k2 (with k :units us :st "healed" :fix d.fix :tried (tried k (str (attemptText k) " state " d.fix (if (stringEmpty? d.path) "" (str " " d.path)) (if (stringEmpty? d.why) "" (str ": " d.why))))))]
          (pair k2 (listAppend head (list (with (eff (if (= d.fix "requeue") "requeue" "resume") k2 "" "") :units us) (eff "healed" k2 d.fix d.why))))))))

; (:m :do "a doctor run that ended or timed out without an answer is an attempt: the next doctor starts while attempts last, else the case escalates")
fn onLost cfg: Cfg k: Case why: String -> (Pair Case (List Effect))
  (if (>= k.attempts cfg.attempts) (escalated k (str (attemptText k) " doctor " why))
    (let [(k2 (with k :attempts (+ k.attempts 1) :tried (tried k (str (attemptText k) " doctor " why))))]
      (pair k2 (list (eff "doctor" k2 "" "")))))

; (:m :do "an executed fix that failed (refused path, failed put) is never retried silently: the case escalates with what ran")
fn onRunFail k: Case why: String -> (Pair Case (List Effect))
  (escalated k (str "fix failed: " why))

fn onFixMerged k: Case -> (Pair Case (List Effect))
  (let [(k2 (with k :st "healed" :tried (tried k (str k.fix " merged"))))]
    (pair k2 (list (eff "requeue" k2 "" "") (eff "healed" k2 k.fix "fix unit merged"))))

fn onFixFailed k: Case st: String -> (Pair Case (List Effect))
  (escalated k (str k.fix " ended " st))

; (:m :ref LEON-SELF-HEAL :do "a clearStale target is removable only when it lies strictly under one of the roots (the store, the repo .asl/cache and .asl/run), names no .. segment, and its content hashes to the :sha the doctor read; empty means removable, else the reason")
fn staleWhy path: String sha: String actual: String roots: (List String) -> String
  (cond
    ((stringContains? (str "/" path "/") "/../") (str "path " path " has a .. segment"))
    ((not (listAny? (fn [(r String)] -> Bool (and (not (stringEmpty? r)) (stringStartsWith? path (str r "/")))) roots)) (str "path " path " is outside the store and the repo caches"))
    ((stringEmpty? actual) (str "path " path " is not a readable file"))
    ((!= actual sha) (str "path " path " content changed: sha " actual " not " sha))
    (else ""))

fn healDir dir: String -> String
  (str dir "/heal")

fn casePath dir: String key: String -> String
  (str (healDir dir) "/" key)

fn casesPath dir: String -> String
  (str dir "/heal.asn")

fn logPath dir: String -> String
  (str dir "/healLog.asn")

fn dxPath dir: String key: String -> String
  (str (casePath dir key) "/wt/dx.asn")

fn briefPath dir: String key: String -> String
  (str (casePath dir key) "/brief.asn")

fn renderCase k: Case -> String
  (str "(:case :key " (st/q k.key) " :kind " (st/q k.kind) " :sig " (st/q k.sig) " :units " (st/q (joinIds k.units)) " :attempts " (stringFromInt64 k.attempts)
       " :st " (st/q k.st) " :fix " (st/q k.fix) " :tried " (st/q k.tried) " :at " (stringFromInt64 k.at) ")")

fn parseCase raw: String -> (Result Case String)
  (match (st/rowFields raw "case")
    ((err e) (err e))
    ((ok fs) (ok (Case :key (st/textField fs "key") :kind (st/textField fs "kind") :sig (st/textField fs "sig") :units (splitIds (st/textField fs "units"))
                       :attempts (st/intField fs "attempts") :st (st/textField fs "st") :fix (st/textField fs "fix") :tried (st/textField fs "tried") :at (st/intField fs "at")))))

fn casesText cases: (List Case) -> String
  (stringJoin (map (fn [(k Case)] -> String (str (renderCase k) "\n")) cases) "")

; (:m :do "every row of heal.asn; a row that does not parse is an error, never a dropped case")
fn casesOf text: String -> (Result (List Case) String)
  (fold (fn [(acc (Result (List Case) String)) (l String)] -> (Result (List Case) String)
          (match acc
            ((err e) (err e))
            ((ok ks) (if (stringEmpty? (stringTrim l)) (ok ks)
                       (match (parseCase l) ((ok k) (ok (listAppend ks (list k)))) ((err e) (err (str "heal.asn row unreadable: " e))))))))
        (ok (list)) (stringLines text))

; (:m :do "the doctor's (:dx ...) row: the first line of the text that starts with (:dx; a list may be given as a comma string or an ASN string list")
fn dxOf text: String -> (Result Dx String)
  (match (listFind (fn [(l String)] -> Bool (stringStartsWith? (stringTrim l) "(:dx ")) (stringLines text))
    ((none) (err "no (:dx ...) row"))
    ((some row)
      (match (st/rowFields (stringTrim row) "dx")
        ((err e) (err (str "dx row unreadable: " e)))
        ((ok fs) (ok (Dx :key (st/textField fs "key") :cls (st/textField fs "class") :fix (st/textField fs "fix") :path (st/textField fs "path") :sha (st/textField fs "sha")
                         :stage (st/textField fs "stage") :units (splitIds (st/textField fs "units")) :todo (st/textField fs "do") :owns (splitIds (st/textField fs "owns"))
                         :gate (st/textField fs "gate") :why (st/textField fs "why")))))))

; (:m :ref LEON-SELF-HEAL :do "the doctor brief is one ASN form: the case, the paths to read by slice with the asl read forms, the closed fix enum and the exact answer row; the doctor never edits the repo, it answers")
fn briefText k: Case reads: (List (Pair String String)) dxFile: String -> String
  (str "(:doctor :key " (st/q k.key) " :kind " k.kind " :attempt " (stringFromInt64 k.attempts) " :units " (st/qList k.units) "\n"
       "  :sig " (st/q k.sig) "\n"
       "  :tried " (st/q k.tried) "\n"
       "  :read (" (stringJoin (map (fn [(p (Pair String String))] -> String (str "(:" (pairFirst p) " " (st/q (pairSecond p)) ")")) reads) " ") ")\n"
       "  :how \"read each path by slice with (:read :file P :start N :end M), search with (:query :text T :in data) and (:observe ...); edit nothing; decide whether the cause is env/state (a stale lock, cache entry or run, a lost stage, a unit needing a fresh start) or the code\"\n"
       "  :allowed ((:fix requeue) (:fix killStage :stage \"write|gates|review|admit|merge\") (:fix clearStale :path \"ABS\" :sha \"SHA256 of its content\") (:fix reseedHostOut :path \"ABS train scratch worktree\"))\n"
       "  :known ((:sig \"derivedFailed with no such file under asl/host/out (libaslrt.a)\" :read \"newest trains/UNIT/NNNNNN.out FAIL line, not the clipped journal verdict\" :cause env :fix reseedHostOut))\n"
       "  :answer (:file " (st/q dxFile) " :end \"end your reply with the same row\" :oneOf ((:dx :key " (st/q k.key) " :class state :fix requeue :units \"A,B\" :why \"...\") (:dx :key " (st/q k.key) " :class state :fix clearStale :path \"ABS\" :sha \"SHA256\" :why \"...\") (:dx :key " (st/q k.key) " :class state :fix killStage :stage \"merge\" :why \"...\") (:dx :key " (st/q k.key) " :class code :do \"what to change\" :owns \"path1,path2\" :gate \"command red now\" :why \"...\"))))\n")
