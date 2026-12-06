(module asl-utils/tests/distinctTest
  :x [runTests]
  :i [(asl-utils/distinct :a d)])

fn testDistinctBy -> Bool
  (do (assert (= (d/distinctBy (list 1 2 1 3 2) (fn [(x Int64)] -> Int64 x)) (list 1 2 3))
              "distinctBy keeps the first occurrence of each key in order")
      (assert (= (d/distinctBy (list) (fn [(x Int64)] -> Int64 x)) (list))
              "an empty list gives an empty list")
      true)

fn testDistinctStrings -> Bool
  (do (assert (= (d/distinctStrings (list "a" "b" "a" "c" "b")) (list "a" "b" "c"))
              "distinctStrings keeps first-seen order")
      (assert (= (d/distinctStrings (list)) (list)) "an empty list gives an empty list")
      true)

fn runTests -> Bool
  (and (testDistinctBy) (testDistinctStrings))
