(module asl-net/tests/httpServerTest
  :x [runTests]
  :i [(asl-net/reactor :a r) (asl-net/httpServer :a hsv) (asl-http/server :a s)])

fn requestConn input: String -> r/Connection
  (r/Connection :fd 7 :connId 9 :buffer input :lastActivityNs 0 :chunkedMode false)

fn route ev: r/HttpEvent -> s/HttpReply
  (cond
    ((= ev.path "/hello") (s/makeReply 200 (list (pair "Content-Type" "text/plain")) "hi"))
    ((= ev.path "/echo") (s/makeReply 200 (list) ev.body))
    (else (s/makeReply 404 (list) "nope")))

fn writeAll! fd: Int64 data: String offset: Int64 -> (Result Int64 String)
  (if (>= offset (stringLength data)) (ok offset)
    (match (fdWrite fd (optionOr (stringSlice data offset (stringLength data)) ""))
      ((err e) (err e))
      ((ok n) (if (<= n 0) (err "ERR_WRITE_ZERO") (writeAll! fd data (+ offset n))))))

fn readAll! fd: Int64 acc: String deadline: Int64 -> String
  (if (> (monotonicNs) deadline) acc
    (match (fdPoll (list (pair fd 1)) 100)
      ((err _) acc)
      ((ok ready)
        (if (listEmpty? ready) acc
          (match (fdRead fd 4096)
            ((err _) acc)
            ((ok data) (if (= (stringLength data) 0) acc (readAll! fd (str acc data) deadline))))))))

fn atEof? fd: Int64 -> Bool
  (match (fdPoll (list (pair fd 1)) 500)
    ((err _) false)
    ((ok ready) (if (listEmpty? ready) false (match (fdRead fd 16) ((ok d) (= (stringLength d) 0)) ((err _) false)))))

fn requestsOf events: (List r/HttpEvent) -> (List r/HttpEvent)
  (filter (fn [(e r/HttpEvent)] -> Bool (= e.kind "request")) events)

fn errorsOf events: (List r/HttpEvent) -> (List r/HttpEvent)
  (filter (fn [(e r/HttpEvent)] -> Bool (= e.kind "error")) events)

; (:m :do "raw byte fixtures framed without a socket")
fn testRawFixtures -> Bool
  (let [(pipelined (pairSecond (r/tryParseRequests (requestConn "GET /a HTTP/1.1\r\nHost: x\r\n\r\nPOST /b HTTP/1.0\r\nContent-Length: 3\r\n\r\nabcGET /c HTTP/1.1\r\nConnection: close\r\n\r\n") 8192)))
        (reqs (requestsOf pipelined))
        (first (optionOr (listHead reqs) (r/mkRequestEvent 0 "" "" (list) "")))
        (second (optionOr (listGet reqs 1) (r/mkRequestEvent 0 "" "" (list) "")))
        (third (optionOr (listGet reqs 2) (r/mkRequestEvent 0 "" "" (list) "")))]
    (assert (= (listLength reqs) 3) "three pipelined requests framed")
    (assert (and (= first.version "HTTP/1.1") (= second.version "HTTP/1.0")) "request version is carried to the handler layer")
    (assert (= second.body "abc") "Content-Length body")
    (assert (and (s/keepAliveFor first.version first.headers) (not (s/keepAliveFor second.version second.headers)) (not (s/keepAliveFor third.version third.headers))) "keep-alive decision per request")
    (let [(chunked (requestsOf (pairSecond (r/tryParseRequests (requestConn "POST /e HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n3\r\nabc\r\n2;ext=1\r\nde\r\n0\r\n\r\n") 8192))))]
      (assert (= (listLength chunked) 1) "chunked request framed")
      (assert (= (optionOr (listHead chunked) (r/mkRequestEvent 0 "" "" (list) "")).body "abcde") "chunk sizes and extension decoded"))
    (let [(partial (r/tryParseRequests (requestConn "POST /p HTTP/1.1\r\nContent-Length: 10\r\n\r\nabc") 8192))]
      (assert (listEmpty? (pairSecond partial)) "a short body waits"))
    true)

fn errorFor input: String -> (Pair Int64 String)
  (let [(evs (errorsOf (pairSecond (r/tryParseRequests (requestConn input) 8192))))
        (e (optionOr (listHead evs) (r/mkErrorEvent 0 0 "NONE")))
        (typed (s/classifyParseError e.reason))]
    (pair typed.statusCode typed.code))

fn testMalformed -> Bool
  (do
    (assert (= (pairFirst (errorFor "GARBAGE\r\n\r\n")) 400) "one-token request line is 400")
    (assert (= (pairSecond (errorFor "GARBAGE\r\n\r\n")) "ERR_HTTP_MALFORMED_REQUEST_LINE") "typed code for a one-token request line")
    (assert (= (pairFirst (errorFor "GET / HTTP/1.1\r\nNoColonHere\r\n\r\n")) 400) "header without colon is 400")
    (assert (= (pairFirst (errorFor "POST / HTTP/1.1\r\nContent-Length: abc\r\n\r\n")) 400) "non-numeric Content-Length is 400")
    (assert (= (pairFirst (errorFor "POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\nzz\r\n")) 400) "bad chunk size is 400")
    (assert (= (pairFirst (errorFor "GET / FTP/1.1\r\n\r\n")) 505) "non-HTTP version is 505")
    true)

fn listenOn! cfg: r/ServerConfig -> (Result (Pair r/Server Int64) String)
  (match (r/httpListen! 0 cfg)
    ((err e) (err e))
    ((ok server)
      (match (sockLocalPort server.listenerFd)
        ((err e) (do (fdClose server.listenerFd) (err e)))
        ((ok port) (ok (pair server port))))))

