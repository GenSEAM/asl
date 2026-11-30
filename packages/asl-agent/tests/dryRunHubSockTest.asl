(module aslAgent/tests/dryRunHubSockTest
  :x [runTests]
  :i [(aslAgent/providers :a pv) (asl-json/json :a j) (asl-tools/fleet/run :a fr)])

; (:m :ref ORCH-DRYRUN-SOCK :do "on the hub node there is no client row and no HTTP port, only HOME/.asl/hub.asn :sock, the agy dry-run info resolves the hub as sendGateway! does: client url, else the local socket named as unix:<sock>, else the loud ERR_GATEWAY_NO_HUB")
fn envFor url: String home: String -> pv/ProviderEnv
  (pv/ProviderEnv :gatewayUrl url :inProcess false :profile "" :gatewayConfig (str home "/.asl/gateway.asn") :tmpDir (str home "/tmp") :childEnv (mapEmpty))

fn infoText r: (Result j/Json pv/ProviderError) -> String
  (match r ((ok info) (pv/pyJsonDumps info)) ((err e) (str (pv/errorCode e) " " (pv/errorMessage e))))

fn ! runTests -> Bool
  (let [(temp (stringTrim (resultOr (fr/shellOut "/usr/bin/mktemp -d /tmp/dryRunHubSockTest.XXXXXX" 5000) "")))
        (homeSock (str temp "/sock"))
        (homeNone (str temp "/none"))
        (homeUrl (str temp "/url"))
        (made (and (ok? (dirCreate (str homeSock "/.asl"))) (and (ok? (dirCreate (str homeNone "/.asl"))) (ok? (dirCreate (str homeUrl "/.asl"))))))
        (wrote (ok? (fileWrite (str homeSock "/.asl/hub.asn") (str "(:hub :sock \"" homeSock "/hub.sock\")\n"))))
        (rSock (pv/buildDryRunInfo! "agy" "scout" (str homeSock "/root") "" 600 1200 (envFor "" homeSock)))
        (rNone (pv/buildDryRunInfo! "agy" "scout" (str homeNone "/root") "" 600 1200 (envFor "" homeNone)))
        (rUrl (pv/buildDryRunInfo! "agy" "scout" (str homeUrl "/root") "" 600 1200 (envFor "http://127.0.0.1:50321/v1/chat/completions" homeUrl)))
        (tSock (infoText rSock))
        (tNone (infoText rNone))
        (tUrl (infoText rUrl))
        (removed (ok? (fr/shellOut (str "/bin/rm -rf " temp) 5000)))]
    (do
      (assert (and made wrote) "fixture homes exist")
      (assert (ok? rSock) (str "hub.asn :sock with no client row yields dry-run info: " tSock))
      (assert (stringContains? tSock (str "unix:" homeSock "/hub.sock")) (str "the info names the socket: " tSock))
      (assert (stringStartsWith? tNone "ERR_GATEWAY_NO_HUB") (str "no client row and no hub.asn is the named error: " tNone))
      (assert (and (ok? rUrl) (stringContains? tUrl "http://127.0.0.1:50321/v1/chat/completions")) (str "a client url is named as before: " tUrl))
      (assert removed "temp dir removed")
      true))
