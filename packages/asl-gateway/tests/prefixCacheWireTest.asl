(module aslGateway/tests/prefixCacheWireTest
  :x [runTests]
  :i [(chat :a ch)
      (config :a cfg)
      (wire :a w)
      (pyText :a pt)
      (asl-json/json :a j)])

; (:m :ref LEON-PREFIX-CACHE-20261026 :do "offline fixtures for the provider cache hints: cache_control breakpoints for Anthropic, cachedContent for Gemini, prompt_cache_key for declared OpenAI-compatible providers, and the cache-write count in the usage receipt")

fn get v: j/Json k: String -> j/Json
  (optionOr (pt/jget v k) (j/jnull))

fn items v: j/Json -> (List j/Json)
  (match v ((j/jarr xs) xs) (_ (list)))

fn msg role: String content: String -> j/Json
  (j/jobj (list (pair "role" (j/jstr role)) (pair "content" (j/jstr content))))

fn tool -> j/Json
  (j/jobj (list (pair "type" (j/jstr "function"))
                (pair "function" (j/jobj (list (pair "name" (j/jstr "add")) (pair "parameters" (j/jobj (list))))))))

fn turnBody extra: (List j/Json) -> j/Json
  (j/jobj (list (pair "messages" (j/jarr (listAppend (list (msg "system" "You are a bot.") (msg "user" "Task: sum")) extra)))
                (pair "tools" (j/jarr (list (tool))))))

fn dump v: j/Json -> String
  (pt/jsonDumps v -1)

fn hasMark v: j/Json -> Bool
  (match (pt/jget v "cache_control") ((some _) true) ((none) false))

fn turn1 -> j/Json
  (turnBody (list (msg "assistant" "read a") (msg "user" "result a")))

fn turn2 -> j/Json
  (turnBody (list (msg "assistant" "read a") (msg "user" "result a") (msg "assistant" "read b") (msg "user" "result b")))

fn hinted src: j/Json -> j/Json
  (ch/cacheHints "anthropic" "anthropic" none src (ch/anthropicBody src "claude-haiku-5-5"))

fn testAnthropicBreakpoints -> Bool
  (let [(up (hinted (turn1)))
        (sysBlocks (items (get up "system")))
        (msgs (items (get up "messages")))
        (n (listLength msgs))]
    (do
      (assert (hasMark (optionOr (listGet sysBlocks 0) (j/jnull))) "system carries a cache_control breakpoint")
      (assert (hasMark (optionOr (listLast (items (get up "tools"))) (j/jnull))) "the last tool carries a cache_control breakpoint")
      (assert (hasMark (optionOr (listGet (items (get (optionOr (listGet msgs (- n 2)) (j/jnull)) "content")) 0) (j/jnull))) "the message before the last user message carries the prefix breakpoint")
      (assert (hasMark (optionOr (listGet (items (get (optionOr (listGet msgs (- n 1)) (j/jnull)) "content")) 0) (j/jnull))) "the final message carries the rolling breakpoint")
      (assert (= (markCount up) (- (listLength (stringSplit (dump up) "1h")) 1)) "every mark carries ttl 1h")
      true))

fn testAnthropicSystemAndToolsStable -> Bool
  (let [(a (hinted (turn1)))
        (b (hinted (turn2)))]
    (do
      (assert (= (dump (get a "system")) (dump (get b "system"))) "system bytes are identical across consecutive turns")
      (assert (= (dump (get a "tools")) (dump (get b "tools"))) "tools bytes are identical across consecutive turns")
      true))

fn ! tableWith! -> (Option cfg/GatewayTable)
  (match (cfg/gatewayConfigParse! "(:gateway :v 2 :providers ((:provider :id openai :kind openai :base \"http://127.0.0.1:1\" :promptCacheKey true) (:provider :id deepseek :kind openai :base \"http://127.0.0.1:1\")) :models ((:model :id m :provider openai :name \"x\")) :profiles ((:profile :id default :routes ((:intent any :chain (m))))) :uses ((:use :for default :profile default)))" "prefixCacheCfg" ".asl/mem/calibration/index.asn")
    ((ok t) (some t))
    ((err _) none))

