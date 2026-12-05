(module asl-cas/tests/lineageTest
  :x [runTests]
  :i [(asl-cas/lineage :a lin)])

; (:m :do "the empty lineage has no hashes and every call returns an equal value, so it is a usable root of a chain")
fn testEmpty -> Bool
  (let [(e (lin/lineageEmpty))]
    (do (assert (listEmpty? e.edges) "the empty lineage has no edges")
        (assert (= e (lin/lineageEmpty)) "two empty lineages are equal")
        true))

fn testChain -> Bool
  (let [(r1 (lin/derive (lin/lineageEmpty) "a" "op" "p"))
        (ka (pairSecond r1))
        (r2 (lin/derive (pairFirst r1) ka "op" "p"))
        (kb (pairSecond r2))
        (r3 (lin/derive (pairFirst r2) kb "op" "p"))
        (kc (pairSecond r3))
        (r4 (lin/derive (pairFirst r3) kc "op" "p"))
        (kd (pairSecond r4))
        (l (pairFirst r4))]
    (do (assert (= (lin/ancestors l kd) (list kc kb ka)) "ancestors of d are c b a")
        (assert (= (lin/descendants l ka) (list kb kc kd)) "descendants of a are b c d")
        true))

fn testDedup -> Bool
  (let [(r1 (lin/derive (lin/lineageEmpty) "a" "op" "p"))
        (r2 (lin/derive (pairFirst r1) "a" "op" "p"))
        (l2 (pairFirst r2))]
    (do (assert (= (listLength l2.edges) 1) "same triple twice keeps one edge")
        (assert (= (pairSecond r1) (pairSecond r2)) "same triple gives same key")
        true))

fn runTests -> Bool
  (do (assert (testEmpty) "empty lineage")
      (assert (testChain) "chain a b c d")
      (assert (testDedup) "dedup")
      true)
