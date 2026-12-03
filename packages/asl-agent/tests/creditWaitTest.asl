(module aslAgent/tests/creditWaitTest
  :x [runTests]
  :i [(aslAgent/retry :a r) (aslAgent/providers :a pv) (aslAgent/context :a ctx)])

; (:m :ref SPEND-PACE-SYN-FLOOR :do "a writer that hits Synthetic's weekly-credit 429 used to end its unit with :stop provider after the quick retries; this suite drives a fake gateway that refuses on the credit class and holds that the turn waits 600 s rounds inside the credit budget and the wall, resumes the same call, and stays distinguishable from an ordinary provider failure")
fn creditMessage -> String
  "Gateway HTTP error 429: You've exceeded your subscription rate limits. Upgrade, or try again later. You can view your usage at https://synthetic.new/billing"

fn fakeGateway failures: Int64 message: String -> (fn [pv/Provider Int64] -> pv/Turn)
  (fn [p attempt]
    (if (< attempt failures)
      (pv/Turn :provider p :reply (err (pv/providerError "ERR_VENDOR" message)) :meta (pv/emptyMeta))
      (pv/Turn :provider p :reply (ok (some "(:done)")) :meta (pv/emptyMeta))))

; (:m :do "the gateway parks the alias after the credit 429, so the quick retries that follow see a 503 circuit-breaker cooldown without the credit wording; the turn must stay on the credit budget from the first message")
fn mixedGateway -> (fn [pv/Provider Int64] -> pv/Turn)
  (let [cooldown "providers synthetic are in circuit-breaker cooldown after quota or timeout failures; retry in 300s"]
    (fn [p attempt]
      (cond
        ((= attempt 0) (pv/Turn :provider p :reply (err (pv/providerError "ERR_VENDOR" (creditMessage))) :meta (pv/emptyMeta)))
        ((< attempt 4) (pv/Turn :provider p :reply (err (pv/providerError "ERR_VENDOR" cooldown)) :meta (pv/emptyMeta)))
        (else (pv/Turn :provider p :reply (ok (some "(:done)")) :meta (pv/emptyMeta))))))

fn provider -> pv/Provider
  (pv/scriptProvider "fake" (list) 0)

fn clock -> Float64
  0.0

fn quickSleep seconds: Int64 -> Bool
  (or (= seconds 1) (or (= seconds 2) (= seconds 4)))

fn creditSleep seconds: Int64 -> Bool
  (or (= seconds 600) (quickSleep seconds))

fn neverSleep seconds: Int64 -> Bool
  false

fn okOf res: (Pair pv/Turn Int64) -> Bool
  (match (pairFirst res).reply ((ok _) true) ((err _) false))

fn ! runTests -> Bool
  (let [rounds 5
        waited (r/retryTurnCredit! (provider) (fakeGateway rounds (creditMessage)) 3 (list 1 2 4) (some 7200) creditSleep clock 600 60 3600)
        noCredit (r/retryTurnCredit! (provider) (fakeGateway rounds (creditMessage)) 3 (list 1 2 4) (some 7200) creditSleep clock 600 60 0)
        shortWall (r/retryTurnCredit! (provider) (fakeGateway rounds (creditMessage)) 3 (list 1 2 4) (some 30) creditSleep clock 600 60 3600)
        notCredit (r/retryTurnCredit! (provider) (fakeGateway rounds "svc HTTP error 401: Unauthorized") 3 (list 1 2 4) (some 7200) creditSleep clock 600 60 3600)
        mixed (r/retryTurnCredit! (provider) (mixedGateway) 3 (list 1 2 4) (some 7200) creditSleep clock 0 60 3600)
        cfg "(:aslConfig :agentLoop (:creditWaitSec 7200))"]
    (do
      (assert (r/creditRegen? (creditMessage)) "the captured Synthetic weekly-credit body is creditRegen")
      (assert (not (r/creditRegen? "Gateway HTTP error 429: Too many concurrent requests")) "a concurrency 429 is not creditRegen")
      (assert (not (r/creditRegen? "svc HTTP error 401: Unauthorized")) "an auth error is not creditRegen")
      (assert (= (r/errorClass "ERR_VENDOR" (creditMessage)) "transient") "the credit 429 stays transient, never permanent")
      (assert (= (r/creditPauseSec) 600) "the probe pause is 10 min")
      (assert (okOf waited) "a turn refused on the credit class waits its rounds and gets the reply")
      (assert (> (pairSecond waited) 3) "the resumed turn counts attempts beyond the three quick retries")
      (assert (not (okOf noCredit)) "no credit budget ends the turn after the quick retries, as before")
      (assert (= (pairSecond noCredit) 3) "without a credit budget only the quick retries run")
      (assert (not (okOf shortWall)) "no credit wait starts when 600 s does not fit the wall budget left")
      (assert (not (okOf notCredit)) "an error outside the credit class never takes the credit wait")
      (assert (okOf mixed) "a cooldown reply after a credit 429 stays on the credit budget and the turn resumes")
      (assert (>= (pairSecond mixed) 4) "the sticky credit wait outlives the quick retries and their cooldown replies")
      (assert (= (ctx/creditWaitSecIn cfg) (some 7200)) "creditWaitSecIn reads the :agentLoop row")
      (assert (= (ctx/creditWaitSecFor! "/nonexistent-root-creditWait") 10800) "no config file keeps the default 10800 s")
      true))
