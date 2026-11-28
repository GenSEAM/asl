(module asl-utils/tests/dropWhileTest
  :x [runTests]
  :i [(asl-utils/dropWhile :a d)])

; (:m :ref DROP-WHILE-TEST :do "dropWhile drops the longest satisfying prefix and keeps the rest, an empty list stays empty, a fully satisfying list becomes empty and a list whose head fails is returned whole")

fn ! testBasic -> Bool
  (do (assert (= (d/dropWhile (list 1 2 5 1) (fn [x] (< x 3))) (list 5 1)) "dropWhile drops the longest prefix below 3")
      (assert (= (d/dropWhile (list 1 2 3) (fn [x] (< x 3))) (list 3)) "dropWhile stops at the first failing item")
      true)

fn ! testEmpty -> Bool
  (do (assert (listEmpty? (d/dropWhile (list) (fn [x] (< x 3)))) "dropWhile of an empty list is empty")
      true)

fn ! testAll -> Bool
  (do (assert (listEmpty? (d/dropWhile (list 1 2 3) (fn [x] (< x 10)))) "dropWhile of a fully satisfying list is empty")
      true)

fn ! testNone -> Bool
  (do (assert (= (d/dropWhile (list 5 1 2) (fn [x] (< x 3))) (list 5 1 2)) "dropWhile keeps a list whose head fails")
      true)

fn ! runTests -> Bool
  (do (testBasic)
      (testEmpty)
      (testAll)
      (testNone)
      true)
