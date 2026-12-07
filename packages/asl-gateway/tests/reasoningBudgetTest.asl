(module aslGateway/tests/reasoningBudgetTest
  :x [runTests]
  :i [(chat :a ch)
      (server :a srv)
      (upstream :a u)
      (config :a c)])

; (:m :ref EMPTYLEN-REASONING-CAP :do "through the real request builder and chat cascade: a reasoning row under :retry :reasoningCap sends its first attempt with max_tokens bounded to the cap plus headroom, a length-empty reply is retried once with effort none and the row's own max_tokens, and the ledger rows carry the reasoning tokens and the max_tokens sent; with :reasoningCap absent nothing is bounded")
(schema Run
  (:f models (List String))
  (:f status Int64)
  (:f body String)
  (:f end String)
  (:f notes (List String))
  (:f ledger String)
  (:f sent String))

fn configText dir: String cap: String route: String rowCap: String -> String
  (str "(:gateway :v 2 :ledgerPath \"" dir "/calls.asn\" :sharedUsagePath \"" dir "/shared.asn\""
       " :providers ((:provider :id test :kind openai :base \"https://example.test/v1\" :keyEnv \"TEST_KEY\" :retry (:max 0 :emptyLength 1 :reasoningCap " cap ")))"
       " :models ((:model :id m1 :provider test :name \"model-1\" :effort low :reasoning true :maxTokens 32768" rowCap ") (:model :id m2 :provider test :name \"model-2\"))"
       " :intents ((:intent :id solo) (:intent :id any))"
       " :profiles ((:profile :id default :routes ((:intent solo :chain (m1)" route ") (:intent any :chain (m1 m2)))))"
       " :uses ((:use :for default :profile default)))")

fn warnCfg cap: String maxTokens: String -> String
  (str "(:gateway :v 2 :providers ((:provider :id test :kind openai :base \"https://example.test/v1\" :keyEnv \"TEST_KEY\" :retry (:max 0 :emptyLength 1 :reasoningCap " cap ")))"
       " :models ((:model :id fl :provider test :name \"flash\" :effort low :reasoning true :stream true :maxTokens " maxTokens "))"
       " :intents ((:intent :id solo))"
       " :profiles ((:profile :id default :routes ((:intent solo :chain (fl)))))"
       " :uses ((:use :for default :profile default)))")

fn rowCfg extra: String -> String
  (str "(:gateway :v 2 :providers ((:provider :id test :kind openai :base \"https://example.test/v1\" :keyEnv \"TEST_KEY\"))"
       " :models ((:model :id fl :provider test :name \"flash\" :effort low :reasoning true :stream true :maxTokens 16384" extra "))"
       " :intents ((:intent :id solo))"
       " :profiles ((:profile :id default :routes ((:intent solo :chain (fl)))))"
       " :uses ((:use :for default :profile default)))")

fn warnsOf cap: String maxTokens: String -> (List String)
  (match (c/gatewayProfilesLoadText! "/test" true (ok (warnCfg cap maxTokens)) "")
    ((ok t) t.warnings)
    ((err e) (list e)))

fn capWarned? ws: (List String) -> Bool
  (listAny? (fn [(w String)] -> Bool (stringContains? w "fl: :reasoningCap")) ws)

fn testEnv -> (Map String String)
  (mapSet (mapEmpty) "TEST_KEY" "test-key")

fn replyUsing model: String content: String finish: String reasoning: String usage: String -> String
  (str "{\"id\":\"x\",\"object\":\"chat.completion\",\"model\":\"" model "\",\"choices\":[{\"index\":0,\"message\":{\"role\":\"assistant\",\"content\":\"" content "\""
       (if (stringEmpty? reasoning) "" (str ",\"reasoning_content\":\"" reasoning "\""))
       "},\"finish_reason\":\"" finish "\"}],\"usage\":" usage "}")

fn reply model: String content: String finish: String reasoning: String -> String
  (replyUsing model content finish reasoning "{\"prompt_tokens\":5,\"completion_tokens\":32768,\"total_tokens\":32773}")

fn request intent: String -> ch/ChatRequest
  (ch/ChatRequest :path "/v1/chat/completions" :headers (list (pair "X-ASL-Intent" intent))
                  :body "{\"messages\":[{\"role\":\"user\",\"content\":\"hi\"}],\"max_tokens\":30000}")

fn statusOf head: (List ch/HeadItem) -> Int64
  (fold (fn [(acc Int64) (h ch/HeadItem)] -> Int64 (match h ((ch/headStatus code) code) (_ acc))) 200 head)

