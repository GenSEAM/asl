(module aslGateway/tests/fixtures/runawayMultiUpstream
  :x [main]
  :i [])

; (:m :ref HUB-HANG-AFTER-CUT :do "stand-in for several concurrent streamed reasoning runaways: bin/asl run runawayMultiUpstream.asl PORTFILE SEENFILE DEADLINESEC accepts connections until the deadline and feeds every open one a reasoning chunk per round for 40 rounds and then holds the connection open silent, so only the client closing or killing curl ends it; a request asking reasoning_effort none gets a short content stream and is closed. Each request body is written to SEENFILE.<n>")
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

fn head -> String
  "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\nConnection: close\r\n\r\n"

fn shortAnswer -> String
  "data: {\"id\":\"r2\",\"model\":\"syn-1017\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"(:step ok)\"},\"finish_reason\":\"stop\"}]}\n\ndata: {\"id\":\"r2\",\"model\":\"syn-1017\",\"choices\":[],\"usage\":{\"prompt_tokens\":5,\"completion_tokens\":3,\"total_tokens\":8}}\n\ndata: [DONE]\n\n"

; (:m :do "one round: every open runaway connection gets a chunk, a failed write drops it")
fn ! feedOne! c: (Pair Int64 Int64) -> (Pair Int64 Int64)
  (if (>= (pairSecond c) 40)
    c
    (if (writeAll! (pairFirst c) (thinkChunk)) (pair (pairFirst c) (+ (pairSecond c) 1)) (do (fdClose (pairFirst c)) (pair (- 0 1) 0))))

fn ! feed! conns: (List (Pair Int64 Int64)) -> (List (Pair Int64 Int64))
  (filter (fn [(c (Pair Int64 Int64))] -> Bool (>= (pairFirst c) 0)) (map feedOne! conns))

fn ! serve! listener: Int64 deadline: Int64 seenFile: String n: Int64 conns: (List (Pair Int64 Int64)) -> Int64
  (if (>= (nowMs!) deadline)
    (do (fold (fn [(a Bool) (c (Pair Int64 Int64))] -> Bool (do (fdClose (pairFirst c)) a)) true conns) n)
    (match (fdPoll (list (pair listener 1)) 20)
      ((err _) 4)
      ((ok ready)
        (if (listEmpty? ready)
          (do (sleepMs 20) (serve! listener deadline seenFile n (feed! conns)))
          (match (sockAccept listener)
            ((err _) 4)
            ((ok fd)
              (let [(raw (readRequest! fd (+ (nowMs!) 10000) ""))
                    (_ (fileWrite (str seenFile "." (stringFromInt64 n)) raw))
                    (flat (stringReplace raw " " ""))]
                (if (stringContains? flat "\"reasoning_effort\":\"none\"")
                  (do (writeAll! fd (str (head) (shortAnswer))) (fdClose fd) (serve! listener deadline seenFile (+ n 1) conns))
                  (do (writeAll! fd (head)) (serve! listener deadline seenFile (+ n 1) (cons (pair fd 0) conns)))))))))))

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
                  (n (serve! listener (+ (nowMs!) (* deadlineSec 1000)) seenFile 0 (list)))]
              (ok 0)))))))
