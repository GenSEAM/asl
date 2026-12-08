(module asl-utils/tests/nearTest
  :x [runTests]
  :i [(asl-utils/near :a n)])

fn ! testNearestIndex -> Bool
  (do (assert (= (n/nearestIndex (list 1 5 10) 6) 1) "6 is nearest to 5 at index 1")
      (assert (= (n/nearestIndex (list 1 5 10) 100) 2) "100 is nearest to 10 at index 2")
      (assert (= (n/nearestIndex (list 1 5 10) 3) 0) "a tie picks the lower index")
      (assert (= (n/nearestIndex (list) 3) -1) "an empty list has no nearest index")
      true)

fn ! testNearest -> Bool
  (do (assert (= (n/nearest (list 1 5 10) 6) (some 5)) "nearest value to 6 is 5")
      (assert (= (n/nearest (list 1 5 10) 100) (some 10)) "nearest value to 100 is 10")
      (assert (= (n/nearest (list) 3) (none)) "an empty list has no nearest value")
      true)

fn ! testWithin -> Bool
  (do (assert (n/nearestWithin? (list 1 5 10) 6 1) "5 is within 1 of 6")
      (assert (not (n/nearestWithin? (list 1 5 10) 6 0)) "5 is not within 0 of 6")
      (assert (not (n/nearestWithin? (list) 3 100)) "an empty list is never within tolerance")
      true)

fn ! runTests -> Bool
  (do (assert (testNearestIndex) "nearest index")
      (assert (testNearest) "nearest value")
      (assert (testWithin) "nearest within tolerance")
      true)
