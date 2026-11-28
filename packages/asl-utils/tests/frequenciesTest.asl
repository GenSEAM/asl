(module asl-utils/tests/frequenciesTest
  :x [runTests]
  :i [(asl-utils/frequencies :a freq)])

fn testBasic -> Bool
  (do (assert (= (freq/frequencies (list "b" "a" "b"))
                 (list (pair "b" 2) (pair "a" 1)))
              "b,a,b gives (b 2) then (a 1) in first-seen order")
      (assert (= (freq/frequencies (list)) (list)) "an empty list gives an empty list")
      (assert (= (freq/frequencies (list "x")) (list (pair "x" 1))) "one item counts once")
      true)

fn testOrderAndCounts -> Bool
  (do (assert (= (freq/frequencies (list "c" "b" "a" "c" "b" "c"))
                 (list (pair "c" 3) (pair "b" 2) (pair "a" 1)))
              "first-seen order is kept regardless of counts")
      (assert (= (freq/frequencies (list "a" "a" "a")) (list (pair "a" 3)))
              "repeated identical items collapse to one pair")
      true)

fn runTests -> Bool
  (and (testBasic) (testOrderAndCounts))
