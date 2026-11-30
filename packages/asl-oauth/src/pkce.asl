(module asl-oauth/pkce
  :x [pkceChallenge pkceNewVerifier! pkceVerifierValid? b64url]
  :i [(asl-text/base64 :a b64) (asl-crypto/hmac :a hm) (asl-crypto/random :a rnd)])

; (:m :do "RFC 7636: the challenge is base64url without padding of the sha256 of the verifier; only S256 exists here, there is no plain method")
fn b64url bs: Bytes -> String
  (stringReplace (stringReplace (stringReplace (b64/encodeBytes bs) "+" "-") "/" "_") "=" "")

fn unreserved? c: String -> Bool
  (stringContains? "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~" c)

fn pkceVerifierValid? v: String -> Bool
  (and (>= (stringLength v) 43) (and (<= (stringLength v) 128) (listAll? (fn [(c String)] -> Bool (unreserved? c)) (stringChars v))))

fn pkceChallenge verifier: String -> (Result String String)
  (if (not (pkceVerifierValid? verifier))
    (err "(:err :code ERR_PKCE_VERIFIER :why length43to128unreserved)")
    (match (hm/hexToBytes (bytesSha256 (stringToBytes verifier)))
      ((err _) (err "(:err :code ERR_PKCE_DIGEST)"))
      ((ok d) (ok (b64url d)))))

fn ! pkceNewVerifier! -> (Result String String)
  (match (rnd/randomBytes 32)
    ((err _) (err "(:err :code ERR_PKCE_RANDOM)"))
    ((ok bs) (ok (b64url bs))))
