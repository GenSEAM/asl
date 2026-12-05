(module aslGateway/tests/clientGoneTest
  :x [runTests]
  :i [(asl-tools/fleet/readyWait :a sk) (asl-tools/fleet/run :a fr)])

; (:m :ref GW-CANCEL-ON-DISCONNECT :do "a real gateway with a concurrency-1 lane and a stub upstream that holds its first call forever: the client that hangs up has its upstream call killed, the slot is free within seconds so a second client is served, and the ledger holds one row with outcome clientGone")
(schema Stub (:f fd Int64) (:f input String) (:f held Bool))
(schema Live (:f listener Int64) (:f stubs (List Stub)) (:f seen (List String)))

fn ! nowMs! -> Int64
  (/ (monotonicNs) 1000000)

fn ! writeAll! fd: Int64 data: String -> Bool
  (if (stringEmpty? data) true
    (match (fdWrite fd data)
      ((err _) false)
      ((ok n) (if (<= n 0) false (writeAll! fd (optionOr (stringSlice data n (stringLength data)) ""))))))

fn headValue head: String name: String -> String
  (fold (fn [(acc String) (line String)] -> String
          (if (stringStartsWith? (stringLower line) (str (stringLower name) ":"))
            (stringTrim (optionOr (stringSlice line (+ (stringLength name) 1) (stringLength line)) "")) acc))
    "" (stringSplit head "\r\n"))

fn requestLine head: String -> String
  (let [(parts (stringSplit (optionOr (listHead (stringSplit head "\r\n")) "") " "))]
    (str (optionOr (listGet parts 0) "") " " (optionOr (listGet parts 1) "")))

fn completeRow raw: String -> (Option String)
  (match (stringIndexOf raw "\r\n\r\n")
    ((none) none)
    ((some end)
      (let [(head (optionOr (stringSlice raw 0 end) ""))
            (want (optionOr (stringToInt64 (headValue head "Content-Length")) 0))]
        (if (< (- (stringLength raw) (+ end 4)) want) none (some (requestLine head))))))

fn reply status: Int64 reason: String body: String -> String
  (str "HTTP/1.1 " (stringFromInt64 status) " " reason "\r\nContent-Type: application/json\r\nContent-Length: " (stringFromInt64 (stringLength body)) "\r\nConnection: close\r\n\r\n" body)

fn okReply -> String
  (reply 200 "OK" "{\"id\":\"stub\",\"object\":\"chat.completion\",\"model\":\"m-o\",\"choices\":[{\"index\":0,\"message\":{\"role\":\"assistant\",\"content\":\"served:m-o\"},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":1,\"completion_tokens\":1,\"total_tokens\":2}}")

fn ready? ready: (List (Pair Int64 Int64)) fd: Int64 -> Bool
  (listAny? (fn [(x (Pair Int64 Int64))] -> Bool (= (pairFirst x) fd)) ready)

; (:m :do "the first completed POST is held until its peer closes; later ones are answered at once")
fn ! stepStub! live: Live stub: Stub ready: (List (Pair Int64 Int64)) -> Live
  (let [(keep (fn [(st Stub) (lv Live)] -> Live (with lv :stubs (listAppend lv.stubs (list st)))))]
    (match (if stub.held none (completeRow stub.input))
      ((some row)
        (if (listEmpty? live.seen)
          (keep (with stub :held true) (with live :seen (listAppend live.seen (list row))))
          (do (writeAll! stub.fd (okReply)) (fdClose stub.fd) (with live :seen (listAppend live.seen (list row))))))
      ((none)
        (if (not (ready? ready stub.fd)) (keep stub live)
          (match (fdRead stub.fd 65536)
            ((err _) (do (fdClose stub.fd) live))
            ((ok chunk) (if (stringEmpty? chunk) (do (fdClose stub.fd) (with live :seen (listAppend live.seen (list "EOF")))) (keep (with stub :input (str stub.input chunk)) live))))))))

fn ! stepLive! live: Live ready: (List (Pair Int64 Int64)) -> Live
  (let [(accepted (if (ready? ready live.listener)
                    (match (sockAccept live.listener)
                      ((ok fd) (with live :stubs (listAppend live.stubs (list (Stub :fd fd :input "" :held false)))))
                      ((err _) live))
                    live))]
    (fold (fn [(acc Live) (s Stub)] -> Live (stepStub! acc s ready))
      (with accepted :stubs (list)) accepted.stubs))

; (:m :do "pump stub and client until the deadline or until the stop predicate holds")
fn ! pump! live: Live client: Int64 untilMs: Int64 stop: (fn [String Live] -> Bool) got: String -> (Pair Live String)
  (if (or (>= (nowMs!) untilMs) (stop got live)) (pair live got)
    (let [(watch (listAppend (list (pair live.listener 1) (pair client 1)) (map (fn [(s Stub)] -> (Pair Int64 Int64) (pair s.fd 1)) live.stubs)))]
      (match (fdPoll watch 50)
        ((err _) (pump! live client untilMs stop got))
        ((ok ready)
          (let [(live2 (stepLive! live ready))
                (got2 (if (and (> client 0) (ready? ready client))
                        (match (fdRead client 65536) ((ok chunk) (str got chunk)) ((err _) got))
                        got))]
            (pump! live2 client untilMs stop got2))))))

fn ! scratch! -> String
  (let [(d (str "/tmp/gwClientGone-" (procSelf) "-" (nowNs)))
        (_ (dirCreate d))
        (_2 (dirCreate (str d "/.asl")))]
    d)

