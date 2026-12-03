(module asl-tools/coord/tests/configCheckTest
  :x [runTests]
  :i [(asl-tools/coord/configCheck :a cc)])

fn ladderText limitS: Int64 stageSec: Int64 batch: Int64 -> String
  (str "(:ladder :train (:limitS " (stringFromInt64 limitS) ") :stageSec " (stringFromInt64 stageSec) " :batch " (stringFromInt64 batch) " :mergeCheckSec 1200)")

fn runTests -> Bool
  (let [(r1 (cc/derivedRows (ladderText 12600 11400 4) "" ""))
        (f1 (cc/failingNames r1))
        (t1 (cc/tableText r1))
        (r2 (cc/derivedRows (ladderText 10200 11400 3) "" ""))
        (f2 (cc/failingNames r2))
        (t2 (cc/tableText r2))
        (r3 (cc/derivedRows (ladderText 10200 11400 4) "" ""))
        (f3 (cc/failingNames r3))
        (t3 (cc/tableText r3))
        (names (map (fn [(d cc/Derived)] -> String d.name) r1))]
    (do
      (assert (listContains? f1 "mergeCheck") "case1 refuses mergeCheck")
      (assert (stringContains? t1 "60") "case1 names 60")
      (assert (listEmpty? f2) "case2 batch3 passes")
      (assert (stringContains? t2 "380") "case2 batch3 shows 380")
      (assert (listContains? f3 "mergeCheck") "case2 batch4 refuses mergeCheck")
      (assert (stringContains? t3 "285") "case2 batch4 shows 285")
      (assert (listContains? names "trainLimitFit") "table lists trainLimitFit")
      (assert (listContains? names "phaseDeadline") "table lists phaseDeadline")
      (assert (listContains? names "admitWall") "table lists admitWall")
      (assert (listContains? names "writeWall") "table lists writeWall")
      true))
