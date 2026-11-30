(module asl-net/childStream
  :x [ChildStream ChildEvent
      makeChildStream childStreamStart! childStreamPoll! childStreamStop!
      childStreamRestarts childStreamLines childStreamRunning?
      parseLineEvent lineKind]
  :i [(asl-net/reactor :a r) (asl-tools/fleet/run :a fr)])

(schema ChildEvent
  (:f kind String)
  (:f text String)
  (:f seq Int64)
  (:f pid Int64))

(schema ChildStream
  (:f argv (List String))
  (:f cwd String)
  (:f env (List String))
  (:f reactor r/Reactor)
  (:f pid Int64)
  (:f stdoutFd Int64)
  (:f errFd Int64)
  (:f buffer String)
  (:f seq Int64)
  (:f restarts Int64)
  (:f maxRestarts Int64)
  (:f backoffMs Int64)
  (:f running Bool)
  (:f tag String))

fn makeChildStream argv: (List String) cwd: String env: (List String) maxRestarts: Int64 backoffMs: Int64 -> ChildStream
  (ChildStream
    :argv argv
    :cwd cwd
    :env env
    :reactor (r/makeReactor 64)
    :pid 0
    :stdoutFd -1
    :errFd -1
    :buffer ""
    :seq 0
    :restarts 0
    :maxRestarts (if (< maxRestarts 0) 0 maxRestarts)
    :backoffMs (if (< backoffMs 0) 0 backoffMs)
    :running false
    :tag "child-stream")

fn lineKind line: String -> String
  (let [(t (stringTrim line))]
    (cond
      ((stringStartsWith? t "{") "json")
      ((stringStartsWith? t "[") "json")
      (else "asn")))

fn parseLineEvent line: String seq: Int64 pid: Int64 -> ChildEvent
  (ChildEvent :kind (lineKind line) :text line :seq seq :pid pid)

fn childStreamRestarts cs: ChildStream -> Int64
  cs.restarts

fn childStreamLines cs: ChildStream -> Int64
  cs.seq

fn childStreamRunning? cs: ChildStream -> Bool
  cs.running

fn hasError? events: (List ChildEvent) -> Bool
  (listAny? (fn [(e ChildEvent)] -> Bool (= e.kind "error")) events)

fn ! spawnChild! cs: ChildStream -> (Result ChildStream String)
  (match (fr/spawnSep cs.argv cs.cwd cs.env)
    ((err po) (err (str "ERR_CHILD_SPAWN: " po.stderr)))
    ((ok run)
      (match (r/reactorRegister cs.reactor run.outFd (r/EVENT_READ) cs.tag)
        ((err e)
          (do
            (fr/killTree! run.pid)
            (procWaitPid run.pid false)
            (fdClose run.outFd)
            (fdClose run.errFd)
            (err e)))
        ((ok reactor1)
          (ok (with cs
                :reactor reactor1
                :pid run.pid
                :stdoutFd run.outFd
                :errFd run.errFd
                :buffer ""
                :running true))))))

fn ! childStreamStart! cs: ChildStream -> (Result ChildStream String)
  (spawnChild! cs)

fn ! readLines! cs: ChildStream -> (Pair ChildStream (List ChildEvent))
  (match (fdRead cs.stdoutFd 65536)
    ((err e)
      (if (= e "wouldBlock")
        (pair cs (list))
        (pair cs (list (ChildEvent :kind "error" :text e :seq cs.seq :pid cs.pid)))))
    ((ok data)
      (if (stringEmpty? data)
        (pair cs (list))
        (let [(buf (str cs.buffer data))
              (parts (stringSplit buf "\n"))
              (complete (filter (fn [(line String)] -> Bool (not (stringEmpty? line)))
                                (listTake parts (- (listLength parts) 1))))
              (rest (optionOr (listLast parts) ""))
              (folded (fold (fn [(acc (Pair Int64 (List ChildEvent))) (line String)] -> (Pair Int64 (List ChildEvent))
                              (let [(s (pairFirst acc))
                                    (ev (parseLineEvent line s cs.pid))]
                                (pair (+ s 1) (listAppend (pairSecond acc) (list ev)))))
                            (pair cs.seq (list)) complete))]
          (pair (with cs :buffer rest :seq (pairFirst folded))
                (pairSecond folded))))))

