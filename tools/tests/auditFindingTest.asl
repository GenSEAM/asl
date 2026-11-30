(module asl-tools/tests/auditFindingTest
  :x [runTests]
  :i [(asl-tools/audit/finding :a af)])

fn sample symbol: String claim: String evidence: String -> af/Finding
  (af/Finding :lens "swallow" :file "asl/tools/audit/run.asl" :symbol symbol
              :line 42 :severity "medium" :claim claim :evidence evidence)

fn roundTrips? f: af/Finding -> Bool
  (match (af/parseRow (af/emitRow f))
    ((ok g) (= f g))
    ((err _) false))

fn runTests -> Bool
  (let [(evidence "match arm returns \"ok\" at C:\\tmp\\new\\finding")
        (a (sample "scanText" "  Same   CLAIM\t here " evidence))
        (b (with a :claim "same claim here"))
        (otherSymbol (with a :symbol "otherScan"))
        (row (af/emitRow a))
        (deduped (af/dedupe (list a b)))
        (merged (af/merge (list a) (list b otherSymbol)))]
    (do
      (assert (roundTrips? a) "a row round-trips quotes and backslashes in evidence")
      (assert (= 1 (listLength (stringLines row))) "an emitted finding is one line")
      (assert (= 1 (listLength deduped)) "claim case and whitespace do not change the dedupe key")
      (assert (= 2 (listLength merged)) "findings with different symbols stay distinct")
      (assert (!= (af/keyOf a) (af/keyOf otherSymbol)) "symbol is part of the dedupe key")
      true))
