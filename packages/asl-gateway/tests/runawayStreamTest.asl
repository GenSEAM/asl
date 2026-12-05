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

fn testState -> Bool
  (do (assert (= (ch/streamState (str (ev "think" "") (ev "more" "") "data: {\"choi")) "runaway") "reasoning events with a cut trailing event are a runaway")
      (assert (= (ch/streamState (str (ev "think" "") (ev "" "(:step") "data: {\"choi")) "settled") "content after reasoning settles the stream")
      (assert (= (ch/streamState "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\n: keepalive\n\n") "wait") "headers and keepalives decide nothing")
      (assert (= (ch/streamState (str (ev "think" "") "data: {\"choices\":[{\"delta\":{\"tool_calls\":[{\"index\":0,\"id\":\"c\",\"function\":{\"name\":\"f\",\"arguments\":\"\"}}]}}]}\n\n" "data: {\"x\"")) "settled") "a tool call settles the stream")
      (assert (= (ch/streamState (str "data: not json\n\n" "data: {\"x\"")) "settled") "an unparseable stream is never cut")
      true)

fn ! testWire cap: String finite: Bool -> Bool
  (let [(here (resultOr (realPath ".") "."))
        (dir (str (scratchBase) "/gwRunaway-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (nowNs))))
        (_0 (do (dirCreate dir) (dirCreate (str dir "/.asl"))))
        (portFile (str dir "/port"))
        (seenFile (str dir "/seen"))
        (g (fr/guardStart! (list (str here "/bin/asl") "run" (str here "/asl/packages/asl-gateway/tests/fixtures/runawayUpstream.asl") portFile seenFile "60" (if finite "finite" "")) here (fr/childEnv (list)) (fr/limits 90 20)))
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
        (stubGone (fr/stubRemove!))
        (dropped (if (stringStartsWith? dir (str (scratchBase) "/gwRunaway-")) (removeTree! dir) false))]
    (do (assert stubGone "the stand-in host dir of this run is removed before any assert")
        (assert (and (ok? g) (not (stringEmpty? port))) (str "the runaway upstream started: " port))
        (assert (= out.exitCode 0) (str "the first request was cut by the gateway and the second was the effortless retry: exit " (stringFromInt64 out.exitCode) " " out.stderr))
        (assert (stringContains? seen0 "\"reasoning_effort\":\"low\"") (str "the first request kept the row effort: " seen0))
        (assert (stringContains? seen1 "\"reasoning_effort\":\"none\"") (str "the retry sent effort none: " seen1))
        (assert (stringContains? (stringReplace raw " " "") "(:stepok)") (str "the retry answers the caller: " raw))
        (assert (and (stringContains? ledger ":outcome \"emptyLengthRetried\"") (stringContains? ledger ":outcome \"ok\"")) (str "the cut row is marked emptyLengthRetried and the retry is ok: " ledger))
        (assert dropped "the scratch home is removed")
        true))

fn ! runTests -> Bool
  (let [(a (testState))
        (w (testWire "10" false))
        (f (testWire "12000" true))]
    (and a (and w f)))
