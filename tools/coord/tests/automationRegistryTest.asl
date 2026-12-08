(module asl-tools/coord/tests/automationRegistryTest
  :x [runTests]
  :i [(asl-tools/coord/automation :a au)])

fn fixture -> String
  (str "(:auto :id loadGovernor :on true :dry true :thresholds (:min 1.0 :max 2.0) :method \"n2doc-loadwatch\" :date \"2026-11-30\")\n"
       "(:auto :id landTrigger :on true :dry false :thresholds (:minBatch 3 :maxBatch 6) :method \"landall\" :date \"2026-11-30\")\n")

fn errKinds reg: au/Registry -> (List String)
  (map (fn [(e au/Err)] -> String e.kind) reg.errs)

fn hasErr reg: au/Registry kind: String -> Bool
  (listAny? (fn [(e au/Err)] -> Bool (= e.kind kind)) reg.errs)

fn errOf reg: au/Registry kind: String -> au/Err
  (optionOr (listFind (fn [(e au/Err)] -> Bool (= e.kind kind)) reg.errs)
            (au/Err :kind "none" :file "" :key "" :msg ""))

fn rowOf reg: au/Registry -> au/AutoRow
  (optionOr (listHead reg.rows)
            (au/AutoRow :id "" :on false :dry false :thresholds (list) :method "" :date "" :keys (list)))

fn testUnknownKey -> Bool
  (let [(reg (au/load "automation.asn" "(:auto :id loadGovernor :on true :dry true :bogus 1 :method \"m\" :date \"d\")"))
        (e (errOf reg "unknownKey"))]
    (do (assert (hasErr reg "unknownKey") (str "an unknown key is a named err: " (stringJoin (errKinds reg) ",")))
        (assert (= e.file "automation.asn") (str "the err names the file: " e.file))
        (assert (= e.key ":bogus") (str "the err names the key: " e.key))
        true))

fn testDry -> Bool
  (let [(reg (au/load "automation.asn" (fixture)))
        (row (rowOf reg))
        (act (au/Act :id row.id :act "hold" :unit "U1" :why "w" :evidence (list "e") :undo "u" :dry row.dry :at 100))]
    (do (assert (listEmpty? reg.errs) (str "the fixture validates: " (stringJoin (errKinds reg) ",")))
        (assert (= (au/decide? row) "dry") (str "a dry row decides dry: " (au/decide? row)))
        (assert (stringContains? (au/autoRow act) " :dry true") (str "the row carries :dry true: " (au/autoRow act)))
        true))

fn testOff -> Bool
  (let [(row (au/AutoRow :id "loadGovernor" :on false :dry false :thresholds (list) :method "m" :date "d" :keys (list ":id" ":on" ":dry" ":method" ":date")))]
    (do (assert (= (au/decide? row) "off") (str "an off row decides off: " (au/decide? row)))
        true))

fn testAct -> Bool
  (let [(row (au/AutoRow :id "loadGovernor" :on true :dry false :thresholds (list) :method "m" :date "d" :keys (list ":id" ":on" ":dry" ":method" ":date")))]
    (do (assert (= (au/decide? row) "act") (str "a live row decides act: " (au/decide? row)))
        true))

fn testOperatorNewer -> Bool
  (let [(rows (list "(:auto :id loadGovernor :act hold :unit \"U1\" :at 100)"
                    "(:hold :unit \"U1\" :by operator :why \"x\" :at 200)"))]
    (do (assert (au/operatorNewer? rows "U1" 100) "an operator hold newer than the auto row outranks it")
        (assert (not (au/operatorNewer? rows "U1" 300)) "an older operator row does not outrank")
        (assert (not (au/operatorNewer? rows "U2" 100)) "another unit's operator row does not count")
        true))

fn testMinGtMax -> Bool
  (let [(reg (au/load "automation.asn" "(:auto :id loadGovernor :on true :dry false :thresholds (:min 5.0 :max 2.0) :method \"m\" :date \"d\")"))
        (e (errOf reg "minGtMax"))]
    (do (assert (hasErr reg "minGtMax") (str "min over max is a named err: " (stringJoin (errKinds reg) ",")))
        (assert (= e.key ":min") (str "the err names the min key: " e.key))
        true))

fn testMissingMethod -> Bool
  (let [(reg (au/load "automation.asn" "(:auto :id loadGovernor :on true :dry false :thresholds (:min 1.0 :max 2.0) :date \"d\")"))]
    (do (assert (hasErr reg "missingMethod") (str "a row without :method is a named err: " (stringJoin (errKinds reg) ",")))
        true))

fn testUnknownId -> Bool
  (let [(reg (au/load "automation.asn" "(:auto :id bogusAuto :on true :dry false :thresholds (:min 1.0 :max 2.0) :method \"m\" :date \"d\")"))]
    (do (assert (hasErr reg "unknownId") (str "an unknown id is a named err: " (stringJoin (errKinds reg) ",")))
        true))

fn testNoDefault -> Bool
  (let [(reg (au/load "automation.asn" "(:auto :id loadGovernor :on true :dry false :thresholds (:min 1.0 :max 2.0) :method \"m\" :date \"d\")"))
        (row (rowOf reg))]
    (do (assert (listEmpty? reg.errs) "a complete row validates")
        (assert (= row.id "loadGovernor") "the row keeps its id")
        (assert (= (au/decide? row) "act") "a live row acts")
        true))

fn ! runTests -> Bool
  (do (assert (testUnknownKey) "unknown key")
      (assert (testDry) "dry")
      (assert (testOff) "off")
      (assert (testAct) "act")
      (assert (testOperatorNewer) "operator newer")
      (assert (testMinGtMax) "min over max")
      (assert (testMissingMethod) "missing method")
      (assert (testUnknownId) "unknown id")
      (assert (testNoDefault) "no default")
      true)
