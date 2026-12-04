(module aslGateway/tests/costLedgerTest
  :x [runTests]
  :i [(config :a c)
      (usageLedger :a ul)
      (limits :a lim)])

; (:m :do "per-call usd from the declared prices: uncached input, cached input and output priced separately, a usd cap stops a covered call with a named verdict, and a usd cap over a model without a price refuses loudly instead of counting 0")
fn nowMs -> Int64
  1793300400000

fn rowAt alias: String inTok: Int64 cachedTok: Int64 outTok: Int64 -> ul/CallRow
  (ul/CallRow :atMs (- (nowMs) 1000) :profile "" :intent "" :alias alias :provider "nim" :model alias
              :inTokens inTok :cachedTokens cachedTok :outTokens outTok :reasoningTokens 0 :ttftMs none :ms none
              :outcome "ok" :charge 0 :tag none :temperature none :topP none :maxTokens none
              :effort none :api "chat" :stream false :toolCount 0 :promptBytes 0 :sysHash "" :session none :turn none :consumer none :cacheWriteTokens none :status 0 :reason none)

fn scope -> c/LimitScope
  (c/LimitScope :groups (list) :bases (list (pair "nim" "http://x"))
                :prices (list (pair "a1" (pair 1.0 2.0)) (pair "a2" (pair 1.0 2.0)))
                :cachedPrices (list (pair "a1" 0.1)) :flatBilling (list "flat1"))

fn usdCap cap: Float64 -> c/GatewayLimit
  (c/GatewayLimit :provider "nim" :scope "account" :model "" :window "hour" :calls 0 :tokens 0 :usd cap)

fn near a: Float64 b: Float64 -> Bool
  (< (abs (- a b)) 0.000001)

fn testCost -> Bool
  (do
    (assert (near (lim/costUsd (scope) "a1" 1000000 600000 500000) 1.46) "400k uncached at 1 + 600k cached at 0.1 + 500k out at 2 = 1.46")
    (assert (near (lim/costUsd (scope) "a2" 1000000 600000 500000) 2.0) "a model without a cached price bills cached tokens at the input price: all 1M input at 1 plus 500k out at 2 = 2.0")
    (assert (near (lim/rowUsd (scope) (rowAt "a1" 1000000 600000 500000)) 1.46) "a ledger row prices through the same function")
    (assert (near (lim/costUsd (scope) "a1" 100 900 0) 0.00001) "cached above in is capped at in")
    (assert (near (lim/costUsd (scope) "zz" 1000000 0 1000000) 0.0) "an undeclared model prices at 0")
    true)

fn testCap -> Bool
  (let [(rows (list (rowAt "a1" 1000000 600000 500000)))
        (over (lim/decideIn (scope) (list (usdCap 1.0)) rows "nim" "a1" (nowMs)))
        (under (lim/decideIn (scope) (list (usdCap 5.0)) rows "nim" "a1" (nowMs)))]
    (do
      (assert (match over ((some v) (= v.outcome "limit:hour")) ((none) false)) "1.46 spent against a 1.0 usd cap stops the call with limit:hour")
      (assert (match over ((some v) (stringContains? v.reason "limit spent")) ((none) false)) "the verdict names the spent limit")
      (assert (none? under) "1.46 against a 5.0 cap lets the call through")
      true))

fn testUnpriced -> Bool
  (let [(v (lim/decideIn (scope) (list (usdCap 5.0)) (list) "nim" "zz" (nowMs)))
        (free (lim/decideIn (scope) (list (c/GatewayLimit :provider "nim" :scope "account" :model "" :window "hour" :calls 100 :tokens 0)) (list) "nim" "zz" (nowMs)))]
    (do
      (assert (match v ((some x) (= x.outcome "limit:unpriced")) ((none) false)) "a usd cap over an unpriced model refuses")
      (assert (match v ((some x) (stringContains? x.reason "ERR_LIMIT_UNPRICED")) ((none) false)) "the refusal is a named error")
      (assert (none? free) "a calls-only limit does not need prices")
      true))

fn priceTable -> String
  "(:gateway :v 2 :providers ((:provider :id test :kind openai :base \"https://example.test/v1\" :keyEnv \"TEST_KEY\")) :models ((:model :id m1 :provider test :name \"a\" :billing flat :priceInPerM 1.0 :priceCachedPerM 0.1 :priceOutPerM 2.0 :priceRefInPerM 1.0 :priceRefOutPerM 4.0 :priceOverageInPerM 2.0 :priceOverageCachedPerM 0.2 :priceOverageOutPerM 8.0 :priceSrc \"vendor page\" :priceAt \"2026-12-01\") (:model :id m2 :provider test :name \"b\" :priceInPerM 1.0 :priceCachedPerM 0.1 :priceOutPerM 2.0 :priceSrc \"vendor page\" :priceAt \"2026-12-01\")) :profiles ((:profile :id p1 :routes ((:intent any :chain (m1))))) :uses ((:use :for default :profile p1)))"

; (:m :do "the price table keys are accepted by the config check; :billing flat reads as costUsd 0 and is never unpriced under a usd cap, a metered model keeps its price, an unknown cached price falls back to the input price")
fn testPriceTable -> Bool
  (let [(parsed (c/gatewayConfigParse! (priceTable) "test" "/tmp/absent.asn"))
        (sc (c/gatewayLimitScopeFromText (priceTable)))
        (rows (list (rowAt "m1" 1000000 0 1000000)))
        (flatCap (lim/decideIn sc (list (usdCap 0.5)) rows "test" "m1" (nowMs)))]
    (do
      (assert (ok? parsed) "the full price key set passes the config check")
      (assert (lim/flat? sc "m1") "m1 is flat")
      (assert (not (lim/flat? sc "m2")) "m2 is metered")
      (assert (near (lim/costUsd sc "m1" 1000000 0 1000000) 0.0) "a flat model costs 0")
      (assert (lim/priced? (scope) "flat1") "a flat model with no price at all counts as priced")
      (assert (lim/priced? sc "m1") "a flat model with price 0 counts as priced")
      (assert (none? flatCap) "a usd cap never refuses or stops a flat model")
      (assert (near (lim/costUsd sc "m2" 1000000 500000 1000000) 2.55) "metered: 500k at 1 + 500k at 0.1 + 1M at 2 = 2.55")
      true))

fn ! runTests -> Bool
  (do (testCost) (testCap) (testUnpriced) (testPriceTable) true)
