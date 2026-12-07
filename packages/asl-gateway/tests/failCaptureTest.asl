(module aslGateway/tests/failCaptureTest
  :x [runTests]
  :i [(chat :a ch)
      (server :a srv)
      (upstream :a u)
      (config :a c)
      (usageLedger :a ul)])

; (:m :ref GW-FAIL-CAPTURE :do "a failed call, emptyLength or 5xx, leaves its request body (no headers, no key) in usage/failBodies for exact replay, an ok call leaves none, and the directory keeps the newest 50")
(schema Run
  (:f models (List String))
  (:f status Int64)
  (:f body String)
  (:f end String)
  (:f notes (List String))
  (:f ledger String)
  (:f bodies (List String))
  (:f bodyText String)
  (:f respText String :default "")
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
    (Run :models models :status 0 :body "" :end "fuel" :notes notes :ledger "" :bodies (list) :bodyText "" :sent sent)
    (match step
      ((ch/stepEffect eff k)
       (match eff
         ((ch/effHttp _ model _ _ req _ _ _)
          (drive! srv (k (ch/outHttp (stub model req.data (listLength models)))) stub (listAppend models (list model)) notes req.data (- fuel 1)))
         (_ (let [(r (srv/runEffect! srv eff))
                  (seen (match eff ((ch/effUsageNote _ _ o _) (listAppend notes (list o))) (_ notes)))]
              (drive! (pairFirst r) (k (pairSecond r)) stub models seen sent (- fuel 1))))))
      ((ch/stepDone resp) (Run :models models :status (statusOf resp.head) :body resp.body :end "done" :notes notes :ledger "" :bodies (list) :bodyText "" :sent sent))
      ((ch/stepRaised kind msg) (Run :models models :status 0 :body "" :end (str "raised " kind ": " msg) :notes notes :ledger "" :bodies (list) :bodyText "" :sent sent))))

