(module asl-tools/coord/tests/planImportPKeyTest
  :x [runTests]
  :i [(asl-tools/coord/planImport :a pi) (asl-tools/coord/store :a st)])

; (:m :ref QUEUE-P-KEY :do "a queue row written with :p p0 imports at a higher claim priority than a :p p2 row; :pri and :prio still win over :p")
fn ! scratchStore name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/planImportPKeyTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! condP store: String id: String -> Int64
  (match (st/rowFields (resultOr (fileReadString (str store "/cond/" id ".asn")) "") "cu")
    ((err _) 0)
    ((ok fs) (st/intField fs "p")))

fn row id: String key: String val: String -> String
  (str "(:u :id " id " :auto true :do \"p key\" :owns (a/" id ".asl) :gate \"true\" " key " " val ")\n")

fn ! testPKeyOrders -> Bool
  (let [(store (scratchStore "order"))
        (_ (dirCreate store))
        (text (str (row "PK0" ":p" "p0") (row "PK1" ":p" "p1") (row "PK2" ":p" "p2") (row "PKW" ":pri" "p2")))
        (r (pi/plan! (str text "(:u :id PKX :auto true :do \"p key\" :owns (a/PKX.asl) :gate \"true\" :p p2 :pri p0)\n") store "dev" false))
        (p0 (condP store "PK0"))
        (p1 (condP store "PK1"))
        (p2 (condP store "PK2"))
        (px (condP store "PKX"))
        (_ (pathRemove store))]
    (do (assert (ok? r) (str "import runs: " r))
        (assert (> p0 p2) (str "p0 claims above p2: " (stringFromInt64 p0) " vs " (stringFromInt64 p2)))
        (assert (and (> p0 p1) (> p1 p2)) (str "p0 > p1 > p2: " (stringFromInt64 p0) " " (stringFromInt64 p1) " " (stringFromInt64 p2)))
        (assert (= px p0) (str ":pri p0 wins over :p p2: " (stringFromInt64 px)))
        true))

fn ! runTests -> Bool
  (do (assert (testPKeyOrders) "queue :p key sets claim priority")
      true)
