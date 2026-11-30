(module asl-runtime/tests/mainCoverTest
  :x [runTests]
  :i [(asl-runtime :a rt)
      (asl-runtime/refcount :a ref)])

fn ! runTests -> Bool
  (do
    (assert (testMakeRefHeader) "testMakeRefHeader must pass")
    (assert (testRtRetain) "testRtRetain must pass")
    (assert (testRtRelease) "testRtRelease must pass")
    (assert (testRtParseF64) "testRtParseF64 must pass")
    (assert (testRtStableSortBy) "testRtStableSortBy must pass")
    (assert (testSetUnion) "testSetUnion must pass")
    (assert (testSetIntersection) "testSetIntersection must pass")
    (assert (testSetDifference) "testSetDifference must pass")
    (assert (testDocScope) "testDocScope must pass")
    true)

fn testDocScope -> Bool
  (let [(doc (fileReadString "asl/packages/asl-runtime/doc.asn"))]
    (do
      (assert (ok? doc) "doc.asn readable")
      (let [(text (resultOr doc ""))]
        (do
          (assert (not (stringContains? text "src/main.asl#rtStableSortBy")) "doc.asn claims no row for non-public rtStableSortBy")
          (assert (not (stringContains? text "rtPanic")) "doc.asn claims no rtPanic/rtPanicCode row")
          (assert (not (stringContains? text "testRtPanic")) "doc.asn claims no rtPanic/rtPanicCode test")
          true))))

fn testMakeRefHeader -> Bool
  (let [(h (rt/makeRefHeader "node"))]
    (do
      (assert (= h.ptr "node") "makeRefHeader ptr")
      (assert (= h.refCount 1) "makeRefHeader refCount 1")
      (assert (not h.isFreed) "makeRefHeader not freed")
      (let [(hEmpty (rt/makeRefHeader ""))]
        (do
          (assert (= hEmpty.ptr "") "makeRefHeader empty ptr")
          (assert (= hEmpty.refCount 1) "makeRefHeader empty refCount 1")
          (assert (not hEmpty.isFreed) "makeRefHeader empty not freed")
          true))))

fn setRefCount (h: ref/RefHeader) n: Int64 -> ref/RefHeader
  (with h :refCount n)

fn testRtRetain -> Bool
  (let [(h (rt/makeRefHeader "x"))
        (h1 (rt/rtRetain h))
        (h2 (rt/rtRetain h1))
        (hZero (rt/rtRelease h))
        (hRevived (rt/rtRetain hZero))
        (hMax (rt/rtRetain (setRefCount (rt/makeRefHeader "max") 9223372036854775806)))]
    (do
      (assert (= h.refCount 1) "rtRetain leaves the original header unchanged")
      (assert (= h1.refCount 2) "rtRetain normal")
      (assert (= h1.ptr "x") "rtRetain preserves ptr")
      (assert (not h1.isFreed) "rtRetain not freed")
      (assert (= h2.refCount 3) "rtRetain again")
      (assert (not h2.isFreed) "rtRetain again not freed")
      (assert (= hZero.refCount 0) "rtRetain zero boundary fixture")
      (assert hZero.isFreed "rtRetain zero boundary fixture freed")
      (assert (= hRevived.refCount 1) "rtRetain from zero increments to one")
      (assert (not hRevived.isFreed) "rtRetain from freed marks live")
      (assert (= hMax.refCount 9223372036854775807) "rtRetain from near max reaches Int64 max")
      (assert (= hMax.ptr "max") "rtRetain at max preserves ptr")
      (assert (not hMax.isFreed) "rtRetain at max not freed")
      true))

fn testRtRelease -> Bool
  (let [(h (rt/makeRefHeader "x"))
        (h1 (rt/rtRetain h))
        (h2 (rt/rtRelease h1))
        (h3 (rt/rtRelease h2))
        (h4 (rt/rtRelease h3))
        (hMax (setRefCount (rt/makeRefHeader "max") 9223372036854775807))
        (hMaxReleased (rt/rtRelease hMax))]
    (do
      (assert (= h2.refCount 1) "rtRelease normal to 1")
      (assert (= h2.ptr "x") "rtRelease preserves ptr")
      (assert (not h2.isFreed) "rtRelease to 1 not freed")
      (assert (= h3.refCount 0) "rtRelease to 0")
      (assert h3.isFreed "rtRelease to 0 freed")
      (assert (= h4.refCount 0) "rtRelease below 0 stays 0")
      (assert h4.isFreed "rtRelease below 0 stays freed")
      (assert (= h4.ptr "x") "rtRelease repeated preserves ptr")
      (assert (= hMaxReleased.refCount 9223372036854775806) "rtRelease from Int64 max")
      (assert (not hMaxReleased.isFreed) "rtRelease from max remains live")
      true))