fn ! dropTree! dir: String -> Bool
  (let [(subs (resultOr (dirList dir) (list)))
        (_ (map (fn [(n String)] -> Bool (if (ok? (pathRemove (str dir "/" n))) true (dropTree! (str dir "/" n)))) subs))]
    (ok? (pathRemove dir)))

fn ! cacheEnvRow! -> String
  (str "ASL_NATIVE_CLI_CACHE=" (optionOr (envGet "ASL_NATIVE_CLI_CACHE") (str (optionOr (envGet "HOME") "/tmp") "/.asl/run/nativeCli")))

fn ! hostExe! -> String
  (optionOr (envGet "ASL_HOST") (resultOr (realPath "bin/asl") "bin/asl"))

fn ! settle! g: fr/Guarded tries: Int64 -> Bool
  (let [(st (fr/guardAdvance! g))]
    (match st.out
      ((some _) true)
      ((none) (if (<= tries 0) false (do (fdPoll (fr/guardFds st.guard) 20) (settle! st.guard (- tries 1)))))))

fn countOf rows: (List String) prefix: String -> Int64
  (listLength (filter (fn [(r String)] -> Bool (stringStartsWith? r prefix)) rows))

fn ! runTests -> Bool
  (let [(dir (scratch!))
        (listener (resultOr (tcpListen 0) -1))
        (stubPort (resultOr (sockLocalPort listener) 0))
        (base (str "http://127.0.0.1:" (stringFromInt64 stubPort)))
        (cfg (str "(:gateway :v 2 :providers ((:provider :id fixa :kind openai :base \"" base "/v1\" :keyEnv FIXA_KEY))"
                  " :models ((:model :id mA :provider fixa :name \"m-a\" :tier paid :costMicros 100))"
                  " :limits ((:limit :provider fixa :scope model :model mA :concurrency 1))"
                  " :profiles ((:profile :id default :routes ((:intent any :chain (mA))))) :uses ((:use :for default :profile default)))\n"))
        (_ (fileWrite (str dir "/.asl/gateway.asn") cfg))
        (readyPath (str dir "/ready"))
        (argv (list "/bin/sh" "-c" (str "exec " (hostExe!) " run asl/packages/asl-gateway/src/server.asl serve --port 0 --upstream " base "/v1 --ready " readyPath " 2>" dir "/gateway.err")))
        (env (fr/childEnv (list (str "HOME=" dir) (str "ASL_GATEWAY_ROOT=" dir) (str "ASL_CALIBRATION_INDEX=" dir "/absent.asn") "FIXA_KEY=aKey" (cacheEnvRow!))))
        (started (fr/guardStart! argv "." env (fr/limits 180 40)))]
    (match started
      ((err po) (do (fdClose listener) (dropTree! dir) (assert false (str "gateway did not start: " po.stderr)) false))
      ((ok g)
        (let [(port (sk/waitPort! readyPath g.run.pid))
              (c1 (if (> port 0) (resultOr (tcpConnect port) -1) -1))
              (body "{\"messages\":[{\"role\":\"user\",\"content\":\"route me\"}]}")
              (req (str "POST /v1/chat/completions HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Type: application/json\r\nContent-Length: " (stringFromInt64 (stringLength body)) "\r\nConnection: close\r\n\r\n" body))
              (sent1 (if (> c1 0) (writeAll! c1 req) false))
              (live0 (Live :listener listener :stubs (list) :seen (list)))
              (held (pump! live0 c1 (+ (nowMs!) 20000) (fn [(got String) (lv Live)] -> Bool (>= (countOf lv.seen "POST ") 1)) ""))
              (_c1 (if (> c1 0) (ok? (fdClose c1)) true))
              (t0 (nowMs!))
              (c2 (if (> port 0) (resultOr (tcpConnect port) -1) -1))
              (sent2 (if (> c2 0) (writeAll! c2 req) false))
              (second (pump! (pairFirst held) c2 (+ t0 12000) (fn [(got String) (lv Live)] -> Bool (stringContains? got "served:")) ""))
              (freedMs (- (nowMs!) t0))
              (ledger (resultOr (fileReadString (str dir "/.asl/run/usage/gatewayCalls.asn")) ""))
              (killed (do (fr/killTree! g.run.pid) (settle! g 100)))
              (_3 (do (if (> c2 0) (ok? (fdClose c2)) true) (fdClose listener)))
              (err (resultOr (fileReadString (str dir "/gateway.err")) ""))
              (cleaned (dropTree! dir))]
          (do
            (assert (and (> port 0) sent1 sent2) (str "gateway up and both requests sent: " err))
            (assert (>= (countOf (pairFirst held).seen "POST ") 1) "the stub received the first call and held it")
            (assert (stringContains? (pairSecond second) "served:m-o") (str "the second client is admitted and served after the first hung up, within 12 s: [" (pairSecond second) "] err=" err " ledger=" ledger " seen=" (stringJoin (pairFirst second).seen ";")))
            (assert (< freedMs 12000) (str "the slot was free within seconds: " (stringFromInt64 freedMs) " ms"))
            (assert (stringContains? ledger ":outcome \"clientGone\"") (str "the ledger holds a clientGone row: " ledger))
            (assert (= (countOf (pairFirst second).seen "POST ") 2) "no retry: the stub saw exactly two calls, one per client")
            (assert killed "the gateway tree is stopped")
            (and killed cleaned))))))
