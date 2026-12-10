(module asl-tools/coord/tests/gwHotReloadTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-TRACK :do "gate: the conductor re-reads gateway.asn once per tick; a good config is used and cached, a model row with no family is refused loudly once per digest while the last-good config stays in force and the tick still returns ok, and a good changed row takes effect on the next tick with no new alarm; a mutant that drops the validator accepts the bad row and is red")
fn ! readOr p: String -> String
  (resultOr (fileReadString p) "")

fn alarms dir: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:alarm :class gatewayRejected ")) (stringLines (readOr (cd/journalPath dir))))

fn goodCfg -> String
  (str "(:gateway :v 2\n"
       "  :models ((:model :id flashLow :provider agy :name \"gemini-3.8-flash\" :effort low))\n"
       "  :profiles ((:profile :id p1 :routes ((:intent any :chain (flashLow)))))\n"
       "  :uses ((:use :for default :profile p1)))\n")

fn lanesText -> String
  "(:reviewLanes :v 1 :lanes ((:lane :alias flashLow :tier free :quality 0 :allowance 5)))\n"

fn ! ctxOf dir: String home: String lanesPath: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "gwHotReloadTest" :ttlMs 3600000 :maxWait 5 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 4 4)
          :home home :lanes lanesPath)

fn ! runTests -> Bool
  (let [(root (pf/scratch "gwHotReload" "g"))
        (_ (pf/cleanup root))
        (store (str root "/store"))
        (home (str root "/home"))
        (_ (dirCreate store))
        (_ (dirCreate (str store "/units")))
        (_ (dirCreate (str home "/.asl")))
        (gw (str home "/.asl/gateway.asn"))
        (lanesPath (str root "/lanes.asn"))
        (_ (fileWrite lanesPath (lanesText)))
        (_ (fileWrite gw (goodCfg)))
        (ctx (ctxOf store home lanesPath))
        (t1 (cd/tick! ctx))
        (eff1 (cd/gatewayConfig! ctx))
        (cache1 (readOr (cd/gatewayLastGoodPath store)))
        (a1 (alarms store))
        (live1 (cd/laneLive! store home lanesPath "p1" "free"))
        (bad (stringReplace (goodCfg) "(:model :id flashLow :provider agy :name \"gemini-3.8-flash\" :effort low)"
                            "(:model :id flashLow :provider agy :name \"gemini-3.8-flash\" :effort low) (:model :id mysteryModel :provider agy :name \"mystery-9\" :effort low)"))
        (_ (fileWrite gw bad))
        (t2 (cd/tick! ctx))
        (eff2 (cd/gatewayConfig! ctx))
        (cache2 (readOr (cd/gatewayLastGoodPath store)))
        (a2 (alarms store))
        (live2 (cd/laneLive! store home lanesPath "p1" "free"))
        (changed (stringReplace (goodCfg) "(:model :id flashLow :provider agy :name \"gemini-3.8-flash\" :effort low)"
                                "(:model :id flashLow :provider agy :name \"gemini-3.8-flash\" :effort low) (:model :id opus :provider claude :name \"opus\" :effort high)"))
        (_ (fileWrite gw changed))
        (t3 (cd/tick! ctx))
        (eff3 (cd/gatewayConfig! ctx))
        (cache3 (readOr (cd/gatewayLastGoodPath store)))
        (a3 (alarms store))
        (_ (pf/cleanup root))]
    (do (assert (and (ok? t1) (stringContains? eff1 "flashLow")) (str "a good config is used: " eff1))
        (assert (and (= cache1 eff1) (listEmpty? a1)) "the good config is cached and no alarm is written")
        (assert live1 "the conductor's lane reader admits the lane from the good config")
        (assert (and (ok? t2) (stringContains? eff2 "flashLow")) (str "the tick still returns ok on a bad row and the last-good config stays: " eff2))
        (assert (not (stringContains? eff2 "mysteryModel")) "the bad row never reaches the effective config")
        (assert (and (= cache2 eff1) (= (listLength a2) 1)) (str "the last-good cache is unchanged and exactly one refusal is written: " (stringFromInt64 (listLength a2))))
        (assert (stringContains? (optionOr (listHead a2) "") "mysteryModel") (str "the refusal names the bad row: " (optionOr (listHead a2) "")))
        (assert (stringContains? (optionOr (listHead a2) "") "gateway.asn") "the refusal names the file")
        (assert live2 "the conductor's lane reader still runs on the last-good config")
        (assert (and (ok? t3) (stringContains? eff3 "opus")) (str "a good changed row takes effect on the next tick: " eff3))
        (assert (and (= cache3 eff3) (= (listLength a3) 1)) "the cache holds the new value and no new alarm is written")
        true))
