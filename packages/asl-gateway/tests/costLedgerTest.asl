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
                :cachedPrices (list (pair "a1" 0.1)))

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

fn ! runTests -> Bool
  (do (testCost) (testCap) (testUnpriced) true)
