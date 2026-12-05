(module asl-gates/tests/receiptRowsTest
  :x [testTotals testZero testKilled runTests]
  :i [(asl-gates/receiptRows :a rr)])

fn sample -> String
  "(:runner :status :passed :scope all :suites 3 :passedSuites 2 :knownRedHeld 0 :notEvaluated 0 :executedAsserts 10 :executedRefutes 1 :declaredAsserts 12 :frozen 0)"

fn testTotals -> Bool
  (let [(t (rr/receiptTotals (sample)))]
    (do
      (assert (= t.status ":passed") "status")
      (assert (= t.suites 3) "suites")
      (assert (= t.passedSuites 2) "passedSuites")
      (assert (= t.executedAsserts 10) "executedAsserts")
      (assert (= t.declaredAsserts 12) "declaredAsserts")
      true))

fn testZero -> Bool
  (let [(t (rr/receiptTotals "(:runner :status :failed :suites 0 :passedSuites 0 :executedAsserts 0 :executedRefutes 0 :declaredAsserts 0)"))]
    (do
      (assert (rr/zeroSuites t) "zero suites")
      (assert (not (rr/allKilled? t)) "zero is not all killed")
      true))

fn testKilled -> Bool
  (let [(t (rr/receiptTotals "(:runner :status :failed :suites 2 :passedSuites 0 :skippedSuites 2 :executedAsserts 0 :executedRefutes 0 :declaredAsserts 0)"))]
    (do
      (assert (not (rr/zeroSuites t)) "not zero")
      (assert (rr/allKilled? t) "all killed")
      true))

fn ! runTests -> Bool
  (do
    (assert (testTotals) "testTotals")
    (assert (testZero) "testZero")
    (assert (testKilled) "testKilled")
    true)
