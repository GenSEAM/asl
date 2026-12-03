(module aslAgent/tests/prefixCacheWireTest
  :x [runTests]
  :i [(aslAgent/providers :a pv) (asl-json/json :a j)])

; (:m :ref PREFIX-APPEND-ONLY :do "the wire a turn sends has a stable penultimate message: profileMessagesStable puts one text block per line of the stable task+transcript text in the first user message and the turn's own tail in the second, so the gateway's breakpoint on the penultimate message lands on bytes the next turn keeps, and Anthropic reads the prefix it wrote instead of writing the whole prompt again")
fn emit v: j/Json -> String
  (j/jsonEmit v)

fn emitBlocks text: String -> String
  (emit (j/jarr (pv/blockLines text)))

fn occurrences hay: String needle: String -> Int64
  (- (listLength (stringSplit hay needle)) 1)

; (:m :ref PREFIX-APPEND-ONLY :do "reference texts for a six-turn write unit: the stable part is Task plus the transcript and only appends one turn line per turn, the tail is the per-turn instruction")
fn turnLine n: Int64 -> String
  (str "(:turn " (stringFromInt64 n) " :sent \"read subject\" :got \"(:receipt :op \\\"read\\\" :status :ok)\")")

fn stableAt n: Int64 -> String
  (if (<= n 0)
    "Task: Write subject.txt"
    (str "Task: Write subject.txt\n"
      (stringJoin (map turnLine (range 1 (+ n 1))) "\n")))

fn tailAt n: Int64 -> String
  (str "Reply with ASN forms only; the next form is a (:step :op ...).")

fn ! testShapes -> Bool
  (let [stable (stableAt 3)
        tail (tailAt 3)
        user (str stable "\n\n" tail)
        msgs (pv/profileMessagesStable "SYS" stable user "")
        text (emit (j/jarr msgs))
        stableMsg (emit (optionOr (listGet msgs 1) (j/jnull)))
        tailMsg (emit (optionOr (listGet msgs 2) (j/jnull)))
        userCount (occurrences text "\"role\":\"user\"")]
    (do
      (assert (= (listLength msgs) 3) (str "system, stable user and tail user: got " (stringFromInt64 (listLength msgs))))
      (assert (= userCount 2) (str "the turn has two user messages: the stable one and the tail, got " (stringFromInt64 userCount)))
      (assert (stringContains? stableMsg "\"content\":[{") "the stable message content is a block array")
      (assert (= (occurrences stableMsg "\"type\":\"text\"") 4) (str "one block per stable line (Task plus three turns), got " (stringFromInt64 (occurrences stableMsg "\"type\":\"text\""))))
      (assert (stringContains? stableMsg "\"text\":\"Task: Write subject.txt\"") "the first block is the task, sent once")
      (assert (stringContains? stableMsg ":turn 3 ") "the last block is the newest turn")
      (assert (not (stringContains? stableMsg "Reply with ASN forms only")) "the tail is not part of the stable blocks")
      (assert (stringContains? tailMsg "Reply with ASN forms only") "the tail rides the second user message")
      true))

; (:m :ref PREFIX-APPEND-ONLY :do "the block list of turn N is a byte prefix of the block list of turn N+1, which is the condition the cache lookback needs: the gateway marks the last stable block and the next turn finds the entry one block back")
fn ! testAppendOnly -> Bool
  (let [b6 (emitBlocks (stableAt 6))
        b7 (emitBlocks (stableAt 7))
        head6 (optionOr (stringSlice b6 0 (- (stringLength b6) 1)) b6)]
    (do
      (assert (> (stringLength b6) 2) "the block list is non-empty")
      (assert (stringStartsWith? b7 head6) "turn 7's blocks keep every block turn 6 sent, byte for byte")
      true))

