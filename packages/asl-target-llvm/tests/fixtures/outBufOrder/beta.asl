(module outBufOrder/beta
  :x [main]
  :i [(asl/packages/asl-target-llvm/tests/fixtures/outBufOrder/alpha :a alpha)])

fn ! main -> (Result Int64 String)
  (do
    (alpha/markA)
    (println "B1")
    (alpha/markA2)
    (println "B2")
    (ok 0))