fn testOpenAiKey -> Bool
  (let [(src (turn1))
        (srcNext (turn2))
        (oa (ch/cacheHints "chat" "openai" (tableWith!) src src))
        (oaNext (ch/cacheHints "chat" "openai" (tableWith!) srcNext srcNext))
        (ds (ch/cacheHints "chat" "deepseek" (tableWith!) src src))]
    (do
      (assert (some? (tableWith!)) "fixture config parses")
      (assert (match (pt/jget oa "prompt_cache_key") ((some (j/jstr k)) (stringStartsWith? k "asl-")) (_ false)) "a provider with :promptCacheKey true gets prompt_cache_key")
      (assert (= (dump (get oa "prompt_cache_key")) (dump (get oaNext "prompt_cache_key"))) "the key is the same on consecutive turns of one run")
      (assert (match (pt/jget ds "prompt_cache_key") ((none) true) (_ false)) "a provider without :promptCacheKey gets no prompt_cache_key")
      (assert (= (dump ds) (dump src)) "a provider without :promptCacheKey body is byte-identical to the input")
      true))

fn testGeminiCachedContent -> Bool
  (let [(src (pt/jset (turn1) "cached_content" (j/jstr "cachedContents/abc")))
        (up (ch/cacheHints "gemini" "google" none src (ch/anthropicBody src "m")))
        (plain (ch/cacheHints "gemini" "google" none (turn1) (ch/anthropicBody (turn1) "m")))]
    (do
      (assert (= (dump (get up "cachedContent")) "\"cachedContents/abc\"") "a named cache is passed as cachedContent")
      (assert (match (pt/jget plain "cachedContent") ((none) true) (_ false)) "no cachedContent without a named cache")
      true))

fn testUsageReceipt -> Bool
  (let [(anth (optionOr (ch/anthropicToChat "{\"content\":[{\"type\":\"text\",\"text\":\"x\"}],\"stop_reason\":\"end_turn\",\"usage\":{\"input_tokens\":10,\"output_tokens\":20,\"cache_read_input_tokens\":5,\"cache_creation_input_tokens\":3}}") ""))
        (deep "{\"usage\":{\"prompt_tokens\":100,\"completion_tokens\":7,\"prompt_cache_hit_tokens\":64}}")]
    (do
      (assert (= (w/chatReplyUsageStr anth) (some "(:input 18 :cached 5 :cacheWrite 3 :output 20)")) "the usage receipt records cache read and cache write separately")
      (assert (= (w/chatReplyUsageStr deep) (some "(:input 100 :cached 64 :output 7)")) "DeepSeek prompt_cache_hit_tokens is recorded as cached")
      true))

fn marked text: String -> j/Json
  (j/jarr (list (j/jobj (list (pair "type" (j/jstr "text")) (pair "text" (j/jstr text)) (pair "cache_control" (j/jobj (list (pair "type" (j/jstr "ephemeral")))))))))

fn markCount v: j/Json -> Int64
  (- (listLength (stringSplit (dump v) "cache_control")) 1)

fn testClientMarksRespected -> Bool
  (let [(src (j/jobj (list (pair "messages" (j/jarr (list
               (msg "system" "sys")
               (j/jobj (list (pair "role" (j/jstr "user")) (pair "content" (marked "one"))))
               (msg "assistant" "a")
               (j/jobj (list (pair "role" (j/jstr "user")) (pair "content" (marked "two"))))
               (msg "assistant" "b")
               (j/jobj (list (pair "role" (j/jstr "user")) (pair "content" (marked "three"))))
               (msg "user" "final"))))
             (pair "tools" (j/jarr (list (tool)))))))
        (up (hinted src))]
    (do
      (assert (= (markCount (ch/anthropicBody src "m")) 3) "the client body carries 3 marks")
      (assert (<= (markCount up) 4) (str "marks after hints stay within 4, got " (stringFromInt64 (markCount up))))
      (assert (hasMark (optionOr (listLast (items (get up "tools"))) (j/jnull))) "the remaining room goes to the last tool first")
      true))

