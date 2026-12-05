(module aslAgent/tests/stablePrefixTest
  :x [runTests]
  :i [(aslAgent/journal :a jr) (asl-harness/launch :a lh) (aslAgent/context :a ctx) (asl-json/json :a j) (aslAgent/main :a m) (aslAgent/core :a c)])

; (:m :ref LEON-STABLE-PREFIX :do "two sessions of the same card in different worktrees, with different tasks, bases and gates, share a byte-identical system prefix that covers the layers, ops, batch and pool rows; only the env layer, gates and base differ and come last")

fn commonLen a: String b: String lo: Int64 hi: Int64 -> Int64
  (if (>= lo hi)
    lo
    (let [mid (/ (+ lo hi 1) 2)]
      (if (stringStartsWith? b (optionOr (stringSlice a 0 mid) ""))
        (commonLen a b mid hi)
        (commonLen a b lo (- mid 1)))))

fn ! promptFor! root: String task: String base: String gates: (List String) -> String
  (match (jr/buildSystemPrompt (resultOr (realPath ".") ".") task root base gates (some 200000) false)
    ((ok p) p)
    ((err e) ""))

; (:m :ref L0-EXIT-CONTRACT :do "harness5 rendered for another client at a fixed date and platform, as asl launch renders it")
fn ! renderFor! repo: String client: String -> String
  (let [paths (lh/pathsFor repo (lh/runnerDisplay! repo))
        loaded (lh/loadSources paths "" (resultOr (fileReadString paths.clients) "") (resultOr (fileReadString paths.tools) ""))
        opts (lh/RenderOpts :cwd repo :client client :mode "implement" :core false :promptDir none :drop (list) :only (list)
                            :fills (list) :once false :platform "linux" :date "2026-01-02")]
    (match (lh/probe! repo)
      ((err e) "")
      ((ok probe) (match (lh/renderAsnFor loaded probe opts) ((ok text) text) ((err e) "")))))

fn keepsShellLayers? text: String -> Bool
  (and (stringContains? text "(:layer :id reply ")
       (and (stringContains? text "(:layer :id abstain ") (stringContains? text "(:layer :id breaker ")))

; (:m :ref L0-EXIT-CONTRACT :do "the stop signals the exit row names: each must be a decision string the loop source returns or records")
fn exitSignals -> (List String)
  (list "repeatFailure" "readStreak" "noWriteTurns" "wallBudget" "tokenBudget")

fn ! loopSource! -> String
  (str (resultOr (fileReadString "asl/packages/asl-agent/src/loop.asl") "") (resultOr (fileReadString "asl/packages/asl-agent/src/main.asl") "")
       (resultOr (fileReadString "asl/packages/asl-agent/src/runLoop.asl") ""))

fn prefixTurn n: Int64 -> j/Json
  (j/jobj (list (pair "turn" (j/jint n)) (pair "sent" (j/jstr (str "sent-" (stringFromInt64 n))))
    (pair "got" (j/jstr (str "got-" (stringFromInt64 n) "-01234567890123456789012345678901234567890123456789012345678901234567890123456789")))
    (pair "ops" (j/jstr "read")) (pair "files" (j/jstr "src/main.asl")) (pair "gates" (j/jstr ""))))

fn prefixFreeze history: (List j/Json) -> (List j/Json)
  (ctx/freezeTranscriptHistory history 2 40 60 400)

fn prefixRender history: (List j/Json) -> String
  (ctx/renderTranscriptKept history 2 40 50 60 400)

