(module asl-net/httpServer
  :x [ServeResult handleEvent! serveStep! serveRequests! shutdownServer!]
  :i [(asl-net/reactor :a r) (asl-http/server :a s)])

(schema ServeResult (:f server r/Server) (:f handled Int64) (:f failures (List String)))

fn closeAfter! server: r/Server connId: Int64 -> (Result r/Server String)
  (r/httpClose! server connId)

fn respondThenClose! server: r/Server connId: Int64 reply: s/HttpReply isHead: Bool close: Bool -> (Pair r/Server (List String))
  (let [(fin (s/finalizeReply reply isHead close))]
    (match (r/httpRespond! server connId fin.statusCode fin.headers fin.body)
      ((err e)
        (match (closeAfter! server connId)
          ((ok srv) (pair srv (list (str "respond conn " (stringFromInt64 connId) ": " e))))
          ((err ce) (pair server (list (str "respond conn " (stringFromInt64 connId) ": " e "; close: " ce))))))
      ((ok srv)
        (if close
          (match (closeAfter! srv connId)
            ((ok srv2) (pair srv2 (list)))
            ((err ce) (pair srv (list (str "close conn " (stringFromInt64 connId) ": " ce)))))
          (pair srv (list))))))

fn handleEvent! server: r/Server handler: (Fn r/HttpEvent s/HttpReply) ev: r/HttpEvent -> (Pair r/Server (List String))
  (cond
    ((= ev.kind "request")
      (let [(keep (s/keepAliveFor ev.version ev.headers))]
        (respondThenClose! server ev.connId (handler ev) (= ev.method "HEAD") (not keep))))
    ((= ev.kind "error")
      (respondThenClose! server ev.connId (s/errorReply (s/classifyParseError ev.reason)) false true))
    (else (pair server (list))))

fn requestCount events: (List r/HttpEvent) -> Int64
  (listLength (filter (fn [(e r/HttpEvent)] -> Bool (= e.kind "request")) events))

fn handleAll! server: r/Server handler: (Fn r/HttpEvent s/HttpReply) events: (List r/HttpEvent) failures: (List String) -> (Pair r/Server (List String))
  (match (listHead events)
    ((none) (pair server failures))
    ((some ev)
      (let [(res (handleEvent! server handler ev))]
        (handleAll! (pairFirst res) handler (optionOr (listTail events) (list)) (listAppend failures (pairSecond res))))))

fn serveStep! server: r/Server handler: (Fn r/HttpEvent s/HttpReply) timeoutMs: Int64 -> (Result ServeResult String)
  (match (r/reactorStep! server timeoutMs)
    ((err e) (err e))
    ((ok stepped)
      (let [(events (pairSecond stepped))
            (res (handleAll! (pairFirst stepped) handler events (list)))]
        (ok (ServeResult :server (pairFirst res) :handled (requestCount events) :failures (pairSecond res))))))

fn serveLoop! server: r/Server handler: (Fn r/HttpEvent s/HttpReply) stepsLeft: Int64 want: Int64 handled: Int64 failures: (List String) -> (Result ServeResult String)
  (if (or (<= stepsLeft 0) (and (> want 0) (>= handled want)))
    (ok (ServeResult :server server :handled handled :failures failures))
    (match (serveStep! server handler 50)
      ((err e) (err e))
      ((ok st)
        (serveLoop! st.server handler (- stepsLeft 1) want (+ handled st.handled) (listAppend failures st.failures)))))

; (:m :ref WORKSPACE-HTTP-SERVER :do "bounded by construction: at most maxSteps reactor steps, and it returns early once want requests (want > 0) were answered")
fn serveRequests! server: r/Server handler: (Fn r/HttpEvent s/HttpReply) maxSteps: Int64 want: Int64 -> (Result ServeResult String)
  (serveLoop! server handler maxSteps want 0 (list))

fn closeConns! server: r/Server -> (Result r/Server String)
  (match (listHead server.connections)
    ((none) (ok server))
    ((some c)
      (match (r/httpClose! server c.connId)
        ((err e) (err e))
        ((ok srv) (closeConns! srv)))))

; (:m :ref WORKSPACE-HTTP-SERVER :do "graceful close: every open connection and then the listener are closed, the first failure is returned")
fn shutdownServer! server: r/Server -> (Result Bool String)
  (match (closeConns! server)
    ((err e) (err e))
    ((ok srv)
      (match (fdClose srv.listenerFd)
        ((err e) (err e))
        ((ok _) (ok true)))))
