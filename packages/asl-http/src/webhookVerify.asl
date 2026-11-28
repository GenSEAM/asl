(module asl-http/webhookVerify
  :x [WebhookCheckResult
      parseKvHeader verifyHmacHex timestampFresh?
      signPaddlePayload signStripePayload signLemonSqueezyPayload
      verifyPaddleSignature verifyStripeSignature verifyLemonSqueezySignature]
  :i [(asl-crypto/hmac :a hmac)])

; (:m :ref "AUTOMATE-GROWTH-TOOLING" :do "Pure-ASL HMAC-SHA256 webhook signature verification for Paddle Billing, Stripe, and Lemon Squeezy over asl-crypto/hmac with constant-time comparison and replay timestamp window checks. Zero external dependencies.")

(schema WebhookCheckResult
  (:f ok Bool)
  (:f provider String)
  (:f timestampSec Int64)
  (:f error String))

fn blank? s: String -> Bool
  (stringEmpty? (stringTrim s))

fn okCheck provider: String tsSec: Int64 -> WebhookCheckResult
  (WebhookCheckResult :ok true :provider provider :timestampSec tsSec :error "")

fn errCheck provider: String tsSec: Int64 msg: String -> WebhookCheckResult
  (WebhookCheckResult :ok false :provider provider :timestampSec tsSec :error msg)

fn parseKvSegment seg: String -> (Option (Pair String String))
  (let [(t (stringTrim seg))]
    (if (stringEmpty? t)
      (none)
      (match (stringIndexOf t "=")
        ((none) (none))
        ((some i)
          (let [(k (stringTrim (optionOr (stringSlice t 0 i) "")))
                (v (stringTrim (optionOr (stringSlice t (+ i 1) (stringLength t)) "")))]
            (if (stringEmpty? k) (none) (some (pair k v))))))))

fn parseKvLoop parts: (List String) acc: (List (Pair String String)) -> (List (Pair String String))
  (match (listHead parts)
    ((none) (listReverse acc))
    ((some seg)
      (let [(rest (optionOr (listTail parts) (list)))]
        (match (parseKvSegment seg)
          ((none) (parseKvLoop rest acc))
          ((some kv) (parseKvLoop rest (cons kv acc)))))))

fn parseKvHeader header: String sep: String -> (List (Pair String String))
  (if (blank? header)
    (list)
    (parseKvLoop (stringSplit header sep) (list)))

fn kvFirst kvs: (List (Pair String String)) key: String -> (Option String)
  (match (listFind (fn [(p (Pair String String))] -> Bool (= (pairFirst p) key)) kvs)
    ((none) (none))
    ((some p) (some (pairSecond p))))

fn kvAll kvs: (List (Pair String String)) key: String -> (List String)
  (map (fn [(p (Pair String String))] -> String (pairSecond p))
       (filter (fn [(p (Pair String String))] -> Bool (= (pairFirst p) key)) kvs))

fn verifyHmacHex secret: String payload: String expectedHex: String -> Bool
  (let [(normExp (stringLower (stringTrim expectedHex)))]
    (if (or (blank? secret) (blank? normExp))
      false
      (let [(calc (hmac/hmacSha256Hex (stringToBytes secret) (stringToBytes payload)))]
        (hmac/constantTimeEqual (stringToBytes calc) (stringToBytes normExp)))))

fn absInt64 x: Int64 -> Int64
  (if (< x 0) (- 0 x) x)

fn timestampFresh? tsSec: Int64 nowSec: Int64 toleranceSec: Int64 -> Bool
  (if (<= toleranceSec 0)
    false
    (and (> tsSec 0) (<= (absInt64 (- nowSec tsSec)) toleranceSec)))

fn signPaddlePayload secret: String tsSec: Int64 rawBody: String -> String
  (let [(tsStr (stringFromInt64 tsSec))
        (sig (hmac/hmacSha256Hex (stringToBytes secret) (stringToBytes (str tsStr ":" rawBody))))]
    (str "ts=" tsStr ";h1=" sig))

fn signStripePayload secret: String tsSec: Int64 rawBody: String -> String
  (let [(tsStr (stringFromInt64 tsSec))
        (sig (hmac/hmacSha256Hex (stringToBytes secret) (stringToBytes (str tsStr "." rawBody))))]
    (str "t=" tsStr ",v1=" sig))

fn signLemonSqueezyPayload secret: String rawBody: String -> String
  (hmac/hmacSha256Hex (stringToBytes secret) (stringToBytes rawBody))