fn ! testTailOnlyDiffers -> Bool
  (let [stable (stableAt 5)
        a (pv/profileMessagesStable "SYS" stable (str stable "\n\nstep A") "")
        b (pv/profileMessagesStable "SYS" stable (str stable "\n\nstep B") "")
        firstA (optionOr (listHead a) (j/jnull))
        firstB (optionOr (listHead b) (j/jnull))
        secondA (optionOr (listGet a 1) (j/jnull))
        secondB (optionOr (listGet b 1) (j/jnull))]
    (do
      (assert (= (emit firstA) (emit firstB)) "a changed tail leaves the system message identical")
      (assert (= (emit secondA) (emit secondB)) "a changed tail leaves the stable user message identical")
      true))

fn ! testPrefillKept -> Bool
  (let [stable (stableAt 2)
        msgs (pv/profileMessagesStable "SYS" stable (str stable "\n\ntail") "(:step")]
    (do
      (assert (= (listLength msgs) 4) (str "system, stable, tail and prefill: got " (stringFromInt64 (listLength msgs))))
      (assert (stringContains? (emit (j/jarr msgs)) "\"role\":\"assistant\"") "the prefill still trails the turn")
      true))

fn ! testFallback -> Bool
  (let [msgs (pv/profileMessagesStable "SYS" "" "the whole text" "")]
    (do
      (assert (= (listLength msgs) 2) "no stable prefix keeps the single user message")
      (assert (stringContains? (emit (j/jarr msgs)) "\"content\":\"the whole text\"") "the whole text is still sent")
      true))

; (:m :ref CACHE-TELEMETRY-ANTHROPIC :do "an anthropic-shaped gateway reply carries cached tokens and the cache write at the top level of usage; the reader records them so the journal and the cacheBreak row see opus's real numbers")
fn anthropicReply -> String
  "{\"model\":\"anClaudeOpus55\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"(:step)\"},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":41647,\"completion_tokens\":120,\"cached_tokens\":7122,\"cache_creation_tokens\":34521}}"

fn usageField fields: (List (Pair String j/Json)) key: String -> Int64
  (match (listHead (filter (fn [p] (= (pairFirst p) key)) fields))
    ((some p) (match (pairSecond p) ((j/jint n) n) (_ 0)))
    ((none) 0))

fn usageInt meta: pv/TurnMeta key: String -> Int64
  (match meta.usage
    ((some fields) (usageField fields key))
    ((none) 0))

fn ! testAnthropicTelemetry -> Bool
  (let [meta (pairSecond (pv/readJsonReply (anthropicReply)))]
    (do
      (assert (= (usageInt meta "cachedTokens") 7122) (str "top-level cached_tokens is read as cached, got " (stringFromInt64 (usageInt meta "cachedTokens"))))
      (assert (= (usageInt meta "cacheWriteTokens") 34521) (str "cache_creation_tokens is read as the cache write, got " (stringFromInt64 (usageInt meta "cacheWriteTokens"))))
      (assert (= (usageInt meta "inputTokens") 41647) "the total input is unchanged")
      true))

fn ! testDetailsPreferred -> Bool
  (let [body "{\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"ok\"}}],\"usage\":{\"prompt_tokens\":100,\"completion_tokens\":5,\"cached_tokens\":1,\"prompt_tokens_details\":{\"cached_tokens\":80}}}"
        meta (pairSecond (pv/readJsonReply body))]
    (do
      (assert (= (usageInt meta "cachedTokens") 80) "prompt_tokens_details still wins when it is present")
      (assert (= (usageInt meta "cacheWriteTokens") 0) "a provider that writes no cache records zero writes")
      true))

fn ! runTests -> Bool
  (do
    (assert (testShapes) "the wire shapes the stable blocks and the tail apart")
    (assert (testAppendOnly) "the stable block list appends")
    (assert (testTailOnlyDiffers) "a new tail never moves the stable message")
    (assert (testPrefillKept) "the prefill still trails")
    (assert (testFallback) "an unsplit text keeps the old message")
    (assert (testAnthropicTelemetry) "anthropic usage is read at the top level")
    (assert (testDetailsPreferred) "prompt_tokens_details is preferred when present")
    true)
