(module aslAgent/tests/gatewayHubClientTest
  :x [runTests]
  :i [(aslAgent/providers :a pv) (aslGateway/config :a gc) (asl-tools/fleet/run :a fr)])

; (:m :ref GATEWAY-NODE-SSOT :do "a client reaches the node hub through the one client row and nothing else: the row's loopback url gets the call, a dead hub is a loud error naming the hub and the tunnel status with no other url tried, a missing or malformed row is refused before any call, and a hub.asn on the machine is not read when the row says tunnel")
fn turnFor! root: String home: String -> pv/Turn
  (let [(env (with (pv/providerEnv! root) :gatewayConfig (str home "/.asl/gateway.asn")))
        (cfg (pv/VendorConfig :vendor "agy" :mode "scout" :rootDir root :model "" :timeout 20 :queueTimeout 20 :sessionId "s1" :intent "auto" :timeoutSet true :env env :link none :turn 0))]
    (pv/nextTurn! (pv/vendorProvider cfg) "sys" "user"))

fn codeOf t: pv/Turn -> String
  (match t.reply ((err e) (pv/errorCode e)) ((ok _) "ok"))

fn replyOf t: pv/Turn -> String
  (match t.reply ((ok (some s)) s) ((ok (none)) "") ((err e) (pv/errorMessage e)))

fn ! waitFile! path: String attempts: Int64 -> Bool
  (if (<= attempts 0) false
    (if (fileExists? path) true (do (sleepMs 20) (waitFile! path (- attempts 1)))))

fn ! freePort! -> Int64
  (match (tcpListen 0)
    ((err _) 0)
    ((ok l) (let [(p (resultOr (sockLocalPort l) 0)) (_ (fdClose l))] p)))

fn row port: Int64 -> String
  (str "(:client :hub \"http://127.0.0.1:" (stringFromInt64 port) "\" :via tunnel :node node2)\n")