fn ! drainTail! cs: ChildStream rounds: Int64 -> (Pair ChildStream (List ChildEvent))
  (if (<= rounds 0)
    (pair cs (list))
    (let [(r (readLines! cs))
          (evs (pairSecond r))]
      (if (or (listEmpty? evs) (hasError? evs))
        r
        (let [(more (drainTail! (pairFirst r) (- rounds 1)))]
          (pair (pairFirst more) (listAppend evs (pairSecond more)))))))

fn ! closeChild! cs: ChildStream -> ChildStream
  (let [(_ (fdClose cs.stdoutFd))
        (_ (fdClose cs.errFd))
        (unreg (r/reactorUnregister cs.reactor cs.stdoutFd))
        (reactor1 (match unreg ((ok rr) rr) ((err _) cs.reactor)))]
    (with cs :reactor reactor1 :running false :stdoutFd -1 :errFd -1 :buffer ""))

fn ! maybeRestart! cs: ChildStream -> (Pair ChildStream (List ChildEvent))
  (if (>= cs.restarts cs.maxRestarts)
    (pair cs (list))
    (let [(_ (match (fdPoll (list) cs.backoffMs) ((ok _) ()) ((err _) ())))
          (spawned (spawnChild! cs))]
      (match spawned
        ((err e) (pair cs (list (ChildEvent :kind "error" :text e :seq cs.seq :pid 0))))
        ((ok cs1)
          (let [(cs1b ChildStream cs1) (cs2 (with cs1b :restarts (+ cs.restarts 1)))
                (evt (ChildEvent :kind "restart" :text (stringFromInt64 cs2.restarts) :seq cs2.seq :pid cs2.pid))]
            (pair cs2 (list evt)))))))

fn ! checkExit! cs: ChildStream -> (Pair ChildStream (List ChildEvent))
  (if (not cs.running)
    (pair cs (list))
    (match (procWaitPid cs.pid true)
      ((err e) (pair cs (list (ChildEvent :kind "error" :text e :seq cs.seq :pid cs.pid))))
      ((ok status)
        (match status
          ((none) (pair cs (list)))
          ((some code)
            (let [(tail (drainTail! cs 8))
                  (cs1 (pairFirst tail))
                  (tailEvents (pairSecond tail))
                  (exitEvt (ChildEvent :kind "exit" :text (stringFromInt64 code) :seq cs1.seq :pid cs1.pid))
                  (closed (closeChild! cs1))
                  (restarted (maybeRestart! closed))]
              (pair (pairFirst restarted)
                    (listAppend tailEvents (cons exitEvt (pairSecond restarted))))))))))

fn ! childStreamPoll! cs: ChildStream timeoutMs: Int64 -> (Result (Pair ChildStream (List ChildEvent)) String)
  (if (not cs.running)
    (ok (pair cs (list)))
    (match (r/reactorPoll cs.reactor timeoutMs)
      ((err e) (err e))
      ((ok polled)
        (let [(reactor1 (pairFirst polled))
              (revents (pairSecond polled))
              (ours (filter (fn [(ev r/ReactorEvent)] -> Bool (= ev.fd cs.stdoutFd)) revents))
              (cs1 (with cs :reactor reactor1))
              (readRes (if (listEmpty? ours) (pair cs1 (list)) (readLines! cs1)))
              (cs2 (pairFirst readRes))
              (lineEvents (pairSecond readRes))
              (exitRes (checkExit! cs2))
              (cs3 (pairFirst exitRes))
              (exitEvents (pairSecond exitRes))]
          (ok (pair cs3 (listAppend lineEvents exitEvents)))))))

fn ! childStreamStop! cs: ChildStream -> ChildStream
  (if (not cs.running)
    cs
    (let [(_ (fr/killTree! cs.pid))
          (_ (procWaitPid cs.pid false))
          (closed (closeChild! cs))]
      closed))