fn ! once! tag: String intent: String stub: (fn [String String Int64] -> ch/HttpReply) -> Run
  (let [(dir (str "/tmp/gwFailCapture-" tag "-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (nowNs))))
        (_ (dirCreate dir))
        (_2 (dirCreate (str dir "/.asl")))
        (_3 (fileWrite (str dir "/.asl/gateway.asn") (str (configText dir) "\n")))
        (run (match (srv/linkOpen! (mapSet (testEnv) "HOME" dir) dir dir (list))
               ((err e) (Run :models (list) :status 0 :body "" :end (str "linkOpen: " e) :notes (list) :ledger "" :bodies (list) :bodyText "" :sent ""))
               ((ok loop)
                (match (u/upstreamSettings (testEnv))
                  ((err e) (Run :models (list) :status 0 :body "" :end (str "settings: " e) :notes (list) :ledger "" :bodies (list) :bodyText "" :sent ""))
                  ((ok settings)
                   (let [(world (ch/ChatWorld :env (testEnv) :rootDir "/" :settings settings :agyPromptMaxBytes 10000
                                              :table (c/gatewayProfilesLoadText! "/test" true (ok (configText dir)) "")))]
                     (drive! loop (ch/chatStart! (request intent) world) stub (list) (list) "" 200)))))))
        (ledger (resultOr (fileReadString (str dir "/calls.asn")) ""))
        (names (match (dirList (str dir "/.asl/run/usage/failBodies")) ((ok ns) (listSort (filter (fn [(n String)] -> Bool (and (!= n ".") (!= n ".."))) ns))) ((err _) (list))))
        (first (match (listHead names) ((some n) (resultOr (fileReadString (str dir "/.asl/run/usage/failBodies/" n)) "")) ((none) "")))
        (respName (optionOr (listFind (fn [(n String)] -> Bool (stringContains? n "emptyLengthResp")) names) ""))
        (resp (if (stringEmpty? respName) "" (resultOr (fileReadString (str dir "/.asl/run/usage/failBodies/" respName)) "")))
        (_4 (removeTree! dir))]
    (with run :ledger ledger :bodies names :bodyText first :respText resp))

; (:m :do "rotation through the real writer: 55 captures into a scratch home leave the newest 50, in name order")
fn ! rotation! -> (Pair (List String) Bool)
  (let [(dir (str "/tmp/gwFailCapture-rot-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (nowNs))))
        (_ (dirCreate dir))
        (rs (map (fn [(i Int64)] -> Bool (ok? (ul/captureFailBody! dir "m1" "http503" (stringFromInt64 i) (ul/failBodiesKeep)))) (range 0 55)))
        (names (match (dirList (ul/failBodiesDir dir)) ((ok ns) (listSort (filter (fn [(n String)] -> Bool (and (!= n ".") (!= n ".."))) ns))) ((err _) (list))))
        (newestBody (match (listLast names) ((some n) (resultOr (fileReadString (str (ul/failBodiesDir dir) "/" n)) "")) ((none) "")))
        (oldestBody (match (listHead names) ((some n) (resultOr (fileReadString (str (ul/failBodiesDir dir) "/" n)) "")) ((none) "")))
        (_2 (removeTree! dir))]
    (pair (list (stringFromInt64 (listLength names)) oldestBody newestBody) (not (listAny? (fn [(b Bool)] -> Bool (not b)) rs))))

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
  (let [(el (once! "el" "solo" (fn [(m String) (d String) (i Int64)] -> ch/HttpReply (lengthEmpty m))))
        (f503 (once! "f503" "solo" (fn [(m String) (d String) (i Int64)] -> ch/HttpReply (failing 503))))
        (good (once! "good" "solo" (fn [(m String) (d String) (i Int64)] -> ch/HttpReply (content m))))
        (rot (rotation!))
        (rv (pairFirst rot))]
    (do (assert (and (not (listEmpty? el.bodies)) (stringContains? (stringJoin el.bodies " ") "emptyLength")) (str "an emptyLength call leaves a body file named by its outcome: " (stringJoin el.bodies " ")))
        (assert (and (stringContains? el.bodyText "\"messages\"") (stringContains? el.bodyText "\"hi\"") (not (stringContains? el.bodyText "test-key")) (not (stringContains? (stringLower el.bodyText) "authorization"))) (str "the body file holds the request JSON and no auth: " el.bodyText))
        (assert (and (stringContains? el.respText "thinking thinking thinking") (not (stringContains? el.respText "test-key")) (<= (stringLength el.respText) 4096)) (str "an emptyLength call also leaves the first 4 KB of the reply it got, so the next cause can be read: " el.respText))
        (assert (and (not (listEmpty? (filter (fn [(n String)] -> Bool (stringContains? n "emptyLengthResp")) el.bodies))) (listEmpty? (filter (fn [(n String)] -> Bool (stringContains? n "emptyLengthResp")) good.bodies))) "the reply file exists for the emptyLength call and not for an ok call")
        (assert (let [(sse (str "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\n: keepalive\n\ndata: {\"a\":1}\n\ndata: {\"b\":2}\n\n"))
                      (big (ch/respSample (stringRepeat "data: {\"reasoning_content\":\"xxxxxxxxxx\"}\n\n" 2000)))]
                  (and (= (ch/respSample sse) "data: {\"a\":1}\ndata: {\"b\":2}") (<= (stringLength big) 4096) (stringStartsWith? big "data: ")))
                "respSample keeps data lines only, never the status line or headers, and at most 4096 chars")
        (assert (stringContains? (stringJoin f503.bodies " ") "http503") (str "a 5xx call leaves a body file: " (stringJoin f503.bodies " ")))
        (assert (and (= good.status 200) (listEmpty? good.bodies)) (str "an ok call leaves no body file: " (stringJoin good.bodies " ")))
        (assert (pairSecond rot) "every capture wrote and rotated without error")
        (assert (= (optionOr (listHead rv) "") "50") (str "rotation keeps 50 files: " (stringJoin rv " ")))
        (assert (and (= (optionOr (listGet rv 1) "") "5") (= (optionOr (listGet rv 2) "") "54")) (str "the oldest 5 are dropped, the newest kept: " (stringJoin rv " | ")))
        true))