fn ! runTests -> Bool
  (let [(temp (stringTrim (resultOr (fr/shellOut "/usr/bin/mktemp -d /tmp/gatewayHubClientTest.XXXXXX" 5000) "")))
        (host (optionOr (envGet "ASL_HOST") (resultOr (realPath "bin/asl") "bin/asl")))
        (stub (resultOr (realPath "asl/packages/asl-agent/tests/hubTcpStub.asl") ""))
        (made (dirCreate (str temp "/.asl")))
        (cacheRow (str "ASL_NATIVE_CLI_CACHE=" (optionOr (envGet "ASL_NATIVE_CLI_CACHE") (str (optionOr (envGet "HOME") "/tmp") "/.asl/run/nativeCli"))))
        (running (fr/spawn 0 (fr/job (list "/bin/sh" "-c" (str "exec " host " run " stub " " temp "/port.txt " temp "/seen.txt 1>" temp "/stub.out 2>" temp "/stub.err"))
                               (resultOr (realPath ".") ".")
                               (list (str "PATH=" (optionOr (envGet "PATH") "/usr/bin:/bin")) (str "HOME=" temp) cacheRow))))
        (pid (match running ((ok r) r.pid) ((err _) 0)))
        (up (and (> pid 0) (waitFile! (str temp "/port.txt") 1500)))
        (port (if up (optionOr (stringToInt64 (stringTrim (resultOr (fileReadString (str temp "/port.txt")) ""))) 0) 0))
        (deadSock (fileWrite (str temp "/.asl/hub.asn") (str "(:hub :sock \"" temp "/none.sock\" :backoffMs 20 :downAfterMs 100)\n")))
        (rowA (fileWrite (str temp "/.asl/client.asn") (row port)))
        (envA (pv/providerEnv! temp))
        (viaHub (turnFor! temp temp))
        (seen (do (waitFile! (str temp "/seen.txt") 250) (resultOr (fileReadString (str temp "/seen.txt")) "")))
        (killed (if (> pid 0) (do (fr/killTree! pid) true) false))
        (pipes (match running ((ok r) (do (fdClose r.outFd) (fdClose r.errFd) true)) ((err _) true)))
        (dead (freePort!))
        (rowB (fileWrite (str temp "/.asl/client.asn") (row dead)))
        (downTurn (turnFor! temp temp))
        (downMsg (replyOf downTurn))
        (otherHome (str temp "/other"))
        (madeOther (dirCreate otherHome))
        (noRow (gc/clientHubRead! (str otherHome "/root") otherHome))
        (noRowMsg (match noRow ((err e) e) ((ok _) "")))
        (parseOk (gc/clientHubFromText "(:client :hub \"http://127.0.0.1:50321\" :via tunnel :node node2 :remote \"/home/n/hub.sock\")"))
        (badUrl (gc/clientHubFromText "(:client :hub \"http://example.com:80\" :via tunnel :node node2)"))
        (badPort (gc/clientHubFromText "(:client :hub \"http://127.0.0.1:0\" :via tunnel :node node2)"))
        (badVia (gc/clientHubFromText "(:client :hub \"http://127.0.0.1:50321\" :via local :node node2)"))
        (noNode (gc/clientHubFromText "(:client :hub \"http://127.0.0.1:50321\" :via tunnel)"))
        (twoForms (gc/clientHubFromText "(:client :hub \"http://127.0.0.1:50321\" :via direct) (:client :hub \"http://127.0.0.1:50322\" :via direct)"))
        (emptyEnv (pv/ProviderEnv :gatewayUrl "" :inProcess false :profile "" :gatewayConfig (str otherHome "/.asl/gateway.asn") :tmpDir (str otherHome "/tmp") :childEnv (mapEmpty)))
        (emptyCfg (pv/VendorConfig :vendor "agy" :mode "scout" :rootDir (str otherHome "/root") :model "" :timeout 20 :queueTimeout 20 :sessionId "s1" :intent "auto" :timeoutSet true :env emptyEnv :link none :turn 0))
        (noHubTurn (pv/nextTurn! (pv/vendorProvider emptyCfg) "sys" "user"))
        (envNone (pv/providerEnv! (str otherHome "/root")))
        (stubErr (resultOr (fileReadString (str temp "/stub.err")) ""))
        (removed (ok? (fr/shellOut (str "/bin/rm -rf " temp) 5000)))]
    (do
      (assert up (str "the fixture hub is listening: " stubErr))
      (assert (and (not envA.inProcess) (= envA.gatewayUrl (str "http://127.0.0.1:" (stringFromInt64 port) "/v1/chat/completions"))) (str "the production env takes its url from the client row and is never in-process: " envA.gatewayUrl))
      (assert (= (replyOf viaHub) "hello from hub") (str "a client call reaches the hub named by the client row: " (codeOf viaHub) " " (replyOf viaHub)))
      (assert (stringContains? seen "POST /v1/chat/completions") (str "the hub received the chat call: " seen))
      (assert (not (= (codeOf viaHub) "ERR_GATEWAY_DOWN")) "a hub.asn on the machine is not read when the row says tunnel")
      (assert (= (codeOf downTurn) "ERR_GATEWAY_OFFLINE") (str "a hub that is down is a loud offline error: " (codeOf downTurn) " " downMsg))
      (assert (stringContains? downMsg (str "http://127.0.0.1:" (stringFromInt64 dead))) (str "the error names the hub url: " downMsg))
      (assert (stringContains? downMsg "tunnel status: down") (str "the error names the tunnel status: " downMsg))
      (assert (stringContains? downMsg "via tunnel node node2") (str "the error names the transport and node: " downMsg))
      (assert (stringContains? downMsg "no other gateway was tried") (str "the error says nothing else was tried: " downMsg))
      (assert (stringContains? noRowMsg "ERR_CLIENT_HUB_NONE") (str "no client row is a refusal: " noRowMsg))
      (assert (and (stringContains? noRowMsg (str otherHome "/root/.asl/client.asn")) (stringContains? noRowMsg (str otherHome "/.asl/client.asn"))) (str "the refusal names every file tried: " noRowMsg))
      (assert (= (codeOf noHubTurn) "ERR_GATEWAY_NO_HUB") (str "a client with no hub never calls a gateway: " (codeOf noHubTurn) " " (replyOf noHubTurn)))
      (assert (match parseOk ((ok h) (and (= h.url "http://127.0.0.1:50321") (and (= h.via "tunnel") (and (= h.node "node2") (= h.remote "/home/n/hub.sock"))))) ((err _) false)) "a valid row parses to url, via, node and remote")
      (assert (match badUrl ((err e) (stringStartsWith? e "ERR_CLIENT_HUB_URL")) ((ok _) false)) "a non-loopback hub url is refused")
      (assert (match badPort ((err e) (stringStartsWith? e "ERR_CLIENT_HUB_URL")) ((ok _) false)) "port 0 is refused")
      (assert (match badVia ((err e) (stringStartsWith? e "ERR_CLIENT_HUB_VIA")) ((ok _) false)) "a via other than tunnel or direct is refused")
      (assert (match noNode ((err e) (stringStartsWith? e "ERR_CLIENT_HUB_NODE")) ((ok _) false)) "via tunnel without a node is refused")
      (assert (match twoForms ((err e) (stringStartsWith? e "ERR_CLIENT_HUB_SHAPE")) ((ok _) false)) "two rows are refused")
      (assert (and (not envNone.inProcess) (not (stringContains? envNone.gatewayUrl ":8765"))) (str "a production env with no row is never in-process and has no default url: " envNone.gatewayUrl))
      (assert (and killed pipes removed) "the fixture hub, its pipes and the temp dir are cleaned up")
      true))