fn ! drive! srv: srv/GatewayLoop step: ch/ChatStep stub: (fn [String] -> String) models: (List String) notes: (List String) sent: String fuel: Int64 -> Run
  (if (<= fuel 0)
    (Run :models models :status 0 :body "" :end "fuel" :notes notes :ledger "" :sent sent)
    (match step
      ((ch/stepEffect eff k)
       (match eff
         ((ch/effHttp _ model _ _ req _ _ _)
          (drive! srv (k (ch/outHttp (ch/httpOk 200 (list (pair "Content-Type" "application/json")) (stub model)))) stub (listAppend models (list model)) notes (str sent "\n" req.data) (- fuel 1)))
         (_ (let [(r (srv/runEffect! srv eff))
                  (seen (match eff ((ch/effUsageNote _ _ o _) (listAppend notes (list o))) (_ notes)))]
              (drive! (pairFirst r) (k (pairSecond r)) stub models seen sent (- fuel 1))))))
      ((ch/stepDone resp) (Run :models models :status (statusOf resp.head) :body resp.body :end "done" :notes notes :ledger "" :sent sent))
      ((ch/stepRaised kind msg) (Run :models models :status 0 :body "" :end (str "raised " kind ": " msg) :notes notes :ledger "" :sent sent))))

fn ! once! tag: String cap: String route: String rowCap: String stub: (fn [String] -> String) -> Run
  (let [(dir (str "/tmp/gwEmptyLength-" tag "-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (nowNs))))
        (_ (dirCreate dir))
        (_2 (dirCreate (str dir "/.asl")))
        (_3 (fileWrite (str dir "/.asl/gateway.asn") (str (configText dir cap route rowCap) "\n")))
        (run (match (srv/linkOpen! (mapSet (testEnv) "HOME" dir) dir dir (list))
               ((err e) (Run :models (list) :status 0 :body "" :end (str "linkOpen: " e) :notes (list) :ledger "" :sent ""))
               ((ok loop)
                (match (u/upstreamSettings (testEnv))
                  ((err e) (Run :models (list) :status 0 :body "" :end (str "settings: " e) :notes (list) :ledger "" :sent ""))
                  ((ok settings)
                   (let [(world (ch/ChatWorld :env (testEnv) :rootDir "/" :settings settings :agyPromptMaxBytes 10000
                                              :table (c/gatewayProfilesLoadText! "/test" true (ok (configText dir cap route rowCap)) "")))]
                     (drive! loop (ch/chatStart! (request "solo") world) stub (list) (list) "" 200)))))))
        (ledger (resultOr (fileReadString (str dir "/calls.asn")) ""))
        (_4 (removeTree! dir))]
    (with run :ledger ledger))

fn lengthEmpty model: String -> String
  (replyUsing model "" "length" "thinking" "{\"prompt_tokens\":5,\"completion_tokens\":9192,\"total_tokens\":9197,\"completion_tokens_details\":{\"reasoning_tokens\":9192}}")

; (:m :do "removes a scratch tree in process (no rm child, so noSelfHost counts no start)")
fn ! removeTree! p: String -> Bool
  (match (fileLstat p)
    ((err _) true)
    ((ok st)
      (if (and st.isDir (not st.isSymlink))
        (let [(kids (match (dirList p) ((ok names) (filter (fn [(n String)] -> Bool (and (!= n ".") (!= n ".."))) names)) ((err _) (list))))
              (gone (fold (fn [(a Bool) (n String)] -> Bool (and (removeTree! (str p "/" n)) a)) true kids))]
          (and gone (ok? (pathRemove p))))
        (ok? (pathRemove p)))))

fn ! runTests -> Bool
  (let [(capped (once! "capped" "1000" "" "" (fn [(m String)] -> String (lengthEmpty m))))
        (routed (once! "routed" "1000" " :effort none :maxTokens 20000 :reasoningCap 2000" "" (fn [(m String)] -> String (lengthEmpty m))))
        (badRoute (c/gatewayProfilesLoadText! "/test" true (ok (configText "/x" "1000" " :effort bogus :reasoningCap 0" "")) ""))
        (rowCapped (once! "rowCapped" "1000" "" " :reasoningCap 3000" (fn [(m String)] -> String (lengthEmpty m))))
        (rowOnly (once! "rowOnly" "0" "" " :reasoningCap 3000" (fn [(m String)] -> String (lengthEmpty m))))
        (rowTable (c/gatewayProfilesLoadText! "/test" true (ok (rowCfg " :reasoningCap 8000")) ""))
        (rowBad (c/gatewayProfilesLoadText! "/test" true (ok (rowCfg " :reasoningCap 0")) ""))
        (typo (c/gatewayProfilesLoadText! "/test" true (ok (rowCfg " :reasoningCapp 8000")) ""))
        (budgetsQuality (c/gatewayProfilesLoadText! "/test" true (ok (rowCfg " :budgets (a) :quality 3")) ""))
        (keyErr (fn [(k String)] -> String (match (c/gatewayProfilesLoadText! "/test" true (ok (rowCfg (str " :" k " 1"))) "") ((err e) e) ((ok _) ""))))
        (paramBadErrs (map (fn [(k String)] -> (Pair String String) (pair k (match (c/gatewayProfilesLoadText! "/test" true (ok (rowCfg (str " :" k " bogus"))) "") ((err e) e) ((ok _) "")))) (c/modelKeysOf "params")))
        (tableKeyErrs (map keyErr (map pairFirst (c/modelRowKeys))))
        (open (once! "open" "0" "" "" (fn [(m String)] -> String (lengthEmpty m))))]
    (do (assert (= capped.models (list "model-1" "model-1")) (str "a length-empty reply is retried once on the same model: " (stringJoin capped.models " ")))
        (assert (stringContains? capped.sent "\"max_tokens\": 9192") (str "the first attempt is bounded to reasoningCap + headroom: " capped.sent))
        (assert (and (stringContains? capped.sent "\"max_tokens\": 30000") (stringContains? capped.sent "\"reasoning_effort\": \"none\""))
                (str "the retry sends effort none and the row's own max_tokens: " capped.sent))
        (assert (and (stringContains? capped.ledger ":reasoning 9192") (stringContains? capped.ledger ":outcome \"emptyLengthRetried\""))
                (str "the capped row records the reasoning tokens spent: " capped.ledger))
        (assert (= (srv/paramsFromRequest (u/UpstreamRequest :url "https://example.test/v1/chat/completions" :fragment "" :method "POST" :headers (list) :data (optionOr (listGet (stringSplit capped.sent "\n") 1) ""))).maxTokens (some 9192))
                "the ledger params read the cap actually sent (max_tokens) back from the first attempt")
        (assert (and (not (stringContains? open.sent "9192")) (stringContains? open.sent "\"max_tokens\": 30000"))
                (str "reasoningCap 0 bounds nothing: " open.sent))
        (assert (and (stringContains? routed.sent "\"max_tokens\": 10192") (stringContains? routed.sent "\"reasoning_effort\": \"none\""))
                (str "route :reasoningCap 2000 beats the provider 1000 (2000+8192), route :effort none and :maxTokens 20000 reach the first body: " routed.sent))
        (assert (and (not (stringContains? routed.sent "\"reasoning_effort\": \"low\"")))
                "the route effort replaces the row's low, not adds to it")
        (assert (match badRoute ((err e) (and (stringContains? e ":effort must be one of") (stringContains? e ":reasoningCap must be a positive integer"))) ((ok _) false))
                "a route with an unknown :effort or a non-positive :reasoningCap is a config error naming the key")
        (assert (stringContains? rowCapped.sent "\"max_tokens\": 11192") (str "a model row :reasoningCap 3000 beats the provider 1000 (3000+8192): " rowCapped.sent))
        (assert (stringContains? rowOnly.sent "\"max_tokens\": 11192") (str "a model row :reasoningCap bounds the first attempt with no provider cap at all (the synDs41Flash shape): " rowOnly.sent))
        (assert (match rowTable ((ok t) (match (mapGet t.models "fl") ((some m) (= m.params.reasoningCap (some 8000))) ((none) false))) ((err _) false)) "a model row :reasoningCap 8000 is the cap of that alias")
        (assert (match rowBad ((err e) (stringContains? e "model fl: :reasoningCap must be a positive integer")) ((ok _) false)) "a model row :reasoningCap 0 is a config error naming the alias")
        (assert (match typo ((err e) (stringContains? e "model fl: unknown key :reasoningCapp")) ((ok _) false)) "a misspelled key on a model row is a load error naming the alias and the key")
        (assert (ok? rowTable) "a known key loads")
        (assert (and (ok? budgetsQuality) (not (listAny? (fn [(e String)] -> Bool (stringContains? e "unknown key")) tableKeyErrs)))
                (str "the keys the pool reader reads (:budgets :quality) and every key of the declared table load clean: " (stringJoin tableKeyErrs " | ")))
        (assert (listAll? (fn [(r (Pair String String))] -> Bool (stringContains? (pairSecond r) (str " :" (pairFirst r)))) paramBadErrs)
                (str "every params key of the table, given an invalid value, is a load error naming that key: " (stringJoin (map (fn [(r (Pair String String))] -> String (str (pairFirst r) "=" (pairSecond r))) paramBadErrs) " | ")))
        (assert (and (listContains? (c/modelKeysOf "params") "reasoningCap") (listContains? (c/modelKeysOf "pool") "budgets") (listContains? (c/modelKeysOf "pool") "quality") (listContains? (c/modelKeysOf "price") "priceInPerM"))
                "the reader groups of the key table carry the keys each reader reads")
        (assert (capWarned? (warnsOf "12000" "16384")) "maxTokens 16384 with cap 12000 (+8192 headroom) makes the cap a no-op: load warns naming the alias")
        (assert (not (capWarned? (warnsOf "6000" "16384"))) "cap 6000 + headroom is below maxTokens 16384: the cap binds, no warning")
        (assert (not (capWarned? (warnsOf "0" "16384"))) "cap 0 is off: no warning")
        (assert (and (= (c/reasoningCapChars 6000) 15000) (< (c/reasoningCapChars 6000) (/ (* 16384 5) 2)))
                "cap 6000 cuts at 15000 chars, before 16384 reasoning tokens at 2.5 chars per token (40960 chars)")
        true))
