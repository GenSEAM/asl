(module aslGateway/server
  :x [healthBody paramsFromRequest gatewayCliMode? hubStatusText! staleHeaderName staleHeaderLine staleMarked addConn requeueWriting stepWriting! failureReason busyOutcome busyOutcomeIn planOutcome breakerEvent! GatewayTurnVerdict Launch GatewayLoop linkOpen! linkSend! extractThinkBlocks detectEshViolation inspectCompletionTurn handleSyncIngest handleBrowserDispatch handleMediaDispatch gatewayHostPath! gatewayStatePath! ensureSessionHeader main mainWith withServedModel
      hubKeyRows hubKeyNames breakerStateFromConfig settledFailure! GatewayConn ConnPhase connReading connTimer connBucketWait connCli connWriting drive! hubLearnedFrom gatewayTurn! loopConns apiKindOf PendingCall packAttrib runEffect! budgetRefusal! cliAdmit! keyFilesWorldEnv! rampedWorldTable! acceptReq! finishReq! dispatch! HttpRequest sharedRollup seedSinceMs withServedModel]
  :i [(wire :a wire) (sync :a sync) (browser :a browser) (media :a media) (aslGateway/cliDispatch :a cli) (sessions :a ses) (binding :a bd) (asl-text/say :a sys) (asl-text/string :a ts)
      (aslGateway/chat :a ch) (aslGateway/upstream :a u) (aslGateway/config :a c) (aslGateway/poolDispatch :a pd) (aslGateway/breaker :a b)
      (aslGateway/dispatch :a dp) (aslGateway/plugin :a p) (aslGateway/usage :a g) (aslGateway/usageLedger :a ul) (aslGateway/limits :a lim) (aslGateway/admission :a adm) (aslGateway/learn :a ln) (aslGateway/router :a rt) (asl-json/json :a j)
      (aslGateway/subPace :a spc) (aslGateway/subsRefresh :a subsr) (aslGateway/affinity :a af) (aslGateway/omniApi :a om) (aslGateway/federation :a fed) (aslGateway/balancer :a bl) (aslGateway/rateLearn :a rl) (aslGateway/requestLog :a rq) (asl-http/http11 :a h) (aslGateway/getRoutes :a gr) (aslGateway/research :a rs) (aslGateway/search :a srch) (aslGateway/pyText :a pt) (asl-tools/fleet/run :a fr)])

(schema GatewayTurnVerdict
  (:f allowed Bool)
  (:f quarantinedThink Str)
  (:f cleanOutput Str)
  (:f toolCalls (List Str))
  (:f rejectionReason Str))

fn extractThinkBlocks text: Str -> (Pair Str Str)
  (let [(openTag "<think>")
        (closeTag "</think>")
        (idxOpen (stringIndexOf text openTag))]
    (match idxOpen
      ((none) (pair "" text))
      ((some o)
        (let [(afterOpen (optionOr (stringSlice text (+ o 7) (stringLength text)) ""))
              (idxClose (stringIndexOf afterOpen closeTag))]
          (match idxClose
            ((none) (pair (stringTrim afterOpen) (optionOr (stringSlice text 0 o) "")))
            ((some c)
              (let [(thinkContent (optionOr (stringSlice afterOpen 0 c) ""))
                    (prefix (optionOr (stringSlice text 0 o) ""))
                    (suffix (optionOr (stringSlice afterOpen (+ c 8) (stringLength afterOpen)) ""))
                    (remaining (stringTrim (str prefix " " suffix)))]
                (pair (stringTrim thinkContent) remaining))))))))

fn detectEshViolation text: Str -> Bool
  (let [(lower (stringLower text))]
    (and (or (stringContains? lower "test") (or (stringContains? lower "gate") (stringContains? lower "assert")))
         (or (stringContains? lower " pass") (or (stringContains? lower "verif") (stringContains? lower "clean")))))

fn inspectCompletionTurn rawText: Str hasVerifiedExec: Bool -> GatewayTurnVerdict
  (let [(demuxThink (extractThinkBlocks rawText))
        (thinkPart (pairFirst demuxThink))
        (remaining (pairSecond demuxThink))
        (demuxAsn (wire/demuxRawAsnTurn remaining))
        (uiPart (pairFirst demuxAsn))
        (toolPart (pairSecond demuxAsn))
        (isEsh (and (detectEshViolation uiPart) (not hasVerifiedExec)))]
    (if isEsh
      (GatewayTurnVerdict
        :allowed false
        :quarantinedThink thinkPart
        :cleanOutput "Action blocked by L7 Cognitive Gateway: verbal claim of test passage without verified execution receipt (ESH violation)."
        :toolCalls (list)
        :rejectionReason "Verbal self-declared execution without verified runtime proof (ESH violation)")
      (GatewayTurnVerdict
        :allowed true
        :quarantinedThink thinkPart
        :cleanOutput uiPart
        :toolCalls toolPart
        :rejectionReason "")))

fn handleSyncIngest rawPayload: Str -> (Pair Str Str)
  (let [(contentHash (sync/computeContentHash rawPayload))]
    (pair "ok" contentHash))

fn handleBrowserDispatch frame: browser/BrowserActionFrame -> browser/BrowserActionReceipt
  (browser/createErrorReceipt frame.actionId 0 "not_supported" "Browser dispatch not supported")

fn handleMediaDispatch req: media/MediaGenRequest -> media/MediaGenReceipt
  (media/createMediaReceipt req.requestId "not_supported" "" "" "" 0 0 0)

fn gatewayServerArg args: (List String) index: Int64 -> String
  (optionOr (listGet args index) "")

fn gatewayDropArgs args: (List String) -> (List String)
  (match (listTail args) ((some tail) tail) ((none) (list)))

fn gatewayFindArg args: (List String) flag: String fallback: String -> String
  (if (< (listLength args) 2) fallback
    (if (= (gatewayServerArg args 0) flag) (gatewayServerArg args 1)
      (gatewayFindArg (gatewayDropArgs args) flag fallback)))

