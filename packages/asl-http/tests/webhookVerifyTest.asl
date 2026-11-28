(module asl-http/tests/webhookVerifyTest
  :x [runTests]
  :i [(asl-http/webhookVerify :a wv)])

; (:m :ref "AUTOMATE-GROWTH-TOOLING" :do "Pure unit tests for Paddle, Stripe, and Lemon Squeezy HMAC-SHA256 webhook verification: valid signatures, key rotation multi-v1, uppercase hex normalization, tampered payload rejection, replay window rejection, and malformed headers.")

fn testPaddle -> Bool
  (let [(secret "pdl_ntfset_test_secret_123")
        (body "{\"event_id\":\"evt_01\",\"event_type\":\"transaction.completed\"}")
        (ts 1795890000)
        (hdr (wv/signPaddlePayload secret ts body))
        (okRes (wv/verifyPaddleSignature secret hdr body (+ ts 10) 300))
        (upperRes (wv/verifyPaddleSignature secret (stringUpper hdr) body (+ ts 10) 300))
        (tampered (wv/verifyPaddleSignature secret hdr "{\"event_id\":\"evt_99\"}" (+ ts 10) 300))
        (wrongSec (wv/verifyPaddleSignature "wrong_secret" hdr body (+ ts 10) 300))
        (stale (wv/verifyPaddleSignature secret hdr body (+ ts 900) 300))
        (noTol (wv/verifyPaddleSignature secret hdr body (+ ts 900) 0))
        (missingTs (wv/verifyPaddleSignature secret "h1=abcdef" body ts 300))]
    (do
      (assert okRes.ok "valid paddle signature passes")
      (assert (= okRes.timestampSec ts) "paddle timestamp extracted")
      (assert (not upperRes.ok) "uppercase header keys rejected (case-sensitive ts/h1)")
      (assert (and (not tampered.ok) (= tampered.error "ERR_WEBHOOK_SIGNATURE_MISMATCH")) "tampered paddle body rejected")
      (assert (and (not wrongSec.ok) (= wrongSec.error "ERR_WEBHOOK_SIGNATURE_MISMATCH")) "wrong paddle secret rejected")
      (assert (and (not stale.ok) (= stale.error "ERR_WEBHOOK_REPLAY_EXPIRED")) "stale paddle timestamp rejected")
      (assert (and (not noTol.ok) (= noTol.error "ERR_WEBHOOK_TOLERANCE_INVALID")) "zero tolerance is refused, never a disabled replay window")
      (assert (and (not missingTs.ok) (= missingTs.error "ERR_WEBHOOK_PADDLE_MISSING_TS")) "missing ts rejected")
      true))

fn testStripe -> Bool
  (let [(secret "whsec_test_stripe_secret")
        (body "{\"id\":\"evt_stripe_1\",\"type\":\"checkout.session.completed\"}")
        (ts 1795890100)
        (hdr (wv/signStripePayload secret ts body))
        (rotatedHdr (str "t=" (stringFromInt64 ts) ",v1=0000000000000000000000000000000000000000000000000000000000000000," (optionOr (stringSlice hdr (+ (stringLength (str "t=" (stringFromInt64 ts) ",")) 0) (stringLength hdr)) "")))
        (okRes (wv/verifyStripeSignature secret hdr body (+ ts 5) 300))
        (rotRes (wv/verifyStripeSignature secret rotatedHdr body (+ ts 5) 300))
        (badRes (wv/verifyStripeSignature secret hdr "{\"tampered\":true}" (+ ts 5) 300))
        (staleRes (wv/verifyStripeSignature secret hdr body (+ ts 500) 300))]
    (do
      (assert okRes.ok "valid stripe signature passes")
      (assert rotRes.ok "stripe key-rotation multiple v1 passes")
      (assert (and (not badRes.ok) (= badRes.error "ERR_WEBHOOK_SIGNATURE_MISMATCH")) "tampered stripe body rejected")
      (assert (and (not staleRes.ok) (= staleRes.error "ERR_WEBHOOK_REPLAY_EXPIRED")) "stale stripe timestamp rejected")
      true))

