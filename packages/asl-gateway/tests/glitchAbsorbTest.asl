(module aslGateway/tests/glitchAbsorbTest
  :x [runTests]
  :i [(chat :a ch)
      (server :a srv)
      (upstream :a u)
      (config :a c)])

; (:m :ref GW-ABSORB-GLITCH :do "provider glitches are absorbed inside one gateway call: an empty length-stop reply is retried on the same model at once without reasoning effort, a 429 or 503 is retried within the provider :retry bound, and only after the bound does the call fail loud naming the real status; every attempt is a ledger row")
(schema Run
  (:f models (List String))
  (:f status Int64)
  (:f body String)
  (:f end String)
  (:f notes (List String))
  (:f ledger String)
  (:f sent String))

fn configText dir: String -> String
  (str "(:gateway :v 2 :ledgerPath \"" dir "/calls.asn\" :sharedUsagePath \"" dir "/shared.asn\""
       " :providers ((:provider :id test :kind openai :base \"https://example.test/v1\" :keyEnv \"TEST_KEY\" :retry (:max 2 :baseMs 1 :capMs 2)))"
       " :models ((:model :id m1 :provider test :name \"model-1\" :effort low :maxTokens 77) (:model :id m2 :provider test :name \"model-2\"))"
       " :intents ((:intent :id solo) (:intent :id any))"
       " :profiles ((:profile :id default :routes ((:intent solo :chain (m1)) (:intent any :chain (m1 m2)))))"
       " :uses ((:use :for default :profile default)))")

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
                  :body "{\"messages\":[{\"role\":\"user\",\"content\":\"hi\"}],\"max_tokens\":10}")

fn statusOf head: (List ch/HeadItem) -> Int64
  (fold (fn [(acc Int64) (h ch/HeadItem)] -> Int64 (match h ((ch/headStatus code) code) (_ acc))) 200 head)

fn ! drive! srv: srv/GatewayLoop step: ch/ChatStep stub: (fn [String String Int64] -> ch/HttpReply) models: (List String) notes: (List String) sent: String fuel: Int64 -> Run
  (if (<= fuel 0)
    (Run :models models :status 0 :body "" :end "fuel" :notes notes :ledger "" :sent sent)
    (match step
      ((ch/stepEffect eff k)
       (match eff
         ((ch/effHttp _ model _ _ req _ _ _)
          (drive! srv (k (ch/outHttp (stub model req.data (listLength models)))) stub (listAppend models (list model)) notes req.data (- fuel 1)))
         (_ (let [(r (srv/runEffect! srv eff))
                  (seen (match eff ((ch/effUsageNote _ _ o _) (listAppend notes (list o))) (_ notes)))]
              (drive! (pairFirst r) (k (pairSecond r)) stub models seen sent (- fuel 1))))))
      ((ch/stepDone resp) (Run :models models :status (statusOf resp.head) :body resp.body :end "done" :notes notes :ledger "" :sent sent))
      ((ch/stepRaised kind msg) (Run :models models :status 0 :body "" :end (str "raised " kind ": " msg) :notes notes :ledger "" :sent sent))))

