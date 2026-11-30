(module aslGateway/tests/researchEngineFixTest
  :x [runTests]
  :i [(asl-json/json :a j) (pyText :a pt) (search :a srch) (research :a rs) (config :a cfg) (asl-tools/fleet/run :a fr) (secrets :a sc)])

; (:m :ref RESEARCH-ENGINE-FIX :do "gates for the Anthropic Messages API, OpenAI SSE streaming with reasoning_effort, size-bounded audit batches and the audit wall reserve; stub curl only, no network")
fn stubScript -> String
  "#!/bin/sh\nd=$(dirname \"$0\")\ncat > \"$d/req.$$\"\nurl=$(sed -n 's/^url = \"\\(.*\\)\"$/\\1/p' \"$d/req.$$\")\nn=$(grep -Fxn -e \"$url\" \"$d/urls\" | head -n 1 | cut -d: -f1)\nif [ -z \"$n\" ]; then echo \"stub: no route for $url\" >&2; exit 90; fi\ncat \"$d/r$n.head\" \"$d/r$n.body\"\n"

fn ! chmodX! path: String -> Bool
  (ok? (fr/shellOut (str "/bin/chmod 755 " path) 5000))

fn ! writeRoutes! dir: String routes: (List (Pair String (Pair String String))) -> Bool
  (and (ok? (dirCreate dir))
       (ok? (fileWrite (str dir "/curl") (stubScript)))
       (chmodX! (str dir "/curl"))
       (ok? (fileWrite (str dir "/urls") (pt/treeJoin (map (fn [(r (Pair String (Pair String String)))] -> String (str (pairFirst r) "\n")) routes))))
       (listAll? (fn [(p (Pair Int64 (Pair String (Pair String String))))] -> Bool
                   (let [(base (str dir "/r" (stringFromInt64 (+ (pairFirst p) 1))))]
                     (and (ok? (fileWrite (str base ".head") (str "HTTP/1.1 200 OK\r\nContent-Type: " (pairFirst (pairSecond (pairSecond p))) "\r\n\r\n")))
                          (ok? (fileWrite (str base ".body") (pairSecond (pairSecond (pairSecond p))))))))
                 (enumerate routes)))

fn ! wireOf! dir: String -> String
  (match (dirList dir)
    ((err _) "")
    ((ok names) (pt/treeJoin (map (fn [(nm String)] -> String (match (fileReadString (str dir "/" nm)) ((ok s) s) ((err _) "")))
                                  (filter (fn [(nm String)] -> Bool (stringStartsWith? nm "req.")) names)))))

fn ! served! dir: String -> Int64
  (match (dirList dir)
    ((err _) 0)
    ((ok names) (listLength (filter (fn [(nm String)] -> Bool (stringStartsWith? nm "req.")) names))))

fn hub dir: String -> srch/HubState
  (srch/newHubState (mapSet (mapSet (mapEmpty) "PATH" (str dir ":/usr/bin:/bin")) "BRAVE_API_KEY" "brave-test") 0 0 (mapEmpty) (mapEmpty))

fn sseReply text: String -> String
  (str "data: {\"id\":\"c1\",\"choices\":[{\"delta\":{\"reasoning_content\":\"think\"}}]}\n\n"
       "data: {\"id\":\"c1\",\"choices\":[{\"delta\":{\"content\":\"" text "\"}}]}\n\n"
       "data: {\"id\":\"c1\",\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":5,\"completion_tokens\":3}}\n\n"
       "data: [DONE]\n\n")

fn truncatedSse -> String
  "data: {\"id\":\"c1\",\"choices\":[{\"delta\":{\"content\":\"partial\"}}]}\n\n"