fn testVectors -> Bool
  (let [(body "{\"x\":1}")
        (pd (wv/verifyPaddleSignature "k1" "ts=1795890000;h1=7fdaaf3a6e45fc0dca300eda598b29acde8eae02faebf1f317746672a30ce8c1" body 1795890001 300))
        (st (wv/verifyStripeSignature "k1" "t=1795890000,v1=3744df13583f46f8782b50e8184d8fbc03ac9238d6f82713ea67ec98e6d9270c" body 1795890001 300))
        (ls (wv/verifyLemonSqueezySignature "k1" "1dabfed88bc37c3571f317574516c31edc6973fcb0adb9fb009fad494d45c368" body))
        (pdSwap (wv/verifyPaddleSignature "k1" "ts=1795890000;h1=3744df13583f46f8782b50e8184d8fbc03ac9238d6f82713ea67ec98e6d9270c" body 1795890001 300))
        (pdLate (wv/verifyPaddleSignature "k1" "ts=1795890000;h1=7fdaaf3a6e45fc0dca300eda598b29acde8eae02faebf1f317746672a30ce8c1" body 1795890301 300))
        (pdEdge (wv/verifyPaddleSignature "k1" "ts=1795890000;h1=7fdaaf3a6e45fc0dca300eda598b29acde8eae02faebf1f317746672a30ce8c1" body 1795890300 300))
        (short (wv/verifyLemonSqueezySignature "k1" "1dabfed88bc37c3571f317574516c31edc6973fcb0adb9fb009fad494d45c3" body))
        (junk (wv/verifyStripeSignature "k1" "garbage,,=,t=,v1" body 1795890001 300))
        (badTs (wv/verifyStripeSignature "k1" "t=abc,v1=3744df13583f46f8782b50e8184d8fbc03ac9238d6f82713ea67ec98e6d9270c" body 1795890001 300))
        (negTol (wv/verifyStripeSignature "k1" "t=1795890000,v1=3744df13583f46f8782b50e8184d8fbc03ac9238d6f82713ea67ec98e6d9270c" body 1795890001 -5))]
    (do
      (assert pd.ok "paddle openssl vector passes")
      (assert st.ok "stripe openssl vector passes")
      (assert ls.ok "lemon squeezy openssl vector passes")
      (assert (not pdSwap.ok) "paddle payload join differs from stripe: the stripe digest is rejected")
      (assert (and (not pdLate.ok) (= pdLate.error "ERR_WEBHOOK_REPLAY_EXPIRED")) "one second past tolerance is expired")
      (assert pdEdge.ok "exactly at tolerance passes")
      (assert (not short.ok) "a truncated signature is rejected")
      (assert (not junk.ok) "a malformed header is an error, never a pass")
      (assert (and (not badTs.ok) (= badTs.error "ERR_WEBHOOK_STRIPE_BAD_T")) "a non numeric timestamp is rejected")
      (assert (and (not negTol.ok) (= negTol.error "ERR_WEBHOOK_TOLERANCE_INVALID")) "negative tolerance is refused")
      (assert (not (stringContains? pdSwap.error "k1")) "error text carries no secret")
      (assert (not (wv/timestampFresh? 100 100 0)) "zero tolerance is never fresh")
      (assert (wv/timestampFresh? 100 160 60) "the window edge is fresh")
      true))

fn testLemonSqueezy -> Bool
  (let [(secret "ls_signing_secret_2026")
        (body "{\"meta\":{\"event_name\":\"order_created\"}}")
        (sig (wv/signLemonSqueezyPayload secret body))
        (okRes (wv/verifyLemonSqueezySignature secret sig body))
        (upperSig (wv/verifyLemonSqueezySignature secret (stringUpper sig) body))
        (badRes (wv/verifyLemonSqueezySignature secret sig "{\"meta\":{\"event_name\":\"refunded\"}}"))
        (emptyHdr (wv/verifyLemonSqueezySignature secret "" body))]
    (do
      (assert okRes.ok "valid lemon squeezy signature passes")
      (assert upperSig.ok "uppercase hex signature normalized and passes")
      (assert (and (not badRes.ok) (= badRes.error "ERR_WEBHOOK_SIGNATURE_MISMATCH")) "tampered ls body rejected")
      (assert (and (not emptyHdr.ok) (= emptyHdr.error "ERR_WEBHOOK_HEADER_MISSING")) "empty header rejected")
      true))

fn ! runTests -> Bool
  (do
    (assert (testPaddle) "paddle webhook verification")
    (assert (testStripe) "stripe webhook verification")
    (assert (testLemonSqueezy) "lemon squeezy webhook verification")
    (assert (testVectors) "pinned openssl vectors and refusals")
    true)