fn testUnmarkableBlockSkipped -> Bool
  (let [(content (j/jarr (list (j/jobj (list (pair "type" (j/jstr "tool_use")) (pair "id" (j/jstr "x")))))))
        (up (ch/anthropicCacheHints (j/jobj (list (pair "messages" (j/jarr (list (j/jobj (list (pair "role" (j/jstr "assistant")) (pair "content" content))) (msg "user" "final"))))))))]
    (do
      (assert (= (markCount up) 1) "only the final text message is marked, a tool_use block never is")
      true))

fn oneMsgBody text: String -> j/Json
  (j/jobj (list (pair "messages" (j/jarr (list (msg "system" "sys") (msg "user" text))))))

fn testSingleLongMessageMarked -> Bool
  (let [(long (stringRepeat "context line. " 2000))
        (up (hinted (oneMsgBody long)))
        (msgs (items (get up "messages")))
        (short (hinted (oneMsgBody "hi")))]
    (do
      (assert (= (listLength msgs) 1) "one message stays one message")
      (assert (hasMark (optionOr (listGet (items (get (optionOr (listGet msgs 0) (j/jnull)) "content")) 0) (j/jnull))) "a long single user message carries a breakpoint")
      (assert (hasMark (optionOr (listGet (items (get up "system")) 0) (j/jnull))) "system keeps its breakpoint")
      (assert (= (markCount short) 1) "a short single message is not marked (only system)")
      true))

fn textOfBlock b: j/Json -> String
  (match (pt/jget b "text") ((some (j/jstr s)) s) (_ ""))

fn textOfMsg m: j/Json -> String
  (match (pt/jget m "content")
    ((some (j/jstr s)) s)
    ((some (j/jarr bs)) (stringJoin (map textOfBlock bs) ""))
    (_ ""))

; (:m :do "rolling prefix: the message the previous turn marked last sits at the same index with the same text in the next turn, and the next turn marks its penultimate message, so the previous write is always a lookup target")
fn testRollingPrefixStable -> Bool
  (let [(a (hinted (turn1)))
        (b (hinted (turn2)))
        (ma (items (get a "messages")))
        (mb (items (get b "messages")))
        (last1 (- (listLength ma) 1))]
    (do
      (assert (= (textOfMsg (optionOr (listGet ma last1) (j/jnull))) (textOfMsg (optionOr (listGet mb last1) (j/jnull)))) "turn 1's marked last message is byte-stable inside turn 2's prefix")
      (assert (hasMark (optionOr (listGet (items (get (optionOr (listGet mb (- (listLength mb) 2)) (j/jnull)) "content")) 0) (j/jnull))) "turn 2 marks its penultimate message")
      (assert (<= (markCount b) 4) "turn 2 stays within 4 marks")
      true))

fn usageResp read: String -> String
  (str "{\"content\":[{\"type\":\"text\",\"text\":\"x\"}],\"stop_reason\":\"end_turn\",\"usage\":{\"input_tokens\":50,\"output_tokens\":20,\"cache_read_input_tokens\":" read ",\"cache_creation_input_tokens\":0}}")

; (:m :do "recorded multi-turn usage fixture: cache_read grows turn over turn and the receipt accounts each read")
fn testCacheReadGrows -> Bool
  (let [(r1 (w/chatReplyUsageStr (optionOr (ch/anthropicToChat (usageResp "6200")) "")))
        (r2 (w/chatReplyUsageStr (optionOr (ch/anthropicToChat (usageResp "9100")) "")))
        (r3 (w/chatReplyUsageStr (optionOr (ch/anthropicToChat (usageResp "13800")) "")))]
    (do
      (assert (match r1 ((some s) (stringContains? s ":cached 6200")) ((none) false)) "turn 1 read accounted")
      (assert (match r2 ((some s) (stringContains? s ":cached 9100")) ((none) false)) "turn 2 read accounted")
      (assert (match r3 ((some s) (stringContains? s ":cached 13800")) ((none) false)) "turn 3 read accounted")
      true))