fn expectedHello -> String
  "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 2\r\nConnection: keep-alive\r\n\r\nhi"

; (:m :do "real loopback on an ephemeral port, in-process server stepped by the test, every wait bounded")
fn testLoopbackKeepAlive! -> Bool
  (match (listenOn! (r/ServerConfig :maxHeaderBytes 8192 :clientTimeoutMs 5000 :maxConnections 16))
    ((err e) (do (assert false (str "listen: " e)) false))
    ((ok lp)
      (let [(server (pairFirst lp))
            (port (pairSecond lp))]
        (match (tcpConnect port)
          ((err e) (do (fdClose server.listenerFd) (assert false (str "connect: " e)) false))
          ((ok cfd)
            (let [(wire (str "GET /hello HTTP/1.1\r\nHost: x\r\n\r\n"
                             "POST /echo HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n3\r\nabc\r\n2\r\nde\r\n0\r\n\r\n"
                             "HEAD /hello HTTP/1.1\r\nHost: x\r\n\r\n"))
                  (_ (writeAll! cfd wire 0))]
              (match (hsv/serveRequests! server route 60 3)
                ((err e) (do (fdClose cfd) (fdClose server.listenerFd) (assert false (str "serve: " e)) false))
                ((ok res)
                  (let [(got (readAll! cfd "" (+ (monotonicNs) 2000000000)))
                        (expected (str (expectedHello)
                                       "HTTP/1.1 200 OK\r\nContent-Length: 5\r\nConnection: keep-alive\r\n\r\nabcde"
                                       "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 2\r\nConnection: keep-alive\r\n\r\n"))]
                    (assert (= res.handled 3) "three pipelined requests handled")
                    (assert (listEmpty? res.failures) "no write failures")
                    (assert (= got expected) (str "exact wire bytes for GET, chunked POST and HEAD: " got))
                    (assert (= (r/serverConnCount res.server) 1) "keep-alive: connection stays open")
                    (let [(_w (writeAll! cfd "GET /nothere HTTP/1.1\r\nHost: x\r\n\r\n" 0))]
                      (match (hsv/serveRequests! res.server route 20 1)
                        ((err e) (do (assert false (str "serve2: " e)) false))
                        ((ok res2)
                          (assert (stringStartsWith? (readAll! cfd "" (+ (monotonicNs) 2000000000)) "HTTP/1.1 404 Not Found\r\n") "second request on the same connection is answered")
                          (let [(_c (writeAll! cfd "GET /hello HTTP/1.0\r\n\r\n" 0))]
                            (match (hsv/serveRequests! res2.server route 20 1)
                              ((err e) (do (assert false (str "serve3: " e)) false))
                              ((ok res3)
                                (let [(last (readAll! cfd "" (+ (monotonicNs) 2000000000)))]
                                  (assert (stringContains? last "Connection: close") "HTTP/1.0 reply says close")
                                  (assert (atEof? cfd) "peer sees EOF after a closing reply")
                                  (assert (= (r/serverConnCount res3.server) 0) "closed connection is dropped")
                                  (assert (ok? (hsv/shutdownServer! res3.server)) "graceful shutdown")
                                  (do (fdClose cfd) true)))))))))))))))))

fn testLoopbackMalformed! -> Bool
  (match (listenOn! (r/ServerConfig :maxHeaderBytes 128 :clientTimeoutMs 5000 :maxConnections 16))
    ((err e) (do (assert false (str "listen: " e)) false))
    ((ok lp)
      (let [(server (pairFirst lp))
            (port (pairSecond lp))]
        (match (tcpConnect port)
          ((err e) (do (fdClose server.listenerFd) (assert false (str "connect: " e)) false))
          ((ok cfd)
            (let [(_w (writeAll! cfd "GARBAGE\r\n\r\n" 0))]
              (match (hsv/serveRequests! server route 8 0)
                ((err e) (do (fdClose cfd) (fdClose server.listenerFd) (assert false (str "serve: " e)) false))
                ((ok res)
                  (let [(got (readAll! cfd "" (+ (monotonicNs) 2000000000)))]
                    (assert (stringStartsWith? got "HTTP/1.1 400 Bad Request\r\n") (str "malformed request line is answered 400: " got))
                    (assert (stringEndsWith? got "ERR_HTTP_MALFORMED_REQUEST_LINE") "400 body is the typed error code")
                    (assert (atEof? cfd) "connection closes after the 400")
                    (assert (= (r/serverConnCount res.server) 0) "no connection left after the 400")
                    (match (tcpConnect port)
                      ((err e) (do (assert false (str "connect2: " e)) false))
                      ((ok cfd2)
                        (let [(_b (writeAll! cfd2 (str "GET / HTTP/1.1\r\nX-Big: " (stringJoin (map (fn [_] "X") (range 0 300)) "") "\r\n\r\n") 0))]
                          (match (hsv/serveRequests! res.server route 8 0)
                            ((err e) (do (assert false (str "serve2: " e)) false))
                            ((ok res2)
                              (assert (stringStartsWith? (readAll! cfd2 "" (+ (monotonicNs) 2000000000)) "HTTP/1.1 431 ") "oversize header is answered 431")
                              (assert (ok? (hsv/shutdownServer! res2.server)) "shutdown")
                              (do (fdClose cfd) (fdClose cfd2) true)))))))))))))))

fn ! runTests -> Bool
  (do
    (assert (testRawFixtures) "raw byte fixtures")
    (assert (testMalformed) "malformed requests")
    (assert (testLoopbackKeepAlive!) "loopback keep-alive")
    (assert (testLoopbackMalformed!) "loopback malformed")
    true)
