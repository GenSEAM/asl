(module asl-utils/tests/chunksTest
  :x [runTests]
  :i [(asl-utils/chunks :a c)])

; (:m :ref CHUNKS-TEST :do "chunks of 2 over 5 items are (1 2) (3 4) (5); an exact divisor gives equal runs; n=1 gives singletons; n greater than the length gives one run; an empty list and n below 1 give the empty list; a 100000-element list is chunked without stack growth")

fn emptyInts -> (List Int64)
  (list)

fn iota i: Int64 n: Int64 acc: (List Int64) -> (List Int64)
  (if (>= i n) (listReverse acc) (iota (+ i 1) n (cons i acc)))

fn ! testBasic -> Bool
  (let [(xs (list 1 2 3 4 5))]
    (do (assert (= (c/chunks xs 2) (list (list 1 2) (list 3 4) (list 5))) "five items with n=2 give two full runs and a shorter last")
        (assert (= (listLength (c/chunks xs 2)) 3) "five items with n=2 give three runs")
        true))

fn ! testExact -> Bool
  (let [(xs (list 1 2 3 4 5 6))]
    (do (assert (= (c/chunks xs 3) (list (list 1 2 3) (list 4 5 6))) "an exact divisor gives equal runs")
        (assert (= (c/chunks xs 6) (list xs)) "n equal to the length gives one run")
        true))

fn ! testSingletons -> Bool
  (do (assert (= (c/chunks (list 1 2 3) 1) (list (list 1) (list 2) (list 3))) "n=1 gives singletons")
      true)

fn ! testLonger -> Bool
  (let [(xs (list 1 2 3))]
    (do (assert (= (c/chunks xs 5) (list xs)) "n greater than the length gives one run of the whole list")
        true))

fn ! testEmptyAndBadN -> Bool
  (do (assert (listEmpty? (c/chunks (emptyInts) 2)) "an empty list gives the empty list")
      (assert (listEmpty? (c/chunks (list 1 2 3) 0)) "n=0 gives the empty list")
      (assert (listEmpty? (c/chunks (list 1 2 3) (- 0 1))) "n below 1 gives the empty list")
      true)

fn ! testLarge -> Bool
  (let [(big (iota 0 100000 (list)))]
    (do (assert (= (listLength (c/chunks big 1000)) 100) "100000 items with n=1000 give 100 runs")
        (assert (= (listLength (c/chunks big 999)) 101) "100000 items with n=999 give 101 runs")
        (assert (= (listLength (c/chunks big 100000)) 1) "100000 items with n=100000 give one run")
        true))

fn ! runTests -> Bool
  (do (assert (testBasic) "chunks: 2 over 5 items")
      (assert (testExact) "chunks: exact divisor and n equal to the length")
      (assert (testSingletons) "chunks: n=1")
      (assert (testLonger) "chunks: n greater than the length")
      (assert (testEmptyAndBadN) "chunks: empty list and n below 1")
      (assert (testLarge) "chunks: 100000 elements")
      true)
