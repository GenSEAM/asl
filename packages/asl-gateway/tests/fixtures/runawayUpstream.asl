(module aslGateway/tests/fixtures/runawayUpstream
  :x [main]
  :i [])

; (:m :ref GW-EMPTY-FAST :do "stand-in for a streamed reasoning runaway: bin/asl run runawayUpstream.asl PORTFILE SEENFILE DEADLINESEC [finite] answers two requests in turn; one asking reasoning_effort none gets a short content stream, any other gets reasoning chunks with no content for far longer than a gateway bound, so it ends only when the gateway closes the connection; SEENFILE keeps both requests; with finite the runaway is 38 chunks (about 41200 wire bytes, under the old 42000 cut) and ends by itself, so exit 3 means the gateway never cut it; exit 0 when the second request was the effortless retry, 3 when the first ran to its end unclosed")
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
            (stringTrim (optionOr (stringSlice line (+ (stringLength name) 1) (stringLength line)) ""))
            acc))
        ""
        (stringSplit head "\r\n"))

fn requestDone? raw: String -> Bool
  (match (stringIndexOf raw "\r\n\r\n")
    ((none) false)
    ((some at)
      (let [(head (optionOr (stringSlice raw 0 at) ""))
            (want (optionOr (stringToInt64 (headValue head "Content-Length")) 0))]
        (>= (- (stringLength raw) (+ at 4)) want))))

fn ! readRequest! fd: Int64 deadline: Int64 acc: String -> String
  (if (or (requestDone? acc) (>= (nowMs!) deadline)) acc
    (match (fdPoll (list (pair fd 1)) 100)
      ((err _) acc)
      ((ok ready)
        (if (listEmpty? ready) (readRequest! fd deadline acc)
          (match (fdRead fd 65536)
            ((err _) acc)
            ((ok chunk) (if (stringEmpty? chunk) acc (readRequest! fd deadline (str acc chunk)))))))))

fn thinkChunk -> String
  (str "data: {\"id\":\"r1\",\"model\":\"syn-1017\",\"choices\":[{\"index\":0,\"delta\":{\"reasoning_content\":\"" (stringRepeat "think " 160) "\"},\"finish_reason\":null}]}\n\n")

fn ! runaway! fd: Int64 left: Int64 -> Bool
  (if (<= left 0) true
    (if (not (writeAll! fd (thinkChunk))) false
      (do (sleepMs 20) (runaway! fd (- left 1)))))

fn ! answer! fd: Int64 raw: String finite: Bool -> Int64
  (let [(flat (stringReplace raw " " ""))
        (head "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\nConnection: close\r\n\r\n")]
    (if (stringContains? flat "\"reasoning_effort\":\"none\"")
      (do (writeAll! fd (str head "data: {\"id\":\"r2\",\"model\":\"syn-1017\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"(:step ok)\"},\"finish_reason\":\"stop\"}]}\n\ndata: {\"id\":\"r2\",\"model\":\"syn-1017\",\"choices\":[],\"usage\":{\"prompt_tokens\":7,\"completion_tokens\":3,\"total_tokens\":10}}\n\ndata: [DONE]\n\n"))
          2)
      (do (writeAll! fd head)
          (if (runaway! fd (if finite 38 400)) 3 1))))

fn ! serve! listener: Int64 deadline: Int64 seenFile: String n: Int64 last: Int64 finite: Bool -> Int64
  (if (>= n 2) last
    (match (fdPoll (list (pair listener 1)) (max 1 (- deadline (nowMs!))))
      ((err _) 4)
      ((ok ready)
        (if (listEmpty? ready) 5
          (match (sockAccept listener)
            ((err _) 4)
            ((ok fd)
              (let [(raw (readRequest! fd (+ (nowMs!) 10000) ""))
                    (_ (fileWrite (str seenFile "." (stringFromInt64 n)) raw))
                    (r (answer! fd raw finite))
                    (_2 (fdClose fd))]
                (if (= r 3) 3 (serve! listener deadline seenFile (+ n 1) r finite)))))))))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(portFile (optionOr (listGet args 0) ""))
        (seenFile (optionOr (listGet args 1) ""))
        (deadlineSec (optionOr (stringToInt64 (optionOr (listGet args 2) "")) 60))]
    (match (tcpListen 0)
      ((err e) (err (str "tcpListen: " e)))
      ((ok listener)
        (match (sockLocalPort listener)
          ((err e) (err (str "sockLocalPort: " e)))
          ((ok port)
            (let [(_ (fileWrite (str portFile ".tmp") (str (stringFromInt64 port) "\n")))
                  (_2 (pathRename (str portFile ".tmp") portFile))
                  (code (serve! listener (+ (nowMs!) (* deadlineSec 1000)) seenFile 0 0 (= (optionOr (listGet args 3) "") "finite")))]
              (ok (if (= code 2) 0 code))))))))
