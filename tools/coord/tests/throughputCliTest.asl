(module asl-tools/coord/tests/throughputCliTest
  :x [runTests]
  :i [(asl-tools/coord/throughput :a tp) (asl-tools/coord/store :a st) (aslGateway/usageLedger :a ul)])

fn callLine atMs: Int64 provider: String outcome: String -> String
  (str "(:call :at " (stringFromInt64 atMs)
       " :profile \"p\" :intent \"chat\" :alias \"a\" :provider \"" provider
       "\" :model \"m\" :in 100 :cached 40 :out 10 :reasoning 0 :ttftMs absent :ms absent :outcome \"" outcome
       "\" :charge 0 :tag absent :temperature absent :topP absent :maxTokens absent :effort absent :api \"chat\" :stream false :toolCount 0 :promptBytes 0 :sysHash \"\")")

fn task id: String channel: String stv: String -> st/Task
  (st/Task :id id :owns (list) :reads (list) :gate "" :channel channel :model "" :base "" :after (list) :st stv :epoch 0 :receipt "")

fn lineAt lines: (List String) i: Int64 -> String
  (optionOr (listGet lines i) "")

fn exitOf r: (Result Int64 String) -> Int64
  (match r ((ok n) n) ((err _) -1))

fn ! runTests -> Bool
  (let [(tmp (str (optionOr (envGet "TMPDIR") "/tmp") "/tpcli." (stringFromInt64 (procSelf)) "." (stringFromInt64 (nowNs))))
        (_ (dirCreate tmp))
        (_ (dirCreate (st/unitsDir tmp)))
        (ledger (str tmp "/calls.asn"))
        (todayMs (* (/ (nowNs) 86400000000000) 86400000))
        (yestMs (- todayMs 86400000))
        (today (ul/dayKeyOf todayMs))
        (yest (ul/dayKeyOf yestMs))
        (_ (fileWrite ledger (str (callLine yestMs "beta" "ok") "\n"
                                  (callLine todayMs "alpha" "ok") "\n"
                                  (callLine (+ todayMs 1000) "alpha" "429") "\n"
                                  (callLine (- todayMs 432000000) "old" "ok") "\n"
                                  (callLine (+ todayMs 172800000) "future" "ok") "\n")))
        (_ (fileWrite (st/unitPath tmp "u1") (str (st/renderUnit (task "u1" "alpha" "merged")) "\n")))
        (_ (fileWrite (st/unitPath tmp "u2") (str (st/renderUnit (task "u2" "alpha" "failed")) "\n")))
        (_ (fileWrite (st/unitPath tmp "u3") (str (st/renderUnit (task "u3" "beta" "blocked")) "\n")))
        (code (exitOf (tp/main (list "--ledger" ledger "--store" tmp "--days" "2"))))
        (lines (resultOr (tp/run ledger tmp 2) (list)))
        (missing (str tmp "/missing.asn"))
        (badCode (exitOf (tp/main (list "--ledger" missing "--store" tmp "--days" "2"))))
        (noArgs (exitOf (tp/main (list))))]
    (do
      (assert (= code 0) "main exits 0 on readable fixtures")
      (assert (= (listLength lines) 4) "two ProviderDay rows then two UnitDay rows; old and future days excluded")
      (assert (stringStartsWith? (lineAt lines 0) (str "(:providerDay :day \"" yest "\" :provider \"beta\"")) "first row is yesterday beta")
      (assert (stringContains? (lineAt lines 0) ":calls 1 :ok 1 :rate429 0") "beta yesterday counts")
      (assert (stringStartsWith? (lineAt lines 1) (str "(:providerDay :day \"" today "\" :provider \"alpha\"")) "second row is today alpha")
      (assert (stringContains? (lineAt lines 1) ":calls 2 :ok 1 :rate429 1 :inTokens 200 :cachedTokens 80 :outTokens 20") "alpha today counts")
      (assert (= (lineAt lines 2) (str "(:unitDay :day \"" today "\" :channel \"alpha\" :merged 1 :failed 1 :escalated 0)")) "unit row alpha")
      (assert (= (lineAt lines 3) (str "(:unitDay :day \"" today "\" :channel \"beta\" :merged 0 :failed 0 :escalated 1)")) "unit row beta")
      (assert (= badCode 2) "missing ledger exits 2")
      (assert (= noArgs 2) "no defaults: omitted flags exit 2 without reading ~/.asl")
      (match (tp/run missing tmp 2)
        ((err e) (assert (stringStartsWith? (tp/errorRow e) "(:throughput :error") "the printed error row"))
        ((ok _) (assert false "missing ledger must be an error")))
      true))
