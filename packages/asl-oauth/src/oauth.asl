(module asl-oauth/oauth
  :x [OauthConfig TokenRefs DeviceGrant oauthAuthorizeUrl oauthExchangeCode! oauthDeviceStart! oauthDevicePoll! oauthRefresh! oauthAccessToken! deviceNextInterval urlAllowed? safeCode]
  :i [(asl-oauth/pkce :a pk) (asl-json/json :a j) (asl-http/client :a hc) (asl-text/percent :a pc) (aslGateway/vault :a v)])

; (:m :do "endpoints, client id and scope are parameters; a token is stored through the gateway vault as soon as it is parsed and the caller holds refs only; an error names a step and, for a server refusal, the RFC 6749 error code if it is a short lowercase word, and never a body, token, code or header")
schema OauthConfig
  (:f clientId String)
  (:f authUrl String)
  (:f tokenUrl String)
  (:f deviceUrl String)
  (:f redirectUri String)
  (:f scope String)
  (:f vaultDir String)
  (:f vaultClient String)

schema TokenRefs
  (:f accessRef String)
  (:f refreshRef String)
  (:f expiresIn Int64)
  (:f scope String)

schema DeviceGrant
  (:f deviceCode String)
  (:f userCode String)
  (:f verificationUri String)
  (:f interval Int64)
  (:f expiresIn Int64)

fn oerr step: String why: String -> String
  (str "(:err :code ERR_OAUTH :step " step " :why " why ")")

; (:m :do "https everywhere except a loopback host, where a test or a local identity provider may speak plain http")
fn urlAllowed? url: String -> Bool
  (or (stringStartsWith? url "https://")
      (or (stringStartsWith? url "http://127.0.0.1:") (or (stringStartsWith? url "http://127.0.0.1/") (stringStartsWith? url "http://localhost:"))))

fn safeCode s: String -> String
  (if (and (not (stringEmpty? s)) (and (<= (stringLength s) 40) (listAll? (fn [(c String)] -> Bool (stringContains? "abcdefghijklmnopqrstuvwxyz_" c)) (stringChars s)))) s "refused")

fn strOf obj: j/Json key: String -> String
  (match (j/jsonGet obj key) ((some (j/jstr s)) s) (_ ""))

fn intOf obj: j/Json key: String dflt: Int64 -> Int64
  (match (j/jsonGet obj key) ((some (j/jint i)) i) ((some (j/jnum f)) (optionOr (float64ToInt64 f) dflt)) (_ dflt))

fn ! post! url: String step: String pairs: (List (Pair String String)) -> (Result (Pair Int64 j/Json) String)
  (if (not (urlAllowed? url))
    (err (oerr step "urlNotHttpsOrLoopback"))
    (match (hc/httpRequest! "POST" url (list (pair "Content-Type" "application/x-www-form-urlencoded") (pair "Accept" "application/json")) (some (pc/formEncode pairs)) 3000 20000)
      ((err _) (err (oerr step "transport")))
      ((ok r) (match (j/jsonParse r.body)
                ((err _) (err (oerr step (str "notJsonHttp" (stringFromInt64 r.statusCode)))))
                ((ok doc) (ok (pair r.statusCode doc)))))))

fn refusal step: String doc: j/Json status: Int64 -> String
  (oerr step (str "refused:" (safeCode (strOf doc "error")) " http" (stringFromInt64 status)))

fn ! storeTokens! cfg: OauthConfig step: String doc: j/Json -> (Result TokenRefs String)
  (let [(access (strOf doc "access_token"))
        (refresh (strOf doc "refresh_token"))]
    (if (stringEmpty? access) (err (oerr step "noAccessToken"))
      (match (v/vaultPutSecretRef! cfg.vaultDir cfg.vaultClient "oauth.access" access)
        ((err _) (err (oerr step "vaultStore")))
        ((ok aref)
          (if (stringEmpty? refresh)
            (ok (TokenRefs :accessRef aref :refreshRef "" :expiresIn (intOf doc "expires_in" 0) :scope (strOf doc "scope")))
            (match (v/vaultPutSecretRef! cfg.vaultDir cfg.vaultClient "oauth.refresh" refresh)
              ((err _) (err (oerr step "vaultStore")))
              ((ok rref) (ok (TokenRefs :accessRef aref :refreshRef rref :expiresIn (intOf doc "expires_in" 0) :scope (strOf doc "scope"))))))))))

fn ! tokenCall! cfg: OauthConfig step: String pairs: (List (Pair String String)) -> (Result TokenRefs String)
  (match (post! cfg.tokenUrl step pairs)
    ((err e) (err e))
    ((ok p) (if (and (>= (pairFirst p) 200) (< (pairFirst p) 300))
              (storeTokens! cfg step (pairSecond p))
              (err (refusal step (pairSecond p) (pairFirst p))))))

