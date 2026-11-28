(module aslAgent/tests/noHardcodedGatewayTest
  :x [runTests hits]
  :i [])

; (:m :ref GATEWAY-NODE-SSOT :do "lint: no source of the agent package may read ASL_GATEWAY_URL or carry a loopback or localhost http origin; the gateway address comes only from the client row (cfg/clientHubRead!), so a hardcoded url or an env read of the old name fails here; the unix-socket placeholder host http://hub/ is the one allowed origin and is not a loopback address")
fn forbidden -> (List String)
  (list "ASL_GATEWAY_URL" "http://127.0.0.1" "http://localhost" "https://127.0.0.1" "http://0.0.0.0" "http://[::1]")

fn hits text: String -> (List String)
  (filter (fn [(needle String)] -> Bool (stringContains? text needle)) (forbidden))

fn ! sourceHits! dir: String -> (List String)
  (listFlatMap (fn [(f String)] -> (List String)
                 (if (stringEndsWith? f ".asl")
                   (map (fn [(h String)] -> String (str f ": " h)) (hits (resultOr (fileReadString (str dir "/" f)) "")))
                   (list)))
               (resultOr (dirList dir) (list)))

fn ! runTests -> Bool
  (let [(found (sourceHits! "asl/packages/asl-agent/src"))
        (count (listLength (resultOr (dirList "asl/packages/asl-agent/src") (list))))]
    (do
      (assert (> count 20) (str "the lint saw the agent sources: " (stringFromInt64 count) " entries"))
      (assert (listEmpty? found) (str "the agent sources hold no hardcoded gateway url and no ASL_GATEWAY_URL read: " (stringJoin found "; ")))
      (assert (= (hits "(envOr! \"ASL_GATEWAY_URL\" \"\")") (list "ASL_GATEWAY_URL")) "mutant: an env read of the old name is caught")
      (assert (= (hits "(let [(gatewayUrl \"http://127.0.0.1:8765/v1\")]") (list "http://127.0.0.1")) "mutant: a hardcoded loopback gateway url is caught")
      (assert (= (hits "(str \"http://localhost:8765\")") (list "http://localhost")) "mutant: a localhost url is caught")
      (assert (listEmpty? (hits "(postUrlVia! cfg \"http://hub/v1/chat/completions\" sock)")) "the unix-socket placeholder host is allowed")
      true))