fn anthGatewayConfig keyFile: String -> String
  (str "(:gateway :v 2 :profile p :keyFiles (\"" keyFile "\")\n"
       " :providers ((:provider :id anthropic :kind anthropic :base \"https://anth.test/v1\" :keyEnv ANTH_TEST_KEY)\n"
       "             (:provider :id synthetic :kind openai :base \"https://syn.test/v1\" :keyEnv SYN_TEST_KEY))\n"
       " :models ((:model :id anOpus :provider anthropic :name \"claude-opus-5-5\" :maxTokens 64000 :timeoutSec 900 :temperature none)\n"
       "          (:model :id synFlash :provider synthetic :name \"hf:deepseek\" :maxTokens 32768 :timeoutSec 900 :temperature 1 :effort low :stream true)\n"
       "          (:model :id synTrunc :provider synthetic :name \"hf:trunc\" :maxTokens 32768 :timeoutSec 900 :stream true))\n"
       " :intents ((:intent :id research) (:intent :id audit))\n"
       " :profiles ((:profile :id defProf :routes ((:intent any :chain (synTrunc))))\n"
       "             (:profile :id p :routes ((:intent research :chain (synFlash synTrunc)) (:intent audit :chain (anOpus)))))\n"
       " :uses ((:use :for default :profile defProf) (:use :for research :profile p)))\n")

fn factItem k: Int64 -> j/Json
  (j/jobj (list (pair "id" (j/jstr (str "fact-" (stringFromInt64 k))))
                (pair "claim" (j/jstr (str "Widget claim " (stringFromInt64 k))))
                (pair "sourceUrl" (j/jstr "https://docs.test/a1"))))

fn ! testAnthropicAndStream! base: String -> Bool
  (let [(d1 (str base "/anth"))
        (d2 (str base "/syn"))
        (d3 (str base "/trunc"))
        (anthBody (pt/jsonDumps (j/jobj (list (pair "content" (j/jarr (list (j/jobj (list (pair "type" (j/jstr "thinking")) (pair "thinking" (j/jstr "internal"))))
                                                                            (j/jobj (list (pair "type" (j/jstr "text")) (pair "text" (j/jstr "(:check :id \"fact-1\" :verdict :supported :why \"ok\")")))))))
                                              (pair "usage" (j/jobj (list (pair "input_tokens" (j/jint 12)) (pair "output_tokens" (j/jint 8))))))) -1))
        (r1 (writeRoutes! d1 (list (pair "https://anth.test/v1/messages" (pair "application/json" anthBody)))))
        (r2 (writeRoutes! d2 (list (pair "https://syn.test/v1/chat/completions" (pair "text/event-stream" (sseReply "hello sse"))))))
        (r3 (writeRoutes! d3 (list (pair "https://syn.test/v1/chat/completions" (pair "text/event-stream" (truncatedSse))))))
        (keyFile (str base "/keys.env"))
        (kw (fileWrite keyFile "export ANTH_TEST_KEY=sk-ant-unit\nexport SYN_TEST_KEY=sk-syn-unit\n"))
        (parsed (cfg/gatewayConfigParse! (anthGatewayConfig keyFile) "research-anth-test" ""))]
    (match parsed
      ((err e) (do (assert false (str "config parse failed: " e)) false))
      ((ok tbl)
        (match (rs/researchGatewayRoutes! tbl (some "p") "")
          ((err e) (do (assert false (str "routes failed: " e.msg)) false))
          ((ok routes)
            (let [(synEntries (pairFirst (pairSecond routes)))
                  (audEntries (pairSecond (pairSecond routes)))
                  (synE (optionOr (listHead synEntries) (j/jnull)))
                  (truncE (optionOr (listGet synEntries 1) (j/jnull)))
                  (anthE (optionOr (listHead audEntries) (j/jnull)))
                  (noDisp (fn [(c String) (m j/Json) (ef j/Json) (pr String)] -> (Result j/Json pt/PyErr) (err (pt/pyErr "RuntimeError" "no cli"))))
                  (noUp (fn [(m String)] -> j/Json (j/jnull)))
                  (cAnth (rs/researchCall! (hub d1) anthE "audit prompt" noUp noDisp))
                  (wAnth (wireOf! d1))
                  (cSyn (rs/researchCall! (hub d2) synE "extract prompt" noUp noDisp))
                  (wSyn (wireOf! d2))
                  (cTrunc (rs/researchCall! (hub d3) truncE "extract prompt" noUp noDisp))]
              (do
                (assert (and r1 r2 r3 (= (pairFirst routes) "p")) "stub HTTP route dirs created and the named profile p is the one routed")
                (assert (match (pairFirst cAnth) ((ok v) (pt/pyEq v (j/jstr "(:check :id \"fact-1\" :verdict :supported :why \"ok\")"))) ((err _) false))
                  "anthropic researchCall! parses content text blocks and skips thinking blocks")
                (assert (let [(lw (stringLower wAnth))]
                          (and (pt/hasSubstr lw "https://anth.test/v1/messages")
                               (pt/hasSubstr lw "x-api-key: sk-ant-unit")
                               (pt/hasSubstr lw "anthropic-version: 2023-06-01")
                               (not (pt/hasSubstr lw "authorization: bearer"))
                               (not (pt/hasSubstr lw "temperature"))
                               (pt/hasSubstr lw "max_tokens\\\": 64000")))
                  "anthropic wire request uses /messages, x-api-key, anthropic-version and max_tokens")
                (assert (match (pairFirst cSyn) ((ok v) (pt/pyEq v (j/jstr "hello sse"))) ((err _) false))
                  "synthetic stream row folds OpenAI SSE deltas into text")
                (assert (and (pt/hasSubstr wSyn "stream\\\": true")
                             (pt/hasSubstr wSyn "reasoning_effort\\\": \\\"low"))
                  "synthetic row forwards stream true and reasoning_effort low")
                (assert (err? (pairFirst cTrunc))
                  "truncated SSE stream without finish_reason fails loud instead of returning partial text")
                true)))))))

