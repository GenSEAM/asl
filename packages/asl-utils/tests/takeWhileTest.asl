(module asl-utils/tests/takeWhileTest
  :x [runTests]
  :i [(asl-utils/takeWhile :a tw)])

fn iota i: Int64 n: Int64 acc: (List Int64) -> (List Int64)
  (if (>= i n) (listReverse acc) (iota (+ i 1) n (cons i acc)))

fn ! testPrefix -> Bool
  (do (assert (= (tw/takeWhile (list 1 2 5 1) (fn [x] (< x 3))) (list 1 2)) "stops at the first failing item")
      (assert (= (tw/takeWhile (list 1 2 3) (fn [x] (< x 3))) (list 1 2)) "excludes the failing item")
      (assert (= (tw/takeWhile (list 1 2) (fn [x] (< x 3))) (list 1 2)) "keeps a prefix that is the whole list")
      (assert (listEmpty? (tw/takeWhile (list 5 1) (fn [x] (< x 3)))) "a failing first item gives an empty list")
      (assert (listEmpty? (tw/takeWhile (list) (fn [x] (< x 3)))) "an empty list gives an empty list")
      true)

fn ! testLarge -> Bool
  (let [(big (iota 0 100000 (list)))]
    (do (assert (= (listLength (tw/takeWhile big (fn [x] (< x 100000)))) 100000) "all 100000 items satisfy")
        (assert (= (listLength (tw/takeWhile big (fn [x] (< x 50000)))) 50000) "half of 100000 items satisfy")
        true))

fn ! runTests -> Bool
  (do (assert (testPrefix) "takeWhile: prefix, whole list, failing first, empty")
      (assert (testLarge) "takeWhile: 100000 elements")
      true)
