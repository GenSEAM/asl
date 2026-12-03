(module aslGateway/tests/balanceRegenTest
  :x [runTests]
  :i [(chat :a ch)
      (upstream :a u)
      (breaker :a b)
      (config :a c)
      (pyText :a pt)
      (asl-json/json :a j)])

; (:m :ref SPEND-PACE-SYN-FLOOR :do "Synthetic's weekly-credit floor answers 429 with You've exceeded your subscription rate limits (captured in node2 gatewayCalls.asn.12), and credits refill 2% every 202 min: the gateway must wait a fixed balance delay and probe again, write outcome balanceRegen to the ledger (not providerFail), and park the alias for creditRegenCooldownSec, so a writer survives a temporary balance instead of ending its unit")
fn body -> String
  "429 Too Many Requests: {\"error\":\"You've exceeded your subscription rate limits. Upgrade, or try again later. You can view your usage at https://synthetic.new/billing\"}"

fn get v: j/Json k: String -> j/Json
  (optionOr (pt/jget v k) (j/jnull))

fn text v: j/Json -> String
  (match v ((j/jstr s) s) (_ ""))

fn opOf step: ch/ChatStep -> String
  (match step
    ((ch/stepEffect eff _) (text (get (ch/effectJson eff) "op")))
    ((ch/stepDone _) "done")
    ((ch/stepRaised kind _) (str "raised:" kind)))

fn fieldOf step: ch/ChatStep key: String -> j/Json
  (match step
    ((ch/stepEffect eff _) (get (ch/effectJson eff) key))
    (_ (j/jnull)))

fn feedDone step: ch/ChatStep -> ch/ChatStep
  (match step
    ((ch/stepEffect _ k) (k (ch/outDone)))
    (_ step))

fn feedFloat step: ch/ChatStep f: Float64 -> ch/ChatStep
  (match step
    ((ch/stepEffect _ k) (k (ch/outFloat f)))
    (_ step))

fn feedHttp step: ch/ChatStep reply: ch/HttpReply -> ch/ChatStep
  (match step
    ((ch/stepEffect _ k) (k (ch/outHttp reply)))
    (_ step))

fn emptySettings -> u/UpstreamSettings
  (u/UpstreamSettings :geminiUrl "" :geminiKey "" :groqUrl "" :ollamaUrl "" :groqKey "" :url "" :key "" :ollamaTimeoutSec 300.0)

fn emptyTable -> c/GatewayTable
  (c/GatewayTable :version 0 :defaultProfile "" :profiles (mapEmpty) :profileOrder (list) :models (mapEmpty) :modelOrder (list)
    :providers (mapEmpty) :intents (mapEmpty) :uses (mapEmpty) :useOrder (list) :source "" :registry "" :registryError (none)
    :warnings (list) :undeclaredIntents (mapEmpty) :keyFiles (list) :limits (list) :bucketWaitSec 5.0 :queueBudgetSec 30.0)

; (:m :ref SPEND-PACE-SYN-FLOOR :do "the provider carries a 900 s attempt deadline (the real synDs41Flash row), so a 600 s balance wait still fits inside it and the retried probe actually runs")
fn tableWithRetry maxAttempts: Int64 -> c/GatewayTable
  (let [(cfgText (str
                "(:gateway :v 2 :profile p1\n"
                "  :providers ((:provider :id synthetic :kind openai :base \"https://example.test/v1\" :timeoutSec 900\n"
                "                :retry (:max " (stringFromInt64 maxAttempts) " :baseMs 1000 :capMs 20000)))\n"
                "  :models ((:model :id synDs41Flash :provider synthetic :name \"m\"))\n"
                "  :profiles ((:profile :id p1 :routes ((:intent any :chain (synDs41Flash))))))"))]
    (match (c/gatewayConfigParse! cfgText "balanceRegenTest" "")
      ((ok tbl) tbl)
      ((err e) (do (assert false (str "tableWithRetry text must parse: " e)) (emptyTable)))))

fn testCtx tbl: (Option c/GatewayTable) -> ch/Ctx
  (ch/Ctx :req (ch/ChatRequest :path "/chat/completions" :headers (list) :body "{}")
    :world (ch/ChatWorld :env (mapEmpty) :rootDir "/tmp" :settings (emptySettings) :agyPromptMaxBytes 188000
             :table (match tbl ((some t) (ok t)) ((none) (err "ERR_GATEWAY_NO_CONFIG: no config loaded"))))
    :path "/chat/completions" :asn true :sanitize false
    :intent "" :role "coder" :workspace "/tmp" :explicitModel "" :profileRouted false :profileName ""
    :table tbl :reqKeys (list) :headerEff (none) :envEff (none) :tempExplicit false :timeoutExplicit false
    :baseBody (j/jnull) :cascadeLen 1 :spread (list) :cooldownSec 60 :session "" :stuck "" :dropOnSwitch false
    :stickWaitSec 0.0 :sticking false :mode "route" :judge (c/judgeDefault) :excludeModel "")

fn testLoop -> ch/Loop
  (ch/Loop :body (j/jnull) :models (list) :idx 0 :lastErr (none) :skipped (list) :emptyRetries 0 :telBound false
    :head (list) :retryAfterSec 0 :ctxNeed 0 :ctxFails 0 :ctxEst 0)