fn cliEntry alias: String model: String -> j/Json
  (j/jobj (list (pair "alias" (j/jstr alias)) (pair "dispatch" (j/jstr (str "codex/" model))) (pair "upstream" (j/jobj (list (pair "provider" (j/jstr "codex-cli"))))) (pair "params" (j/jobj (list)))))

fn bigFact k: Int64 -> j/Json
  (factItem k)

fn ! testAuditBatching! -> Bool
  (let [(facts (map factItem (range 1 121)))
        (snippet (pt/treeJoin (map (fn [(i Int64)] -> String "abcdefghij") (range 1 151))))
        (byUrl (j/jobj (list (pair "https://docs.test/a1" (j/jobj (list (pair "snippet" (j/jstr snippet))))))))
        (okDisp (fn [(c String) (m j/Json) (ef j/Json) (prompt String)] -> (Result j/Json pt/PyErr)
                  (let [(checks (pt/joinSep (map (fn [(k Int64)] -> String (str "(:check :id \"fact-" (stringFromInt64 k) "\" :verdict :supported :why \"ok\")"))
                                                 (filter (fn [(k Int64)] -> Bool (pt/hasSubstr prompt (str "(:fact :id \"fact-" (stringFromInt64 k) "\""))) (range 1 121)))
                                            "\n"))]
                    (ok (j/jobj (list (pair "text" (j/jstr checks))))))))
        (failSecondDisp (fn [(c String) (m j/Json) (ef j/Json) (prompt String)] -> (Result j/Json pt/PyErr)
                          (if (not (pt/hasSubstr prompt "(:fact :id \"fact-1\""))
                            (err (pt/pyErr "RuntimeError" "HTTP 503"))
                            (okDisp c m ef prompt))))
        (noUp (fn [(m String)] -> j/Json (j/jnull)))
        (st0 (srch/newHubState (mapEmpty) 0 0 (mapEmpty) (mapEmpty)))
        (rOk (rs/researchAudit! st0 facts byUrl (list (cliEntry "A" "m-aud")) noUp okDisp))
        (rFail (rs/researchAudit! st0 facts byUrl (list (cliEntry "A" "m-aud")) noUp failSecondDisp))
        (prompts (map (fn [(c j/Json)] -> Int64 (stringLength (pt/pyStr (optionOr (pt/jget c "prompt") (j/jstr ""))))) (pairSecond rOk).cliCalls))
        (longClaim (pt/treeJoin (map (fn [(i Int64)] -> String "abcdefghij") (range 1 2001))))
        (rHuge (rs/researchAudit! st0 (map (fn [(k Int64)] -> j/Json (pt/jset (factItem k) "claim" (j/jstr longClaim))) (range 1 11)) byUrl (list (cliEntry "A" "m-aud")) noUp okDisp))]
    (do
      (assert (> (listLength (pairSecond rOk).cliCalls) 1)
        "120 facts with 1500-char sources are audited in several batches instead of one prompt")
      (assert (listAll? (fn [(n Int64)] -> Bool (< n 61000)) prompts) "no audit prompt is longer than the 60000-char batch bound plus its header")
      (assert (> (listLength (pairSecond rHuge).cliCalls) 1) "10 facts with 20000-char claims (the source text is cut at 1200), under the 25-fact cap, still split by the char cap")
      (assert (match (pairFirst rOk)
                ((ok obj) (match (pt/jget obj "verdicts")
                            ((some (j/jobj kvs)) (= (listLength kvs) 120))
                            (_ false)))
                ((err _) false))
        "batched audit merges all 120 fact verdicts")
      (assert (match (pairFirst rFail)
                ((ok obj) (none? (pt/jget obj "verdicts")))
                ((err _) false))
        "a failed audit batch leaves every fact unaudited instead of auditing part of them")
      true))

