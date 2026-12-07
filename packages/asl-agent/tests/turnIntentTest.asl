(module aslAgent/tests/turnIntentTest
  :x [runTests]
  :i [(aslAgent/providers :a pv)])

; (:m :ref LEON-TURN-INTENT :do "the vendor config carries a run-level intent and a turn counter: setIntent writes the intent, withTurn writes the counter, makeProvider! defaults an empty intent to auto; both setters are exported so a test can pin them (per-turn classification from loop state is the open LEON-INTENT-PASS unit)")
fn baseCfg intent: String turn: Int64 -> pv/VendorConfig
  (pv/VendorConfig :vendor "agy" :mode "scout" :rootDir "/tmp" :model "" :timeout 600 :queueTimeout 1200
    :sessionId "sturnintent" :intent intent :timeoutSet true
    :env (pv/ProviderEnv :gatewayUrl "" :inProcess false :profile "" :gatewayConfig "" :tmpDir "/tmp" :childEnv (mapEmpty))
    :link none :turn turn)

fn intentOf p: pv/Provider -> String
  (match p ((pv/vendorProvider cfg) cfg.intent) (_ ""))

fn turnOf p: pv/Provider -> Int64
  (match p ((pv/vendorProvider cfg) cfg.turn) (_ -1))

fn ! runTests -> Bool
  (let [cfg (baseCfg "auto" 0)
        set (pv/setIntent cfg "plan")
        turned (pv/withTurn cfg 4)
        made (pv/makeProvider! "agy" "scout" "/tmp" "" 600 "sturnintent" 1200 true cfg.env "plan")
        madeAuto (pv/makeProvider! "agy" "scout" "/tmp" "" 600 "sturnintent" 1200 true cfg.env "")]
    (do
      (assert (= set.intent "plan") "setIntent writes the intent field")
      (assert (= (turnOf (pv/vendorProvider turned)) 4) "withTurn writes the turn field and a vendor provider hands it back")
      (assert (match made ((ok p) (= (intentOf p) "plan")) ((err _) false)) "makeProvider! keeps a non-empty intent")
      (assert (match madeAuto ((ok p) (= (intentOf p) "auto")) ((err _) false)) "makeProvider! defaults an empty intent to auto")
      true))
