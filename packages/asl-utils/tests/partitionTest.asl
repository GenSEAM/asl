(module asl-utils/tests/partitionTest
  :x [runTests]
  :i [(asl-utils/partition :a p)])

; (:m :ref PARTITION-TEST :do "partition puts the evens of 1..5 first as (2 4) and the odds second as (1 3 5); an empty list gives two empty halves, an always-true predicate puts everything first, an always-false one puts everything second, order is kept in both halves, and a 100000-element list is split without stack growth")

fn emptyInts -> (List Int64)
  (list)

fn iota i: Int64 n: Int64 acc: (List Int64) -> (List Int64)
  (if (>= i n) (listReverse acc) (iota (+ i 1) n (cons i acc)))

fn ! testExample -> Bool
  (let [(r (p/partition (list 1 2 3 4 5) (fn [x] (= (mod x 2) 0))))]
    (do (assert (= (pairFirst r) (list 2 4)) "the satisfying items come first, in input order")
        (assert (= (pairSecond r) (list 1 3 5)) "the rest come second, in input order")
        true))

fn ! testEmpty -> Bool
  (let [(r (p/partition (emptyInts) (fn [x] (= (mod x 2) 0))))]
    (do (assert (listEmpty? (pairFirst r)) "an empty list gives an empty first half")
        (assert (listEmpty? (pairSecond r)) "an empty list gives an empty second half")
        true))

fn ! testAllAndNone -> Bool
  (let [(xs (list 1 2 3))
        (yesAll (p/partition xs (fn [x] true)))
        (noAll (p/partition xs (fn [x] false)))]
    (do (assert (= (pairFirst yesAll) xs) "an always-true predicate keeps every item first")
        (assert (listEmpty? (pairSecond yesAll)) "an always-true predicate leaves the second half empty")
        (assert (listEmpty? (pairFirst noAll)) "an always-false predicate leaves the first half empty")
        (assert (= (pairSecond noAll) xs) "an always-false predicate puts every item second")
        true))

fn ! testOrderPreserved -> Bool
  (let [(r (p/partition (list 5 1 4 2 3) (fn [x] (> x 2))))]
    (do (assert (= (pairFirst r) (list 5 4 3)) "the first half keeps input order")
        (assert (= (pairSecond r) (list 1 2)) "the second half keeps input order")
        true))

fn ! testLarge -> Bool
  (let [(big (iota 0 100000 (list)))
        (r (p/partition big (fn [x] (= (mod x 2) 0))))]
    (do (assert (= (listLength (pairFirst r)) 50000) "half of 100000 is even")
        (assert (= (listLength (pairSecond r)) 50000) "half of 100000 is odd")
        (assert (= (listHead (pairFirst r)) (some 0)) "the first even is 0")
        (assert (= (listHead (pairSecond r)) (some 1)) "the first odd is 1")
        (assert (= (listLast (pairFirst r)) (some 99998)) "the last even is 99998")
        (assert (= (listLast (pairSecond r)) (some 99999)) "the last odd is 99999")
        true))

fn ! runTests -> Bool
  (do (assert (testExample) "partition: (2 4) and (1 3 5) from 1..5")
      (assert (testEmpty) "partition: an empty list")
      (assert (testAllAndNone) "partition: always-true and always-false predicates")
      (assert (testOrderPreserved) "partition: input order in both halves")
      (assert (testLarge) "partition: 100000 elements")
      true)
