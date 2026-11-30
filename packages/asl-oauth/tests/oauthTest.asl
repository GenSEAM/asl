(module asl-oauth/tests/oauthTest
  :x [runTests]
  :i [(asl-oauth/oauth :a o) (asl-oauth/tests/oauthStub :a st) (aslGateway/vault :a v)])

fn cfgFor base: String dir: String client: String -> o/OauthConfig
  (o/OauthConfig :clientId "client-xyz" :authUrl (str base "/authorize") :tokenUrl (str base "/token") :deviceUrl (str base "/device")
                 :redirectUri "http://127.0.0.1:9/cb" :scope "read" :vaultDir dir :vaultClient client)

fn errOfD r: (Result o/DeviceGrant String) -> String
  (match r ((err e) e) ((ok _) "UNEXPECTED-OK"))

fn errOf r: (Result o/TokenRefs String) -> String
  (match r ((err e) e) ((ok _) "UNEXPECTED-OK"))

fn refsOf r: (Result o/TokenRefs String) -> o/TokenRefs
  (match r ((ok t) t) ((err _) (o/TokenRefs :accessRef "" :refreshRef "" :expiresIn 0 :scope "")))

fn tokOf r: (Result String String) -> String
  (match r ((ok t) t) ((err e) (str "ERR " e)))

fn ! freePort! -> Int64
  (match (tcpListen 0)
    ((err _) 0)
    ((ok l) (let [(p (resultOr (sockLocalPort l) 0)) (_ (fdClose l))] p)))

fn flag k: String b: Bool -> String
  (str k "=" (if b "1" "0") "\n")

fn field k: String v: String -> String
  (str k "=" (stringReplace v "\n" " ") "\n")

; (:m :do "the client side of the scenario runs in a forked worker and returns key=value lines: flags for what held, text only for errors, which must be free of tokens; a token value is compared in the worker and never returned")
fn ! clientRun! base: String vdir: String -> String
  (let [(cfgD (cfgFor base vdir "deviceClient"))
        (cfgC (cfgFor base vdir "codeClient"))
        (authUrl (o/oauthAuthorizeUrl cfgC "st-1" "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"))
        (grant (o/oauthDeviceStart! cfgD))
        (g (match grant ((ok x) x) ((err _) (o/DeviceGrant :deviceCode "" :userCode "" :verificationUri "" :interval 1 :expiresIn 1))))
        (polled (o/oauthDevicePoll! cfgD g))
        (t1 (refsOf polled))
        (acc1 (tokOf (o/oauthAccessToken! cfgD t1)))
        (coded (o/oauthExchangeCode! cfgC "CODE-SECRET-1" "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"))
        (badCode (o/oauthExchangeCode! cfgC "WRONG" "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"))
        (badVerifier (o/oauthExchangeCode! cfgC "CODE-SECRET-1" "short"))
        (refreshed (o/oauthRefresh! cfgD t1))
        (t2 (refsOf refreshed))
        (acc2 (tokOf (o/oauthAccessToken! cfgD t2)))
        (oldAccess (tokOf (o/oauthAccessToken! cfgD t1)))
        (replay (o/oauthRefresh! cfgD t1))
        (crossClient (o/oauthRefresh! cfgC t2))
        (second (o/oauthRefresh! cfgD t2))
        (t3 (refsOf second))
        (acc3 (tokOf (o/oauthAccessToken! cfgD t3)))
        (refusedByServer (o/oauthRefresh! cfgC (refsOf coded)))
        (httpOnly (o/oauthDeviceStart! (cfgFor "http://idp.example.com" vdir "deviceClient")))
        (dead (o/oauthDeviceStart! (cfgFor (str "http://127.0.0.1:" (stringFromInt64 (freePort!))) vdir "deviceClient")))]
    (stringJoin (list
      (field "authUrl" (match authUrl ((ok u) u) ((err e) e)))
      (flag "grantOk" (and (ok? grant) (and (= g.userCode "WDJB-MJHT") (= g.interval 1))))
      (field "devicePoll" (if (ok? polled) "ok" (errOf polled)))
      (flag "refsOnly" (and (not (stringEmpty? t1.accessRef)) (and (not (stringContains? t1.accessRef "ACC-SECRET")) (not (stringContains? t1.refreshRef "REF-SECRET")))))
      (flag "acc1" (= acc1 "ACC-SECRET-D"))
      (flag "codeOk" (ok? coded))
      (field "badCode" (errOf badCode))
      (field "badVerifier" (errOf badVerifier))
      (flag "refreshOk" (and (ok? refreshed) (= acc2 "ACC-SECRET-2")))
      (flag "rotated" (not (= t1.refreshRef t2.refreshRef)))
      (flag "oldAccessRevoked" (stringContains? oldAccess "ERR"))
      (field "replay" (errOf replay))
      (field "crossClient" (errOf crossClient))
      (flag "secondOk" (and (ok? second) (= acc3 "ACC-SECRET-3")))
      (field "refusedByServer" (errOf refusedByServer))
      (field "httpOnly" (errOfD httpOnly))
      (field "dead" (errOfD dead))
      (field "refs" (str t1.accessRef " " t1.refreshRef " " t2.accessRef " " t2.refreshRef))) ""))

fn lineOf out: String key: String -> String
  (match (listFind (fn [(l String)] -> Bool (stringStartsWith? l (str key "="))) (stringSplit out "\n"))
    ((some l) (optionOr (stringSlice l (+ (stringLength key) 1) (stringLength l)) ""))
    ((none) "MISSING"))

