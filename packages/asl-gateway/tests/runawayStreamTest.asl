(module aslGateway/tests/runawayStreamTest
  :x [runTests]
  :i [(chat :a ch)
      (server :a srv)
      (asl-tools/fleet/run :a fr)])

; (:m :ref GW-EMPTY-FAST :do "a streamed call that spends its reasoning bound with no content is cut by the reactor and retried at once without reasoning effort: over the real in-process link and curl against fixtures/runawayUpstream.asl (started through fleet/run.asl guardStart! with a deadline) the first request is cut mid-stream, the second carries effort none and answers, the ledger marks the cut row emptyLengthRetried and the retry ok; streamState judges partial streams")
fn configText dir: String base: String cap: String -> String
  (str "(:gateway :v 2 :ledgerPath \"" dir "/calls.asn\" :sharedUsagePath \"" dir "/shared.asn\""
       " :providers ((:provider :id syn :kind openai :base \"" base "\" :keyEnv \"SYN_TEST_KEY\" :retry (:max 0 :baseMs 1 :capMs 1 :reasoningCap " cap ")))"
       " :models ((:model :id s1 :provider syn :name \"syn-1017\" :stream true :effort low :timeoutSec 30))"
       " :intents ((:intent :id solo))"
       " :profiles ((:profile :id default :routes ((:intent solo :chain (s1)))))"
       " :uses ((:use :for default :profile default)))")

fn testEnv -> (Map String String)
  (mapSet (mapEmpty) "SYN_TEST_KEY" "test-key")

fn ! scratchBase -> String
  (let [(t (optionOr (envGet "TMPDIR") "/tmp"))] (if (stringEndsWith? t "/") (optionOr (stringSlice t 0 (- (stringLength t) 1)) t) t))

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

fn ! waitFile! p: String tries: Int64 -> String
  (if (<= tries 0) ""
    (match (fileReadString p)
      ((ok t) (if (stringEmpty? (stringTrim t)) (do (sleepMs 50) (waitFile! p (- tries 1))) (stringTrim t)))
      ((err _) (do (sleepMs 50) (waitFile! p (- tries 1))))))

fn ev reasoning: String content: String -> String
  (str "data: {\"choices\":[{\"index\":0,\"delta\":{" (if (stringEmpty? content) (str "\"reasoning_content\":\"" reasoning "\"") (str "\"content\":\"" content "\"")) "},\"finish_reason\":null}]}\n\n")

fn tiny r: String -> String
  (str "data: {\"id\":\"r1\",\"choices\":[{\"delta\":{\"reasoning_content\":\"" r "\"}}]}\n\n")

fn tinyContent c: String -> String
  (str "data: {\"id\":\"r1\",\"choices\":[{\"delta\":{\"content\":\"" c "\"}}]}\n\n")

; (:m :ref GW-EMPTY-FAST :do "one streamed token as a real provider sends it: a full chunk wrapper of about 230 bytes around 2 or 3 reasoning chars, so raw bytes run about 90 times the reasoning text")
fn wrapped r: String -> String
  (str "data: {\"id\":\"chatcmpl-0123456789abcdef\",\"object\":\"chat.completion.chunk\",\"created\":1764900000,\"model\":\"hf:deepseek-ai/DeepSeek-V4.1-Flash\",\"choices\":[{\"index\":0,\"delta\":{\"reasoning_content\":\"" r "\"},\"finish_reason\":null}]}\n\n")

fn pairOfTokens -> String
  (str (wrapped "ab") (wrapped "cde"))

fn testWrapped -> Bool
  (let [(capChars (/ (* 8000 5) 2))
        (early (str (stringRepeat (pairOfTokens) 150) "data: {\"id\":\"chat"))
        (late (str (stringRepeat (pairOfTokens) 4050) "data: {\"id\":\"chat"))
        (verdictEarly (ch/streamJudge early capChars))
        (verdictLate (ch/streamJudge late capChars))]
    (do (assert (>= (stringLength early) capChars) (str "300 tokens of wrapped events already pass the cap in raw bytes, the old trigger: " (stringFromInt64 (stringLength early))))
        (assert (and (= (pairFirst verdictEarly) "wait") (= (pairSecond verdictEarly) 750)) (str "cap 8000 does not cut at 300 tokens of reasoning: " (pairFirst verdictEarly) " " (stringFromInt64 (pairSecond verdictEarly))))
        (assert (and (= (pairFirst verdictLate) "runaway") (>= (pairSecond verdictLate) capChars)) (str "cap 8000 cuts once the reasoning passes 8000 tokens: " (pairFirst verdictLate) " " (stringFromInt64 (pairSecond verdictLate))))
        (assert (= (pairFirst (ch/streamJudge (str late (wrapped "x") "data: {\"choices\":[{\"delta\":{\"content\":\"hi\"}}]}\n\n" "data: {\"i") capChars)) "settled") "content after the reasoning settles the stream, whatever its length")
        true))