fn ! once! tag: String intent: String stub: (fn [String String Int64] -> ch/HttpReply) -> Run
  (let [(dir (str "/tmp/gwGlitchAbsorb-" tag "-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (nowNs))))
        (_ (dirCreate dir))
        (_2 (dirCreate (str dir "/.asl")))
        (_3 (fileWrite (str dir "/.asl/gateway.asn") (str (configText dir) "\n")))
        (run (match (srv/linkOpen! (mapSet (testEnv) "HOME" dir) dir dir (list))
               ((err e) (Run :models (list) :status 0 :body "" :end (str "linkOpen: " e) :notes (list) :ledger "" :sent ""))
               ((ok loop)
                (match (u/upstreamSettings (testEnv))
                  ((err e) (Run :models (list) :status 0 :body "" :end (str "settings: " e) :notes (list) :ledger "" :sent ""))
                  ((ok settings)
                   (let [(world (ch/ChatWorld :env (testEnv) :rootDir "/" :settings settings :agyPromptMaxBytes 10000
                                              :table (c/gatewayProfilesLoadText! "/test" true (ok (configText dir)) "")))]
                     (drive! loop (ch/chatStart! (request intent) world) stub (list) (list) "" 200)))))))
        (ledger (resultOr (fileReadString (str dir "/calls.asn")) ""))
        (_4 (removeTree! dir))]
    (with run :ledger ledger))

fn ok200 body: String -> ch/HttpReply
  (ch/httpOk 200 (list (pair "Content-Type" "application/json")) body)

fn lengthEmpty model: String -> ch/HttpReply
  (ok200 (reply model "" "length" "thinking thinking thinking"))

fn content model: String -> ch/HttpReply
  (ok200 (reply model "(:step ok)" "stop" ""))

fn failing status: Int64 -> ch/HttpReply
  (ch/httpError status "glitch" (list) (str "upstream glitch " (stringFromInt64 status)))

fn okAfter n: Int64 bad: ch/HttpReply -> (fn [String String Int64] -> ch/HttpReply)
  (fn [(m String) (d String) (i Int64)] -> ch/HttpReply (if (< i n) bad (content m)))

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
  (let [(elOnce (once! "elOnce" "solo" (okAfter 1 (lengthEmpty "model-1"))))
        (elAlways (once! "elAlways" "solo" (fn [(m String) (d String) (i Int64)] -> ch/HttpReply (lengthEmpty m))))
        (elCascade (once! "elCascade" "any" (fn [(m String) (d String) (i Int64)] -> ch/HttpReply (if (= m "model-1") (lengthEmpty m) (content m)))))
        (r429 (once! "r429" "solo" (okAfter 1 (failing 429))))
        (r503 (once! "r503" "solo" (fn [(m String) (d String) (i Int64)] -> ch/HttpReply (failing 503))))]
    (do (assert (and (= elOnce.end "done") (= elOnce.status 200) (stringContains? elOnce.body "(:step ok)")) (str "emptyLength then content answers one call with the content: " elOnce.end " " (stringFromInt64 elOnce.status) " " elOnce.body))
        (assert (= elOnce.models (list "model-1" "model-1")) (str "two attempts on the same model: " (stringJoin elOnce.models " ")))
        (assert (stringContains? elOnce.sent "\"reasoning_effort\": \"none\"") (str "the retry sends effort none: " elOnce.sent))
        (assert (and (stringContains? elOnce.ledger ":outcome \"emptyLengthRetried\"") (stringContains? elOnce.ledger ":outcome \"ok\"")) (str "both attempts are ledger rows: " elOnce.ledger))
        (assert (and (= elAlways.status 502) (stringContains? elAlways.body "ERR_EMPTY_LENGTH") (= elAlways.models (list "model-1" "model-1"))) (str "after the bound the loud failure names ERR_EMPTY_LENGTH after exactly one retry: " (stringFromInt64 elAlways.status) " " (stringJoin elAlways.models " ") " " elAlways.body))
        (assert (and (= elCascade.status 200) (= elCascade.models (list "model-1" "model-1" "model-2"))) (str "a cascade retries the same member once before moving on: " (stringJoin elCascade.models " ")))
        (assert (and (= r429.status 200) (= r429.models (list "model-1" "model-1")) (stringContains? r429.body "(:step ok)")) (str "429 then 200 is one successful call: " (stringFromInt64 r429.status) " " (stringJoin r429.models " ")))
        (assert (stringContains? r429.ledger ":outcome \"retry 429\"") (str "the 429 attempt is a ledger row: " r429.ledger))
        (assert (and (= r503.models (list "model-1" "model-1" "model-1")) (!= r503.status 200) (stringContains? r503.body "503")) (str "503 x N fails after the :retry :max bound naming the status: " (stringFromInt64 r503.status) " " (stringJoin r503.models " ") " " r503.body))
        true))