fn testRtParseF64 -> Bool
  (do
    (assert (match (rt/rtParseF64 "3.14")
              ((some v) (= v 3.14))
              ((none) false)) "rtParseF64 normal value")
    (assert (match (rt/rtParseF64 "-2.5")
              ((some v) (= v -2.5))
              ((none) false)) "rtParseF64 negative value")
    (assert (match (rt/rtParseF64 "0")
              ((some v) (= v 0.0))
              ((none) false)) "rtParseF64 zero value")
    (assert (match (rt/rtParseF64 "-0")
              ((some v) (= v 0.0))
              ((none) false)) "rtParseF64 negative zero value")
    (assert (match (rt/rtParseF64 "1.7976931348623157e308")
              ((some v) (= v 1.7976931348623157e308))
              ((none) false)) "rtParseF64 maximum finite value")
    (assert (match (rt/rtParseF64 "")
              ((some _) false)
              ((none) true)) "rtParseF64 empty none")
    (assert (match (rt/rtParseF64 "abc")
              ((some _) false)
              ((none) true)) "rtParseF64 invalid none")
    (assert (match (rt/rtParseF64 "1.2.3")
              ((some _) false)
              ((none) true)) "rtParseF64 malformed none")
    true)

fn testRtStableSortBy -> Bool
  (let [(cmp (fn [(a Str) (b Str)] -> Bool (<= a b)))
        (descending (fn [(a Str) (b Str)] -> Bool (>= a b)))
        (byKey (fn [(a Str) (b Str)] -> Bool (<= (optionOr (stringSlice a 0 1) "") (optionOr (stringSlice b 0 1) ""))))
        (ascending (map (fn [(n Int64)] -> Str (stringFromInt64 n)) (range 0 64)))]
    (do
      (assert (= (rt/rtStableSortBy (list "b" "a" "c") cmp) (list "a" "b" "c")) "rtStableSortBy normal")
      (assert (= (rt/rtStableSortBy (list "a" "c" "b") descending) (list "c" "b" "a")) "rtStableSortBy uses supplied comparator")
      (assert (= (rt/rtStableSortBy (list) cmp) (list)) "rtStableSortBy empty")
      (assert (= (rt/rtStableSortBy (list "x") cmp) (list "x")) "rtStableSortBy single")
      (assert (= (rt/rtStableSortBy (list "b1" "a1" "a2" "b2" "a3") byKey) (list "a1" "a2" "a3" "b1" "b2")) "rtStableSortBy stable: equal keys keep distinct payloads in original order")
      (assert (= (rt/rtStableSortBy (list "z" "y" "x") cmp) (list "x" "y" "z")) "rtStableSortBy reverse")
      (let [(sorted (rt/rtStableSortBy ascending cmp))
            (reversedSorted (rt/rtStableSortBy (listReverse ascending) cmp))
            (descendingSorted (rt/rtStableSortBy ascending descending))]
        (do
          (assert (= reversedSorted sorted) "rtStableSortBy 64-item boundary order independent of input order")
          (assert (= (listGet sorted 0) (some "0")) "rtStableSortBy 64-item boundary first value")
          (assert (= (listGet sorted 63) (some "9")) "rtStableSortBy 64-item lexicographic sort ends with 9")
          (assert (= (listGet sorted 64) (none)) "rtStableSortBy 64-item boundary has exactly 64 values")
          (assert (= descendingSorted (listReverse sorted)) "rtStableSortBy 64-item boundary honors descending comparator")
          true))
      true))

