(module asl-oauth/tests/pkceTest
  :x [runTests]
  :i [(asl-oauth/pkce :a pk)])

fn ! runTests -> Bool
  (let [(vec (pk/pkceChallenge "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"))
        (short (pk/pkceChallenge "tooShort"))
        (bad (pk/pkceChallenge "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjX!"))
        (fresh (pk/pkceNewVerifier!))
        (fresh2 (pk/pkceNewVerifier!))]
    (do
      (assert (= (resultOr vec "") "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM") (str "the S256 challenge equals the RFC 7636 appendix B vector: " (resultOr vec "")))
      (assert (not (ok? short)) "a verifier under 43 characters is refused")
      (assert (not (ok? bad)) "a verifier outside the unreserved set is refused")
      (assert (match fresh ((ok v) (pk/pkceVerifierValid? v)) ((err _) false)) "a generated verifier is valid")
      (assert (= (pk/b64url (bytesAlloc 3)) "AAAA") "b64url is unpadded base64url")
      (assert (not (= (resultOr fresh "a") (resultOr fresh2 "a"))) "two generated verifiers differ")
      true))