fn on? out: String key: String -> Bool
  (= (lineOf out key) "1")

; (:m :do "stub and client are two forked workers of one parMap; the listener is bound before the fork so the client never races the stub, and every accept and read in the stub is poll-bounded, so a dead peer fails the gate instead of hanging; the test starts no other process")
fn ! scenario! vdir: String log: String -> (Pair String String)
  (match (tcpListen 0)
    ((err e) (pair (str "listen " e) ""))
    ((ok listener)
      (let [(port (resultOr (sockLocalPort listener) 0))
            (outs (parMap (fn [(role Int64)] -> String
                            (if (= role 0)
                              (str "stubRc=" (stringFromInt64 (st/serveWith! listener 8 log)))
                              (clientRun! (str "http://127.0.0.1:" (stringFromInt64 port)) vdir)))
                          (list 0 1) 2))
            (_c (fdClose listener))]
        (pair (optionOr (listGet outs 0) "no stub verdict") (optionOr (listGet outs 1) "no client verdict")))))

fn ! runTests -> Bool
  (let [(temp (str "/tmp/oauthTest-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (nowNs))))
        (made (dirCreate temp))
        (vdir (str temp "/vault"))
        (log (str temp "/seen.txt"))
        (run (scenario! vdir log))
        (stubOut (pairFirst run))
        (out (pairSecond run))
        (seen (resultOr (fileReadString log) ""))
        (outputs (stringJoin (list (lineOf out "authUrl") (lineOf out "devicePoll") (lineOf out "badCode") (lineOf out "badVerifier") (lineOf out "replay") (lineOf out "crossClient") (lineOf out "refusedByServer") (lineOf out "httpOnly") (lineOf out "dead") (lineOf out "refs")) "\n"))
        (removed (ok? (pathRemove log)))
        (names (resultOr (dirList vdir) (list)))
        (_v (map (fn [(n String)] -> Bool (ok? (pathRemove (str vdir "/" n)))) names))
        (_d (pathRemove vdir))
        (gone (ok? (pathRemove temp)))]
    (do
      (assert (= stubOut "stubRc=0") (str "the fake identity provider served its requests and exited: " stubOut))
      (assert (stringContains? (lineOf out "authUrl") "code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM") (str "the authorize url carries the S256 challenge: " (lineOf out "authUrl")))
      (assert (and (stringContains? (lineOf out "authUrl") "code_challenge_method=S256") (not (stringContains? (lineOf out "authUrl") "dBjftJeZ4CVP"))) "the authorize url names S256 and never holds the verifier")
      (assert (on? out "grantOk") "the device grant parses user code and interval")
      (assert (= (lineOf out "devicePoll") "ok") (str "the device poll gets tokens after authorization_pending: " (lineOf out "devicePoll")))
      (assert (on? out "refsOnly") "the caller holds refs, not tokens")
      (assert (on? out "acc1") "the access ref resolves to the access token through the vault")
      (assert (stringContains? seen "device_code=DEV-SECRET-1") "the device code was sent to the token endpoint")
      (assert (on? out "codeOk") "the code exchange with the RFC verifier succeeds")
      (assert (and (stringContains? (lineOf out "badCode") "refused:invalid_grant") (stringContains? (lineOf out "badCode") "http400")) (str "a refused code is a typed error with the RFC code: " (lineOf out "badCode")))
      (assert (stringContains? (lineOf out "badVerifier") "verifierInvalid") "a short verifier is refused before any request")
      (assert (on? out "refreshOk") "refresh returns a new access token")
      (assert (on? out "rotated") "refresh rotates the refresh ref")
      (assert (on? out "oldAccessRevoked") "the previous access ref is revoked by the rotation")
      (assert (stringContains? (lineOf out "replay") "refreshRefUnusable") (str "replaying the rotated refresh ref fails without a request: " (lineOf out "replay")))
      (assert (stringContains? (lineOf out "crossClient") "refreshRefUnusable") "another client cannot refresh with these refs")
      (assert (on? out "secondOk") "the rotated refresh ref refreshes again")
      (assert (stringContains? (lineOf out "refusedByServer") "refused:invalid_grant") "a server refusal on refresh is typed")
      (assert (stringContains? (lineOf out "httpOnly") "urlNotHttpsOrLoopback") "plain http to a non-loopback host is refused")
      (assert (stringContains? (lineOf out "dead") "transport") "a dead endpoint is a typed transport error")
      (assert (and (o/urlAllowed? "https://idp.example.com/t") (not (o/urlAllowed? "http://idp.example.com/t"))) "https and loopback only")
      (assert (and (= (o/safeCode "invalid_grant") "invalid_grant") (= (o/safeCode "Bad Body {x}") "refused")) "only a short lowercase word is echoed from a server error")
      (assert (= (o/deviceNextInterval 5 "slow_down") 10) "slow_down adds 5 seconds")
      (assert (= (o/deviceNextInterval 5 "authorization_pending") 5) "authorization_pending keeps the interval")
      (assert (not (listAny? (fn [(s String)] -> Bool (stringContains? outputs s)) (list "ACC-SECRET" "REF-SECRET" "CODE-SECRET" "DEV-SECRET" "DESC-LEAK-CHECK"))) (str "no token, code or server text in any error, receipt or ref: " outputs))
      (assert (and removed gone) "the scratch dir is removed")
      true))