fn testSetUnion -> Bool
  (let [(s1 (rt/makeSet (list "a" "b" "c")))
        (s2 (rt/makeSet (list "b" "c" "d")))
        (empty (rt/makeSet (list)))
        (u (rt/setUnion s1 s2))
        (same (rt/setUnion s1 s1))
        (disjoint (rt/setUnion s1 (rt/makeSet (list "x" "y"))))]
    (do
      (assert (= (rt/setSize u) 4) "setUnion normal size")
      (assert (= (rt/setSize (rt/setUnion empty empty)) 0) "setUnion empty empty")
      (assert (= (rt/setToList (rt/setUnion s1 empty)) (rt/setToList s1)) "setUnion with empty values")
      (assert (= (rt/setSize (rt/setUnion empty s2)) (rt/setSize s2)) "setUnion empty with set values keeps all elements")
      (assert (rt/setContains? (rt/setUnion empty s2) "b") "setUnion empty contains b")
      (assert (rt/setContains? (rt/setUnion empty s2) "c") "setUnion empty contains c")
      (assert (rt/setContains? (rt/setUnion empty s2) "d") "setUnion empty contains d")
      (assert (not (rt/setContains? (rt/setUnion empty s2) "a")) "setUnion empty does not invent a")
      (assert (= (rt/setSize same) 3) "setUnion identical sets has no duplicates")
      (assert (= (rt/setSize disjoint) 5) "setUnion disjoint size")
      (assert (rt/setContains? u "a") "setUnion has a")
      (assert (rt/setContains? u "b") "setUnion has b")
      (assert (rt/setContains? u "c") "setUnion has c")
      (assert (rt/setContains? u "d") "setUnion has d")
      (assert (not (rt/setContains? u "missing")) "setUnion absent value remains absent")
      (let [(big (rt/makeSet (map (fn [(n Int64)] -> Str (stringFromInt64 n)) (range 0 64))))]
        (do
          (assert (= (rt/setSize (rt/setUnion big empty)) 64) "setUnion 64-element boundary keeps all")
          (assert (= (rt/setSize (rt/setUnion big big)) 64) "setUnion 64-element self union has no duplicates")
          true))
      true))

fn testSetIntersection -> Bool
  (let [(s1 (rt/makeSet (list "a" "b" "c")))
        (s2 (rt/makeSet (list "b" "c" "d")))
        (empty (rt/makeSet (list)))
        (both (rt/setIntersection s1 s2))
        (same (rt/setIntersection s1 s1))
        (disjoint (rt/setIntersection s1 (rt/makeSet (list "x" "y"))))]
    (do
      (assert (= (rt/setSize both) 2) "setIntersection normal size")
      (assert (rt/setContains? both "b") "setIntersection has b")
      (assert (rt/setContains? both "c") "setIntersection has c")
      (assert (not (rt/setContains? both "a")) "setIntersection no a")
      (assert (not (rt/setContains? both "d")) "setIntersection no d")
      (assert (= (rt/setToList (rt/setIntersection empty s1)) (list)) "setIntersection empty values")
      (assert (= (rt/setToList (rt/setIntersection s1 empty)) (list)) "setIntersection with empty values")
      (assert (= (rt/setToList same) (rt/setToList s1)) "setIntersection identical set values")
      (assert (= (rt/setToList disjoint) (list)) "setIntersection disjoint empty")
      (let [(big (rt/makeSet (map (fn [(n Int64)] -> Str (stringFromInt64 n)) (range 0 64))))]
        (do
          (assert (= (rt/setSize (rt/setIntersection big big)) 64) "setIntersection 64-element self intersection keeps all")
          (assert (= (rt/setSize (rt/setIntersection big empty)) 0) "setIntersection 64-element with empty is empty")
          true))
      true))

fn testSetDifference -> Bool
  (let [(s1 (rt/makeSet (list "a" "b" "c")))
        (s2 (rt/makeSet (list "b" "c" "d")))
        (empty (rt/makeSet (list)))
        (diff (rt/setDifference s1 s2))
        (reverseDiff (rt/setDifference s2 s1))
        (same (rt/setDifference s1 s1))
        (disjoint (rt/setDifference s1 (rt/makeSet (list "x" "y"))))]
    (do
      (assert (= (rt/setSize diff) 1) "setDifference normal size")
      (assert (rt/setContains? diff "a") "setDifference has a")
      (assert (not (rt/setContains? diff "b")) "setDifference no b")
      (assert (not (rt/setContains? diff "c")) "setDifference no c")
      (assert (= (rt/setToList reverseDiff) (list "d")) "setDifference is directional")
      (assert (= (rt/setToList (rt/setDifference empty s1)) (list)) "setDifference empty values")
      (assert (= (rt/setToList (rt/setDifference s1 empty)) (rt/setToList s1)) "setDifference with empty values")
      (assert (= (rt/setToList same) (list)) "setDifference identical sets empty")
      (assert (= (rt/setToList disjoint) (rt/setToList s1)) "setDifference disjoint preserves values")
      (assert (not (rt/setContains? diff "missing")) "setDifference absent value remains absent")
      (let [(big (rt/makeSet (map (fn [(n Int64)] -> Str (stringFromInt64 n)) (range 0 64))))]
        (do
          (assert (= (rt/setSize (rt/setDifference big big)) 0) "setDifference 64-element self difference is empty")
          (assert (= (rt/setSize (rt/setDifference big empty)) 64) "setDifference 64-element minus empty keeps all")
          true))
      true))
