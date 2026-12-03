(module aslAgent/tests/attractorLaneTest
  :x [runTests]
  :i [(aslAgent/main :a m) (aslAgent/attractor :a at) (asl-json/json :a j)])

; (:m :ref LEON-INTEL-ATTR-ON :do "one lane, not all: a run whose taskKind is implement opens the ASN attractor when the caller named none, and scout, review and an unset kind stay byte-identical; the journal names asn before its tail cards; a mutant that returns empty for implement fails the first assertion")
fn ra hint: String -> m/RunArgs
  (m/runArgsOf (list (pair "task" (j/jstr "t")) (pair "modeHint" (j/jstr hint))) 60 0 false)

fn shapes -> (List String)
  (list "(:step :op \"read\" :file f)" "(:done)")

fn names cs: (List String) -> String
  (stringJoin cs ",")

fn ! runTests -> Bool
  (let [impl (m/effectiveAttractor (ra "implement"))
        scout (m/effectiveAttractor (ra "scout"))
        review (m/effectiveAttractor (ra "review"))
        unset (m/effectiveAttractor (ra ""))
        sys (at/attractorSystem impl (shapes) "SYS")]
    (do
      (assert (= impl "asn") "an implement lane with no explicit attractor opens the ASN lane")
      (assert (= scout "") "a scout lane stays off")
      (assert (= review "") "a review lane stays off")
      (assert (= unset "") "an unset task kind stays off")
      (assert (stringStartsWith? sys "(:reply :format asn") "the implement system prompt opens with the ASN contract")
      (assert (stringContains? sys ":content :raw") "it carries the raw write example")
      (assert (= (names (m/attractorTurnNames impl (list (pair "stepOnly" "x")))) "asn,stepOnly") "the journal names asn before the tail cards")
      (assert (= (names (m/attractorTurnNames "" (list))) "") "an off lane journals no attractor names")
      true))