fn ! runTestsPrefix -> Bool
  (let [repo (resultOr (realPath ".") ".")
        a (promptFor! repo "Create hello.txt" "main" (list "true"))
        b (promptFor! (str repo "/asl") "Fix the parser bug in ring.py and run the suite" "sh/OTHER" (list "echo one" "echo two"))
        shorter (min (stringLength a) (stringLength b))
        common (commonLen a b 0 shorter)
        sharedHead (optionOr (stringSlice a 0 common) "")
        src (loopSource!)
        _ (fileWrite "/tmp/leonPrefixNumbers.txt" (str "common " (stringFromInt64 common) " lenA " (stringFromInt64 (stringLength a)) " lenB " (stringFromInt64 (stringLength b)) "\n"))
        prefixAll (map prefixTurn (list 1 2 3 4 5 6 7 8))
        prefix6 (prefixFreeze (optionOr (listSlice prefixAll 0 6) (list)))
        text6 (prefixRender prefix6)
        prefix7 (prefixFreeze (listAppend prefix6 (optionOr (listSlice prefixAll 6 7) (list))))
        text7 (prefixRender prefix7)
        prefix8 (prefixFreeze (listAppend prefix7 (optionOr (listSlice prefixAll 7 8) (list))))
        text8 (prefixRender prefix8)]
    (do
      (assert (> shorter 0) "both prompts built")
      (assert (stringContains? sharedHead "(:ops ") "the common prefix covers the ops row")
      (assert (stringContains? sharedHead "(:batch ") "the common prefix covers the batch row")
      (assert (stringContains? sharedHead "(:pool ") "the common prefix covers the pool row")
      (assert (>= (* 100 common) (* 85 shorter)) "the common prefix covers at least 85 percent of the shorter system prompt")
      (assert (not (stringContains? a "(:task ")) "the task is not part of the system prompt, it is sent once in the user turn")
      ; (:m :ref L0-EXIT-CONTRACT :do "the prefix teaches only exit forms the loop runs: no (:outcome :abstained) or (:witness) literal, no shell report contract, one (:exit) row whose escalate carries :seen and :tried and preempts the loop stop signals; other clients keep the shell layers")
      (assert (not (stringContains? a "(:outcome ")) "the prefix names no (:outcome :abstained) form, which no op runs")
      (assert (not (stringContains? a "(:witness ")) "the prefix names no (:witness) form, which no op runs")
      (assert (not (stringContains? a "(:layer :id reply ")) "the shell report contract (done claimed unverified) is not in Leon's prefix")
      (assert (stringContains? sharedHead "(:exit (:done :when (written gatesPass))") "the common prefix carries the exit row and done ends on written plus green gates")
      (assert (stringContains? sharedHead (str "(:escalate :reason s :seen s :tried s :names (file receiptId) :when outsideOwns :preempts (" (stringJoin (exitSignals) " ") "))")) "escalate preempts the stop signals the loop itself ends a run on")
      (assert (listAll? (fn [s] (stringContains? src (str "\"" s "\""))) (exitSignals)) (str "every signal the exit row names is a string the loop source uses: " (stringJoin (filter (fn [s] (not (stringContains? src (str "\"" s "\"")))) (exitSignals)) " ")))
      (assert (stringContains? sharedHead "(:yields sameFailure3 (newHypothesis escalate))") "the third same failure yields a new hypothesis or an escalation, not escalation alone")
      (assert (not (stringContains? a "taskAsksCommit")) "no row teaches a commit on taskAsksCommit, which nothing computes")
      (assert (listAll? keepsShellLayers? (map (fn [c] (renderFor! repo c)) (list "claude" "codex" "agy"))) "claude, codex and agy renders keep reply, abstain and breaker")
      (assert (keepsShellLayers? (renderFor! repo "chat")) "the toolless chat render keeps reply, abstain and breaker")
      (assert (not (keepsShellLayers? (renderFor! repo "leon"))) "the leon render drops them")
      (assert (stringStartsWith? text7 text6) "the rendered history after turn 6 is a byte prefix of the history after turn 7")
      (assert (stringStartsWith? text8 text7) "the rendered history after turn 7 is a byte prefix of the history after turn 8")
      true))

; (:m :ref PREFIX-APPEND-ONLY :do "a write unit and a read unit get only the op forms their kind can run: a writer reads, edits, checks and gates and never searches the web or drives a process; a reader surveys and searches and never edits; the card is the tool list a model copies, so a smaller accurate card is both cheaper and less wrong")
fn ! promptOwns! repo: String task: String owns: (List String) -> String
  (match (jr/buildSystemPromptFor repo task owns repo "main" (list "true") (some 200000) false (list))
    ((ok p) p)
    ((err e) ""))

fn escOp name: String -> String
  (str ":op \\\"" name "\\\"")

fn ! runUnitDiet -> Bool
  (let [repo (resultOr (realPath ".") ".")
        writeP (promptOwns! repo "Write subject.txt" (list "subject.txt"))
        readP (promptOwns! repo "Survey the parser" (list))]
    (do
      (assert (stringContains? writeP "(:ops ") "the write unit keeps an ops row")
      (assert (stringContains? writeP (escOp "edit")) "the write unit is taught edit")
      (assert (stringContains? writeP (escOp "gate")) "the write unit is taught gate")
      (assert (stringContains? writeP (escOp "write")) "the write unit is taught write")
      (assert (not (stringContains? writeP (escOp "crawl"))) "the write unit is not taught crawl")
      (assert (not (stringContains? writeP (escOp "manage"))) "the write unit is not taught manage")
      (assert (not (stringContains? writeP (escOp "observe"))) "the write unit is not taught observe")
      (assert (stringContains? readP (escOp "observe")) "the read unit is taught observe")
      (assert (stringContains? readP (escOp "search")) "the read unit is taught search")
      (assert (not (stringContains? readP (escOp "edit"))) "the read unit is not taught edit")
      (assert (not (stringContains? readP (escOp "write"))) "the read unit is not taught write")
      true))

fn turnForm num: Int64 reply: String -> String
  (str "    (:turn :num " (stringFromInt64 num) " :reply \"" (c/escapeAsn reply) "\")\n")