fn ! testWallReserveAndStageTimeout! base: String -> Bool
  (let [(d (str base "/budget"))
        (topic "Widget engines: (1) alpha rotor torque; (2) beta valve leakage")
        (q1 (srch/braveReq "Widget engines alpha rotor torque" 4 "brave-test"))
        (q2 (srch/braveReq "Widget engines beta valve leakage" 4 "brave-test"))
        (h1 (pt/jsonDumps (j/jobj (list (pair "web" (j/jobj (list (pair "results" (j/jarr (list (j/jobj (list (pair "title" (j/jstr "A1")) (pair "url" (j/jstr "https://docs.test/a1")) (pair "description" (j/jstr "s"))))
                                                                                               (j/jobj (list (pair "title" (j/jstr "A2")) (pair "url" (j/jstr "https://lab.test/a2")) (pair "description" (j/jstr "s")))))))))))) -1))
        (p1 "<html><body><p>Alpha rotor delivers 40 Nm torque.</p></body></html>")
        (p2 "<html><body><p>Alpha rotor torque falls 12 percent above 90 C.</p></body></html>")
        (extReply (str "(:researchReport :topic \"t\" :summary \"s\" :positiveSynthesis \"p\" :falsificationCritique \"c\" :facts ("
                       "(:fact :id \"f1\" :predicate (:relation \"states\" :subject \"alpha rotor\" :object \"40 Nm\") :claim \"alpha rotor 40 Nm\" :evidence \"Alpha rotor delivers 40 Nm torque\" :source \"https://docs.test/a1\" :verificationStatus :corroborated :isFalsifying false) "
                       "(:fact :id \"f2\" :predicate (:relation \"states\" :subject \"alpha rotor\" :object \"falls 12 percent\") :claim \"alpha rotor falls 12 percent\" :evidence \"Alpha rotor torque falls 12 percent above 90 C\" :source \"https://lab.test/a2\" :verificationStatus :corroborated :isFalsifying false)) "
                       ":sources (\"https://docs.test/a1\" \"https://lab.test/a2\"))"))
        (llmJson (pt/jsonDumps (j/jobj (list (pair "choices" (j/jarr (list (j/jobj (list (pair "message" (j/jobj (list (pair "role" (j/jstr "assistant")) (pair "content" (j/jstr extReply)))))))))))) -1))
        (anthAudJson (pt/jsonDumps (j/jobj (list (pair "content" (j/jarr (list (j/jobj (list (pair "type" (j/jstr "text")) (pair "text" (j/jstr "(:check :id \"fact-1\" :verdict :supported :why \"ok\")\n(:check :id \"fact-2\" :verdict :supported :why \"ok\")"))))))))) -1))
        (rw (writeRoutes! d (list (pair q1.url (pair "application/json" h1))
                                  (pair q2.url (pair "application/json" h1))
                                  (pair "https://docs.test/a1" (pair "text/html; charset=utf-8" p1))
                                  (pair "https://lab.test/a2" (pair "text/html; charset=utf-8" p2))
                                  (pair "https://syn.test/v1/chat/completions" (pair "application/json" llmJson))
                                  (pair "https://anth.test/v1/messages" (pair "application/json" anthAudJson)))))
        (modeTxt "(:mode :id deep :pipeline plan :depth targeted :engine auto :decompose enumerated :subQuestions 2 :queriesPerSub 1 :resultsPerQuery 4 :fetchPerQuery 3 :batchSources 2 :maxSourcesPerSub 4 :saturationBatches 1 :resolveMargin 2 :maxDepth 0 :maxChildren 0 :maxNodes 2 :childSharedTerms 1 :childChars 80 :counterQuery false :minFacts 2 :minSources 2 :followUpRounds 0 :followUpQueries 0 :maxSearches 6 :maxFetches 10 :maxModelCalls 10 :wallSeconds 600 :auditWallSeconds 180 :queryChars 200 :reformulations ())\n")
        (synE (j/jobj (list (pair "alias" (j/jstr "synDs41Flash")) (pair "dispatch" (j/jstr "hf:ds")) (pair "upstream" (j/jobj (list (pair "provider" (j/jstr "synthetic")) (pair "kind" (j/jstr "openai")) (pair "url" (j/jstr "https://syn.test/v1")) (pair "key" (j/jstr "sk-syn"))))) (pair "params" (j/jobj (list))) (pair "timeoutSec" (j/jint 900)))))
        (anthE (j/jobj (list (pair "alias" (j/jstr "anClaudeOpus55")) (pair "dispatch" (j/jstr "claude-opus-5-5")) (pair "upstream" (j/jobj (list (pair "provider" (j/jstr "anthropic")) (pair "kind" (j/jstr "anthropic")) (pair "url" (j/jstr "https://anth.test/v1")) (pair "key" (j/jstr "sk-ant"))))) (pair "params" (j/jobj (list (pair "maxTokens" (j/jint 64000))))) (pair "timeoutSec" (j/jint 900)))))
        (noDisp (fn [(c String) (m j/Json) (ef j/Json) (pr String)] -> (Result j/Json pt/PyErr) (err (pt/pyErr "RuntimeError" "no cli"))))
        (noUp (fn [(m String)] -> j/Json (j/jnull)))
        (clock (fn [(u Int64)] -> Int64 (if (>= (served! d) 5) 590000 0)))]
    (match (rs/researchModeOf modeTxt "deep")
      ((err e) (do (assert false (str "mode parse failed: " e.msg)) false))
      ((ok mode)
        (let [(ledger (str d "/ledger.asn"))
              (res (rs/researchPipeline! topic "targeted" mode false (pair "p" (pair (list synE) (list anthE))) (hub d).env noDisp noDisp 0 clock ledger))
              (rows (match (fileReadString ledger) ((ok t) t) ((err _) "")))
              (w (wireOf! d))
              (mode2 (match (rs/researchModeOf (stringReplace modeTxt " :auditWallSeconds 180" "") "deep") ((ok m) m) ((err _) (j/jnull))))
              (bw (fileWrite (str d "/blocked") "x"))
              (res2 (rs/researchPipeline! topic "targeted" mode2 false (pair "p" (pair (list synE) (list anthE))) (hub d).env noDisp noDisp 0 (fn [(u Int64)] -> Int64 0) (str d "/blocked/ledger.asn")))]
          (do
            (assert rw "budget stub routes written")
            (assert (pt/hasSubstr w "max-time = 420\n") "extraction route timeout of 900s is cut to the wall minus the audit reserve: 600 - 180 = 420")
            (assert (not (pt/hasSubstr w "max-time = 900")) "no call waits its full 900s provider timeout")
            (assert (pt/hasSubstr w "max-time = 10\n") "the audit call still gets the wall left after extraction (10s), not a spent wall")
            (assert (and (pt/hasSubstr rows "synDs41Flash") (pt/hasSubstr rows "anClaudeOpus55") (pt/hasSubstr rows "research")) "researchPipeline! appends every upstream attempt of the run to the ledger path it is given")
            (assert (match res
                      ((ok rep) (and (pt/pyEq (optionOr (pt/jget rep "status") (j/jnull)) (j/jstr "verified"))
                                     (pt/pyEq (optionOr (pt/jget (optionOr (pt/jget rep "auditor") (j/jnull)) "alias") (j/jnull)) (j/jstr "anClaudeOpus55"))))
                      ((err _) false))
              "the plan run ends :verified with the Anthropic auditor")
            (assert (ok? bw) "blocked ledger parent written")
            (assert (match res2 ((ok rep) (and (some? (pt/jget rep "ledgerError")) (some? (pt/jget rep "auditReserve")))) ((err _) false))
              "a ledger that cannot be written is named in the run result as :ledgerError, and a mode row without :auditWallSeconds is named as :auditReserve")
            (assert (match res ((ok rep) (and (none? (pt/jget rep "ledgerError")) (none? (pt/jget rep "auditReserve")))) ((err _) false))
              "a run with a writable ledger and an audit reserve reports neither")
            (assert (err? (rs/researchLogCalls! "rel/ledger.asn" "p" 0 (list (j/jarr (list (j/jstr "a") (j/jstr "b") (j/jstr "ok") (j/jnull))))))
              "a relative ledger path, as an empty HOME gives, is refused instead of written under the cwd")
            true)))))

