(module aslAgent/readPolicy
  :x [ReadPolicy readFloor readPolicyIn readPolicyFor! readCount readAction hintText planText intendedEdit journalReads journalIntent journalLastGate checkpointForm noopReceipt]
  :i [(aslAgent/core :a c) (aslAgent/agentConfig :a ac)])

; (:m :ref READSTREAK-POLICY :do "the one place that decides what a run does after turns that read and wrote nothing: hint at hintAt, ask for the intended edit at planAt, stop with a checkpoint at stopAt; refusedAt and notFoundAt bound turns that tried a write or read a missing file; every number is an :agentLoop row, scaled by the unit kind")
schema ReadPolicy
  (:f hintAt Int64) (:f planAt Int64) (:f stopAt Int64) (:f refusedAt Int64) (:f notFoundAt Int64) (:f scale Int64)

; (:m :ref READSTREAK-POLICY :do "the fallback for a run root whose config lacks a row, with no kind scaling; readPolicyTest keeps it equal to the rows of the workspace .asl.config.asn, so the config stays the source of the numbers")
fn readFloor -> ReadPolicy
  (ReadPolicy :hintAt 6 :planAt 9 :stopAt 12 :refusedAt 12 :notFoundAt 2 :scale 1)

fn floorScaleText -> String
  ""

; (:m :ref READSTREAK-POLICY :do "a row outside its range reads as absent and the floor stands, as the workspaceConfig contract says for a bad value")
fn rowInt text: String key: String hi: Int64 floor: Int64 -> Int64
  (match (ac/agentLoopValue text key)
    ((some v) (match (ac/positiveInt v)
      ((some n) (if (<= n hi) n floor))
      ((none) floor)))
    ((none) floor))

fn scaleLookup words: (List String) kind: String -> (Option Int64)
  (cond
    ((< (listLength words) 2) none)
    ((= (optionOr (listGet words 0) "") kind) (ac/positiveInt (optionOr (listGet words 1) "")))
    (else (scaleLookup (listDrop words 2) kind)))

; (:m :ref READSTREAK-POLICY :do "read-heavy kinds (scout, review, audit, research) earn a multiple of the budget; the kind is the session's mode, else its intent, looked up in the :readKindScale row")
fn kindScale text: String mode: String intent: String -> Int64
  (let [table (stringSplit (optionOr (ac/agentLoopValue text ":readKindScale") (floorScaleText)) " ")
        n (match (scaleLookup table mode) ((some k) k) ((none) (optionOr (scaleLookup table intent) 1)))]
    (if (<= n 20) n 1))

fn readPolicyIn text: String mode: String intent: String -> ReadPolicy
  (let [f (readFloor)
        k (kindScale text mode intent)
        stop (* k (rowInt text ":readStreakEscalate" 200 f.stopAt))
        plan (max 1 (min (- stop 1) (* k (rowInt text ":readPlanAt" 200 f.planAt))))
        hint (max 1 (min (- plan 1) (* k (rowInt text ":readStreakNudge" 200 f.hintAt))))]
    (ReadPolicy :hintAt hint :planAt plan :stopAt stop
      :refusedAt (rowInt text ":stalledTurnCap" 200 f.refusedAt)
      :notFoundAt (rowInt text ":readNotFoundTurns" 200 f.notFoundAt)
      :scale k))

fn ! readPolicyFor! root: String mode: String intent: String -> ReadPolicy
  (readPolicyIn (ac/configText! root) mode intent)

; (:m :ref READSTREAK-POLICY :do "the turns without a write the ladder counts: the longer of the read-only tail and, while a declared gate is red, the read streak")
fn readCount readOnlyN: Int64 redGate: Bool readStreak: Int64 -> Int64
  (if redGate (max readOnlyN readStreak) readOnlyN)

; (:m :ref READSTREAK-POLICY :do "hint and plan fire once, on the turn whose count first reaches them (prev below, n at or above); stop fires at the count and after")
fn readAction p: ReadPolicy prev: Int64 n: Int64 -> String
  (cond
    ((>= n p.stopAt) "stop")
    ((and (< prev p.planAt) (>= n p.planAt)) "plan")
    ((and (< prev p.hintAt) (>= n p.hintAt)) "hint")
    (else ""))

fn quoteAsn s: String -> String
  (str "\"" (c/escapeAsn s) "\"")