fn blocksMsg lines: (List String) -> j/Json
  (j/jobj (list (pair "role" (j/jstr "user"))
                (pair "content" (j/jarr (map (fn [l] (j/jobj (list (pair "type" (j/jstr "text")) (pair "text" (j/jstr l))))) lines)))))

; (:m :ref PREFIX-APPEND-ONLY :do "the agent sends the stable task plus transcript as one user message of per-line blocks and the turn's own tail as the second; the gateway's existing penultimate mark then lands on the last stable block, and the next turn's stable message keeps every block it sent")
fn stableBody n: Int64 -> j/Json
  (let [lines (listAppend (list "Task: write") (map (fn [i] (str "(:turn " (stringFromInt64 i) " :got x)")) (range 1 (+ n 1))))]
    (j/jobj (list (pair "messages" (j/jarr (list (msg "system" "sys") (blocksMsg lines) (msg "user" "tail"))))
                  (pair "tools" (j/jarr (list (tool)))))))

fn testTwoMessageStablePenultimate -> Bool
  (let [(a (hinted (stableBody 2)))
        (b (hinted (stableBody 3)))
        (ma (items (get a "messages")))
        (mb (items (get b "messages")))
        (penA (optionOr (listGet ma (- (listLength ma) 2)) (j/jnull)))
        (penB (optionOr (listGet mb (- (listLength mb) 2)) (j/jnull)))
        (blocksA (items (get penA "content")))]
    (do
      (assert (= (listLength ma) 2) "the stable message and the tail are two messages")
      (assert (hasMark (optionOr (listLast blocksA) (j/jnull))) "the penultimate stable message carries the breakpoint on its last block")
      (assert (stringStartsWith? (textOfMsg penB) (textOfMsg penA)) "the next turn's stable message keeps every block the marked one sent")
      (assert (stringContains? (textOfMsg (optionOr (listLast mb) (j/jnull))) "tail") "the dynamic tail rides its own message")
      true))

; (:m :ref PREFIX-APPEND-ONLY :do "Gemini carries one text per part, so the agent's block-array user turn is joined in order into the one string it wants instead of being sent as an array it cannot read")
fn testGeminiBlockArray -> Bool
  (let [up (ch/geminiBody (stableBody 2) "gemini-x")
        contents (items (get up "contents"))
        parts (items (get (optionOr (listHead contents) (j/jnull)) "parts"))
        text (match (pt/jget (optionOr (listHead parts) (j/jnull)) "text") ((some (j/jstr s)) s) (_ ""))]
    (do
      (assert (stringContains? text "Task: write") "a block-array user turn reaches Gemini as one text part")
      (assert (stringContains? text "(:turn 2 :got x)") "every block is joined in order")
      true))

fn ! runTests -> Bool
  (do
    (assert (testGeminiBlockArray) "testGeminiBlockArray passed")
    (assert (testTwoMessageStablePenultimate) "testTwoMessageStablePenultimate passed")
    (assert (testRollingPrefixStable) "testRollingPrefixStable passed")
    (assert (testCacheReadGrows) "testCacheReadGrows passed")
    (assert (testAnthropicBreakpoints) "testAnthropicBreakpoints passed")
    (assert (testAnthropicSystemAndToolsStable) "testAnthropicSystemAndToolsStable passed")
    (assert (testOpenAiKey) "testOpenAiKey passed")
    (assert (testGeminiCachedContent) "testGeminiCachedContent passed")
    (assert (testUsageReceipt) "testUsageReceipt passed")
    (assert (testClientMarksRespected) "testClientMarksRespected passed")
    (assert (testUnmarkableBlockSkipped) "testUnmarkableBlockSkipped passed")
    true)