fn oauthAuthorizeUrl cfg: OauthConfig state: String verifier: String -> (Result String String)
  (match (pk/pkceChallenge verifier)
    ((err e) (err e))
    ((ok ch) (ok (str cfg.authUrl (if (stringContains? cfg.authUrl "?") "&" "?")
                      (pc/formEncode (list (pair "response_type" "code") (pair "client_id" cfg.clientId) (pair "redirect_uri" cfg.redirectUri)
                                           (pair "scope" cfg.scope) (pair "state" state) (pair "code_challenge" ch) (pair "code_challenge_method" "S256")))))))

fn ! oauthExchangeCode! cfg: OauthConfig code: String verifier: String -> (Result TokenRefs String)
  (if (not (pk/pkceVerifierValid? verifier))
    (err (oerr "code" "verifierInvalid"))
    (tokenCall! cfg "code" (list (pair "grant_type" "authorization_code") (pair "code" code) (pair "redirect_uri" cfg.redirectUri)
                                 (pair "client_id" cfg.clientId) (pair "code_verifier" verifier))))

fn ! oauthDeviceStart! cfg: OauthConfig -> (Result DeviceGrant String)
  (match (post! cfg.deviceUrl "deviceStart" (list (pair "client_id" cfg.clientId) (pair "scope" cfg.scope)))
    ((err e) (err e))
    ((ok p)
      (let [(doc (pairSecond p))
            (dc (strOf doc "device_code"))]
        (if (not (and (>= (pairFirst p) 200) (< (pairFirst p) 300)))
          (err (refusal "deviceStart" doc (pairFirst p)))
          (if (stringEmpty? dc) (err (oerr "deviceStart" "noDeviceCode"))
            (ok (DeviceGrant :deviceCode dc :userCode (strOf doc "user_code")
                             :verificationUri (let [(u (strOf doc "verification_uri"))] (if (stringEmpty? u) (strOf doc "verification_url") u))
                             :interval (max 1 (intOf doc "interval" 5)) :expiresIn (intOf doc "expires_in" 300))))))))

; (:m :do "RFC 8628 3.5: slow_down adds 5 seconds to the interval for this and every later poll; authorization_pending keeps it")
fn deviceNextInterval interval: Int64 code: String -> Int64
  (if (= code "slow_down") (+ interval 5) interval)

fn ! pollLoop! cfg: OauthConfig grant: DeviceGrant interval: Int64 waited: Int64 -> (Result TokenRefs String)
  (if (>= waited grant.expiresIn)
    (err (oerr "devicePoll" "expired"))
    (do
      (sleepMs (* interval 1000))
      (match (post! cfg.tokenUrl "devicePoll" (list (pair "grant_type" "urn:ietf:params:oauth:grant-type:device_code") (pair "device_code" grant.deviceCode) (pair "client_id" cfg.clientId)))
        ((err e) (err e))
        ((ok p)
          (let [(status (pairFirst p))
                (doc (pairSecond p))
                (code (safeCode (strOf doc "error")))]
            (cond
              ((and (>= status 200) (< status 300)) (storeTokens! cfg "devicePoll" doc))
              ((or (= code "authorization_pending") (= code "slow_down"))
                (pollLoop! cfg grant (deviceNextInterval interval code) (+ waited interval)))
              (else (err (refusal "devicePoll" doc status)))))))))

fn ! oauthDevicePoll! cfg: OauthConfig grant: DeviceGrant -> (Result TokenRefs String)
  (pollLoop! cfg grant grant.interval 0)

; (:m :do "refresh resolves the refresh token from the vault inside this call; a rotated token is stored under the same name, which revokes the previous ref, and when the server sends none the old refresh ref stays")
fn ! oauthRefresh! cfg: OauthConfig refs: TokenRefs -> (Result TokenRefs String)
  (match (v/vaultGetSecretRef! cfg.vaultDir cfg.vaultClient refs.refreshRef)
    ((err _) (err (oerr "refresh" "refreshRefUnusable")))
    ((ok rt)
      (match (tokenCall! cfg "refresh" (list (pair "grant_type" "refresh_token") (pair "refresh_token" rt) (pair "client_id" cfg.clientId)))
        ((err e) (err e))
        ((ok n) (ok (if (stringEmpty? n.refreshRef) (TokenRefs :accessRef n.accessRef :refreshRef refs.refreshRef :expiresIn n.expiresIn :scope n.scope) n))))))

; (:m :do "the only place a caller turns an access ref back into a bearer value, for the one request that needs it")
fn ! oauthAccessToken! cfg: OauthConfig refs: TokenRefs -> (Result String String)
  (match (v/vaultGetSecretRef! cfg.vaultDir cfg.vaultClient refs.accessRef)
    ((err _) (err (oerr "access" "accessRefUnusable")))
    ((ok t) (ok t)))