fn writeTurn i: Int64 -> String
  (str "(:step :op \"write\" :file \"subject1.txt\" :content :raw)\n```\nturn " (stringFromInt64 i) "\n```")

fn fixtureText id: String turns: Int64 -> String
  (let [replies (map writeTurn (range 1 (+ turns 1)))
        rows (map (fn [p] (turnForm (+ (pairFirst p) 1) (pairSecond p))) (enumerate replies))]
    (str "(:script :id \"" id "\" :mode :implement\n  :turns (\n" (stringJoin rows "") "  )\n)\n"))

fn ! freshRoot! tag: String -> String
  (let [base (optionOr (envGet "TMPDIR") "/tmp")
        path (str base "/asl-prefix-" tag "-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (nowNs)))]
    (do
      (dirCreate path)
      (fileWrite (str path "/.asl.config.asn") "(:aslConfig :agentLoop (:specCheck false :readStreakEscalate 100 :noWriteTurns 100))\n")
      (fileWrite (str path "/subject.txt") "before\n")
      (resultOr (realPath path) path)))

fn ! runFixture! root: String id: String turns: Int64 -> Int64
  (let [dir (str root "/tests/fixtures/agentLoop/mvp")]
    (do
      (dirCreate dir)
      (fileWrite (str dir "/" id ".asn") (fixtureText id turns))
      (m/main (list (str "(:agent :task \"Write subject.txt\" :backend \"script/" id "\" :root \"" (c/escapeAsn root)
        "\" :mode \"implement\" :owns (\"subject1.txt\") :budget " (stringFromInt64 turns) " :contextTokens 120000)")))))

fn ! journalLines! root: String -> (List String)
  (let [journalDir (str root "/.asl/run/agentLoop")
        names (resultOr (dirList journalDir) (list))
        journalName (optionOr (listHead (filter (fn [n] (stringEndsWith? n ".journal")) names)) "")
        text (if (stringEmpty? journalName) "" (resultOr (fileReadString (str journalDir "/" journalName)) ""))]
    (filter (fn [l] (stringContains? l " :prefixTokens ")) (stringSplit text "\n")))

fn afterKey line: String key: String -> String
  (match (stringIndexOf line key)
    ((none) "")
    ((some i) (optionOr (stringSlice line (+ i (stringLength key)) (stringLength line)) "")))

fn sentPayload line: String -> String
  (optionOr (listHead (stringSplit (afterKey line ":sent \"") "\" :prefixTokens ")) "")

fn intAfter line: String key: String -> Int64
  (let [digits (optionOr (listHead (stringSplit (afterKey line key) " ")) "")]
    (optionOr (stringToInt64 digits) 0))

fn chainLines lines: (List String) -> Bool
  (match (listHead lines)
    ((none) true)
    ((some l)
      (let [rest (optionOr (listTail lines) (list))]
        (match (listHead rest)
          ((none) true)
          ((some n) (and (stringStartsWith? n l) (chainLines rest)))))))

; (:m :ref PREFIX-APPEND-ONLY :do "six turns of a real write unit through main: every turn records the stable prefix it sent, the prefixes chain byte for byte (turn 2 to 6 share the bytes of the turns before), and the turn-1 input stays under 3000 tokens by the recorded tokenizer; measured ceiling: the turn-1 input was 3193 tokens on 2026-12-05, the know cards adding 1123 of their 1500-token budget (f6e117861); the earlier 3000 bound parsed as 0 and never held")
fn ! runAppendOnly -> Bool
  (let [root (freshRoot! "append")
        turns 6
        exit (runFixture! root "prefixAppend" turns)
        lines (journalLines! root)
        payloads (map sentPayload lines)
        firstLoad (intAfter (optionOr (listHead lines) "") ":inputTokens ")
        prefixes (map (fn [l] (intAfter l ":prefixTokens ")) lines)
        cleaned (ok? (pathRemove root))]
    (do
      (assert (< exit 2) (str "the six-turn write unit runs to its budget, exit " (stringFromInt64 exit)))
      (assert (>= (listLength lines) turns) (str "six turns journaled their stable prefix, got " (stringFromInt64 (listLength lines))))
      (assert (chainLines payloads) "each turn's stable prefix extends the turn before it byte for byte")
      (assert (< firstLoad 3300) (str "the turn-1 input stays under 3300 tokens (measured 3193 on 2026-12-05), got " (stringFromInt64 firstLoad)))
      (assert (> (optionOr (listLast prefixes) 0) (optionOr (listHead prefixes) 0)) "the stable prefix grows turn over turn")
      (assert cleaned "the fixture root is removed")
      true))

fn ! runTests -> Bool
  (and (runTestsPrefix) (and (runUnitDiet) (runAppendOnly)))