fn testAttempt providerId: String data: String -> ch/Attempt
  (ch/Attempt :entry (c/entryUnresolved "synDs41Flash") :v2 (none) :model "synDs41Flash" :target "synDs41Flash"
    :upstream (u/UpstreamEndpoint :provider providerId :url "https://example.test/v1" :key "" :sessionHeader "")
    :alias "synDs41Flash" :pool (str providerId ":synDs41Flash") :providerPool providerId
    :sentEffort (none) :poolConfig (none) :data data :api "chat" :path "/chat/completions"
    :retryUsed 0 :retryDeadline (none))

fn testClassified -> Bool
  (do
    (assert (u/balanceRegenError? 429 (body)) "the captured Synthetic weekly-credit body is balanceRegen")
    (assert (b/breakerIsBalanceRegen (body)) "the breaker names the same body balanceRegen")
    (assert (u/retryableHttpStatus? 429 (body)) "a balanceRegen 429 is retryable: a wait clears it")
    (refute (u/looksProviderWideQuota? (body)) "balanceRegen is not the provider-wide quota class, which is never retried")
    (refute (u/balanceRegenError? 429 "429 Too Many Requests: {\"error\":\"Too many concurrent requests\"}") "the concurrency 429 is not balanceRegen")
    (refute (u/balanceRegenError? 429 "429 Too Many Requests: Upstream model provider is temporarily unavailable") "an ordinary 429 is not balanceRegen")
    (refute (u/balanceRegenError? 500 (body)) "the body on a non-429 status is not balanceRegen")
    (refute (u/balanceRegenError? 402 "402 Payment Required: insufficient balance") "a 402 balance error is not the Synthetic weekly class")
    (assert (= (b/creditRegenCooldownSec) 900) "the credit park is 15 min")
    (assert (= (u/balanceRegenDelayMs) 600000) "the probe waits 10 min")
    true)

fn testBalanceRetryWaitsFixedDelay -> Bool
  (let [(cx (testCtx (some (tableWithRetry 2))))
        (a (with (testAttempt "synthetic" "{\"model\":\"synDs41Flash\"}") :retryDeadline (some 10000.0)))
        (step0 (ch/httpAttempt cx (testLoop) a))]
    (do
      (assert (= (opOf step0) "http") "the first effect is the upstream call")
      (let [(step1 (feedHttp step0 (ch/httpError 429 "Too Many Requests" (list) (body))))]
        (do
          (assert (= (opOf step1) "clock") "a balanceRegen 429 asks the clock before scheduling the probe")
          (let [(step2 (feedFloat step1 100.0))]
            (do
              (assert (= (opOf step2) "log") (str "the retry is logged next, got " (opOf step2)))
              (let [(step3 (feedDone step2))]
                (do
                  (assert (= (opOf step3) "usageNote") "then the ledger row is written")
                  (assert (= (text (fieldOf step3 "outcome")) "balanceRegen") "the ledger outcome is balanceRegen, never a bare retry or providerFail")
                  (let [(step4 (feedDone step3))]
                    (do
                      (assert (= (opOf step4) "sleepMs") "then it sleeps instead of failing the call")
                      (match (fieldOf step4 "ms")
                        ((j/jint ms) (assert (= ms 600000) (str "the balance wait is the fixed 600000 ms, got " ms)))
                        (_ (assert false "effSleepMs must carry an integer ms field")))
                      (let [(step5 (feedDone step4))
                            (step6 (feedHttp step5 (ch/httpOk 200 (list) "{\"choices\": [{\"message\": {\"role\": \"assistant\", \"content\": \"(:ok)\"}}]}")))]
                        (do
                          (assert (= (opOf step5) "http") "after the wait it probes the exact same call again")
                          (assert (= (text (fieldOf step5 "data")) "{\"model\":\"synDs41Flash\"}") "the probe carries the same request body")
                          (assert (not (= (opOf step6) "sleepMs")) "a regenerated balance answers and the call succeeds")
                          true))))))))))))

fn testBalanceDelayDoesNotFitShortAttempt -> Bool
  (let [(cx (testCtx (some (tableWithRetry 2))))
        (a (with (testAttempt "synthetic" "{}") :retryDeadline (some 100.0)))
        (step0 (ch/httpFailed cx (testLoop) a 429 "Too Many Requests" (list) (body)))]
    (do
      (assert (= (opOf step0) "clock") "it still consults the clock")
      (let [(step1 (feedFloat step0 200.0))]
        (assert (= (opOf step1) "breaker") "when the 600 s wait no longer fits the attempt deadline it ends through the breaker path instead of sleeping past it")
        true)))

fn testFinalParksCreditCooldown -> Bool
  (let [(cx (testCtx (some (tableWithRetry 2))))
        (a (with (testAttempt "synthetic" "{}") :retryUsed 2))
        (step0 (ch/httpFailed cx (testLoop) a 429 "Too Many Requests" (list) (body)))]
    (do
      (assert (= (opOf step0) "breaker") "a balanceRegen 429 past its retries trips the breaker first")
      (assert (= (text (fieldOf step0 "event")) "markDown") "the alias is marked down")
      (match (fieldOf step0 "parkSec")
        ((j/jint sec) (assert (= sec 900) (str "the credit park is 900 s (15 min), not the 600 s provider cooldown or a 15 s quota streak: got " sec)))
        (_ (assert false "the breaker event must carry parkSec")))
      true))

fn ! runTests -> Bool
  (do
    (assert (testClassified) "testClassified passed")
    (assert (testBalanceRetryWaitsFixedDelay) "testBalanceRetryWaitsFixedDelay passed")
    (assert (testBalanceDelayDoesNotFitShortAttempt) "testBalanceDelayDoesNotFitShortAttempt passed")
    (assert (testFinalParksCreditCooldown) "testFinalParksCreditCooldown passed")
    true)
