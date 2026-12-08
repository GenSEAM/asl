(module asl-utils/tests/getOrTest
  :x [runTests]
  :i [(asl-utils/getOr :a g)])

; (:m :do "listGetOr returns the element at an in-range index")
fn ! testGetInRange -> Bool
  (do (assert (= (g/listGetOr (list 1 2 3) 1 0) 2) "listGetOr returns the element at an in-range index")
      true)

; (:m :do "listGetOr returns the default for an out-of-range index")
fn ! testGetOutOfRange -> Bool
  (do (assert (= (g/listGetOr (list 1 2 3) 5 42) 42) "listGetOr returns the default for an out-of-range index")
      true)

; (:m :do "listGetOr returns the default for a negative index")
fn ! testGetNegative -> Bool
  (do (assert (= (g/listGetOr (list 1 2 3) -1 42) 42) "listGetOr returns the default for a negative index")
      true)

; (:m :do "listGetOr returns the default for an empty list")
fn ! testGetEmpty -> Bool
  (do (assert (= (g/listGetOr (list) 0 42) 42) "listGetOr returns the default for an empty list")
      true)

; (:m :do "listHeadOr returns the first element of a non-empty list")
fn ! testHead -> Bool
  (do (assert (= (g/listHeadOr (list 1 2 3) 0) 1) "listHeadOr returns the first element")
      true)

; (:m :do "listHeadOr returns the default for an empty list")
fn ! testHeadEmpty -> Bool
  (do (assert (= (g/listHeadOr (list) 42) 42) "listHeadOr returns the default for an empty list")
      true)

; (:m :do "listLastOr returns the last element of a non-empty list")
fn ! testLast -> Bool
  (do (assert (= (g/listLastOr (list 1 2 3) 0) 3) "listLastOr returns the last element")
      true)

; (:m :do "listLastOr returns the default for an empty list")
fn ! testLastEmpty -> Bool
  (do (assert (= (g/listLastOr (list) 42) 42) "listLastOr returns the default for an empty list")
      true)

fn ! runTests -> Bool
  (do (testGetInRange)
      (testGetOutOfRange)
      (testGetNegative)
      (testGetEmpty)
      (testHead)
      (testHeadEmpty)
      (testLast)
      (testLastEmpty)
      true)