; (:m :do "Verifies Paddle Billing Paddle-Signature header (ts=<epoch>;h1=<hmac_sha256_hex>) over '<ts>:<rawBody>'.")
fn verifyPaddleSignature secret: String header: String rawBody: String nowSec: Int64 toleranceSec: Int64 -> WebhookCheckResult
  (cond
    ((blank? secret) (errCheck "paddle" 0 "ERR_WEBHOOK_SECRET_EMPTY"))
    ((blank? header) (errCheck "paddle" 0 "ERR_WEBHOOK_HEADER_MISSING"))
    (else
      (let [(kvs (parseKvHeader header ";"))
            (tsOpt (kvFirst kvs "ts"))
            (h1s (kvAll kvs "h1"))]
        (match tsOpt
          ((none) (errCheck "paddle" 0 "ERR_WEBHOOK_PADDLE_MISSING_TS"))
          ((some tsStr)
            (match (stringToInt64 tsStr)
              ((none) (errCheck "paddle" 0 "ERR_WEBHOOK_PADDLE_BAD_TS"))
              ((some tsNum)
                (cond
                  ((listEmpty? h1s) (errCheck "paddle" tsNum "ERR_WEBHOOK_PADDLE_MISSING_H1"))
                  ((<= toleranceSec 0) (errCheck "paddle" tsNum "ERR_WEBHOOK_TOLERANCE_INVALID"))
                  ((not (timestampFresh? tsNum nowSec toleranceSec)) (errCheck "paddle" tsNum "ERR_WEBHOOK_REPLAY_EXPIRED"))
                  ((listAny? (fn [(sig String)] -> Bool (verifyHmacHex secret (str tsStr ":" rawBody) sig)) h1s)
                    (okCheck "paddle" tsNum))
                  (else (errCheck "paddle" tsNum "ERR_WEBHOOK_SIGNATURE_MISMATCH"))))))))))

; (:m :do "Verifies Stripe Stripe-Signature header (t=<epoch>,v1=<hmac_sha256_hex>[,v1=...]) over '<t>.<rawBody>'.")
fn verifyStripeSignature secret: String header: String rawBody: String nowSec: Int64 toleranceSec: Int64 -> WebhookCheckResult
  (cond
    ((blank? secret) (errCheck "stripe" 0 "ERR_WEBHOOK_SECRET_EMPTY"))
    ((blank? header) (errCheck "stripe" 0 "ERR_WEBHOOK_HEADER_MISSING"))
    (else
      (let [(kvs (parseKvHeader header ","))
            (tOpt (kvFirst kvs "t"))
            (v1s (kvAll kvs "v1"))]
        (match tOpt
          ((none) (errCheck "stripe" 0 "ERR_WEBHOOK_STRIPE_MISSING_T"))
          ((some tStr)
            (match (stringToInt64 tStr)
              ((none) (errCheck "stripe" 0 "ERR_WEBHOOK_STRIPE_BAD_T"))
              ((some tNum)
                (cond
                  ((listEmpty? v1s) (errCheck "stripe" tNum "ERR_WEBHOOK_STRIPE_MISSING_V1"))
                  ((<= toleranceSec 0) (errCheck "stripe" tNum "ERR_WEBHOOK_TOLERANCE_INVALID"))
                  ((not (timestampFresh? tNum nowSec toleranceSec)) (errCheck "stripe" tNum "ERR_WEBHOOK_REPLAY_EXPIRED"))
                  ((listAny? (fn [(sig String)] -> Bool (verifyHmacHex secret (str tStr "." rawBody) sig)) v1s)
                    (okCheck "stripe" tNum))
                  (else (errCheck "stripe" tNum "ERR_WEBHOOK_SIGNATURE_MISMATCH"))))))))))

; (:m :do "Verifies Lemon Squeezy X-Signature header (<hmac_sha256_hex>) over rawBody.")
fn verifyLemonSqueezySignature secret: String header: String rawBody: String -> WebhookCheckResult
  (cond
    ((blank? secret) (errCheck "lemon-squeezy" 0 "ERR_WEBHOOK_SECRET_EMPTY"))
    ((blank? header) (errCheck "lemon-squeezy" 0 "ERR_WEBHOOK_HEADER_MISSING"))
    ((verifyHmacHex secret rawBody header) (okCheck "lemon-squeezy" 0))
    (else (errCheck "lemon-squeezy" 0 "ERR_WEBHOOK_SIGNATURE_MISMATCH")))