fn hintText owns: (List String) n: Int64 p: ReadPolicy -> String
  (str "(:nudge :readOnly " (stringFromInt64 n) " :cap " (stringFromInt64 p.stopAt) " :owns (" (c/joinSep (map quoteAsn owns) " ")
       ") :do \"" (stringFromInt64 n) " turns only read; the reads above hold what the task needs; the next reply edits one owned file with (:edit), then the gates run; the run stops at " (stringFromInt64 p.stopAt) " read-only turns\")")

; (:m :ref READSTREAK-POLICY :do "the plan rung: the model names the edit it will make as a note step, which the journal keeps as the run's intent for a checkpoint or a no-op receipt")
fn planText n: Int64 p: ReadPolicy -> String
  (str "(:nudge :plan " (stringFromInt64 n) " :cap " (stringFromInt64 p.stopAt)
       " :do \"state the edit you will make as (:step :op note :text \\\"intend: FILE: what changes\\\") in this reply, with the edit itself if you can; the run stops at " (stringFromInt64 p.stopAt) " read-only turns\")")

; (:m :ref READSTREAK-POLICY :do "the text after intend: of the first note step that states one, else empty")
fn intendedEdit ops: (List (Pair String String)) -> String
  (match (listHead (filter (fn [o] (and (= (pairFirst o) "note") (stringStartsWith? (pairSecond o) "intend:"))) ops))
    ((some o) (let [rest (c/sliceOf (pairSecond o) 7 (stringLength (pairSecond o)))]
      (if (stringStartsWith? rest " ") (c/sliceOf rest 1 (stringLength rest)) rest)))
    ((none) ""))

fn fieldAfter line: String key: String -> String
  (match (stringIndexOf line key)
    ((some at)
      (let [rest (c/sliceOf line (+ at (stringLength key)) (stringLength line))]
        (match (stringIndexOf rest "\"")
          ((some end) (c/sliceOf rest 0 end))
          ((none) ""))))
    ((none) ""))

fn distinctOf xs: (List String) acc: (List String) -> (List String)
  (cond
    ((listEmpty? xs) acc)
    ((or (stringEmpty? (c/firstOf xs)) (listContains? acc (c/firstOf xs))) (distinctOf (listDrop xs 1) acc))
    (else (distinctOf (listDrop xs 1) (listAppend acc (list (c/firstOf xs))))))

; (:m :ref READSTREAK-POLICY :do "the files the run read successfully, newest last, from the journal's one-row-per-op log, so a checkpoint names what need not be read again")
fn journalReads journal: String -> (List String)
  (distinctOf
    (map (fn [l] (fieldAfter l " :file \""))
      (filter (fn [l] (and (stringStartsWith? l "(:op ")
                        (and (stringContains? l " :status ok")
                          (or (stringContains? l " :name \"read\"") (or (stringContains? l " :name \"outline\"") (stringContains? l " :name \"query\""))))))
        (stringSplit journal "\n")))
    (list))

fn journalIntent journal: String -> String
  (optionOr (listHead (listReverse (filter (fn [t] (not (stringEmpty? t)))
    (map (fn [l] (fieldAfter l " :signal :readIntent :text \""))
      (filter (fn [l] (stringContains? l " :signal :readIntent ")) (stringSplit journal "\n")))))) "")

; (:m :ref LEON-READSTREAK-PIN :do "the last red gate row of the journal: the checkpoint's intent when the model never stated one, so a retry sees which gate was red (FABLE-ECO-02 stopped with :intent empty and the retry re-read everything)")
fn journalLastGate journal: String -> String
  (optionOr (listHead (listReverse (filter (fn [l] (and (stringStartsWith? l "(:gate :cmd ") (not (stringContains? l " :exit 0)")))) (stringSplit journal "\n")))) "")

; (:m :ref READSTREAK-POLICY :do "what a stopped or no-op session hands the next one: the files already read and the edit it meant to make, so the next brief starts from the edit and not from the reads")
fn checkpointForm journal: String -> String
  (let [intent (journalIntent journal)]
    (str "(:read (" (c/joinSep (map quoteAsn (journalReads journal)) " ") ") :intent "
      (quoteAsn (if (stringEmpty? intent) (journalLastGate journal) intent)) ")"))

fn noopReceipt journal: String turn: Int64 last: String -> String
  (str "ERR_AGENT_NOOP: (:noop :turn " (stringFromInt64 turn) " :read (" (c/joinSep (map quoteAsn (journalReads journal)) " ")
       ") :intent " (quoteAsn (journalIntent journal)) " :last " (quoteAsn last) ")")