; (:m this path must never collide with c/gatewayProfilesPath's home/.asl/gateway.asn, the real hand-maintained provider/model/profile config, or with ul/defaultLedgerPath's home/.asl/run/gatewayCalls.asn: gatewayStartWithHost! below unconditionally overwrites this path with a one-line run-state receipt, and a collision silently destroys whatever real file sits at the same path on every start; serverTest.asl's testStatePathIsolation asserts this directly so a future edit cannot reintroduce the collision)
fn ! gatewayStatePath! -> String
  (str (optionOr (envGet "HOME") "/tmp") "/.asl/run/gatewayState.asn")

fn ! gatewayReadyPath! -> String
  (str (gatewayStatePath!) ".ready")

fn gatewayNumberAfter text: String marker: String fallback: Int64 -> Int64
  (match (stringIndexOf text marker)
    ((none) fallback)
    ((some at)
      (let [(start (+ at (stringLength marker)))
            (tail (optionOr (stringSlice text start (stringLength text)) ""))
            (space (stringIndexOf tail " "))
            (close (stringIndexOf tail ")"))
            (end (if (some? space) (optionOr space (stringLength tail))
                  (if (some? close) (optionOr close (stringLength tail)) (stringLength tail))))
            (token (optionOr (stringSlice tail 0 end) ""))]
        (optionOr (stringToInt64 token) fallback))))

fn gatewayStateNumbers text: String -> (Pair Int64 Int64)
  (pair (gatewayNumberAfter text ":pid " 0) (gatewayNumberAfter text ":port " 0))

fn ! gatewayServiceOwnsPid! launch: Launch pid: Int64 -> Bool
  (if (<= pid 1) false
    (let [(ps (processRun (str "/bin/ps -p " pid " -o command=")))
          (cmd ps.stdout)]
      (and (= ps.exitCode 0)
        (and (stringContains? cmd " serve --port ")
          (or (stringContains? cmd launch.module) (stringContains? cmd " --ready "))))))

fn gatewaySafeShellArgAt? text: String index: Int64 -> Bool
  (if (>= index (stringLength text)) true
    (let [(character (optionOr (stringSlice text index (+ index 1)) ""))]
      (and (stringContains? "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._/:=-+%" character)
        (gatewaySafeShellArgAt? text (+ index 1)))))

fn gatewaySafeShellArg? text: String -> Bool
  (and (not (stringEmpty? text)) (gatewaySafeShellArgAt? text 0))

fn gatewayUpstreamPort upstream: String -> Int64
  (let [(scheme (stringIndexOf upstream "http://"))
        (after (if (some? scheme) (+ (optionOr scheme 0) 7) (stringLength upstream)))
        (tail (optionOr (stringSlice upstream after (stringLength upstream)) ""))
        (colon (stringIndexOf tail ":"))
        (hostPort (if (some? colon)
                    (optionOr (stringSlice tail (+ (optionOr colon 0) 1) (stringLength tail)) "")
                    ""))
        (slash (stringIndexOf hostPort "/"))
        (query (stringIndexOf hostPort "?"))
        (end (if (some? slash) (optionOr slash (stringLength hostPort))
              (if (some? query) (optionOr query (stringLength hostPort)) (stringLength hostPort))))]
    (optionOr (stringToInt64 (optionOr (stringSlice hostPort 0 end) "")) 0))

; (:m :ref GW-REQUEST-ACCOUNTING :do "the request accounting of gateway status, read from gatewayRequests.asn: requests accepted and not finished past :requestDeadlineSec (stuck, up to 5 ids) and requests that ended lost in the last 24 hours")
fn ! requestsStatusText! -> String
  (let [(home (optionOr (envGet "HOME") "."))
        (cfgPath (c/gatewayProfilesPath home))
        (text (if (fileExists? cfgPath) (resultOr (fileReadString cfgPath) "") ""))
        (rows (resultOr (rq/readReqs! (rq/reqPath home)) (list)))
        (now (nowMs!))
        (stuck (rq/stuckRows rows now (rq/requestDeadlineFromText text)))]
    (str " :requests (:stuck " (stringFromInt64 (listLength stuck)) " :stuckIds (" (stringJoin (map (fn [(r rq/ReqRow)] -> String (str "\"" r.id "\"")) (listTake stuck 5)) " ") ") :lost24h " (stringFromInt64 (rq/lostSince rows (- now 86400000))) ")"))

fn ! gatewayStatus! launch: Launch requestedPort: Int64 -> (Result Int64 String)
  (match (fileReadString (gatewayStatePath!))
    ((err _) (do (sys/say! (str "(:gateway :status :offline :port " requestedPort (requestsStatusText!) ")")) (ok 0)))
    ((ok state)
      (let [(numbers (gatewayStateNumbers state))
            (pid (pairFirst numbers))
            (port (if (> (pairSecond numbers) 0) (pairSecond numbers) requestedPort))
            (running (and (> pid 1) (gatewayServiceOwnsPid! launch pid)))]
        (do (sys/say! (if running
                        (str "(:gateway :status :running :port " port " :pid " pid (requestsStatusText!) ")")
                        (str "(:gateway :status :offline :port " port (requestsStatusText!) ")")))
          (ok 0)))))

fn ! gatewayLegacyStatus! launch: Launch requestedPort: Int64 -> (Result Int64 String)
  (match (fileReadString (gatewayStatePath!))
    ((err _) (do (sys/say! (str "ASL Cognitive Gateway: OFFLINE (Port: " requestedPort ")")) (ok 0)))
    ((ok state)
      (let [(numbers (gatewayStateNumbers state))
            (pid (pairFirst numbers))
            (port (if (> (pairSecond numbers) 0) (pairSecond numbers) requestedPort))
            (running (and (> pid 1) (gatewayServiceOwnsPid! launch pid)))]
        (do (sys/say! (if running
                        (str "ASL Cognitive Gateway: ACTIVE (PID: " pid ", Port: " port ")")
                        (str "ASL Cognitive Gateway: OFFLINE (Port: " port ")")))
          (ok 0)))))

fn ! gatewayWaitGone! pid: Int64 attempts: Int64 -> Bool
  (if (<= attempts 0) (not (resultOr (procAlive? pid) false))
    (if (resultOr (procAlive? pid) false)
      (do (processRun "/bin/sleep 0.02") (gatewayWaitGone! pid (- attempts 1))) true))

fn ! gatewayStop! launch: Launch -> (Result Int64 String)
  (match (fileReadString (gatewayStatePath!))
    ((err _) (do (sys/say! "(:gateway :status :offline :port 0)") (ok 0)))
    ((ok state)
      (let [(numbers (gatewayStateNumbers state))
            (pid (pairFirst numbers))
            (port (pairSecond numbers))]
        (if (not (gatewayServiceOwnsPid! launch pid))
          (do (sys/say! (str "(:gateway :status :offline :port " port ")")) (ok 0))
          (match (procKill pid "SIGTERM")
            ((err e) (err (str "gateway stop failed: " e)))
            ((ok _)
              (if (gatewayWaitGone! pid 100)
                (do (sys/say! (str "(:gateway :status :offline :port " port ")")) (ok 0))
                (err "gateway process did not exit after SIGTERM"))))))))

fn gatewayStateUpstream text: String -> String
  (match (stringIndexOf text ":upstream ")
    ((none) "")
    ((some at)
      (let [(start (+ at 10))
            (tail (optionOr (stringSlice text start (stringLength text)) ""))
            (space (stringIndexOf tail " "))
            (close (stringIndexOf tail ")"))
            (end (if (some? space) (optionOr space (stringLength tail))
                  (if (some? close) (optionOr close (stringLength tail)) (stringLength tail))))]
        (optionOr (stringSlice tail 0 end) ""))))

fn ! gatewayRestart! launch: Launch args: (List String) -> (Result Int64 String)
  (match (fileReadString (gatewayStatePath!))
    ((err _) (gatewayStart! launch args))
    ((ok state)
      (let [(numbers (gatewayStateNumbers state))
            (oldPid (pairFirst numbers))
            (oldPort (pairSecond numbers))
            (requestedPort (gatewayFindArg args "--port" ""))
            (portText (if (stringEmpty? requestedPort) (stringFromInt64 oldPort) requestedPort))
            (requestedUpstream (gatewayFindArg args "--upstream" ""))
            (oldUpstream (gatewayStateUpstream state))
            (upstream (if (stringEmpty? requestedUpstream) oldUpstream requestedUpstream))]
        (if (or (stringEmpty? upstream) (not (gatewaySafeShellArg? upstream)))
          (err "gateway restart requires a safe upstream URL")
          (match (stringToInt64 portText)
            ((none) (err "gateway restart port must be an integer between 0 and 65535"))
            ((some port)
              (if (or (< port 0) (> port 65535))
                (err "gateway restart port must be an integer between 0 and 65535")
                (match (if (gatewayServiceOwnsPid! launch oldPid) (gatewayStop! launch) (ok 0))
                  ((err e) (err e))
                  ((ok _) (gatewayStart! launch (list "start" "--port" portText "--upstream" upstream)))))))))))

(schema Launch
  (:f module String)
  (:f families (List dp/LifecycleFamily)))

fn ! main args: (List String) -> (Result Int64 String)
  (mainWith args "asl/packages/asl-gateway/src/server.asl" (list))

; (:m :ref GW-MODELS-MODE :do "the gateway subcommands that run in the CLI main instead of the server: config, configCheck, convert, stats, session, models and subs (models sync and subs refresh reach cliDispatch)")
fn gatewayCliMode? mode: String -> Bool
  (listContains? (list "config" "configCheck" "convert" "stats" "learn" "health" "session" "models" "subs" "order" "hubStatus") mode)

fn ! mainWith args: (List String) module: String families: (List dp/LifecycleFamily) -> (Result Int64 String)
  (let [(launch (Launch :module module :families (listAppend (dp/builtinFamilies) families)))
        (first (gatewayServerArg args 0))
        (mode (if (= first "--port") (gatewayServerArg args 2) first))
        (portText (gatewayFindArg args "--port" "0"))
        (port (optionOr (stringToInt64 portText) 0))]
    (cond
      ((= mode "start")
        (match (gatewayStart! launch args)
          ((err e) (do (sys/sayErr! e) (ok 1)))
          ((ok boundPort)
            (let [(state (resultOr (fileReadString (gatewayStatePath!)) ""))]
              (do (sys/say! (str "(:gateway :status :running :port " boundPort
                              " :pid " (gatewayNumberAfter state ":pid " 0) ")"))
                (ok 0))))))
      ((= mode "hubJob") (hubJobMain! args))
      ((= mode "status") (gatewayStatus! launch port))
      ((= mode "stop") (gatewayStop! launch))
      ((= mode "serve")
        (let [(upstream (gatewayFindArg args "--upstream" ""))
              (ready (gatewayFindArg args "--ready" ""))]
          (match (gatewayRunAt! launch port upstream ready (gatewayFindArg args "--unix" ""))
            ((err e) (do (sys/sayErr! e) (ok 1)))
            ((ok _) (ok 0)))))
      ((= mode "run")
        (let [(upstream (gatewayFindArg args "--upstream" ""))]
          (match (gatewayRunAt! launch port upstream "" (gatewayFindArg args "--unix" ""))
            ((err e) (do (sys/sayErr! e) (ok 1)))
            ((ok _) (ok 0)))))
      ((gatewayCliMode? mode)
        (cli/gatewayCliMain args))
      ((or (= mode "restart") (= mode "update"))
        (match (gatewayRestart! launch args)
          ((err e) (do (sys/sayErr! e) (ok 1)))
          ((ok boundPort)
            (let [(state (resultOr (fileReadString (gatewayStatePath!)) ""))
                  (pid (gatewayNumberAfter state ":pid " 0))
                  (status (if (= mode "update") "updated" "restarted"))]
              (do (sys/say! (str "(:gateway :status :" status " :port " boundPort " :pid " pid ")"))
                (ok 0))))))
      ((stringEmpty? mode)
        (gatewayLegacyStatus! launch (optionOr (stringToInt64 (optionOr (envGet "ASL_GATEWAY_PORT") "8765")) 8765)))
      (else (do (sys/say! (str "(:gateway :status :unsupported :command " mode ")")) (ok 2)))))


fn ! gatewayWaitReady! path: String attempts: Int64 -> (Result Int64 String)
  (if (<= attempts 0) (err "gateway server did not become ready")
    (match (fileReadString path)
      ((err _) (do (processRun "/bin/sleep 0.02") (gatewayWaitReady! path (- attempts 1))))
      ((ok text)
        (match (stringToInt64 (stringTrim text))
          ((none) (do (processRun "/bin/sleep 0.02") (gatewayWaitReady! path (- attempts 1))))
          ((some port) (if (> port 0) (ok port) (err "gateway server published an invalid port")))))))

fn gatewayHostPath! hostResult: (Result String String) -> (Result String String)
  (match hostResult
    ((err e) (err (str "cannot resolve gateway host executable: " e)))
    ((ok host)
      (if (stringEmpty? host)
        (err "resolved gateway host executable path is empty")
        (if (or (not (= (optionOr (stringSlice host 0 1) "") "/")) (not (fileExists? host)))
          (err "resolved gateway host executable path is invalid")
          (if (not (gatewaySafeShellArg? host))
            (err "resolved gateway host executable path contains unsupported shell characters")
            (ok host))))))

fn ! gatewaySelfHost! -> (Result String String)
  (let [(root (optionOr (envGet "ASL_GATEWAY_ROOT") ""))]
    (if (stringEmpty? root) (procExePath) (ok (str root "/bin/asl"))))

fn ! gatewayStart! launch: Launch args: (List String) -> (Result Int64 String)
  (match (gatewayHostPath! (gatewaySelfHost!))
    ((err e) (err e))
    ((ok host) (gatewayStartWithHost! launch args host)))

fn ! gatewayStartWithHost! launch: Launch args: (List String) host: String -> (Result Int64 String)
  (let [(statePath (gatewayStatePath!))
        (readyPath (gatewayReadyPath!))
        (dir (str (optionOr (envGet "HOME") "/tmp") "/.asl/run"))
        (portText (gatewayFindArg args "--port" "0"))
        (port (optionOr (stringToInt64 portText) (- 1)))
        (upstream (gatewayFindArg args "--upstream" ""))
        (root (optionOr (envGet "ASL_GATEWAY_ROOT")
                 (stringTrim (processRun "pwd").stdout)))
        (modulePath (str root "/" launch.module))]
    (if (or (< port 0) (> port 65535)) (err "port must be between 0 and 65535")
      (if (stringEmpty? upstream) (err "gateway start needs --upstream URL")
      (if (or (not (gatewaySafeShellArg? host))
              (or (not (gatewaySafeShellArg? modulePath))
                (or (not (gatewaySafeShellArg? upstream))
                  (or (not (gatewaySafeShellArg? portText)) (not (gatewaySafeShellArg? readyPath))))))
        (err "gateway launch arguments contain unsupported shell characters (host path, module path, --upstream, --port or ready path)")
        (match (dirCreate dir)
          ((err e) (err (str "cannot create gateway state directory: " e)))
          ((ok _)
            (match (fileWrite readyPath "pending")
              ((err e) (err (str "cannot prepare gateway readiness file: " e)))
              ((ok _)
                (let [(launch (processRun (str "/usr/bin/nohup " host " run " modulePath
                                        " serve --port " portText " --upstream " upstream
                                        " --ready " readyPath " >/dev/null 2>&1 & echo $!")))
                      (pid (optionOr (stringToInt64 (stringTrim launch.stdout)) 0))]
                  (if (or (not (= launch.exitCode 0)) (<= pid 1))
                    (err "failed to launch ASL gateway server")
                    (match (gatewayWaitReady! readyPath 250)
                      ((err e) (do (procKill pid "SIGTERM") (err e)))
                      ((ok boundPort)
                        (match (fileWrite statePath
                              (str "(:gateway :status :running :pid " pid " :port " boundPort
                                " :upstream " upstream ")"))
                          ((err e) (do (procKill pid "SIGTERM") (err (str "cannot persist gateway state: " e))))
                          ((ok _) (ok boundPort)))))))))))))))

fn ! gatewayRunServer! launch: Launch port: Int64 upstream: String readyPath: String -> (Result Int64 String)
  (let [(upstreamPort (gatewayUpstreamPort upstream))]
    (if (or (<= upstreamPort 0) (> upstreamPort 65535))
      (err "upstream must be an http URL with an explicit port")
      (match (tcpListen port)
        ((err e) (err (str "gateway listen failed: " e)))
        ((ok listenerFd)
          (match (sockLocalPort listenerFd)
            ((err e) (do (fdClose listenerFd) (err e)))
            ((ok boundPort)
              (gatewayServe! listenerFd upstreamPort launch.families readyPath boundPort)))))))

; (:m :ref ORCH-1 :do "serve --unix PATH listens on a unix socket (mode 0600) instead of a TCP port, for the one-per-node orchestrator daemon; a live listener on PATH refuses the start, a dead socket file is replaced, the ready file gets 1 in place of a port")
fn ! gatewayRunAt! launch: Launch port: Int64 upstream: String readyPath: String unixPath: String -> (Result Int64 String)
  (if (stringEmpty? unixPath) (gatewayRunServer! launch port upstream readyPath)
    (let [(upstreamPort (gatewayUpstreamPort upstream))]
      (if (or (<= upstreamPort 0) (> upstreamPort 65535))
        (err "upstream must be an http URL with an explicit port")
        (match (unixConnect unixPath)
          ((ok liveFd) (do (fdClose liveFd) (err (str "gateway socket already served: " unixPath))))
          ((err _)
            (do (pathRemove unixPath)
              (match (unixListen unixPath)
                ((err e) (err (str "gateway listen failed: " e)))
                ((ok listenerFd)
                  (match (fileChmod unixPath 384)
                    ((err e) (do (fdClose listenerFd) (pathRemove unixPath) (err (str "gateway socket chmod failed: " e))))
                    ((ok _) (gatewayServe! listenerFd upstreamPort launch.families readyPath 1)))))))))))

(enum ConnPhase
  (:c connReading [])
  (:c connHttp [(call u/UpstreamCall) (k (fn [ch/ChatOutcome] -> ch/ChatStep)) (slot String) (provider String) (startMs Int64) (model String) (intent String) (tag String) (params ul/CallParams) (profile String)])
  (:c connPool [(requestId Int64) (k (fn [ch/ChatOutcome] -> ch/ChatStep))])
  (:c connWarm [(slot String) (provider String) (request u/UpstreamRequest) (timeout Float64) (k (fn [ch/ChatOutcome] -> ch/ChatStep)) (deadlineMs Int64) (model String) (intent String) (tag String) (profile String) (deadlines u/CallDeadlines)])
  ; (:m :tags (retry) :do "a retry backoff wait (effSleepMs) parks here instead of blocking: no fd, just a wall-clock deadline; the reactor resumes it once nowMs! passes deadlineMs, same turn it would otherwise have spent sleeping, so every other connection keeps being served meanwhile")
  (:c connTimer [(deadlineMs Int64) (k (fn [ch/ChatOutcome] -> ch/ChatStep)) (tag String)])
  ; (:m :tags (retry) :do "a token-bucket wait (effBucket) parks here instead of blocking, same shape as connTimer: the token is already reserved/debited into srv.buckets at park time (GW-BUCKET-RESERVE), so a second concurrent request for the same model+rpm sees the debit and computes a wait pushed out by another 1/rate, giving N parked requests deadlines spaced ~1/rate apart instead of all waking at once; resume just proceeds (the reservation already happened), no stale-snapshot write-back needed here")
  (:c connBucketWait [(deadlineMs Int64) (k (fn [ch/ChatOutcome] -> ch/ChatStep)) (tag String)])
  ; (:m :ref GW-SESSION-BIND :do "a bound CLI turn parks here instead of blocking the reactor: the vendor child runs under fleet/run limits, the reactor polls its pipes with every other connection and steps it each turn, and the continuation resumes when the child has ended")
  (:c connCli [(p bd/BoundPend) (k (fn [ch/ChatOutcome] -> ch/ChatStep)) (tag String) (t0 Int64)])
  (:c connJob [(g fr/Guarded) (tmp String)])
  (:c connProxy [(upstreamFd Int64) (pending String) (response String)])
  (:c connWriting [(data String)])
  (:c connStatusPoll [(call u/UpstreamCall) (budget String)]))

(schema GatewayConn
  (:f fd Int64)
  (:f input String)
  (:f phase ConnPhase))

; (:m latency, served model, intent, the caller tag and the effective request params are known only where the direct HTTP attempt completes (settled!); stashed here and merged into the next effUsageNote row, since that call alone carries alias and outcome)
(schema PendingCall
  (:f intent String)
  (:f model String)
  (:f latencyMs Int64)
  (:f charge Int64)
  (:f tag String)
  (:f params ul/CallParams)
  (:f profile String)
  (:f status Int64)
  (:f reason String))

; (:m :ref LEON-ATTRIB-20261028 :do "the connection tag is an opaque string all the way to the ledger row, so the caller attribution (X-ASL-Tag, X-ASL-Session, X-ASL-Turn, X-ASL-Consumer) rides in it as four newline-joined parts (a header value never holds a newline) and is split only where the row is built; an absent header stays an empty part and the row omits that field")
fn packAttrib tag: String session: String turn: String consumer: String -> String
  (stringJoin (list tag session turn consumer) "\n")

fn attribPart packed: String i: Int64 -> String
  (optionOr (listGet (stringSplit packed "\n") i) "")

fn attribText packed: String i: Int64 -> (Option String)
  (let [(p (attribPart packed i))] (if (stringEmpty? p) none (some p)))

fn attribTurn packed: String -> (Option Int64)
  (match (stringToInt64 (attribPart packed 2))
    ((some n) (if (> n 0) (some n) none))
    ((none) none))

; (:m a consumer outside the closed set is recorded as other, an absent one stays absent)
fn attribConsumer packed: String -> (Option String)
  (match (attribText packed 3)
    ((some c) (some (if (listContains? (list "leon" "conductor" "bench" "other") c) c "other")))
    ((none) none))

(schema GatewayLoop
  (:f listener Int64)
  (:f upstreamPort Int64)
  (:f env (Map String String))
  (:f home String)
  (:f rootDir String)
  (:f registryPath String)
  (:f promptMaxBytes Int64)
  (:f conns (List GatewayConn))
  (:f pools pd/PoolRegistry)
  (:f replies (List pd/PoolReply))
  (:f breaker b/BreakerState)
  (:f buckets u/BucketRegistry)
  (:f profiles c/ProfilesCache)
  (:f wiring dp/Wiring)
  (:f wiringText (Option String))
  (:f families (List dp/LifecycleFamily))
  (:f outbox (List (Pair Int64 String)))
  (:f pendingCall (Option PendingCall))
  ; (:m :ref GW-SPREAD-LIVE-20261018 :do "live SWRR state: keyed profile|intent, each a (List (Pair String Int64)) alias->current-weight map persisted across calls; spreadLast429 is alias->epoch-ms of its last 429, independent of and in addition to srv.breaker's own per-model trip")
  (:f spreadState (Map String (Map String Int64)))
  (:f spreadLast429 (Map String Int64))
  ; (:m :ref GW-SESSION-AFFINITY :do "session key -> the member that last answered it and when; af/affinityNote forgets records past :affinityForgetSec")
  (:f affinity (Map String af/AffinityRecord))
  (:f omni om/OmniState)
  (:f admitWaits (List Int64))
  ; (:m :ref LIMITS-LEDGER-COST :do "rows the provider limit windows count over, and when they were last read from the shared ledger (0 = never)")
  (:f limitRows (List ul/CallRow))
  (:f limitSeededMs Int64)
  ; (:m :ref GW-LIMIT-LONG-WINDOW :do "the shared ledger's day rows, read with limitRows, so a week or month window counts calls of pruned generations")
  (:f limitDays (List ul/DayRow) :default (list))
  ; (:m :ref GW-CANCEL-ON-DISCONNECT :do "fd -> the alias whose concurrency lease its call took at the limit check, so a call cut by its caller releases that lane; one entry per fd, replaced on reuse")
  (:f leaseAliases (List (Pair Int64 String)) :default (list))
  ; (:m :ref GW-LIMIT-SCOPES :do "concurrency slots held by calls in flight: taken when a call passes its limit check, freed by the sent usage row of its provider and alias or when the lease runs out")
  (:f leases (List lim/Lease) :default (list))
  ; (:m :ref GW-REQUEST-ACCOUNTING :do "the accepted requests still open, one per connection fd: id, start, and once the reply is rendered the outcome and status their done row carries")
  (:f reqs (List rq/ReqInfo) :default (list))
  (:f startMs Int64))

fn omniZeroKey -> om/Word64
  (om/Word64 :hi 0 :lo 0)

fn loopOmni srv: GatewayLoop state: om/OmniState -> GatewayLoop
  (with srv :omni state)

fn loopConns srv: GatewayLoop conns: (List GatewayConn) -> GatewayLoop
  (with srv :conns conns)

fn loopPending srv: GatewayLoop pendingCall: (Option PendingCall) -> GatewayLoop
  (with srv :pendingCall pendingCall)

fn loopPools srv: GatewayLoop pools: pd/PoolRegistry replies: (List pd/PoolReply) -> GatewayLoop
  (with srv :pools pools :replies replies)

fn loopState srv: GatewayLoop breaker: b/BreakerState buckets: u/BucketRegistry profiles: c/ProfilesCache -> GatewayLoop
  (with srv :breaker breaker :buckets buckets :profiles profiles)

fn loopSpreadState srv: GatewayLoop spreadState: (Map String (Map String Int64)) spreadLast429: (Map String Int64) -> GatewayLoop
  (with srv :spreadState spreadState :spreadLast429 spreadLast429)

fn loopWiring srv: GatewayLoop wiring: dp/Wiring text: (Option String) -> GatewayLoop
  (with srv :pools (pd/poolWithPlugins srv.pools wiring.plugins) :wiring wiring :wiringText text)

; (:m :ref GW-REQUEST-ACCOUNTING :do "the first rendered reply of an open request fixes the outcome and status its done row will carry; the rest of a partly written reply changes nothing")
fn reqMark srv: GatewayLoop fd: Int64 data: String -> GatewayLoop
  (if (= (rq/statusOfWire data) 0)
    srv
    (with srv :reqs (map (fn [(r rq/ReqInfo)] -> rq/ReqInfo (if (and (= r.fd fd) (stringEmpty? r.outcome)) (with r :outcome (rq/outcomeOfWire data) :status (rq/statusOfWire data)) r)) srv.reqs)))

; (:m :ref GW-CONFIG-STALE-LOUD :do "while the hub serves its last good config because the file on disk does not load, every reply it writes carries the header X-Asl-Config-Stale with the one-line error (file and cause, line breaks folded, 300 characters at most): a client sees it on every call, not only in hub status. The error text is the loader's own, a path and a parse message, never a key value. Only the first write of a reply (the one that starts with the HTTP status line) gets the header, the rest of a streamed body and a partial write are untouched, and a reply that already holds it is left alone")
; (:m :ref GW-CONFIG-REJECT-LOUD :do "GET /health reports degraded with a fixed reason token while the last reload was rejected, never the error text, which stays behind the bearer in /hub/status")
fn healthBody stale: String -> String
  (if (stringEmpty? stale) "(:health :status ok)\n" "(:health :status degraded :reason configRejected)\n")

fn staleHeaderName -> String
  "X-Asl-Config-Stale"

fn staleHeaderLine err: String -> String
  (str (staleHeaderName) ": " (let [(flat (stringJoin (map (fn [(c String)] -> String (let [(n (charCode c))] (if (or (< n 32) (= n 127)) " " c))) (stringChars err)) ""))] (optionOr (stringSlice flat 0 (min 300 (stringLength flat))) "")) "\r\n")

fn staleMarked stale: String data: String -> String
  (if (or (stringEmpty? stale) (or (not (stringStartsWith? data "HTTP/1.")) (stringContains? data (str "\r\n" (staleHeaderName) ":"))))
    data
    (match (stringIndexOf data "\r\n")
      ((none) data)
      ((some i) (str (optionOr (stringSlice data 0 (+ i 2)) "") (staleHeaderLine stale) (optionOr (stringSlice data (+ i 2) (stringLength data)) "")))))

; (:m :ref GW-CONFIG-STALE-LOUD :do "the unwritten rest of a reply goes back on the socket as it is: only the first write of a reply is marked, so a body chunk that happens to start with HTTP/1. is never rewritten")
fn requeueWriting srv: GatewayLoop fd: Int64 rest: String -> GatewayLoop
  (loopConns srv (listAppend srv.conns (list (GatewayConn :fd fd :input "" :phase (connWriting rest)))))

fn addConn srv: GatewayLoop fd: Int64 phase: ConnPhase -> GatewayLoop
  (match phase
    ((connWriting raw)
      (let [(data (staleMarked (c/profilesStale srv.profiles) raw))
            (marked (reqMark srv fd data))]
        (if (<= fd (linkFd))
          (with marked :outbox (listAppend marked.outbox (list (pair fd data))))
          (loopConns marked (listAppend marked.conns (list (GatewayConn :fd fd :input "" :phase (connWriting data))))))))
    (_ (loopConns srv (listAppend srv.conns (list (GatewayConn :fd fd :input "" :phase phase))))))

fn linkFd -> Int64
  -2

fn ! nowMs! -> Int64
  (/ (monotonicNs) 1000000)

fn ! nowSec! -> Int64
  (/ (nowNs) 1000000000)

fn readyOn? ready: (List (Pair Int64 Int64)) fd: Int64 -> Bool
  (listAny? (fn [(p (Pair Int64 Int64))] -> Bool (= (pairFirst p) fd)) ready)

fn reasonPhrase code: Int64 -> String
  (cond
    ((= code 200) "OK") ((= code 400) "Bad Request") ((= code 404) "Not Found") ((= code 401) "Unauthorized") ((= code 429) "Too Many Requests")
    ((= code 500) "Internal Server Error") ((= code 502) "Bad Gateway") ((= code 503) "Service Unavailable")
    ((= code 504) "Gateway Timeout") (else "Status"))

fn renderResponse resp: ch/ChatResponse -> String
  (let [(head resp.head)
        (code (fold (fn [(acc Int64) (h ch/HeadItem)] -> Int64 (match h ((ch/headStatus n) n) ((ch/headField _ _) acc))) 200 head))
        (fields (fold (fn [(acc (List String)) (h ch/HeadItem)] -> (List String)
                        (match h ((ch/headStatus _) acc) ((ch/headField n v) (if (= (stringLower n) "content-length") acc (listAppend acc (list (str n ": " v "\r\n"))))))) (list) head))
        (length (str "Content-Length: " (stringFromInt64 (bytesLength (stringToBytes resp.body))) "\r\n"))]
    (str "HTTP/1.1 " (stringFromInt64 code) " " (reasonPhrase code) "\r\n" (stringJoin fields "") length "Connection: close\r\n\r\n" resp.body))

fn errorResponse code: Int64 text: String -> String
  (renderResponse (ch/ChatResponse :head (list (ch/headStatus code) (ch/headField "Content-Type" "application/asn+sexpr"))
                    :body (str "(:error :status " (stringFromInt64 code) " :reason \"" (wire/asnEscape text) "\")\n")))

(schema HttpRequest
  (:f method String)
  (:f path String)
  (:f headers (List (Pair String String)))
  (:f body String))

fn headerPair line: String -> (Option (Pair String String))
  (match (stringIndexOf line ":")
    ((none) none)
    ((some at) (some (pair (stringTrim (optionOr (stringSlice line 0 at) ""))
                           (stringTrim (optionOr (stringSlice line (+ at 1) (stringLength line)) ""))))))

fn contentLength headers: (List (Pair String String)) -> Int64
  (fold (fn [(acc Int64) (h (Pair String String))] -> Int64
          (if (= (stringLower (pairFirst h)) "content-length") (optionOr (stringToInt64 (pairSecond h)) acc) acc))
    0 headers)

fn parseRequest raw: String -> (Option HttpRequest)
  (match (stringIndexOf raw "\r\n\r\n")
    ((none) none)
    ((some end)
      (let [(lines (stringSplit (optionOr (stringSlice raw 0 end) "") "\r\n"))
            (requestLine (stringSplit (optionOr (listHead lines) "") " "))
            (headers (fold (fn [(acc (List (Pair String String))) (l String)] -> (List (Pair String String))
                             (match (headerPair l) ((some h) (listAppend acc (list h))) ((none) acc)))
                       (list) (optionOr (listTail lines) (list))))
            (bodyStart (+ end 4))
            (want (contentLength headers))]
        (if (< (- (stringLength raw) bodyStart) want) none
          (some (HttpRequest :method (optionOr (listGet requestLine 0) "") :path (optionOr (listGet requestLine 1) "")
                  :headers headers :body (optionOr (stringSlice raw bodyStart (+ bodyStart want)) "")))))))

fn chatPath? path: String -> Bool
  (or (stringStartsWith? path "/v1/chat/completions") (stringStartsWith? path "/chat/completions"))

fn failureStatus f: u/UpstreamFailure -> Int64
  (match f ((u/httpFailure status _ _ _) status) (_ 0))

fn failureHeaders f: u/UpstreamFailure -> (List (Pair String String))
  (match f ((u/httpFailure _ _ _ headers) headers) (_ (list)))

; (:m :ref GW-LEDGER-ROTATION-WINDOW :do "what a failed attempt's ledger row keeps as its reason: the status line and the start of the upstream body, the curl exit and its text, or the tool or protocol detail; ul/callRowLine redacts it before writing")
fn failureReason f: u/UpstreamFailure -> String
  (match f
    ((u/httpFailure status reason body _) (str (stringFromInt64 status) " " reason ": " (ts/stringClipUtf8 body 400)))
    ((u/transportFailure code text) (str "curl exit " (stringFromInt64 code) ": " (stringTrim text)))
    ((u/toolAbsent tool detail) (str tool ": " detail))
    ((u/protocolFailure detail) detail))

fn failureReply f: u/UpstreamFailure -> ch/HttpReply
  (match f
    ((u/httpFailure status reason body headers) (ch/httpError status reason headers body))
    ((u/transportFailure code text) (ch/httpRaised (= code 28) (str "curl exit " (stringFromInt64 code) ": " (stringTrim text))))
    ((u/toolAbsent tool detail) (ch/httpRaised false (str tool ": " detail)))
    ((u/protocolFailure detail) (ch/httpRaised false detail)))

fn poolReplyHttp result: (Result u/UpstreamResponse pd/PoolFailure) -> ch/HttpReply
  (match result
    ((ok resp) (ch/httpOk resp.status (list) resp.body))
    ((err failure)
      (match failure
        ((pd/poolUpstream f) (failureReply f))
        ((pd/poolTimedOut id ms) (ch/httpRaised true (str "ERR_POOL_TIMEOUT: request " (stringFromInt64 id) " waited past requestTimeoutMs " (stringFromInt64 ms))))
        ((pd/poolRejected reason) (ch/httpRaised false (str "ERR_POOL_REJECTED: " reason))))))

fn ! logLine! text: String -> Bool
  (do (eprintln text) true)

fn breakerEvent! st: b/BreakerState event: String pool: String now: Int64 parkSec: Int64 -> b/BreakerState
  (cond
    ((= event "markDown") (b/breakerMarkDownFor st pool now parkSec))
    ((= event "note503") (pairFirst (b/breakerNote503 st pool now)))
    ((= event "note429") (b/breakerNote429 st pool now parkSec 0))
    ((stringStartsWith? event "note429window:") (b/breakerNote429 st pool now parkSec (optionOr (stringToInt64 (optionOr (stringSlice event 14 (stringLength event)) "")) 0)))
    ((= event "reset503") (b/breakerReset503 st pool))
    ((= event "noteTimeout") (pairFirst (b/breakerNoteTimeout st pool now)))
    ((= event "clear") (b/breakerClear st pool))
    (else (do (logLine! (str "(:gateway :breaker :unknownEvent \"" (wire/asnEscape event) "\")")) st)))

fn cliPromptTokens args: (List (Pair String j/Json)) -> Int64
  (match (listFind (fn [(p (Pair String j/Json))] -> Bool (= (pairFirst p) "prompt")) args)
    ((some p) (match (pairSecond p) ((j/jstr s) (/ (stringLength s) 4)) (_ 0)))
    ((none) 0))

; (:m :ref GW-BALANCER-CLI-WIRE :do "a vendor CLI run asks the balancer first: poolPickLanes over the cli lane, refused means the run is skipped (none, so chat fails over to the next candidate), picked charges the picked alias with the prompt-size estimate at admission so concurrent runs pace each other; no pool, or a pool with no cli lane, admits every run")
fn cliAliasesFor pool: bl/Pool client: String -> (List String)
  (filter (fn [(id String)] -> Bool (and (= (bl/laneOf pool id) "cli") (match (bl/poolTarget pool id) ((some t) (= (pairFirst t) client)) ((none) false)))) (mapKeys pool.lanes))

fn balOnly bal: bl/Balancer ids: (List String) -> bl/Balancer
  (with bal :models (filter (fn [(m bl/PoolModel)] -> Bool (listContains? ids m.id)) bal.models))

fn poolWithBal pool: bl/Pool bal: bl/Balancer -> bl/Pool
  (with pool :bal bal)

fn poolOnly pool: bl/Pool ids: (List String) -> bl/Pool
  (poolWithBal pool (balOnly pool.bal ids))

fn ! cliAdmit! srv: GatewayLoop client: String args: (List (Pair String j/Json)) -> (Pair GatewayLoop Bool)
  (match srv.wiring.pool
    ((none) (pair srv true))
    ((some pool)
      (if (listEmpty? (cliAliasesFor pool client))
        (pair srv true)
        (let [(now (nowMs!))
              (tokens (cliPromptTokens args))
              (intent (match srv.pendingCall ((some x) x.intent) ((none) "")))]
          (match (bl/poolPickLanes (poolOnly pool (cliAliasesFor pool client)) (bl/poolRequest pool intent now tokens) (list "cli"))
            ((bl/refused reason) (do (logLine! (str "(:gateway :cli :refused \"" (wire/asnEscape reason) "\")")) (pair srv false)))
            ((bl/picked id _ _ _) (pair (loopWiring srv (wiringPool srv.wiring (some (bl/poolCharge pool id now tokens))) srv.wiringText) true)))))))

fn ! cliRunSync! srv: GatewayLoop client: String args: (List (Pair String j/Json)) -> (Pair GatewayLoop ch/ChatOutcome)
  (let [(sctx (ses/sessCtxAt! srv.home (envList)))]
    (if (bd/boundCliEligible? sctx client args)
      (pair srv (ch/outCli (bd/boundCliEffect! sctx client args)))
      (do (logLine! (str "(:gateway :cli :unavailable \"" (wire/asnEscape client) "\" :entry http)")) (pair srv (ch/outCli none)))))

; (:m :ref LIMITS-LEDGER-COST :do "reads the shared ledger only when the held rows are unseeded or older than seedTtlMs, and keeps just the rows a configured window can still count")
; (:m :ref GW-LIMIT-LONG-WINDOW :do "the day rollup of the shared ledger: (:gateway :ledgerRollupPath P) or the ledger path with .days, keeping (:gateway :ledgerRollupKeepDays N) days, 62 by default")
fn sharedRollup text: String sharedPath: String -> ul/Rollup
  (ul/Rollup :path (match (c/gatewayTopScalarOverride text "ledgerRollupPath") ((some (c/scalarStr s)) (if (stringEmpty? s) (ul/defaultRollupPath sharedPath) s)) (_ (ul/defaultRollupPath sharedPath)))
             :keepDays (inRangeOr (c/gatewayTopIntOverride text "ledgerRollupKeepDays") 62 3660 (ul/defaultRollupKeepDays)))

; (:m :ref GW-LIMIT-LONG-WINDOW :do "rows at or before the rollup's :last are in its day rows, so a seed reads the ledger only from there, never later than 24 h back, the longest trailing window (rollingDay)")
fn seedSinceMs limits: (List c/GatewayLimit) days: (List ul/DayRow) nowMs: Int64 -> Int64
  (max (lim/longestStartMs limits nowMs) (min (+ (ul/daysThrough days) 1) (- nowMs 86400000)))

fn ! limitSeeded! srv: GatewayLoop text: String limits: (List c/GatewayLimit) nowMs: Int64 -> GatewayLoop
  (if (not (lim/needsSeed? srv.limitSeededMs nowMs))
    srv
    (let [(sharedPath (optionOr (c/gatewaySharedUsagePathOverride text) (ul/defaultSharedUsagePath srv.home)))
          (days (match (ul/readDays! (sharedRollup text sharedPath).path)
                  ((ok ds) ds)
                  ((err e) (do (logLine! (str "(:gateway :limitRollup :error \"" (wire/asnEscape e) "\")")) (list)))))
          (since (seedSinceMs limits days nowMs))
          (rows (resultOr (ul/readRowsSince! sharedPath since) (list)))]
      (with srv :limitRows (lim/keepRows rows since) :limitDays days :limitSeededMs nowMs)))

; (:m :ref GW-ADAPTIVE-ADMISSION :do "a call that passed its windows takes a slot in every concurrency limit covering it, in one cross-process transaction on the shared HOME registry under the lane's learned cap; when any is full, or the shared state cannot be read, the answer is park with the poll interval and nothing is taken. srv.leases only mirrors the last count and is never consulted. Leases older than :concurrencyLeaseSec (default 600) are dropped first")
fn ! limitConcurrency! srv: GatewayLoop text: String sc: c/LimitScope limits: (List c/GatewayLimit) provider: String alias: String now: Int64 -> (Pair GatewayLoop ch/ChatOutcome)
  (let [(lims (lim/concurrencyOf sc limits provider alias))
        (leaseSec (inRangeOr (c/gatewayTopIntOverride text "concurrencyLeaseSec") 10 86400 (c/defaultConcurrencyLeaseSec)))
        (pollMs (inRangeOr (c/gatewayTopIntOverride text "concurrencyPollMs") 10 5000 (c/defaultConcurrencyPollMs)))
        (park (fn [(why String)] -> (Pair GatewayLoop ch/ChatOutcome) (pair srv (ch/outStrings (list "park" why (stringFromInt64 pollMs))))))]
    (if (listEmpty? lims)
      (pair srv (ch/outStrings (list)))
      (match (adm/admitShared! srv.home lims provider alias now (* 1000 leaseSec))
        ((err e) (do (logLine! (str "(:gateway :admission :error \"" (wire/asnEscape e) "\")")) (park "provider concurrency admission unavailable")))
        ((ok taken) (if taken (pair srv (ch/outStrings (list))) (park "provider concurrency limit full"))))))

; (:m :ref GW-ADAPTIVE-ADMISSION :do "the limits that cover provider and alias, for the shared admission calls made outside the limit check")
fn ! admissionLimits! srv: GatewayLoop provider: String alias: String -> (List c/GatewayLimit)
  (let [(text (optionOr srv.wiringText ""))
        (limits (ln/rampedLimitsFor! srv.home text (c/gatewayLimitsFromText text)))]
    (lim/concurrencyOf (c/gatewayLimitScopeFromText text) limits provider alias))

fn inRangeOr v: (Option Int64) lo: Int64 hi: Int64 d: Int64 -> Int64
  (match v
    ((some n) (if (and (>= n lo) (<= n hi)) n d))
    ((none) d))

fn ! runEffect! srv: GatewayLoop eff: ch/ChatEffect -> (Pair GatewayLoop ch/ChatOutcome)
  (match eff
    ; (:m :ref GW-LIMIT-WINDOWS :do "counts the shared usage ledger against the config's limit rows for this provider and alias; empty means go ahead")
    ((ch/effLimit provider alias)
      (let [(text (optionOr srv.wiringText ""))
            (limits (ln/rampedLimitsFor! srv.home text (c/gatewayLimitsFromText text)))
            (sc (c/gatewayLimitScopeFromText text))
            (now (/ (nowNs) 1000000))
            (srv1 (limitSeeded! srv text limits now))
            (verdict (lim/decideWith sc limits srv1.limitRows srv1.limitDays provider alias now))]
        (match verdict
          ((some v) (pair srv1 (ch/outStrings (list v.outcome v.reason))))
          ((none) (limitConcurrency! srv1 text sc limits provider alias now)))))
    ; (:m :ref GW-ADAPTIVE-ADMISSION :do "the upstream said 429 for concurrency: free this call's lease and lower the lane cap; a shared-state failure is logged, the call still parks")
    ((ch/effConcurrency429 provider alias retryAfterMs)
      (let [(r (adm/concurrency429After! srv.home (admissionLimits! srv provider alias) provider alias (/ (nowNs) 1000000) retryAfterMs))]
        (do (match r ((ok _) true) ((err e) (logLine! (str "(:gateway :admission :error \"" (wire/asnEscape e) "\")"))))
          (pair srv ch/outDone))))
    ((ch/effRealpath p) (pair srv (ch/outPath (resultOr (realPath p) p))))
    ((ch/effIsDir p) (pair srv (ch/outBool (match (fileStat p) ((ok st) st.isDir) ((err _) false)))))
    ((ch/effClock) (pair srv (ch/outFloat (/ (int64ToFloat64 (nowNs)) 1000000000.0))))
    ((ch/effBreakerDown "agy:bin")
      (pair srv (ch/outFloat (if (fileExists? (cli/resolveCliBin! "AGY_BIN" "agy" "")) 0.0 1.0))))
    ((ch/effBreakerDown pool)
      (let [(r (b/breakerDownFor srv.breaker pool (nowSec!)))]
        (pair (loopState srv (pairFirst r) srv.buckets srv.profiles) (ch/outFloat (int64ToFloat64 (pairSecond r))))))
    ((ch/effBreakerDownAll pools)
      (let [(now (nowSec!))
            (r (fold (fn [(acc (Pair b/BreakerState (List Float64))) (pool String)] -> (Pair b/BreakerState (List Float64))
                       (let [(d (b/breakerDownFor (pairFirst acc) pool now))]
                         (pair (pairFirst d) (listAppend (pairSecond acc) (list (int64ToFloat64 (pairSecond d)))))))
                 (pair srv.breaker (list)) pools))]
        (pair (loopState srv (pairFirst r) srv.buckets srv.profiles) (ch/outFloats (pairSecond r)))))
    ((ch/effBreakerEvent event pool parkSec)
      (pair (loopState srv (breakerEvent! srv.breaker event pool (nowSec!) parkSec) srv.buckets srv.profiles) ch/outDone))
    ((ch/effUsageNote p a o usage)
      (let [(pc srv.pendingCall)
            ; (:m :ref GW-BALANCER-ALIAS :do "after a balancer dispatch the row names the pool alias the settle charged, so two pool aliases on one upstream model stay apart; any other row keeps the chat alias")
            (alias (match pc ((some _) (optionOr srv.wiring.settledAlias a)) ((none) a)))
            (tokens (g/usageTokens usage))
            (params (match pc ((some x) x.params) ((none) (ul/defaultCallParams))))
            (row (ul/CallRow :atMs (/ (nowNs) 1000000) :profile (match pc ((some x) x.profile) ((none) "")) :intent (match pc ((some x) x.intent) ((none) "")) :alias alias :provider p
                   :model (match pc ((some x) x.model) ((none) "")) :inTokens (optionOr (listGet tokens 0) 0)
                   :cachedTokens (optionOr (listGet tokens 1) 0) :outTokens (optionOr (listGet tokens 2) 0)
                   :reasoningTokens (optionOr (listGet tokens 3) 0)
                   :ttftMs none :ms (match pc ((some x) (some x.latencyMs)) ((none) none)) :outcome o
                   :charge (match pc ((some x) x.charge) ((none) 0))
                   :tag (match pc ((some x) (attribText x.tag 0)) ((none) none))
                   :temperature params.temperature :topP params.topP :maxTokens params.maxTokens :effort params.effort
                   :api params.api :stream params.stream :toolCount params.toolCount :promptBytes params.promptBytes :sysHash params.sysHash
                   :session (match pc ((some x) (attribText x.tag 1)) ((none) none)) :turn (match pc ((some x) (attribTurn x.tag)) ((none) none))
                   :consumer (match pc ((some x) (attribConsumer x.tag)) ((none) none)) :cacheWriteTokens (g/usageCacheWrite usage)
                   :status (match pc ((some x) x.status) ((none) 0)) :reason (match pc ((some x) (if (stringEmpty? x.reason) none (some x.reason))) ((none) none))))
            (ledgerPath (optionOr (match srv.wiringText ((some t) (c/gatewayLedgerPathOverride t)) ((none) none)) (ul/defaultLedgerPath srv.home)))
            ; (:m :ref GW-LEDGER-ROTATION-WINDOW :do "the ledger rotates at (:gateway :ledgerMaxBytes N) and keeps (:gateway :ledgerKeep N) generations; absent rows keep the defaults in usageLedger")
            (maxBytes (optionOr (match srv.wiringText ((some t) (c/gatewayTopIntOverride t "ledgerMaxBytes")) ((none) none)) (ul/maxLedgerBytes)))
            (keep (optionOr (match srv.wiringText ((some t) (c/gatewayTopIntOverride t "ledgerKeep")) ((none) none)) (ul/defaultLedgerKeep)))
            (sharedPath (optionOr (match srv.wiringText ((some t) (c/gatewaySharedUsagePathOverride t)) ((none) none)) (ul/defaultSharedUsagePath srv.home)))
            (ru (sharedRollup (optionOr srv.wiringText "") sharedPath))
            (wrote (ul/appendCallRowRolled! ledgerPath row maxBytes keep (if (= sharedPath ledgerPath) ru (ul/noRollup))))
            ; (:m :ref GW-USAGE-ACCOUNTING-20261017 :do "written in addition to, never instead of, the stats ledger above: GW-STATS's per-HOME ledgerPath keeps serving its own calibration/--by queries unchanged, this is the separate shared ledger (default outside scratch homes once the operator sets :sharedUsagePath, see gatewaySharedUsagePathOverride) that a scratch HOME's deletion cannot take with it")
            (wroteShared (if (= sharedPath ledgerPath) (ok true) (ul/appendCallRowRolled! sharedPath row maxBytes keep ru)))]
        (do (match wrote ((ok _) true) ((err e) (logLine! (str "(:gateway :statsLedger :error \"" (wire/asnEscape e) "\")"))))
          (do (match wroteShared ((ok _) true) ((err e) (logLine! (str "(:gateway :sharedUsageLedger :error \"" (wire/asnEscape e) "\")"))))
            (do (logLine! (str "(:gateway :usage :provider \"" (wire/asnEscape p) "\" :alias \"" (wire/asnEscape alias) "\" :outcome \"" (wire/asnEscape o) "\")"))
              (do (if (lim/sentRow? row)
                    (match (adm/releaseShared! srv.home (admissionLimits! srv p alias) p alias row.atMs (= o "ok"))
                      ((ok _) true)
                      ((err e) (logLine! (str "(:gateway :admission :error \"" (wire/asnEscape e) "\")"))))
                    true)
              (pair (loopPending (with srv :wiring (dp/settledConsumed srv.wiring) :limitRows (lim/withOwnRow srv.limitRows srv.limitSeededMs row) :leases srv.leases) none) ch/outDone)))))))
    ((ch/effUsageFallback p a)
      (do (logLine! (str "(:gateway :fallback :provider \"" (wire/asnEscape p) "\" :alias \"" (wire/asnEscape a) "\")")) (pair srv ch/outDone)))
    ; (:m :ref GW-SPREAD-LIVE-20261018 :do "the only place rt/spreadOrder is ever called: real per-profile+intent state read from and written back to srv.spreadState, real wall clock, real breaker availability via srv.breaker keyed by the pool the caller resolved per alias -- chat.asl and router.asl both stay clock/breaker-free")
    ; (:m :ref SUBPACE :do "pacing hook below: subscription factors come from the cache the spread state keeps under paceCacheKey, refreshed from subscriptions.asn and the shared ledger at most once a minute; a member whose subscription is over its hard pace leaves the spread and so falls behind the rest of the chain")
    ((ch/effSpreadOrder profile intent spread cooldownSec pools)
      (let [(key (str profile "|" intent))
            (state (match (mapGet srv.spreadState key) ((some s) s) ((none) (rt/spreadSeedState spread (nowNs)))))
            (now (/ (nowNs) 1000000))
            (poolMap (mapFromPairs pools))
            (breakerOpen? (fn [(alias String)] -> Bool
                            (let [(pk (optionOr (mapGet poolMap alias) ""))]
                              (if (stringEmpty? pk) false (> (pairSecond (b/breakerDownFor srv.breaker pk (nowSec!))) 0)))))
            (cached (optionOr (mapGet srv.spreadState (spc/paceCacheKey)) (mapEmpty)))
            (factors (if (spc/paceCacheFresh? cached now) cached
                       (subsr/paceFactors! srv.home (optionOr (match srv.wiringText ((some t) (c/gatewaySharedUsagePathOverride t)) ((none) none)) (ul/defaultSharedUsagePath srv.home)) now)))
            (paced (spc/adjustSpread factors pools spread))
            (stepped (rt/spreadOrder now cooldownSec paced srv.spreadLast429 breakerOpen? state))
            (order (pairFirst stepped))
            (nextState (pairSecond stepped))]
        (pair (loopSpreadState srv (mapSet (mapSet srv.spreadState key nextState) (spc/paceCacheKey) factors) srv.spreadLast429) (ch/outStrings order))))
    ((ch/effSpreadNote429 alias)
      (pair (loopSpreadState srv srv.spreadState (mapSet srv.spreadLast429 alias (/ (nowNs) 1000000))) ch/outDone))
    ; (:m :ref GW-SESSION-AFFINITY :do "the affinity rows come from the loaded config text on every ask, so a gw apply takes effect without a restart; no text means the defaults")
    ((ch/effAffinity session)
      (pair srv (ch/outStrings (af/affinityAnswer (af/affinityConfigFromText (optionOr srv.wiringText "")) srv.affinity session (/ (nowNs) 1000000)))))
    ((ch/effAffinityNote session alias)
      (pair (with srv :affinity (af/affinityNote (af/affinityConfigFromText (optionOr srv.wiringText "")) srv.affinity session alias (/ (nowNs) 1000000))) ch/outDone))
    ((ch/effTelemetry rec)
      (do (match rec ((some r) (logLine! r)) ((none) true)) (pair srv ch/outDone)))
    ((ch/effNoteIntent i)
      (do (logLine! (str "(:gateway :unknownIntent \"" (wire/asnEscape i) "\")")) (pair srv ch/outDone)))
    ((ch/effLog text) (do (logLine! (stringTrim text)) (pair srv ch/outDone)))
    ((ch/effCaptureBody alias outcome data)
      (match (ul/captureFailBody! srv.home alias outcome data (ul/failBodiesKeep))
        ((ok _) (pair srv ch/outDone))
        ((err e) (do (logLine! (str "(:gateway :failBodyError " "\"" (wire/asnEscape e) "\"" ")")) (pair srv ch/outDone)))))
    ; (:m :tags (retry) :do "unreachable from the reactor: drive! matches ch/effBucket itself and parks a connBucketWait instead of calling the blocking geminiAcquire! below; this fallback only serves a caller that invokes runEffect! directly outside drive! (e.g. a test), where there is no reactor turn to protect")
    ((ch/effBucket model rpm timeout)
      (let [(r (u/geminiAcquire! srv.buckets model rpm timeout))]
        (pair (loopState srv srv.breaker (pairFirst r) srv.profiles) (ch/outBool (resultOr (pairSecond r) false)))))
    ; (:m :tags (retry) :do "unreachable from the reactor: drive! matches ch/effSleepMs itself and parks a connTimer instead of calling runEffect!; this blocking fallback only serves a caller that invokes runEffect! directly outside drive! (e.g. a test), where there is no reactor turn to protect")
    ((ch/effSleepMs ms) (do (sleepMs (max 0 ms)) (pair srv ch/outDone)))
    ((ch/effCli client args)
      (let [(adm (cliAdmit! srv client args))]
        (if (pairSecond adm) (cliRunSync! (pairFirst adm) client args) (pair (pairFirst adm) (ch/outCli none)))))
    ((ch/effHttp _ _ _ _ _ _ _ _) (pair srv (ch/outHttp (ch/httpRaised false "an HTTP effect reached the synchronous effect runner"))))
    ((ch/effPoolHttp _ _ _ _ _ _) (pair srv (ch/outHttp (ch/httpRaised false "a pool effect reached the synchronous effect runner")))))

; (:m :ref ORCH-AIMD-LIVE :do "the learner writes ratesByName.asn under the hub run dir: per upstream model name the learned :rpm and the configured :cfg. A bucket whose incoming rpm is already below its :cfg is paced down (subscription pace): it takes the lower of the two and is never lifted; a bucket at its config takes the learned rate; a model with no row, a non-positive rpm or learned rate keeps the incoming rpm, so a hub with no learner behaves as before")
fn hubLearnedFrom text: String model: String rpm: Float64 -> Float64
  (if (<= rpm 0.0) rpm
    (let [(rows (filter (fn [(l String)] -> Bool (and (stringStartsWith? l "(:rate ") (= (spc/quotedAfter l ":alias") model))) (stringSplit text "\n")))]
      (match (listHead rows)
        ((none) rpm)
        ((some row)
          (let [(learned (optionOr (stringToFloat64 (spc/tokAfter row ":rpm")) 0.0))
                (cfg (optionOr (stringToFloat64 (spc/tokAfter row ":cfg")) 0.0))]
            (cond
              ((<= learned 0.0) rpm)
              ((and (> cfg 0.0) (< rpm (* cfg 0.999))) (min rpm learned))
              (else learned)))))))

fn ! hubLearnedRpm! home: String model: String rpm: Float64 -> Float64
  (hubLearnedFrom (resultOr (fileReadString (str home "/.asl/run/hub/ratesByName.asn")) "") model rpm)

fn leaseNoted srv: GatewayLoop fd: Int64 alias: String -> GatewayLoop
  (with srv :leaseAliases (cons (pair fd alias) (filter (fn [(x (Pair Int64 String))] -> Bool (!= (pairFirst x) fd)) srv.leaseAliases)))

fn ! drive! srv: GatewayLoop fd: Int64 tag: String step: ch/ChatStep -> GatewayLoop
  (match step
    ((ch/stepDone resp) (addConn srv fd (connWriting (renderResponse resp))))
    ((ch/stepRaised kind message) (addConn srv fd (connWriting (errorResponse 500 (str kind ": " message)))))
    ((ch/stepEffect eff k)
      (match eff
        ((ch/effHttp provider model intent role request timeout profile deadlines)
          (dispatchHttp! srv fd tag (dp/RouteHint :provider provider :model model :intent intent :role role
                                  :promptTokens (/ (stringLength request.data) 4)) request timeout k profile deadlines))
        ((ch/effPoolHttp provider model base pool request timeout)
          (let [(sub (pd/poolSubmit! srv.pools provider model base pool request timeout srv.env (nowMs!)))
                (out (pairSecond sub))]
            (addConn (loopPools srv out.registry (listAppend srv.replies out.replies)) fd (connPool (pairFirst sub) k))))
        ; (:m :tags (retry) :do "park, don't block: effSleepMs never reaches runEffect!'s own (blocking) case from here, so a retry backoff never stalls the single-threaded reactor for any other connection")
        ((ch/effSleepMs ms) (addConn srv fd (connTimer (+ (nowMs!) ms) k tag)))
        ; (:m :tags (retry) :do "park, don't block, same as effSleepMs: tokenBucketBegin is pure and cheap, so it always runs synchronously now (committing the refilled bucket state immediately). GW-BUCKET-RESERVE: on an actual bucketWait, the token is debited now too (takeToken on the already-under-1.0 bucket, going negative -- a reservation, not an acquisition), so the NEXT concurrent request for this same model+rpm reads that debit and computes a wait pushed out by another 1/rate, spacing parked requests instead of letting them all wake at the same instant and over-acquire")
        ((ch/effBucket model rpm0 timeout)
          (let [(rpm (hubLearnedRpm! srv.home model rpm0))
                (got (u/geminiBucket srv.buckets model rpm (u/wallSeconds!)))
                (begun (u/tokenBucketBegin (pairSecond got) timeout (u/wallSeconds!)))
                (b1 (pairFirst begun))]
            (match (pairSecond begun)
              ((err _) (drive! (loopState srv srv.breaker (u/bucketRegistryPut (pairFirst got) model rpm b1) srv.profiles) fd tag (k (ch/outBool false))))
              ((ok s)
               (match s
                 ((u/bucketAcquired) (drive! (hubNoteAdmit (loopState srv srv.breaker (u/bucketRegistryPut (pairFirst got) model rpm b1) srv.profiles) 0) fd tag (k (ch/outBool true))))
                 ((u/bucketRefused) (drive! (loopState srv srv.breaker (u/bucketRegistryPut (pairFirst got) model rpm b1) srv.profiles) fd tag (k (ch/outBool false))))
                 ((u/bucketWait secs)
                  (addConn (hubNoteAdmit (loopState srv srv.breaker (u/bucketRegistryPut (pairFirst got) model rpm (u/takeToken b1)) srv.profiles) (u/ceilMs secs)) fd
                    (connBucketWait (+ (nowMs!) (u/ceilMs secs)) k tag))))))))
        ((ch/effCli client args)
          (let [(adm (cliAdmit! srv client args))
                (srv2 (pairFirst adm))
                (sctx (ses/sessCtxAt! srv2.home (envList)))]
            (cond
              ((not (pairSecond adm)) (drive! srv2 fd tag (k (ch/outCli none))))
              ((bd/boundCliEligible? sctx client args)
                (match (bd/boundCliBegin! sctx client args)
                  ((bd/boundCliNow r) (drive! srv2 fd tag (k (ch/outCli r))))
                  ((bd/boundCliRunning p) (addConn srv2 fd (connCli p k tag (monotonicNs))))))
              (else (let [(r (cliRunSync! srv2 client args))] (drive! (pairFirst r) fd tag (k (pairSecond r))))))))
        ((ch/effLimit provider alias)
          (let [(r (runEffect! srv eff))]
            (drive! (leaseNoted (pairFirst r) fd alias) fd tag (k (pairSecond r)))))
        (_ (let [(r (runEffect! srv eff))] (drive! (pairFirst r) fd tag (k (pairSecond r))))))))

fn errorOutcome status: Int64 reason: String -> ch/ChatOutcome
  (ch/outHttp (ch/httpError status reason (list (pair (ch/gatewayOriginHeader) "gateway")) (str "{\"error\": \"" (wire/asnEscape reason) "\"}")))

; (:m :ref GW-LIMIT-LEFTOVERS :do "a 503 the gateway makes itself because a retry soon is the right answer carries Retry-After from (:gateway :busyRetrySec), default 1; a caller that waits Retry-After no longer guesses")
fn busyOutcome srv: GatewayLoop reason: String -> ch/ChatOutcome
  (busyOutcomeIn (optionOr srv.wiringText "") reason)

fn busyOutcomeIn wiringText: String reason: String -> ch/ChatOutcome
  (let [(sec (inRangeOr (c/gatewayTopIntOverride wiringText "busyRetrySec") 1 3600 (c/defaultBusyRetrySec)))]
    (ch/outHttp (ch/httpError 503 reason (list (pair (ch/gatewayOriginHeader) "gateway") (pair "Retry-After" (stringFromInt64 sec))) (str "{\"error\": \"" (wire/asnEscape reason) "\"}"))))

fn planOutcome srv: GatewayLoop status: Int64 reason: String -> ch/ChatOutcome
  (if (= status 503) (busyOutcome srv reason) (errorOutcome status reason))

fn jsonFloatOf v: (Option j/Json) -> (Option Float64)
  (match v ((none) none) ((some jv) (match jv ((j/jint i) (some (int64ToFloat64 i))) ((j/jfloat f) (some f)) ((j/jnum n) (some n)) (_ none))))

fn jsonIntOf v: (Option j/Json) -> (Option Int64)
  (match v ((none) none) ((some jv) (match jv ((j/jint i) (some i)) ((j/jfloat f) (float64ToInt64 f)) ((j/jnum n) (float64ToInt64 n)) (_ none))))

fn jsonStrOf v: (Option j/Json) -> (Option String)
  (match v ((none) none) ((some jv) (match jv ((j/jstr s) (some s)) (_ none))))

fn jsonBoolOf v: (Option j/Json) d: Bool -> Bool
  (match v ((none) d) ((some jv) (match jv ((j/jbool b) b) (_ d))))

fn jsonArrOf v: (Option j/Json) -> (List j/Json)
  (match v ((none) (list)) ((some jv) (match jv ((j/jarr xs) xs) (_ (list)))))

fn apiKindOf url: String -> String
  (cond
    ((stringEndsWith? url "/responses") "responses")
    ((stringEndsWith? url "/messages") "messages")
    ((stringEndsWith? url ":generateContent") "generateContent")
    (else "chat"))

; (:m a short, non-reversible fingerprint of the system prefix, to see prefix-cache reuse across calls without storing the prefix text itself)
fn systemPrefixHash messages: (List j/Json) -> String
  (match (listHead messages)
    ((none) "")
    ((some first)
     (if (= (optionOr (jsonStrOf (j/jsonGet first "role")) "") "system")
       (match (jsonStrOf (j/jsonGet first "content"))
         ((none) "")
         ((some content) (optionOr (stringSlice (bytesSha256 (stringToBytes content)) 0 16) "")))
       "")))

; (:m the effective request parameters as actually sent, read back out of sent.data rather than re-derived from config, so a parameter the provider ignores is still recorded as sent, not guessed; on an unparseable body this is honestly the api kind alone with every other field defaulted, not a guess at what was meant)
fn paramsFromRequest sent: u/UpstreamRequest -> ul/CallParams
  (match (j/jsonParse sent.data)
    ((err _) (with (ul/defaultCallParams) :api (apiKindOf sent.url)))
    ((ok body)
     (let [(messages (jsonArrOf (j/jsonGet body "messages")))
           (effortDirect (jsonStrOf (j/jsonGet body "effort")))
           ; (:m :ref GW-LENGTH-USAGE :do "the openrouter dialect writes reasoning.effort, so the ledger reads it back too; before this such a row showed effort absent")
           (effort (match effortDirect ((some s) (some s))
                     ((none) (match (jsonStrOf (j/jsonGet body "reasoning_effort"))
                               ((some s) (some s))
                               ((none) (match (j/jsonGet body "reasoning") ((some r) (jsonStrOf (j/jsonGet r "effort"))) ((none) none)))))))]
       (ul/CallParams
         :temperature (jsonFloatOf (j/jsonGet body "temperature"))
         :topP (jsonFloatOf (j/jsonGet body "top_p"))
         :maxTokens (jsonIntOf (j/jsonGet body "max_tokens"))
         :effort effort
         :api (apiKindOf sent.url)
         :stream (jsonBoolOf (j/jsonGet body "stream") false)
         :toolCount (listLength (jsonArrOf (j/jsonGet body "tools")))
         :promptBytes (stringLength (j/jsonEmit (j/jarr messages)))
         :sysHash (systemPrefixHash messages)))))

; (:m :ref GW-BUDGET-ENFORCE-20261018 :do "no budget row for this profile (none configured, or profile empty on an unprofiled/passthrough dispatch) means allow, same as absent ever meant; a configured cap compares against today's shared-ledger total for that exact profile (profileTokensToday), never a cross-profile or cross-day figure, so one profile's dispatches never throttle another's")
fn ! budgetRefusal! srv: GatewayLoop profile: String -> (Option String)
  (if (stringEmpty? profile) none
    (let [(text (optionOr srv.wiringText ""))]
      (match (c/gatewayDailyTokenBudget text profile)
        ((none) none)
        ((some cap)
          (let [(sharedPath (optionOr (c/gatewaySharedUsagePathOverride text) (ul/defaultSharedUsagePath srv.home)))
                (rows (resultOr (ul/readRowsSince! sharedPath (- (/ (nowNs) 1000000) 86400000)) (list)))
                (day (ul/dayKeyOf (/ (nowNs) 1000000)))
                (total (ul/profileTokensToday rows day profile))]
            (if (>= total cap)
              (some (str "profile " profile " is over its daily token budget (" (stringFromInt64 total) "/" (stringFromInt64 cap) " tokens today)"))
              none))))))

fn ! dispatchHttp! srv: GatewayLoop fd: Int64 tag: String hint: dp/RouteHint request: u/UpstreamRequest timeout: Float64 k: (fn [ch/ChatOutcome] -> ch/ChatStep) profile: String deadlines: u/CallDeadlines -> GatewayLoop
  (match (budgetRefusal! srv profile)
    ((some reason) (do (logLine! (str "(:gateway :budget :profile \"" (wire/asnEscape profile) "\" :result refused :reason \"" (wire/asnEscape reason) "\")")) (drive! srv fd tag (k (errorOutcome 429 reason)))))
    ((none)
      (let [(w srv.wiring)
            (reserved (dp/planReserving w hint request srv.env (nowMs!)))
            (planned (pairFirst reserved))]
        (match planned
          ((dp/planReject status reason row)
            (do (logLine! (dp/decisionText row))
              (drive! srv fd tag (k (planOutcome srv status reason)))))
          ((dp/planSend slot provider sent row)
            (do (logLine! (dp/decisionText row))
              (sendPlanned! (loopWiring srv (pairSecond reserved) srv.wiringText) fd tag slot provider sent (dp/sendTimeout w hint provider timeout) (servedModelK w slot hint k) hint.model hint.intent profile deadlines)))
          ((dp/planWait slot provider sent row cold deadline)
            (do (logLine! (dp/decisionText row))
              (if cold
                (match (dp/startSlot! w slot (nowMs!) deadline)
                  ((dp/startRefused status reason line) (do (logLine! line) (drive! srv fd tag (k (errorOutcome status reason)))))
                  ((dp/startOk next line) (do (logLine! line) (addConn (loopWiring srv next srv.wiringText) fd (connWarm slot provider sent (dp/sendTimeout w hint provider timeout) k deadline hint.model hint.intent tag profile deadlines)))))
                (addConn (loopWiring srv (dp/waiting w slot) srv.wiringText) fd (connWarm slot provider sent (dp/sendTimeout w hint provider timeout) k deadline hint.model hint.intent tag profile deadlines)))))))))

; (:m :ref GW-SERVED-MODEL-HEADER :do "when the planned slot is not the model the caller asked for, the client reply carries x-asl-served-model: <alias>/<upstream model> so a substituted pick is visible")
fn servedModelK w: dp/Wiring slot: String hint: dp/RouteHint k: (fn [ch/ChatOutcome] -> ch/ChatStep) -> (fn [ch/ChatOutcome] -> ch/ChatStep)
  (match (match w.pool ((some pool) (bl/poolTarget pool slot)) ((none) none))
    ((none) k)
    ((some t)
      (if (and (= (pairFirst t) hint.provider) (= (pairSecond t) hint.model)) k
        (fn [(o ch/ChatOutcome)] -> ch/ChatStep (k (withServedModel o (str slot "/" (pairSecond t))))))))

fn withServedModel o: ch/ChatOutcome label: String -> ch/ChatOutcome
  (match o
    ((ch/outHttp (ch/httpOk status headers body)) (ch/outHttp (ch/httpOk status (listAppend headers (list (pair "x-asl-served-model" label))) body)))
    ((ch/outHttp (ch/httpError status reason headers body)) (ch/outHttp (ch/httpError status reason (listAppend headers (list (pair "x-asl-served-model" label))) body)))
    (_ o))

fn ! sendPlanned! srv: GatewayLoop fd: Int64 tag: String slot: String provider: String sent: u/UpstreamRequest timeout: Float64 k: (fn [ch/ChatOutcome] -> ch/ChatStep) model: String intent: String profile: String deadlines: u/CallDeadlines -> GatewayLoop
  (let [(w srv.wiring)
        (params (paramsFromRequest sent))]
    (match (p/sendHttp! w.plugins provider sent srv.env timeout)
      ((err f) (drive! (settledFailure! srv slot provider intent model tag params 0 profile f) fd tag (k (ch/outHttp (failureReply f)))))
      ((ok call) (addConn (loopWiring srv (dp/started w slot) srv.wiringText) fd (connHttp (u/upstreamCallWithDeadlines call (nowMs!) deadlines) k slot provider (nowMs!) model intent tag params profile)))))

fn ! stepWarm! srv: GatewayLoop conn: GatewayConn tag: String slot: String provider: String sent: u/UpstreamRequest timeout: Float64 k: (fn [ch/ChatOutcome] -> ch/ChatStep) deadline: Int64 model: String intent: String profile: String deadlines: u/CallDeadlines -> GatewayLoop
  (let [(now (nowMs!))]
    (match (dp/slotReady srv.wiring slot now)
      ((dp/readyNow) (sendPlanned! srv conn.fd tag slot provider sent timeout k model intent profile deadlines))
      ((dp/readyGone reason) (drive! srv conn.fd tag (k (busyOutcome srv reason))))
      ((dp/readyLater)
        (if (> now deadline)
          (do (logLine! (str "(:gateway :lifecycle :op wait :endpoint \"" slot "\" :result timeout)"))
            (drive! srv conn.fd tag (k (busyOutcome srv (str "endpoint " slot " did not warm within coldStartMs")))))
          (loopConns srv (listAppend srv.conns (list conn)))))))

fn ! settled! srv: GatewayLoop slot: String provider: String intent: String model: String tag: String params: ul/CallParams body: String startMs: Int64 success: Bool profile: String status: Int64 headers: (List (Pair String String)) reason: String -> GatewayLoop
  (if (stringEmpty? slot) srv
    (let [(now (nowMs!))
          (latencyMs (if (> startMs 0) (- now startMs) 1))
          (total (dp/usageTokens body))
          (out (dp/settle srv.wiring slot provider total latencyMs success now))
          (srv1 (loopWiring srv (dp/observeReply (pairFirst out) slot status headers now) srv.wiringText))
          (served (dp/servedModel body model))
          (charge (/ (* (max 0 total) (dp/priceFor srv1.wiring slot)) 1000000))
          (pending (PendingCall :intent intent :model served :latencyMs latencyMs :charge charge :tag tag :params params :profile profile :status status :reason reason))]
      (do (logLine! (pairSecond out)) (loopPending srv1 (some pending)))))

; (:m :ref GW-LEDGER-ROTATION-WINDOW :do "every failed upstream attempt settles here, so its status and reason ride on the pending call into the ledger row the following usage note writes")
fn ! settledFailure! srv: GatewayLoop slot: String provider: String intent: String model: String tag: String params: ul/CallParams startMs: Int64 profile: String f: u/UpstreamFailure -> GatewayLoop
  (settled! srv slot provider intent model tag params "" startMs false profile (failureStatus f) (failureHeaders f) (failureReason f))

; (:m :ref GW-KEYFILES-WIRED :do "the loop env itself carries the key-file values, so dispatch retargeting, the wiring and the balancer status polls read the same keys chat does")
fn loopEnv srv: GatewayLoop env: (Map String String) -> GatewayLoop
  (with srv :env env)

; (:m :ref GW-LEARN-RPM :do "the loaded table with the ramped per-model rpm buckets swapped in when :learnRamp is on")
fn ! rampedWorldTable! home: String table: (Result c/GatewayTable String) -> (Result c/GatewayTable String)
  (match table
    ((err e) (err e))
    ((ok t)
      (let [(path (c/gatewayProfilesPath home))
            (text (if (fileExists? path) (resultOr (fileReadString path) "") ""))]
        (ok (ln/rampedTableFor! home text t)))))

fn ! chatWorld! srv: GatewayLoop -> (Pair GatewayLoop (Result ch/ChatWorld String))
  (let [(loaded (c/gatewayProfilesLoad! srv.profiles srv.home srv.registryPath))
        (srv0 (loopState srv srv.breaker srv.buckets (pairFirst loaded)))
        (srv1 (loopEnv srv0 (keyFilesWorldEnv! (pairSecond loaded) srv0.env)))]
    (match (u/upstreamSettings srv1.env)
      ((err e) (pair srv1 (err e)))
      ((ok settings) (pair (wired! srv1 (pairSecond loaded) settings) (ok (ch/ChatWorld :env srv1.env :rootDir srv.rootDir :settings settings
                                      :agyPromptMaxBytes srv.promptMaxBytes :table (rampedWorldTable! srv.home (pairSecond loaded))))))))

; (:m :ref GW-KEYFILES-SEND :do "a provider key held only in a (:gateway :keyFiles) file reaches the provider call: the world env the chat effects read is the process env overlaid, per provider row with a keyEnv, by the key file value, the file winning as GW-KEYSTORE-20261019 orders it; values are never logged")
fn ! keyFilesWorldEnv! table: (Result c/GatewayTable String) env: (Map String String) -> (Map String String)
  (match table
    ((err _) env)
    ((ok t)
      (fold (fn [(acc (Map String String)) (pv c/GatewayProvider)] -> (Map String String)
              (if (stringEmpty? pv.keyEnv) acc
                (match (c/keyFileLookup! t.keyFiles pv.keyEnv) ((some v) (mapSet acc pv.keyEnv v)) ((none) acc))))
        env (mapValues t.providers))))

fn ! wired! srv: GatewayLoop table: (Result c/GatewayTable String) settings: u/UpstreamSettings -> GatewayLoop
  (let [(path (c/gatewayProfilesPath srv.home))
        (text (if (fileExists? path) (resultOr (fileReadString path) "") ""))
        (tableOpt (match table ((ok t) (some t)) ((err _) none)))]
    (if (= srv.wiringText (some text)) srv
      (match (dp/wiringFromConfig tableOpt text settings srv.env srv.families)
        ((ok w) (loopWiring srv (dp/carrySpend srv.wiring w) (some text)))
        ((err e) (do (logLine! (str "(:gateway :wiring :error \"" (wire/asnEscape e) "\")"))
                   (loopWiring srv (dp/emptyWiring settings) (some text)))))))

; (:m a provider that declares :sessionHeader (e.g. OpenCode's x-opencode-session) rejects a call with no session id at all; withSessionHeader only maps a caller-supplied X-ASL-Session onto it, so a caller that never sends one still needs a value here, not a MissingSessionID failure; this fallback is per-run, not truly session-scoped, but it is non-empty and stable for the lifetime of this one request)
fn sessionFallbackId fd: Int64 nowMs: Int64 -> String
  (str "asl-run-" (stringFromInt64 fd) "-" (stringFromInt64 nowMs))

; (:m ensures request.headers carries an X-ASL-Session value: a caller-supplied one is left exactly as sent, never overwritten; an absent one is filled with a per-run fallback, so a provider's :sessionHeader always has something to map onto; serverTest.asl's testEnsureSessionHeader covers both branches)
fn ensureSessionHeader headers: (List (Pair String String)) fd: Int64 nowMs: Int64 -> (List (Pair String String))
  (let [(existing (c/headerGet headers "X-ASL-Session"))]
    (if (stringEmpty? existing) (u/headerPut headers "X-ASL-Session" (sessionFallbackId fd nowMs)) headers))

; (:m :ref GW-FEDERATION-20261027 :do "when the secrets file holds a gatewayServeToken every request must carry it as a bearer, else a 401 before any routing: the host gateway that serves the VPS over the tunnel is never open on its port; without that secret the gateway behaves as before")
; (:m :ref GW-SERVE-AUTH-HEALTH-EXEMPT :do "GET /health answers without a bearer so a tunnel keeper or a load check can see the gateway is up; it returns a fixed status row and nothing about providers, models, budgets or keys, every other path still needs the bearer")
fn ! dispatch! srv: GatewayLoop fd: Int64 raw: String request: HttpRequest -> GatewayLoop
  (if (and (= request.method "GET") (= request.path "/hub/status"))
    (hubStatusRoute! srv fd request)
  (if (and (= request.method "GET") (= request.path "/health"))
    (addConn srv fd (connWriting (renderResponse (ch/ChatResponse :head (list (ch/headStatus 200) (ch/headField "Content-Type" "application/asn+sexpr")) :body (healthBody (c/profilesStale srv.profiles))))))
    (dispatchGuarded! srv fd raw request)))

; (:m :ref GW-REQUEST-ACCOUNTING :do "an authenticated request is accepted: it gets an id, an accepted row in gatewayRequests.asn and an entry in srv.reqs; a failed note is logged and the request goes on")
fn ! acceptReq! srv: GatewayLoop fd: Int64 -> GatewayLoop
  (let [(now (nowMs!))
        (id (str "r" (stringFromInt64 now) "-" (stringFromInt64 fd) "-" (stringFromInt64 (monotonicNs))))
        (open (filter (fn [(r rq/ReqInfo)] -> Bool (= r.fd fd)) srv.reqs))
        (_ (map (fn [(r rq/ReqInfo)] -> Bool
                  (do (logLine! (str "(:gateway :requests :fdReused \"" r.id "\")"))
                      (match (rq/noteDone! srv.home r.id now "gatewayError" r.status (- now r.startMs)) ((ok _) true) ((err _) false))))
                open))
        (noted (rq/noteAccept! srv.home id now))]
    (do (match noted
          ((err e) (logLine! (str "(:gateway :requests :acceptNoteFailed \"" (wire/asnEscape e) "\")")))
          ((ok _) true))
        (with srv :reqs (cons (rq/ReqInfo :fd fd :id id :startMs now :outcome "" :status 0) (filter (fn [(r rq/ReqInfo)] -> Bool (!= r.fd fd)) srv.reqs)))))

fn ! dispatchGuarded! srv: GatewayLoop fd: Int64 raw: String request: HttpRequest -> GatewayLoop
  (match (fed/serveAuthError srv.env request.headers)
    ((some e) (addConn srv fd (connWriting (errorResponse 401 e))))
    ((none) (dispatchAuthed! (acceptReq! srv fd) fd raw request)))

fn ! dispatchAuthed! srv: GatewayLoop fd: Int64 raw: String request: HttpRequest -> GatewayLoop
  (if (and (= request.method "POST") (chatPath? request.path))
    (let [(w (chatWorld! srv))
          (tag (packAttrib (c/headerGet request.headers "X-ASL-Tag") (c/headerGet request.headers "X-ASL-Session") (c/headerGet request.headers "X-ASL-Turn") (c/headerGet request.headers "X-ASL-Consumer")))
          (headersWithSession (ensureSessionHeader request.headers fd (nowMs!)))]
      (match (pairSecond w)
        ((err e) (addConn (pairFirst w) fd (connWriting (errorResponse 500 e))))
        ((ok world) (drive! (pairFirst w) fd tag (ch/chatStart! (ch/ChatRequest :path request.path :headers headersWithSession :body request.body) world)))))
    (match (hubApiRoute! srv fd request)
      ((some next) next)
      ((none)
        (match (tcpConnect srv.upstreamPort)
          ((err e) (addConn srv fd (connWriting (errorResponse 502 (str "upstream connect failed: " e)))))
          ((ok upstreamFd) (addConn srv fd (connProxy upstreamFd (if (fed/serveAuthOn? srv.env) (fed/withoutAuthorization raw) raw) "")))))))

; (:m :ref ORCH-HUB-STATUS :do "GET /hub/status (bearer-checked like every route but /health): in-flight streams, those parked on a bucket or a retry timer, per-bucket fill and queue (a bucket's reserved tokens drive it below zero), and the p50/p95 of the last 500 admit waits since start (0 for an immediate token, the park time for a wait)")
fn hubNoteAdmit srv: GatewayLoop ms: Int64 -> GatewayLoop
  (with srv :admitWaits (listTake (cons ms srv.admitWaits) 500))

fn hubInFlight? c: GatewayConn -> Bool
  (match c.phase
    ((connReading) false)
    ((connWriting d) false)
    (_ true))

fn hubParked? c: GatewayConn -> Bool
  (match c.phase
    ((connBucketWait d k t) true)
    ((connTimer d k t) true)
    (_ false))

fn hubPercentile xs: (List Int64) pct: Int64 -> Int64
  (let [(n (listLength xs))
        (sorted (listSort xs))]
    (if (= n 0) 0
      (optionOr (listGet sorted (max 0 (- (/ (+ (* pct n) 99) 100) 1))) 0)))

fn hubBucketRow key: String b: u/TokenBucket nowSec: Float64 -> String
  (let [(tokens (hubMinF b.capacity (+ b.tokens (* (- nowSec b.lastUpdate) b.rate))))
        (queued (if (< tokens 0.0) (optionOr (float64ToInt64 (ceil (- 0.0 tokens))) 0) 0))]
    (str "(:bucket :model " (hubAsnStr (optionOr (listHead (stringSplit key "\u{0}")) key)) " :rpm " (stringFromFloat64 (* b.rate 60.0))
         " :tokens " (stringFromFloat64 tokens) " :queued " (stringFromInt64 queued) ")"))

fn hubMinF a: Float64 b: Float64 -> Float64
  (if (< b a) b a)

fn hubAsnStr s: String -> String
  (str "\"" s "\"")

fn ! hubStatusText! srv: GatewayLoop -> String
  (let [(now (nowMs!))
        (nowSec (u/wallSeconds!))
        (flying (filter hubInFlight? srv.conns))
        (waits srv.admitWaits)]
    (str "(:hub :uptimeSec " (stringFromInt64 (/ (- now srv.startMs) 1000))
         " :streams " (stringFromInt64 (listLength flying))
         " :waiting " (stringFromInt64 (listLength (filter hubParked? flying)))
         (if (stringEmpty? (c/profilesStale srv.profiles)) "" " :status degraded :degradedReason configRejected")
         (if (stringEmpty? (c/profilesStale srv.profiles)) "" (str " :configStale (:error " (hubAsnStr (wire/asnEscape (c/profilesStale srv.profiles))) ")"))
         " :requests " (stringFromInt64 (listLength srv.reqs))
         " :stuck " (stringFromInt64 (listLength (filter (fn [(r rq/ReqInfo)] -> Bool (> (- now r.startMs) (* 1000 (rq/requestDeadlineFromText (optionOr srv.wiringText ""))))) srv.reqs)))
         " :buckets (" (stringJoin (map (fn [(p (Pair String u/TokenBucket))] -> String (hubBucketRow (pairFirst p) (pairSecond p) nowSec)) srv.buckets.buckets) " ") ")"
         " :admitWait (:n " (stringFromInt64 (listLength waits)) " :p50 " (stringFromInt64 (hubPercentile waits 50)) " :p95 " (stringFromInt64 (hubPercentile waits 95)) "))"))

fn ! hubStatusRoute! srv: GatewayLoop fd: Int64 request: HttpRequest -> GatewayLoop
  (match (fed/serveAuthError srv.env request.headers)
    ((some e) (addConn srv fd (connWriting (errorResponse 401 e))))
    ((none) (addConn srv fd (connWriting (renderResponse (ch/ChatResponse :head (list (ch/headStatus 200) (ch/headField "Content-Type" "application/asn+sexpr")) :body (str (hubStatusText! srv) "\n")))))))

; (:m :ref HUB-GETROUTES-WIRING :do "getRoutes.asl implemented GET /v1/models and /api/asl/search but server.asl never imported it, so both fell through to the generic proxy and 502'd against the dummy --upstream; POST /api/asl/research had no HTTP route at all. hubApiRoute! claims only these three routes (after the bearer check) and returns none for everything else, so every other request keeps its old path; the handlers run the same code as the agent plane: getRoutes gatewayGet and search.asl executeSearchHub! for the GETs, research.asl researchPipeline! for the POST. A search or research call blocks this loop for its own duration, like the curl stages beneath it")
fn hubRoutePath path: String -> String
  (optionOr (listHead (stringSplit path "?")) path)

fn hubGetPath? path: String -> Bool
  (let [(base (hubRoutePath path))]
    (or (= base "/v1/models") (= base "/models") (= base "/api/asl/search")))

fn ! hubSearchEnv! env: (Map String String) -> (Map String String)
  (rs/withSearchKeys! env (list "~/.asl/keys.env"))

; (:m :ref HUB-GETROUTES-WIRING :do "search and research never run in the hub's poll loop: a search is seconds and a research minutes of curl and model waits, so the route starts a child (this module's hubJob mode) through fleet/run guardStart with a timeout and a descendant limit, parks the client connection as connJob and the loop goes on serving every other connection; the child prints one JSON line {status type body} and the loop answers the client when the child has ended, a child that overran its timeout is a 504")
fn jobLine status: Int64 kind: String body: String -> String
  (pt/jsonDumps (j/jobj (list (pair "status" (j/jint status)) (pair "type" (j/jstr kind)) (pair "body" (j/jstr body)))) -1)

fn jobError status: Int64 text: String -> String
  (jobLine status "application/json" (str (pt/jsonDumps (j/jobj (list (pair "error" (j/jstr text)))) -1) "\n"))

fn jobJson status: Int64 v: j/Json -> String
  (jobLine status "application/json" (str (pt/jsonDumps v -1) "\n"))

fn hubJsonReply srv: GatewayLoop fd: Int64 code: Int64 body: j/Json -> GatewayLoop
  (addConn srv fd (connWriting (renderResponse (ch/ChatResponse :head (list (ch/headStatus code) (ch/headField "Content-Type" "application/json")) :body (str (pt/jsonDumps body -1) "\n")))))

fn hubErrorReply srv: GatewayLoop fd: Int64 code: Int64 text: String -> GatewayLoop
  (hubJsonReply srv fd code (j/jobj (list (pair "error" (j/jstr text)))))

fn hubGetState table: (Result c/GatewayTable String) -> gr/GetState
  (gr/GetState :projects (list) :channels (list) :sessions (list) :targets (list) :targetQueues (list) :extensionQueues (list)
    :health (gr/HealthInputs :pools (list) :clis (list) :breaker (list) :undeclared (list)
              :update (g/GatewayStatus :pid 0 :version "" :diskVersion "" :stale false :diskValid true :updates 0 :updatedFrom "" :inFlight 0 :draining false)
              :usage (j/jnull) :profiles table :envProfile none :profilePath "" :profileExists false))

; (:m :do "the child side of GET /api/asl/search: argv carries query, engine, limit and whether the caller asked for JSON")
fn ! hubSearchJob! env: (Map String String) args: (List String) -> String
  (let [(req (gr/SearchRequest :query (optionOr (listGet args 2) "") :engine (optionOr (listGet args 3) "auto")
                               :limit (optionOr (stringToInt64 (optionOr (listGet args 4) "5")) 5) :json (= (optionOr (listGet args 5) "") "true")))
        (st (srch/newHubState (hubSearchEnv! env) (nowMs!) 0 (mapEmpty) (mapEmpty)))
        (step (srch/executeSearchHub! st req.query req.engine req.limit))]
    (match (pairFirst step)
      ((err e) (jobError 502 e.msg))
      ((ok res)
        (match (gr/searchResponse req res)
          ((err e) (jobError 502 e.msg))
          ((ok resp) (jobLine 200 (if req.json "application/json" "application/asn+sexpr") resp.body))))))

fn ! hubModesPath! root: String -> String
  (let [(a (str root "/asl/packages/asl-gateway/researchModes.asn"))
        (b (str root "/packages/asl-gateway/researchModes.asn"))]
    (if (fileExists? a) a b))

fn hubCliRefused cli: String model: j/Json effort: j/Json prompt: String -> (Result j/Json pt/PyErr)
  (err (pt/pyErr "RuntimeError" (str "research provider " cli " is a CLI route; the hub serves HTTP routes only")))

fn hubTriage? body: j/Json -> Bool
  (match (optionOr (j/jsonGet body "triage") (j/jnull))
    ((j/jbool b) b)
    ((j/jstr s) (listContains? (list "true" "1" "yes" ":true") (stringLower s)))
    (_ false))

fn hubBodyText body: j/Json key: String fallback: String -> String
  (match (optionOr (j/jsonGet body key) (j/jnull)) ((j/jstr s) s) (_ fallback))

; (:m :do "the child side of POST /api/asl/research, the same pipeline the (:research) op runs")
fn ! hubResearchJob! env: (Map String String) home: String root: String registry: String bodyText: String -> String
  (match (j/jsonParse bodyText)
    ((err _) (jobError 400 "research body must be a JSON object"))
    ((ok body)
      (let [(topic (hubBodyText body "topic" ""))
            (depth (hubBodyText body "depth" "flash"))
            (dTarget (rs/researchDepth depth))
            (loaded (c/gatewayProfilesLoad! (c/emptyProfilesCache) home registry))]
        (cond
          ((stringEmpty? topic) (jobError 400 "Missing topic argument"))
          ((stringEmpty? dTarget) (jobError 400 (str "unknown depth " depth "; allowed: flash deep exhaustive")))
          (else
            (match (rs/researchModeAt! (str root "/.asl/researchModes.asn") (hubModesPath! root) depth)
              ((err e) (jobError 400 e.msg))
              ((ok mode)
                (match (pairSecond loaded)
                  ((err e) (jobError 500 e))
                  ((ok table)
                    (match (rs/researchGatewayRoutes! table none (hubBodyText body "model" ""))
                      ((err e) (jobError 400 e.msg))
                      ((ok routes)
                        (let [(clock (fn [(u Int64)] -> Int64 (/ (monotonicNs) 1000000)))]
                          (match (rs/researchPipeline! topic dTarget mode (hubTriage? body) routes (hubSearchEnv! env) hubCliRefused hubCliRefused (nowMs!) clock (ul/defaultLedgerPath (optionOr (mapGet env "HOME") "")))
                            ((err e) (jobError 502 e.msg))
                            ((ok rep) (jobJson (if (= (pt/pyStr (optionOr (pt/jget rep "status") (j/jstr ""))) "failed") 502 200) rep)))))))))))))))
; (:m :ref HUB-GETROUTES-WIRING :do "a hub-job child also leaves a lease, and at start the hub reaps leases whose owner is gone (KillMode=process lets children outlive a restart). hubJob <kind> <arg>: the child of a hub route; its env is the hub's non-secret env plus the provider and search key rows the hub passed, overlaid like the server does (secrets file, config keyFiles); a research body arrives as a file the child reads and removes, never on argv; one JSON line goes to stdout")
fn ! hubJobMain! args: (List String) -> (Result Int64 String)
  (let [(env0 (u/envMapFromList (envList)))
        (home (optionOr (mapGet env0 "HOME") ""))
        (env (keyFilesAt! home (resultOr (secretsOverlayAt! home env0) env0)))
        (root (optionOr (mapGet env "ASL_GATEWAY_ROOT") (optionOr (mapGet env "ROOT_DIR") (resultOr (realPath ".") "."))))
        (registryEnv (optionOr (mapGet env "ASL_CALIBRATION_INDEX") ""))
        (registry (if (stringEmpty? registryEnv) (str root "/.asl/mem/calibration/index.asn") registryEnv))
        (kind (optionOr (listGet args 1) ""))]
    (cond
      ((= kind "search") (do (sys/say! (hubSearchJob! env args)) (ok 0)))
      ((= kind "research")
        (let [(file (optionOr (listGet args 2) ""))
              (text (resultOr (fileReadString file) ""))
              (_ (pathRemove file))]
          (do (sys/say! (hubResearchJob! env home root registry text)) (ok 0))))
      (else (do (sys/sayErr! (str "hubJob: unknown kind " kind)) (ok 2)))))

; (:m :ref HUB-GETROUTES-WIRING :do "the NAME=value rows a hub child may keep from the hub's env: only the named keys that are set (every provider keyEnv of the config and the search keys), so fleet/run childEnv still strips every other secret row")
fn hubKeyRows names: (List String) env: (Map String String) -> (List String)
  (fold (fn [(acc (List String)) (n String)] -> (List String)
          (let [(v (optionOr (mapGet env n) ""))]
            (if (or (stringEmpty? n) (stringEmpty? v)) acc (listAppend acc (list (str n "=" v))))))
    (list) names)

fn hubKeyNames table: (Result c/GatewayTable String) -> (List String)
  (listAppend (rs/searchKeyNames)
    (match table
      ((ok t) (map (fn [(pv c/GatewayProvider)] -> String pv.keyEnv) (mapValues t.providers)))
      ((err _) (list))))

; (:m :ref HUB-GETROUTES-WIRING :do "at most (:gateway :hubJobMax N) hub jobs run at once, 3 when unset; the next request is a 429 with Retry-After, so a burst of researches cannot fill the node with children")
fn ! hubJobMax srv: GatewayLoop -> Int64
  (match (c/gatewayTopIntOverride (resultOr (fileReadString (c/gatewayProfilesPath srv.home)) "") "hubJobMax")
    ((some n) (if (>= n 1) n 3))
    ((none) 3))

fn hubJobsRunning srv: GatewayLoop -> Int64
  (listLength (filter (fn [(x GatewayConn)] -> Bool (match x.phase ((connJob _ _) true) (_ false))) srv.conns))

fn ! hubJobDrop! tmp: String -> Bool
  (if (stringEmpty? tmp) true (do (pathRemove tmp) true))

fn ! hubSpawnJob! srv: GatewayLoop fd: Int64 argsTail: (List String) timeoutS: Int64 tmp: String -> GatewayLoop
  (if (>= (hubJobsRunning srv) (hubJobMax srv))
    (do (hubJobDrop! tmp)
        (addConn srv fd (connWriting (renderResponse (ch/ChatResponse :head (list (ch/headStatus 429) (ch/headField "Content-Type" "application/json") (ch/headField "Retry-After" "5")) :body "{\"error\": \"too many hub jobs running\"}\n")))))
    (match (gatewayHostPath! (ok (str srv.rootDir "/bin/asl")))
      ((err e) (do (hubJobDrop! tmp) (hubErrorReply srv fd 502 e)))
      ((ok host)
        (let [(argv (listAppend (list host "run" (str srv.rootDir "/asl/packages/asl-gateway/src/server.asl") "hubJob") argsTail))
              (rows (hubKeyRows (hubKeyNames (pairSecond (c/gatewayProfilesLoad! srv.profiles srv.home srv.registryPath))) srv.env))]
          (match (fr/guardBegin! argv srv.rootDir (fr/childEnv rows) (fr/limits timeoutS 40))
            ((err po) (do (hubJobDrop! tmp) (hubErrorReply srv fd 502 "hub job did not start")))
            ((ok g) (addConn srv fd (connJob g tmp))))))))

fn hubJobReply srv: GatewayLoop fd: Int64 po: fr/ProcOut -> GatewayLoop
  (if po.timedOut (hubErrorReply srv fd 504 "hub job overran its timeout")
    (match (j/jsonParse (stringTrim po.stdout))
      ((err _) (hubErrorReply srv fd 502 (str "hub job exited " (stringFromInt64 po.exitCode) " with no reply")))
      ((ok r)
        (addConn srv fd (connWriting (renderResponse (ch/ChatResponse :head (list (ch/headStatus (match (optionOr (j/jsonGet r "status") (j/jnull)) ((j/jint n) n) (_ 502))) (ch/headField "Content-Type" (hubBodyText r "type" "application/json"))) :body (hubBodyText r "body" ""))))))))

; (:m :ref HUB-GETROUTES-WIRING :do "one reactor turn of a hub job: the client's fd is watched too, so a caller that hung up (end of stream or an error) has the child's whole tree killed and its request closed as clientGone; otherwise guardPoll! (no ps in the loop) judges the child and the reply goes out when it ended")
fn ! jobClientGone? fd: Int64 ready: (List (Pair Int64 Int64)) -> Bool
  (if (not (readyOn? ready fd)) false
    (match (fdRead fd 4096)
      ((err e) (!= e "wouldBlock"))
      ((ok chunk) (stringEmpty? chunk))))

fn ! stepJob! srv: GatewayLoop conn: GatewayConn g: fr/Guarded tmp: String ready: (List (Pair Int64 Int64)) -> GatewayLoop
  (if (jobClientGone? conn.fd ready)
    (do (fr/stopGuard! g) (hubJobDrop! tmp) (finishReq! srv conn true))
    (let [(s (fr/guardPoll! g))]
      (match s.out
        ((none) (loopConns srv (listAppend srv.conns (list (GatewayConn :fd conn.fd :input conn.input :phase (connJob s.guard tmp))))))
        ((some po) (do (hubJobDrop! tmp) (hubJobReply srv conn.fd po))))))

fn ! hubGetRoute! srv: GatewayLoop fd: Int64 request: HttpRequest -> GatewayLoop
  (let [(loaded (c/gatewayProfilesLoad! srv.profiles srv.home srv.registryPath))
        (srv1 (loopState srv srv.breaker srv.buckets (pairFirst loaded)))]
    (match (gr/gatewayGet request.path request.headers (hubGetState (pairSecond loaded)))
      ((gr/getRespond _ resp) (addConn srv1 fd (connWriting (h/formatHttpResponse resp))))
      ((gr/getSearch req) (hubSpawnJob! srv1 fd (list "search" req.query req.engine (stringFromInt64 req.limit) (if req.json "true" "false")) 70 ""))
      ((gr/getCockpit _) (hubErrorReply srv1 fd 404 "not served here"))
      ((gr/getFail e) (hubErrorReply srv1 fd 400 e.msg))))

fn hubResearchSeconds depth: String -> Int64
  (if (= depth "flash") 600 2400)

fn ! hubResearchRoute! srv: GatewayLoop fd: Int64 request: HttpRequest -> GatewayLoop
  (match (j/jsonParse request.body)
    ((err _) (hubErrorReply srv fd 400 "research body must be a JSON object"))
    ((ok body)
      (let [(dir (str srv.home "/.asl/run"))
            (_ (dirCreate (str srv.home "/.asl")))
            (_2 (dirCreate dir))
            (tmp (str dir "/hubJob-" (stringFromInt64 (nowNs)) "-" (stringFromInt64 fd) ".json"))]
        (match (fileWrite tmp request.body)
          ((err e) (hubErrorReply srv fd 502 "hub job body could not be staged"))
          ((ok _) (do (fileChmod tmp 384) (hubSpawnJob! srv fd (list "research" tmp) (hubResearchSeconds (hubBodyText body "depth" "flash")) tmp)))))))

fn ! hubApiRoute! srv: GatewayLoop fd: Int64 request: HttpRequest -> (Option GatewayLoop)
  (cond
    ((and (= request.method "GET") (hubGetPath? request.path)) (some (hubGetRoute! srv fd request)))
    ((and (= request.method "POST") (= (hubRoutePath request.path) "/api/asl/research")) (some (hubResearchRoute! srv fd request)))
    (else (omniRoute! srv fd request)))

; (:m :ref MAINFIX10 :do "omniApi.asl implemented every /api/asl/ route (browser target+extension registration and poll, project/channel sync ingest) but was never imported outside itself, so every /api/asl/ request fell through to the generic proxy and 502'd against whatever --upstream happened to be. omniRoute! handles only paths omniDispatch itself recognizes under /api/asl/, returning none for anything else (including every non-/api/asl path) so the existing fallback arm's proxy call is unchanged for everything this does not claim")
fn ! omniRoute! srv: GatewayLoop fd: Int64 request: HttpRequest -> (Option GatewayLoop)
  (if (not (stringStartsWith? request.path "/api/asl/")) none
    (match (om/omniDispatch srv.omni request.method request.path request.body (nowMs!))
      ((none) none)
      ((some (ok reply)) (some (addConn (loopOmni srv reply.state) fd (connWriting (h/formatHttpResponse reply.response)))))
      ((some (err e)) (some (addConn srv fd (connWriting (errorResponse 502 (str "omni dispatch failed: " e))))))))

fn ! closeConn! conn: GatewayConn -> Bool
  (do (fdClose conn.fd) true)

; (:m :ref GW-REQUEST-ACCOUNTING :do "the one terminal row of an open request, written where its connection closes: gone true when the write to the client failed (clientGone), else the outcome the reply carried; a connection with no open request just closes")
fn ! finishReq! srv: GatewayLoop conn: GatewayConn gone: Bool -> GatewayLoop
  (match (listHead (filter (fn [(r rq/ReqInfo)] -> Bool (= r.fd conn.fd)) srv.reqs))
    ((none) (do (closeConn! conn) srv))
    ((some r)
      (let [(now (nowMs!))
            (outcome (if gone "clientGone" (if (stringEmpty? r.outcome) "gatewayError" r.outcome)))
            (noted (rq/noteDone! srv.home r.id now outcome r.status (- now r.startMs)))]
        (do (match noted
              ((err e) (logLine! (str "(:gateway :requests :doneNoteFailed \"" (wire/asnEscape e) "\")")))
              ((ok _) true))
            (closeConn! conn)
            (with srv :reqs (filter (fn [(x rq/ReqInfo)] -> Bool (!= x.fd conn.fd)) srv.reqs))))))

fn ! stepReading! srv: GatewayLoop conn: GatewayConn ready: (List (Pair Int64 Int64)) -> GatewayLoop
  (if (not (readyOn? ready conn.fd)) (loopConns srv (listAppend srv.conns (list conn)))
    (match (fdRead conn.fd 65536)
      ((err e) (if (= e "wouldBlock") (loopConns srv (listAppend srv.conns (list conn))) (do (closeConn! conn) srv)))
      ((ok chunk)
        (if (stringEmpty? chunk) (do (closeConn! conn) srv)
          (let [(input (str conn.input chunk))]
            (match (parseRequest input)
              ((none) (loopConns srv (listAppend srv.conns (list (with conn :input input :phase connReading)))))
              ((some request) (dispatch! srv conn.fd input request))))))))

fn ! stepProxy! srv: GatewayLoop conn: GatewayConn upstreamFd: Int64 pending: String response: String ready: (List (Pair Int64 Int64)) -> GatewayLoop
  (let [(keep (fn [(p String) (r String)] -> GatewayLoop
                (loopConns srv (listAppend srv.conns (list (with conn :input "" :phase (connProxy upstreamFd p r)))))))]
    (if (not (readyOn? ready upstreamFd)) (keep pending response)
      (if (not (stringEmpty? pending))
        (match (fdWrite upstreamFd pending)
          ((err e) (do (fdClose upstreamFd) (addConn srv conn.fd (connWriting (errorResponse 502 (str "upstream write failed: " e))))))
          ((ok n) (keep (optionOr (stringSlice pending n (stringLength pending)) "") response)))
        (match (fdRead upstreamFd 65536)
          ((err e) (do (fdClose upstreamFd) (addConn srv conn.fd (connWriting (errorResponse 502 (str "upstream read failed: " e))))))
          ((ok chunk)
            (if (stringEmpty? chunk)
              (do (fdClose upstreamFd) (addConn srv conn.fd (connWriting response)))
              (keep pending (str response chunk))))))))

fn ! stepWriting! srv: GatewayLoop conn: GatewayConn data: String ready: (List (Pair Int64 Int64)) -> GatewayLoop
  (if (not (readyOn? ready conn.fd)) (loopConns srv (listAppend srv.conns (list conn)))
    (match (fdWrite conn.fd data)
      ((err e) (if (= e "wouldBlock") (loopConns srv (listAppend srv.conns (list conn))) (finishReq! srv conn true)))
      ((ok n)
        (let [(rest (optionOr (stringSlice data n (stringLength data)) ""))]
          (if (stringEmpty? rest) (finishReq! srv conn false)
            (requeueWriting srv conn.fd rest))))))

; (:m :ref GW-CANCEL-ON-DISCONNECT :do "a caller that hung up while its upstream call runs has that call killed, its in-process and shared concurrency slots freed, one ledger row written with outcome clientGone and the request closed as clientGone; the chat continuation is never run, so nothing is retried")
fn ! clientGoneHttp! srv: GatewayLoop conn: GatewayConn tag: String call: u/UpstreamCall slot: String provider: String startMs: Int64 model: String intent: String params: ul/CallParams profile: String -> GatewayLoop
  (do (u/upstreamCallAbort! call)
    (let [(settledSrv (settled! srv slot provider intent model tag params "" startMs true profile 0 (list) "clientGone"))
          (alias (optionOr (optionMap pairSecond (listFind (fn [(x (Pair Int64 String))] -> Bool (= (pairFirst x) conn.fd)) settledSrv.leaseAliases)) slot))
          (noted (runEffect! settledSrv (ch/effUsageNote provider alias "clientGone" (j/jnull))))]
      (finishReq! (pairFirst noted) conn true)))

; (:m :ref GW-EMPTY-FAST :do "once the stream has spent its reasoning bound in bytes, one look at what arrived: reasoning with no content and no tool call is cut at once and the chat continuation retries it without effort; no decisive event yet asks again next pump; otherwise the bound is cleared and the call runs on")
fn ! stepHttp! srv: GatewayLoop conn: GatewayConn tag: String call: u/UpstreamCall k: (fn [ch/ChatOutcome] -> ch/ChatStep) slot: String provider: String startMs: Int64 model: String intent: String params: ul/CallParams profile: String ready: (List (Pair Int64 Int64)) -> GatewayLoop
  (if (jobClientGone? conn.fd ready) (clientGoneHttp! srv conn tag call slot provider startMs model intent params profile)
  ; (:m :ref TLE-2-PROVIDER-WAIT :do "bytes already in the pipe are read before the silence limits are judged, so a busy reactor never cuts a call that did answer in time")
  (match (u/upstreamCallPump! call ready)
    ((err f) (drive! (settledFailure! srv slot provider intent model tag params startMs profile f) conn.fd tag (k (ch/outHttp (failureReply f)))))
    ((ok pumped)
      (let [(now (nowMs!))
            (next (u/upstreamCallProgress pumped ready now))]
        (cond
          ((not (u/upstreamCallOpen? next))
            (match (u/upstreamCallFinish! next)
              ((ok resp) (drive! (settled! srv slot provider intent model tag params resp.body startMs true profile resp.status resp.headers "") conn.fd tag (k (ch/outHttp (ch/httpOk resp.status (list) resp.body)))))
              ((err f) (drive! (settledFailure! srv slot provider intent model tag params startMs profile f) conn.fd tag (k (ch/outHttp (failureReply f)))))))
          ((or (u/upstreamCallFirstByteExpired? next now) (u/upstreamCallIdleExpired? next now))
            (let [(f (u/transportFailure 28 (if (u/upstreamCallFirstByteExpired? next now) (u/firstByteDeadlineText) (u/idleDeadlineText))))]
              (do (u/upstreamCallAbort! next)
                (drive! (settledFailure! srv slot provider intent model tag params startMs profile f) conn.fd tag (k (ch/outHttp (failureReply f)))))))
          ((u/upstreamCallReasonCheckDue? next)
            (let [(raw (stringJoin (listReverse next.pipe.out) ""))
                  (judged (ch/streamJudge raw next.reasonCapChars))
                  (state (pairFirst judged))]
              (cond
                ((= state "runaway")
                  (let [(f (u/transportFailure 28 (u/reasoningRunawayText)))
                        (cap (ul/captureFailBody! srv.home model "reasoningRunawayResp" (ch/respSample raw) (ul/failBodiesKeep)))]
                    (do (match cap ((ok _) true) ((err e) (logLine! (str "(:gateway :failBodyError \"" (wire/asnEscape e) "\")"))))
                      (u/upstreamCallAbort! next)
                      (drive! (settledFailure! srv slot provider intent model tag params startMs profile f) conn.fd tag (k (ch/outHttp (failureReply f)))))))
                ((= state "wait") (addConn srv conn.fd (connHttp (u/upstreamCallAfterLook next (pairSecond judged)) k slot provider startMs model intent tag params profile)))
                (else (addConn srv conn.fd (connHttp (with next :reasonCapChars 0) k slot provider startMs model intent tag params profile))))))
          (else (addConn srv conn.fd (connHttp next k slot provider startMs model intent tag params profile))))))))

; (:m :tags (retry) :do "resumes once the wall clock passes deadlineMs, same as any other conn this turn; otherwise re-parks for the next poll, exactly like stepWarm!'s coldStart wait")
fn ! stepTimer! srv: GatewayLoop conn: GatewayConn deadlineMs: Int64 k: (fn [ch/ChatOutcome] -> ch/ChatStep) tag: String -> GatewayLoop
  (if (>= (nowMs!) deadlineMs)
    (drive! srv conn.fd tag (k ch/outDone))
    (loopConns srv (listAppend srv.conns (list conn))))

; (:m :tags (retry) :do "GW-BUCKET-RESERVE: the token was already debited into srv.buckets at park time (drive!'s bucketWait case), so resuming needs no bucket math and no write-back of a now-stale snapshot -- just proceed once the monotonic deadline passes, same shape as stepTimer!")
fn ! stepBucketWait! srv: GatewayLoop conn: GatewayConn deadlineMs: Int64 k: (fn [ch/ChatOutcome] -> ch/ChatStep) tag: String -> GatewayLoop
  (if (>= (nowMs!) deadlineMs)
    (drive! srv conn.fd tag (k (ch/outBool true)))
    (loopConns srv (listAppend srv.conns (list conn))))

; (:m :ref GW-SESSION-BIND :do "one reactor turn of a parked bound CLI turn: boundAdvance! pumps the child's pipes and judges its limits without waiting; while it runs the conn is re-parked, when it ends the reply (or the failure, as none) goes to the chat continuation")
fn ! stepCli! srv: GatewayLoop conn: GatewayConn p: bd/BoundPend k: (fn [ch/ChatOutcome] -> ch/ChatStep) tag: String t0: Int64 -> GatewayLoop
  (let [(s (bd/boundAdvance! p))]
    (match (pairFirst s)
      ((none) (loopConns srv (listAppend srv.conns (list (GatewayConn :fd conn.fd :input conn.input :phase (connCli (pairSecond s) k tag t0))))))
      ((some r) (drive! srv conn.fd tag (k (ch/outCli (bd/boundCliFinish r (/ (- (monotonicNs) t0) 1000000))))))))

fn ! stepConn! srv: GatewayLoop conn: GatewayConn ready: (List (Pair Int64 Int64)) -> GatewayLoop
  (match conn.phase
    ((connReading) (stepReading! srv conn ready))
    ((connHttp call k slot provider startMs model intent tag params profile) (stepHttp! srv conn tag call k slot provider startMs model intent params profile ready))
    ((connPool _ _) (loopConns srv (listAppend srv.conns (list conn))))
    ((connWarm slot provider sent timeout k deadline model intent tag profile deadlines) (stepWarm! srv conn tag slot provider sent timeout k deadline model intent profile deadlines))
    ((connTimer deadlineMs k tag) (stepTimer! srv conn deadlineMs k tag))
    ((connCli p k tag t0) (stepCli! srv conn p k tag t0))
    ((connJob g tmp) (stepJob! srv conn g tmp ready))
    ((connBucketWait deadlineMs k tag) (stepBucketWait! srv conn deadlineMs k tag))
    ((connProxy upstreamFd pending response) (stepProxy! srv conn upstreamFd pending response ready))
    ((connWriting data) (stepWriting! srv conn data ready))
    ((connStatusPoll call budget) (stepStatusPoll! srv call budget ready)))

fn waitsFor? conn: GatewayConn requestId: Int64 -> Bool
  (match conn.phase ((connPool id _) (= id requestId)) (_ false))

fn ! deliverReplies! srv: GatewayLoop -> GatewayLoop
  (match (listHead srv.replies)
    ((none) srv)
    ((some reply)
      (let [(rest (loopPools srv srv.pools (optionOr (listTail srv.replies) (list))))
            (target (listHead (filter (fn [(cn GatewayConn)] -> Bool (waitsFor? cn reply.requestId)) rest.conns)))]
        (match target
          ((none) (deliverReplies! rest))
          ((some conn)
            (let [(others (loopConns rest (filter (fn [(cn GatewayConn)] -> Bool (not (waitsFor? cn reply.requestId))) rest.conns)))]
              (match conn.phase
                ((connPool _ k) (deliverReplies! (drive! others conn.fd "" (k (ch/outHttp (poolReplyHttp reply.result))))))
                (_ (deliverReplies! rest)))))))))

; (:m :ref GW-CANCEL-ON-DISCONNECT :do "an in-process link call has no socket to watch for a hang-up: its fd is a negative stand-in (linkFd and below) that poll refuses as badFd")
fn connWatch conn: GatewayConn -> (List (Pair Int64 Int64))
  (match conn.phase
    ((connReading) (list (pair conn.fd 1)))
    ((connHttp call _ _ _ _ _ _ _ _ _) (if (<= conn.fd (linkFd)) (u/upstreamCallWatch call) (cons (pair conn.fd 1) (u/upstreamCallWatch call))))
    ((connPool _ _) (list))
    ((connWarm _ _ _ _ _ _ _ _ _ _ _) (list))
    ((connTimer _ _ _) (list))
    ((connCli p _ _ _) (bd/boundFds p))
    ((connJob g _) (cons (pair conn.fd 1) (fr/guardFds g)))
    ((connBucketWait _ _ _) (list))
    ((connProxy upstreamFd pending _) (list (pair upstreamFd (if (stringEmpty? pending) 1 2))))
    ((connWriting _) (list (pair conn.fd 2)))
    ((connStatusPoll call _) (u/upstreamCallWatch call)))

fn ! acceptReady! srv: GatewayLoop ready: (List (Pair Int64 Int64)) -> GatewayLoop
  (if (not (readyOn? ready srv.listener)) srv
    (match (sockAccept srv.listener)
      ((err e) (do (logLine! (str "(:gateway :acceptFailed \"" e "\")")) srv))
      ((ok fd)
        (match (fdNonBlocking fd true)
          ((err e) (do (fdClose fd) (logLine! (str "(:gateway :acceptFailed \"" e "\")")) srv))
          ((ok _) (addConn srv fd connReading))))))

fn ! warmPolled! srv: GatewayLoop -> GatewayLoop
  (let [(polled (dp/pollSlots! srv.wiring (nowMs!)))]
    (do (fold (fn [(acc Bool) (line String)] -> Bool (logLine! line)) true (pairSecond polled))
      (loopWiring srv (pairFirst polled) srv.wiringText)))

; (:m :ref GW-BALANCER-POLL-WIRE :do "the balancer's status polls run on the reactor: a due poll (bl/pollsDue) is marked with poolPolled first, sent as a GET through the same curl path as any provider call with the poll provider's own key, and answered by poolPollReply when the reply lands; the key goes only into the request headers and no log row carries it")
fn wiringPool w: dp/Wiring pool: (Option bl/Pool) -> dp/Wiring
  (with w :pool pool)

fn ! statusPolls! srv: GatewayLoop -> GatewayLoop
  (match srv.wiring.pool
    ((none) srv)
    ((some pool)
      (fold (fn [(acc GatewayLoop) (poll bl/Poll)] -> GatewayLoop (startStatusPoll! acc poll (nowMs!)))
        srv (bl/pollsDue pool (nowMs!)))))

fn ! startStatusPoll! srv: GatewayLoop poll: bl/Poll now: Int64 -> GatewayLoop
  (let [(w srv.wiring)
        (key (match (u/upstreamProviderNamed w.rows poll.provider) ((some row) (row.key w.settings srv.env)) ((none) "")))
        (base (list (pair "User-Agent" "ASL-Gateway/1.0") (pair "Accept" "application/json")))
        (headers (if (stringEmpty? key) base (u/headerPut base "Authorization" (str "Bearer " key))))
        (req (u/UpstreamRequest :url poll.url :fragment "" :method "GET" :headers headers :data ""))
        (marked (loopWiring srv (wiringPool w (optionMap (fn [(p bl/Pool)] -> bl/Pool (bl/poolPolled p poll.budget now)) w.pool)) srv.wiringText))]
    (match (u/upstreamCallStart! req srv.env 15.0)
      ((err f) (do (logLine! (str "(:gateway :statusPoll :budget \"" poll.budget "\" :provider \"" poll.provider "\" :failed " (stringFromInt64 (failureStatus f)) ")")) marked))
      ((ok call) (addConn marked -1 (connStatusPoll call poll.budget)))))

fn ! stepStatusPoll! srv: GatewayLoop call: u/UpstreamCall budget: String ready: (List (Pair Int64 Int64)) -> GatewayLoop
  (match (u/upstreamCallPump! call ready)
    ((err f) (statusPolled! srv budget (failureStatus f) ""))
    ((ok next)
      (if (u/upstreamCallOpen? next) (addConn srv -1 (connStatusPoll next budget))
        (match (u/upstreamCallFinish! next)
          ((ok resp) (statusPolled! srv budget resp.status resp.body))
          ((err f) (statusPolled! srv budget (failureStatus f) ""))))))

fn ! statusPolled! srv: GatewayLoop budget: String status: Int64 body: String -> GatewayLoop
  (match srv.wiring.pool
    ((none) srv)
    ((some pool)
      (let [(res (bl/poolPollReply pool budget status body (nowMs!)))
            (_ (if (stringEmpty? (pairSecond res)) true (logLine! (str "(:gateway :statusPoll :budget \"" budget "\" :note \"" (wire/asnEscape (pairSecond res)) "\")"))))]
        (loopWiring srv (wiringPool srv.wiring (some (pairFirst res))) srv.wiringText))))

fn pollsPending? srv: GatewayLoop -> Bool
  (match srv.wiring.pool ((some p) (not (listEmpty? p.polls))) ((none) false))

fn cliParked? conn: GatewayConn -> Bool
  (match conn.phase ((connCli _ _ _ _) true) ((connJob _ _) true) (_ false))

fn parked? conn: GatewayConn -> Bool
  (match conn.phase ((connWarm _ _ _ _ _ _ _ _ _ _ _) true) (_ false))

; (:m :tags (retry) :do "the deadline-ordered timer queue the poll loop watches alongside its sockets: how long until this one conn's connTimer or connBucketWait should fire, clamped to >=0; none for every other phase")
fn timerWaitMs now: Int64 conn: GatewayConn -> (Option Int64)
  (match conn.phase
    ((connTimer deadlineMs _ _) (some (max 0 (- deadlineMs now))))
    ((connBucketWait deadlineMs _ _) (some (max 0 (- deadlineMs now))))
    ; (:m :ref GW-SLOW-STREAM :do "a call with a first-byte deadline wakes the reactor when it falls due, so a silent connection is failed on time even with no fd ready")
    ((connHttp call _ _ _ _ _ _ _ _ _) (u/upstreamCallDeadlineWaitMs call now))
    (_ none))

; (:m :tags (retry) :do "the soonest a parked connTimer needs the reactor to look again; -1 (no constraint) when none are parked")
fn nearestTimerWaitMs now: Int64 conns: (List GatewayConn) -> Int64
  (fold (fn [(acc Int64) (cn GatewayConn)] -> Int64
          (match (timerWaitMs now cn)
            ((none) acc)
            ((some w) (if (< acc 0) w (min acc w)))))
    -1 conns)

; (:m :tags (retry) :do "combines two poll-timeout constraints, each either a nonnegative ms bound or -1 for \"no constraint from this source\"; the tighter (smaller) bound wins, matching fdPoll's own -1-means-block convention")
fn combineTimeoutMs a: Int64 b: Int64 -> Int64
  (if (< a 0) b (if (< b 0) a (min a b)))

fn ! gatewayTurn! srv: GatewayLoop ready: (List (Pair Int64 Int64)) -> GatewayLoop
  (let [(polled (statusPolls! (warmPolled! srv)))
        (stepped (fold (fn [(acc GatewayLoop) (conn GatewayConn)] -> GatewayLoop (stepConn! acc conn ready))
                   (loopConns polled (list)) polled.conns))
        (advanced (pd/poolAdvance! stepped.pools ready stepped.env (nowMs!)))
        (pooled (loopPools stepped advanced.registry (listAppend stepped.replies advanced.replies)))]
    (acceptReady! (deliverReplies! pooled) ready))

fn ! gatewayEventLoop! srv: GatewayLoop -> (Result Int64 String)
  (let [(watch (listAppend (list (pair srv.listener 1))
                 (listAppend (fold (fn [(acc (List (Pair Int64 Int64))) (cn GatewayConn)] -> (List (Pair Int64 Int64)) (listAppend acc (connWatch cn))) (list) srv.conns)
                   (pd/poolWatch srv.pools))))
        (timeout (combineTimeoutMs (if (pollsPending? srv) 1000 -1) (combineTimeoutMs (if (pd/poolActive? srv.pools) 10 -1)
                   (combineTimeoutMs (if (listAny? parked? srv.conns) 20 -1)
                     (combineTimeoutMs (if (listAny? cliParked? srv.conns) 50 -1)
                       (nearestTimerWaitMs (nowMs!) srv.conns))))))]
    (match (fdPoll watch timeout)
      ((err e) (if (= e "interrupted") (gatewayEventLoop! srv) (err (str "gateway poll failed: " e))))
      ((ok ready) (gatewayEventLoop! (gatewayTurn! srv ready)))))

; (:m :ref GW-READY-BEFORE-REFUSE :do "the --ready file is written only after the config and secrets overlay succeed, so a refused serve leaves no ready file for a launcher to trust")
fn ! gatewayServe! listenerFd: Int64 upstreamPort: Int64 families: (List dp/LifecycleFamily) readyPath: String boundPort: Int64 -> (Result Int64 String)
  (match (secretsOverlayAt! (optionOr (mapGet (u/envMapFromList (envList)) "HOME") "") (u/envMapFromList (envList)))
    ((err e) (do (fdClose listenerFd) (err e)))
    ((ok env)
      (match (if (stringEmpty? readyPath) (ok true) (resultMap (fileWrite readyPath (str boundPort)) (fn [(_ Unit)] -> Bool true)))
        ((err e) (do (fdClose listenerFd) (err e)))
        ((ok _) (gatewayServeWith! listenerFd upstreamPort families (keyFilesAt! (optionOr (mapGet env "HOME") "") env))))))

; (:m :ref GW-SERVE-KEYFILES :do "the config's keyFiles supply provider keys the world env lacks")
fn ! keyFilesAt! home: String env: (Map String String) -> (Map String String)
  (c/keyFilesEnvOverlay! (resultOr (fileReadString (c/gatewayProfilesPath home)) "") env)

; (:m :ref GW-SECRETS-FILE-OVERRIDE :do "the secrets file is the config's (:gateway :secretsFile) when set, else HOME/.asl/secrets.asn, the same choice config check makes")
; (:m :ref AUDIT12-B6 :do "serve auth must not fail open: a config that cannot be read for its :secretsFile, or a named file that is missing, refuses to start instead of falling back to no token")
fn ! secretsPathAt! home: String -> (Result String String)
  (match (c/gatewaySecretsFileChoice (resultOr (fileReadString (c/gatewayProfilesPath home)) ""))
    ((err e) (err e))
    ((ok (none)) (ok (str home "/.asl/secrets.asn")))
    ((ok (some p)) (if (fileExists? p) (ok p) (err (str "ERR_SECRETS_MISSING: the :secretsFile " p " does not exist")))))

fn ! secretsOverlayAt! home: String env: (Map String String) -> (Result (Map String String) String)
  (match (secretsPathAt! home)
    ((err e) (err e))
    ((ok path) (fed/secretsEnvOverlay! path env)))

fn ! gatewayServeWith! listenerFd: Int64 upstreamPort: Int64 families: (List dp/LifecycleFamily) env: (Map String String) -> (Result Int64 String)
  (let [        (root (optionOr (mapGet env "ASL_GATEWAY_ROOT") (optionOr (mapGet env "ROOT_DIR") (resultOr (realPath ".") "."))))
        (registryEnv (optionOr (mapGet env "ASL_CALIBRATION_INDEX") ""))
        (reaped (fr/reapStaleLeases!))
        (quarantined (match (rq/quarantineCorrupt! (optionOr (mapGet env "HOME") root) (nowMs!))
                       ((some to) (logLine! (str "(:gateway :requests :corrupt \"" (wire/asnEscape to) "\")")))
                       ((none) true)))
        (torn (if (rq/tornTail! (rq/reqPath (optionOr (mapGet env "HOME") root))) (logLine! "(:gateway :requests :tornTail 1)") true))
        (recovered (rq/recoverLost! (optionOr (mapGet env "HOME") root) (nowMs!) 604800000 (rq/requestKeepRowsFromText (resultOr (fileReadString (c/gatewayProfilesPath (optionOr (mapGet env "HOME") root))) ""))))
        (logged (match recovered
                  ((ok n) (logLine! (str "(:gateway :requests :lost " (stringFromInt64 n) ")")))
                  ((err e) (logLine! (str "(:gateway :requests :recoverFailed \"" (wire/asnEscape e) "\")")))))]
    (gatewayEventLoop! (GatewayLoop :listener listenerFd :upstreamPort upstreamPort :env env :home (optionOr (mapGet env "HOME") root)
      :rootDir root :registryPath (if (stringEmpty? registryEnv) (str root "/.asl/mem/calibration/index.asn") registryEnv)
      :promptMaxBytes (optionOr (stringToInt64 (optionOr (mapGet env "AGY_PROMPT_MAX_BYTES") "188000")) 188000)
      :conns (list) :pools (pd/emptyPoolRegistry) :replies (list) :breaker (b/defaultBreakerState)
      :buckets (u/emptyBucketRegistry) :profiles (c/emptyProfilesCache)
      :wiring (dp/emptyWiring (resultOr (u/upstreamSettings env) (u/UpstreamSettings :geminiUrl "" :geminiKey "" :groqUrl "" :ollamaUrl "" :groqKey "" :url "" :key "" :ollamaTimeoutSec 45.0)))
      :wiringText none :families families :outbox (list) :pendingCall none :spreadState (mapEmpty) :spreadLast429 (mapEmpty) :affinity (mapEmpty)
      :omni (om/emptyOmniState (omniZeroKey) (omniZeroKey)) :admitWaits (list) :limitRows (list) :limitSeededMs 0 :startMs (nowMs!))))


; (:m :ref PARKMAX-SERVER-TEST :do "the breaker a loaded config text gets: :breakerCooldownSec, the three 429 cooldown rows and the :parkMaxSec park ceiling, each absent row keeping its default; linkOpenWith! builds GatewayLoop.breaker from it, and parkMaxServerTest drives it")
fn breakerStateFromConfig text: String -> b/BreakerState
  (b/withParkMax (b/makeBreakerStateWith (optionOr (c/gatewayBreakerCooldownSecOverride text) 600) (b/quotaPolicy (optionOr (c/gatewayTopIntOverride text "cooldown429Sec") 15) (optionOr (c/gatewayTopIntOverride text "cooldown429MaxSec") 600) (optionOr (c/gatewayTopIntOverride text "cooldownSlackSec") 1))) (optionOr (c/gatewayTopIntOverride text "parkMaxSec") 0))

; (:m :ref GW-BREAKER-STALE-20261018 :tags (breaker config) :do "the breaker's cooldown comes from the loaded config's (:gateway ... :breakerCooldownSec N) when present, else the 600s default via makeBreakerState's own guard; a config that never sets it is unchanged from before. BreakerState itself is held only in this GatewayLoop value, freshly built here on every linkOpen! call -- there is no file-backed persistence across processes, so GW-BREAKER-STALE-20261018's '45-cell sweep stuck open' incident was one long-lived in-process breaker outlasting a fixed 600s cooldown within a single sweep run, not state surviving a restart")
fn ! linkOpen! env: (Map String String) home: String rootDir: String families: (List dp/LifecycleFamily) -> (Result GatewayLoop String)
  (match (secretsOverlayAt! home env)
    ((err e) (err e))
    ((ok overlaid) (linkOpenWith! (keyFilesAt! home overlaid) home rootDir families)))

fn ! linkOpenWith! env: (Map String String) home: String rootDir: String families: (List dp/LifecycleFamily) -> (Result GatewayLoop String)
  (let [(registryEnv (optionOr (mapGet env "ASL_CALIBRATION_INDEX") ""))
        (registryPath (if (stringEmpty? registryEnv) (str rootDir "/.asl/mem/calibration/index.asn") registryEnv))
        (loaded (c/gatewayProfilesLoad! (c/emptyProfilesCache) home registryPath))
        (path (c/gatewayProfilesPath home))]
    (match (pairSecond loaded)
      ((err e) (err e))
      ((ok table)
        (match (u/upstreamSettings env)
          ((err e) (err e))
          ((ok settings)
            (let [(text (resultOr (fileReadString path) ""))]
              (match (dp/wiringFromConfig (some table) text settings env families)
                ((err e) (err (str "gateway wiring: " e)))
                ((ok w)
                  (ok (GatewayLoop :listener -1 :upstreamPort 0 :env env :home home :rootDir rootDir :registryPath registryPath
                        :promptMaxBytes (optionOr (stringToInt64 (optionOr (mapGet env "AGY_PROMPT_MAX_BYTES") "188000")) 188000)
                        :conns (list) :pools (pd/poolWithPlugins (pd/emptyPoolRegistry) w.plugins) :replies (list)
                        :breaker (breakerStateFromConfig text)
                        :buckets (u/emptyBucketRegistry) :profiles (pairFirst loaded) :wiring w :wiringText (some text)
                        :families families :outbox (list) :pendingCall none :spreadState (mapEmpty) :spreadLast429 (mapEmpty) :affinity (mapEmpty)
                        :omni (om/emptyOmniState (omniZeroKey) (omniZeroKey)) :admitWaits (list) :limitRows (list) :limitSeededMs 0 :startMs (nowMs!)))))))))))

fn outboxFor srv: GatewayLoop fd: Int64 -> (Option String)
  (optionMap pairSecond (listHead (filter (fn [(x (Pair Int64 String))] -> Bool (= (pairFirst x) fd)) srv.outbox)))

; (:m :ref GW-LINK-CORRELATION :do "a link call reads only the answer rendered for its own connection id. A call that passed its limit leaves its request in flight, so the provider's answer still settles and writes its usage row under that call's tag, and the next call takes the id below every one still in the loop: the late answer lands in the outbox under the old id, where no call reads it. One call waits at a time, so whatever the outbox holds when a call starts or ends belongs to no reader and is dropped")
fn linkCallFd srv: GatewayLoop -> Int64
  (- (fold (fn [(low Int64) (cn GatewayConn)] -> Int64 (min low cn.fd)) (+ (linkFd) 1) srv.conns) 1)

fn withoutLinkAnswers srv: GatewayLoop -> GatewayLoop
  (with srv :outbox (list))

fn pending? srv: GatewayLoop fd: Int64 -> Bool
  (or (listAny? (fn [(cn GatewayConn)] -> Bool (= cn.fd fd)) srv.conns) (not (listEmpty? srv.replies)))

fn ! linkPump! srv: GatewayLoop fd: Int64 deadlineMs: Int64 -> (Pair GatewayLoop (Result String String))
  (match (outboxFor srv fd)
    ((some data) (pair (withoutLinkAnswers srv) (ok data)))
    ((none)
      (cond
        ((not (or (pending? srv fd) (pd/poolActive? srv.pools))) (pair srv (err "in-process gateway request ended without a response")))
        ((> (nowMs!) deadlineMs) (pair srv (err "in-process gateway request timed out")))
        (else
          (let [(watch (listAppend (fold (fn [(acc (List (Pair Int64 Int64))) (cn GatewayConn)] -> (List (Pair Int64 Int64)) (listAppend acc (connWatch cn))) (list) srv.conns)
                         (pd/poolWatch srv.pools)))
                (timeout (combineTimeoutMs (if (pd/poolActive? srv.pools) 10 -1)
                           (combineTimeoutMs (if (or (listEmpty? watch) (listAny? parked? srv.conns)) 20 -1)
                             (combineTimeoutMs (nearestTimerWaitMs (nowMs!) srv.conns) 1000))))]
            (match (fdPoll watch timeout)
              ((err e) (if (= e "interrupted") (linkPump! srv fd deadlineMs) (pair srv (err (str "gateway poll failed: " e)))))
              ((ok ready) (linkPump! (gatewayTurn! srv ready) fd deadlineMs))))))))

fn ! linkSend! srv: GatewayLoop method: String path: String headers: (List (Pair String String)) body: String timeoutMs: Int64 -> (Pair GatewayLoop (Result String String))
  (let [(request (HttpRequest :method method :path path :headers headers :body body))
        (fd (linkCallFd srv))
        (started (dispatchAuthed! (withoutLinkAnswers srv) fd "" request))]
    (linkPump! started fd (+ (nowMs!) timeoutMs)))
