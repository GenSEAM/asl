(module asl-text/tests/wordDistanceTest
  :x [runTests]
  :i [(asl-text/wordDistance :a wd)])

fn testSubstitute -> Bool
  (do (assert (= (wd/wordDistance (list "a" "b" "c") (list "a" "x" "c")) 1) "one substitution is 1")
      true)

fn testDeleteAll -> Bool
  (do (assert (= (wd/wordDistance (list "a" "b") (list)) 2) "two deletes is 2")
      true)

fn testEqual -> Bool
  (do (assert (= (wd/wordDistance (list "a" "b") (list "a" "b")) 0) "equal is 0")
      (assert (= (wd/wordDistance (list) (list)) 0) "empty/empty is 0")
      true)

fn testInsert -> Bool
  (do (assert (= (wd/wordDistance (list "a" "c") (list "a" "b" "c")) 1) "one insert is 1")
      true)

fn testEmpty -> Bool
  (do (assert (= (wd/wordDistance (list) (list "a" "b" "c")) 3) "empty vs three is 3")
      true)

fn runTests -> Bool
  (and (testSubstitute)
       (testDeleteAll)
       (testEqual)
       (testInsert)
       (testEmpty))
