(module asl-tools/coord/tests/opsViewTest
  :x [runTests]
  :i [(asl-tools/coord/opsView :a ov) (asl-tools/fleet/run :a fr)])

; (:m :ref OPS-STATUS-VIEW :do "gate: a fixture store with two (:auto) rows, an operator hold, a repeatCap hold and a ladder threshold lists each with owner and why; a held cond row with no journal row prints (:unexplainedHold U); the full table is saved and paged with a footer; a mutant that drops the owner column is red")
fn hasRow rows: (List String) part: String -> Bool
  (listAny? (fn [(l String)] -> Bool (stringContains? l part)) rows)

fn exitOf r: (Result Int64 String) -> Int64
  (match r ((ok n) n) ((err _) -1))

fn autoRow id: String dry: String -> String
  (str "(:auto :id " id " :on true :dry " dry " :thresholds (:min 1.0 :max 2.0) :method \"m\" :date \"2026-11-30\")\n")

fn condRow id: String sig: String since: Int64 -> String
  (str "(:cu :id \"" id "\" :st blocked :lane \"free\" :fails 0 :sig \"" sig "\" :waited 0 :parked 0 :epoch 0 :branch \"\" :wt \"\" :model \"\" :tokens 0 :costMicro 0 :esc 0 :launched 0 :await \"hold\" :since " (stringFromInt64 since) ")\n")

fn ! runTests -> Bool
  (let [(root (str (optionOr (envGet "TMPDIR") "/tmp") "/opsView." (stringFromInt64 (procSelf)) "." (stringFromInt64 (nowNs))))
        (_ (dirCreate root))
        (_ (dirCreate (str root "/cond")))
        (_ (fileWrite (str root "/automation.asn") (str (autoRow "loadGovernor" "true") (autoRow "landTrigger" "false"))))
        (_ (fileWrite (str root "/journal.asn")
                      (str "(:auto :id \"loadGovernor\" :act \"hold\" :unit \"U1\" :why \"load\" :evidence () :undo \"u\" :dry true :at 1000)\n"
                           "(:auto :id \"landTrigger\" :act \"land\" :unit \"U2\" :why \"batch\" :evidence () :undo \"u\" :dry false :at 2000)\n"
                           "(:hold :unit \"U1\" :by operator :why \"operator says stop\" :head \"abc\" :at 3000)\n"
                           "(:hold :unit \"U2\" :by repeatCap :why \"3x same failure\" :head \"abc\" :at 4000)\n")))
        (_ (fileWrite (str root "/cond/U1.asn") (condRow "U1" "hold: operator: operator says stop" 9999000)))
        (_ (fileWrite (str root "/cond/U2.asn") (condRow "U2" "hold: repeatCap: 3x same failure" 9999000)))
        (_ (fileWrite (str root "/ladder.asn") "(:conductor :stuckMin 30)\n"))
        (now 10000000)
        (rows (ov/buildRows! root now))
        (auto1 (hasRow rows "(:automation :id \"loadGovernor\" :state dry :last \"hold\""))
        (auto2 (hasRow rows "(:automation :id \"landTrigger\" :state on :last \"land\""))
        (hold1 (hasRow rows "(:hold :unit \"U1\" :owner \"operator\" :why \"operator says stop\""))
        (hold2 (hasRow rows "(:hold :unit \"U2\" :owner \"repeatCap\" :why \"3x same failure\""))
        (thr1 (hasRow rows "(:threshold :name \"conductor.stuckMin\" :value \"30\" :source \"ladder.asn\")"))
        (thr2 (hasRow rows "(:threshold :name \"loadGovernor.min\" :value \"1.0\" :source \"automation.asn\")"))
        (_ (fileWrite (str root "/cond/U3.asn") (condRow "U3" "hold: operator: lost journal" 9999000)))
        (rows2 (ov/buildRows! root now))
        (unexplained (hasRow rows2 "(:unexplainedHold :unit \"U3\")"))
        (code (exitOf (ov/main (list "--store" root "--top" "100"))))
        (saved (resultOr (fileReadString (str root "/opsView.asn")) ""))
        (page (ov/pageRows (list "a" "b" "c" "d" "e") 2 2 "saved.asn"))
        (footer (optionOr (listLast page) ""))
        (_ (fr/shellOut (str "/bin/rm -rf " root) 5000))]
    (do (assert auto1 "the dry automation row lists with its last action")
        (assert auto2 "the live automation row lists as on with its last action")
        (assert hold1 "the operator hold lists with owner and why")
        (assert hold2 "the repeatCap hold lists with owner and why")
        (assert thr1 "the ladder threshold lists with its source")
        (assert thr2 "the automation threshold lists with its source")
        (assert unexplained "a hold with no journal row prints (:unexplainedHold U)")
        (assert (= code 0) (str "main exits 0 on a readable store: " (stringFromInt64 code)))
        (assert (stringContains? saved "(:automation :id \"loadGovernor\"") "the full table is saved")
        (assert (stringContains? footer "(:opsView :shown 2 :total 5 :page 2 :pages 3 :hidden 3 :hiddenPct 60") (str "the footer states shown, total, page, pages, hidden and the hidden share: " footer))
        (assert (stringContains? footer " :next ") "the footer names the next page")
        true))