fn testState -> Bool
  (do (assert (= (ch/streamState (str (ev "think" "") (ev "more" "") "data: {\"choi")) "runaway") "reasoning events with a cut trailing event are a runaway")
      (assert (= (ch/streamState (str (ev "think" "") (ev "" "(:step") "data: {\"choi")) "settled") "content after reasoning settles the stream")
      (assert (= (ch/streamState "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\n: keepalive\n\n") "wait") "headers and keepalives decide nothing")
      (assert (= (ch/streamState (str (ev "think" "") "data: {\"choices\":[{\"delta\":{\"tool_calls\":[{\"index\":0,\"id\":\"c\",\"function\":{\"name\":\"f\",\"arguments\":\"\"}}]}}]}\n\n" "data: {\"x\"")) "settled") "a tool call settles the stream")
      (assert (= (ch/streamState (str "data: not json\n\n" "data: {\"x\"")) "wait") "an unparseable stream decides nothing and is never cut")
      (assert (= (ch/streamState (str (ev "think" "") "data: {oops}\n\n" (ev "more" "") "data: {\"choi")) "runaway") "an odd complete event between reasoning events does not drop the bound")
      (assert (= (ch/streamState (str (ev "think" "") "data: {\"error\":null,\"choices\":[{\"delta\":{\"reasoning_content\":\"a\"}}]}\n\n" "data: {\"choi")) "runaway") "a null error key is no error")
      (assert (= (ch/streamState (str (ev "think" "") "data: {\"error\":{\"message\":\"x\"}}\n\n" "data: {\"choi")) "settled") "a real error event settles the stream")
      (assert (= (ch/streamState (str ": keepalive\n\n" (stringRepeat (tiny "t") 40) "data: {\"id\":\"r1\",\"choices\":[{\"delta\":{\"reas")) "runaway") "small per-token events cut mid-event still judge the whole ones")
      (assert (= (ch/streamState (str (stringRepeat (tiny "t") 40) (tinyContent "x") "data: {\"id\":\"r1\",\"cho")) "settled") "content among small events settles")
      true)

fn ! testWire cap: String mode: String -> Bool
  (let [(here (resultOr (realPath ".") "."))
        (dir (str (scratchBase) "/gwRunaway-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (nowNs))))
        (_0 (do (dirCreate dir) (dirCreate (str dir "/.asl"))))
        (portFile (str dir "/port"))
        (seenFile (str dir "/seen"))
        (g (fr/guardStart! (list (str here "/bin/asl") "run" (str here "/asl/packages/asl-gateway/tests/fixtures/runawayUpstream.asl") portFile seenFile "60" mode) here (fr/childEnv (list)) (fr/limits 90 20)))
        (port (match g ((ok _) (waitFile! portFile 4000)) ((err _) "")))
        (_cfg (fileWrite (str dir "/.asl/gateway.asn") (str (configText dir (str "http://127.0.0.1:" port "/v1") cap) "\n")))
        (sent (if (stringEmpty? port)
                (err "no port")
                (match (srv/linkOpen! (mapSet (testEnv) "HOME" dir) dir dir (list))
                  ((err e) (err (str "linkOpen: " e)))
                  ((ok l) (pairSecond (srv/linkSend! l "POST" "/v1/chat/completions" (list (pair "Content-Type" "application/json") (pair "Accept" "application/json") (pair "X-ASL-Intent" "solo"))
                                                     "{\"messages\":[{\"role\":\"user\",\"content\":\"hi\"}],\"max_tokens\":10}" 60000))))))
        (out (match g ((ok gd) (fr/guardLoop gd)) ((err o) o)))
        (raw (match sent ((ok t) t) ((err e) (str "sendError " e))))
        (seen0 (stringReplace (resultOr (fileReadString (str seenFile ".0")) "") " " ""))
        (seen1 (stringReplace (resultOr (fileReadString (str seenFile ".1")) "") " " ""))
        (ledger (resultOr (fileReadString (str dir "/calls.asn")) ""))
        (tokens (optionOr (stringToInt64 (stringTrim (resultOr (fileReadString (str seenFile ".tokens")) ""))) -1))
        (caps (match (dirList (str dir "/.asl/run/usage/failBodies")) ((ok ns) (filter (fn [(n String)] -> Bool (stringContains? n "reasoningRunawayResp")) ns)) ((err _) (list))))
        (capText (match (listHead caps) ((some n) (resultOr (fileReadString (str dir "/.asl/run/usage/failBodies/" n)) "")) ((none) "")))
        (stubGone (fr/stubRemove!))
        (dropped (if (stringStartsWith? dir (str (scratchBase) "/gwRunaway-")) (removeTree! dir) false))]
    (do (assert stubGone "the stand-in host dir of this run is removed before any assert")
        (assert (and (ok? g) (not (stringEmpty? port))) (str "the runaway upstream started: " port))
        (assert (= out.exitCode 0) (str "the first request was cut by the gateway and the second was the effortless retry: exit " (stringFromInt64 out.exitCode) " " out.stderr))
        (assert (stringContains? seen0 "\"reasoning_effort\":\"low\"") (str "the first request kept the row effort: " seen0))
        (assert (stringContains? seen1 "\"reasoning_effort\":\"none\"") (str "the retry sent effort none: " seen1))
        (assert (stringContains? (stringReplace raw " " "") "(:stepok)") (str "the retry answers the caller: " raw))
        (assert (and (stringContains? ledger ":outcome \"emptyLengthRetried\"") (stringContains? ledger ":outcome \"ok\"")) (str "the cut row is marked emptyLengthRetried and the retry is ok: " ledger))
        (assert (not (listEmpty? caps)) (str "a cut stream leaves its reply sample under failBodies: " (stringJoin caps " ")))
        (assert (and (stringStartsWith? capText "data: ") (not (stringContains? capText "HTTP/1.1")) (<= (stringLength capText) 4096)) (str "the sample holds data lines only, at most 4096 chars: " capText))
        (assert (or (!= mode "wrapped") (and (>= tokens 7900) (< tokens 20000)))
                (str "wrapped per-token events (bytes far above chars): cap 8000 holds past 300 tokens and cuts once the reasoning passes the cap, tokens sent before the cut: " (stringFromInt64 tokens)))
        (assert dropped "the scratch home is removed")
        true))

fn ! runTests -> Bool
  (let [(a (and (testState) (testWrapped)))
        (w (testWire "10" ""))
        (f (testWire "12000" "finite"))
        (s (testWire "10" "small"))
        (r (testWire "8000" "wrapped"))]
    (and a (and w (and f (and s r)))))