fn secretConfig -> String
  (str "(:gateway :v 2 :profile p\n"
       " :providers ((:provider :id sec :kind openai :base \"https://sec.test/v1\" :secret sec1 :sessionHeader x-sess))\n"
       " :models ((:model :id secM :provider sec :name \"m\" :maxTokens 100 :timeoutSec 30))\n"
       " :intents ((:intent :id research) (:intent :id audit))\n"
       " :profiles ((:profile :id p :routes ((:intent research :chain (secM)) (:intent audit :chain (secM)))))\n"
       " :uses ((:use :for default :profile p)))\n")

fn ! testSecretSessionLedger! base: String -> Bool
  (let [(d (str base "/sec"))
        (reply "{\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"hi\"}}],\"usage\":{\"prompt_tokens\":4,\"completion_tokens\":2}}")
        (rw (writeRoutes! d (list (pair "https://sec.test/v1/chat/completions" (pair "application/json" reply)))))
        (env (mapSet (mapSet (mapEmpty) "PATH" (str d ":/usr/bin:/bin")) (sc/secretEnvName "sec1") "sk-sec-unit"))
        (ledger (str d "/ledger.asn"))
        (noDisp (fn [(c String) (m j/Json) (ef j/Json) (pr String)] -> (Result j/Json pt/PyErr) (err (pt/pyErr "RuntimeError" "no cli"))))
        (noUp (fn [(m String)] -> j/Json (j/jnull)))]
    (match (cfg/gatewayConfigParse! (secretConfig) "research-secret-test" "")
      ((err e) (do (assert false (str "config parse failed: " e)) false))
      ((ok tbl)
        (match (rs/researchGatewayRoutes! tbl (some "p") "")
          ((err e) (do (assert false (str "routes failed: " e.msg)) false))
          ((ok routes)
            (let [(entry (optionOr (listHead (pairFirst (pairSecond routes))) (j/jnull)))
                  (call (rs/researchCall! (srch/newHubState env 0 0 (mapEmpty) (mapEmpty)) entry "ping" noUp noDisp))
                  (wire (stringLower (wireOf! d)))
                  (logged (rs/researchLogCalls! ledger "p" 7 (pairSecond call).usage))
                  (rows (match (fileReadString ledger) ((ok t) t) ((err _) "")))]
              (do
                (assert rw "secret route stub written")
                (assert (match (pairFirst call) ((ok v) (pt/pyEq v (j/jstr "hi"))) ((err _) false)) "the research call answers through the provider route")
                (assert (pt/hasSubstr wire "authorization: bearer sk-sec-unit") "a provider :secret is read from the env the chat path reads it from, and sent as the bearer")
                (assert (pt/hasSubstr wire "x-sess: asl-research-0") "the provider :sessionHeader is sent with one session value per run")
                (assert (and (ok? logged) (pt/hasSubstr rows "research") (pt/hasSubstr rows "sec") (pt/hasSubstr rows "secM")) "every upstream attempt of the run becomes a ledger row through usageLedger's appender")
                (assert (not (pt/hasSubstr rows "sk-sec-unit")) "no key value reaches the ledger")
                true)))))))

fn ! runTests -> Bool
  (let [(base (str "/tmp/aslResearchAnth." (stringFromInt64 (procSelf))))
        (_ (pathRemove base))
        (ok1 (testAnthropicAndStream! base))
        (ok2 (testAuditBatching!))
        (ok3 (testWallReserveAndStageTimeout! base))
        (ok4 (testSecretSessionLedger! base))
        (cleaned (pathRemove base))]
    (do
      (assert (ok? cleaned) "temp dir cleaned")
      (and ok1 (and ok2 (and ok3 ok4)))))
