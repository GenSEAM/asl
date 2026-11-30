(module asl-oauth/tests/oauthStub
  :x [serveWith!]
  :i [])

; (:m :do "bounded loopback identity provider run as a forked worker of the test process: the caller binds the listener before the fork, every accept and read is poll-bounded, and it stops after a fixed number of requests; /device hands out a device code, /token answers pending then tokens for the device grant, tokens for the code grant, and a rotating refresh token whose previous value is refused")
fn bodyComplete? raw: String -> Bool
  (match (stringIndexOf raw "\r\n\r\n")
    ((none) false)
    ((some end)
      (let [(head (stringLower (optionOr (stringSlice raw 0 end) "")))
            (want (match (stringIndexOf head "content-length:")
                    ((none) 0)
                    ((some at) (optionOr (stringToInt64 (stringTrim (optionOr (listHead (stringSplit (optionOr (stringSlice head (+ at 15) (stringLength head)) "") "\r\n")) ""))) 0))))]
        (>= (- (stringLength raw) (+ end 4)) want))))

fn ! readBounded! fd: Int64 -> (Result String String)
  (match (fdPoll (list (pair fd 1)) 8000)
    ((err e) (err e))
    ((ok ready) (if (listEmpty? ready) (err "ERR_STUB_READ_TIMEOUT") (fdRead fd 65536))))

fn ! readRequest! fd: Int64 acc: String -> String
  (if (bodyComplete? acc) acc
    (match (readBounded! fd)
      ((err _) acc)
      ((ok chunk) (if (stringEmpty? chunk) acc (readRequest! fd (str acc chunk))))))

fn tokens acc: String ref: String exp: Int64 -> String
  (str "{\"access_token\":\"" acc "\",\"refresh_token\":\"" ref "\",\"token_type\":\"Bearer\",\"expires_in\":" (stringFromInt64 exp) ",\"scope\":\"read\"}")

fn errBody code: String -> (Pair Int64 String)
  (pair 400 (str "{\"error\":\"" code "\",\"error_description\":\"DESC-LEAK-CHECK\"}"))

; (:m :do "the device grant is pending on its first poll only; the refresh token in play is REF-SECRET-1, then REF-SECRET-2, and a replay of one already rotated is invalid_grant")
fn answer req: String polls: Int64 -> (Pair Int64 String)
  (cond
    ((stringStartsWith? req "POST /device ") (pair 200 "{\"device_code\":\"DEV-SECRET-1\",\"user_code\":\"WDJB-MJHT\",\"verification_uri\":\"http://127.0.0.1/verify\",\"expires_in\":30,\"interval\":1}"))
    ((not (stringStartsWith? req "POST /token ")) (pair 404 "{}"))
    ((stringContains? req "grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Adevice_code")
      (cond
        ((not (stringContains? req "device_code=DEV-SECRET-1")) (errBody "invalid_grant"))
        ((< polls 1) (errBody "authorization_pending"))
        (else (pair 200 (tokens "ACC-SECRET-D" "REF-SECRET-1" 3600)))))
    ((stringContains? req "grant_type=authorization_code")
      (if (and (stringContains? req "code=CODE-SECRET-1") (stringContains? req "code_verifier=dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"))
        (pair 200 (tokens "ACC-SECRET-C" "REF-SECRET-C" 3600))
        (errBody "invalid_grant")))
    ((stringContains? req "grant_type=refresh_token")
      (cond
        ((stringContains? req "refresh_token=REF-SECRET-1") (pair 200 (tokens "ACC-SECRET-2" "REF-SECRET-2" 3600)))
        ((stringContains? req "refresh_token=REF-SECRET-2") (pair 200 (tokens "ACC-SECRET-3" "REF-SECRET-3" 3600)))
        (else (errBody "invalid_grant"))))
    (else (errBody "unsupported_grant_type")))

fn ! acceptBounded! listener: Int64 -> (Result Int64 String)
  (match (fdPoll (list (pair listener 1)) 15000)
    ((err e) (err e))
    ((ok ready) (if (listEmpty? ready) (err "ERR_STUB_ACCEPT_TIMEOUT") (sockAccept listener))))

fn ! serve! listener: Int64 left: Int64 polls: Int64 log: String -> Int64
  (if (<= left 0) 0
    (match (acceptBounded! listener)
      ((err _) 1)
      ((ok conn)
        (let [(req (readRequest! conn ""))
              (isPoll (stringContains? req "device_code=DEV-SECRET-1"))
              (a (answer req polls))
              (body (pairSecond a))
              (_l (fileAppend log (str req "\n---\n")))
              (_w (fdWrite conn (str "HTTP/1.1 " (stringFromInt64 (pairFirst a)) " X\r\nContent-Type: application/json\r\nContent-Length: " (stringFromInt64 (stringLength body)) "\r\nConnection: close\r\n\r\n" body)))
              (_c (fdClose conn))]
          (serve! listener (- left 1) (if isPoll (+ polls 1) polls) log)))))

fn ! serveWith! listener: Int64 left: Int64 log: String -> Int64
  (serve! listener left 0 log)
