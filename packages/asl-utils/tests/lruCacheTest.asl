(module asl-utils/tests/lruCacheTest
  :x [runTests]
  :i [(asl-utils/lruCache :a lc)])

fn modelTrim m: (List (Pair String String)) cap: Int64 -> (List (Pair String String))
  (if (> (listLength m) cap)
    (modelTrim (listReverse (listDrop (listReverse m) 1)) cap)
    m)

fn modelPut m: (List (Pair String String)) cap: Int64 k: String v: String -> (List (Pair String String))
  (modelTrim (cons (pair k v) (filter (fn [(p (Pair String String))] -> Bool (not (= (pairFirst p) k))) m)) cap)

fn modelGet m: (List (Pair String String)) k: String -> (Pair (Option String) (List (Pair String String)))
  (match (listHead (filter (fn [(p (Pair String String))] -> Bool (= (pairFirst p) k)) m))
    ((none) (pair (none) m))
    ((some p) (pair (some (pairSecond p)) (cons p (filter (fn [(q (Pair String String))] -> Bool (not (= (pairFirst q) k))) m)))))

fn keysOf m: (List (Pair String String)) -> (List String)
  (map (fn [(p (Pair String String))] -> String (pairFirst p)) m)

fn testBasic -> Bool
  (let [(c0 (lc/newLru 2))
        (c1 (lc/lruPut c0 "a" "1"))
        (c2 (lc/lruPut c1 "b" "2"))
        (g (lc/lruGet c2 "a"))
        (c3 (pairSecond g))]
    (do (assert (= (pairFirst g) (some "1")) "get a is 1")
        (assert (= (lc/lruKeys c3) (list "a" "b")) "get refreshes a to front")
        (assert (= (lc/lruKeys c2) (list "b" "a")) "c2 unchanged by get")
        (assert (= (lc/lruSize c3) 2) "size 2")
        true))

fn testEvict -> Bool
  (let [(c (lc/lruPut (lc/lruPut (lc/lruPut (lc/newLru 2) "a" "1") "b" "2") "c" "3"))]
    (do (assert (= (lc/lruKeys c) (list "c" "b")) "put c evicts a")
        (assert (= (pairFirst (lc/lruGet c "a")) (none)) "a evicted")
        (assert (= (pairFirst (lc/lruGet c "b")) (some "2")) "b present")
        true))

fn testRefreshEvict -> Bool
  (let [(c0 (lc/lruPut (lc/lruPut (lc/newLru 2) "a" "1") "b" "2"))
        (c1 (pairSecond (lc/lruGet c0 "a")))
        (c2 (lc/lruPut c1 "c" "3"))]
    (do (assert (= (lc/lruKeys c2) (list "c" "a")) "b evicted after a refreshed")
        (assert (= (pairFirst (lc/lruGet c2 "b")) (none)) "b gone")
        true))

fn testUpdate -> Bool
  (let [(c (lc/lruPut (lc/lruPut (lc/newLru 2) "a" "1") "a" "9"))]
    (do (assert (= (lc/lruSize c) 1) "update keeps size 1")
        (assert (= (pairFirst (lc/lruGet c "a")) (some "9")) "value updated")
        true))

fn testCapZero -> Bool
  (let [(c (lc/lruPut (lc/newLru 0) "a" "1"))]
    (do (assert (= (lc/lruSize c) 0) "cap 0 holds nothing")
        (assert (= (pairFirst (lc/lruGet c "a")) (none)) "cap 0 get none")
        true))

fn testModel -> Bool
  (let [(c0 (lc/newLru 2))
        (m0 (list))
        (c1 (lc/lruPut c0 "a" "1"))
        (m1 (modelPut m0 2 "a" "1"))
        (c2 (lc/lruPut c1 "b" "2"))
        (m2 (modelPut m1 2 "b" "2"))
        (g1 (lc/lruGet c2 "a"))
        (mg1 (modelGet m2 "a"))
        (c3 (pairSecond g1))
        (m3 (pairSecond mg1))
        (c4 (lc/lruPut c3 "c" "3"))
        (m4 (modelPut m3 2 "c" "3"))
        (g2 (lc/lruGet c4 "b"))
        (mg2 (modelGet m4 "b"))
        (c5 (pairSecond g2))
        (m5 (pairSecond mg2))
        (c6 (lc/lruPut c5 "d" "4"))
        (m6 (modelPut m5 2 "d" "4"))]
    (do (assert (= (lc/lruKeys c6) (keysOf m6)) "model keys match")
        (assert (= (pairFirst g1) (pairFirst mg1)) "model get a matches")
        (assert (= (pairFirst g2) (pairFirst mg2)) "model get b matches")
        (assert (= (pairFirst (lc/lruGet c6 "c")) (pairFirst (modelGet m6 "c"))) "model get c matches")
        true))

fn testCapNegative -> Bool
  (let [(c (lc/lruPut (lc/newLru -1) "a" "1"))]
    (do (assert (= (lc/lruSize c) 0) "negative cap clamps to 0")
        (assert (= (pairFirst (lc/lruGet c "a")) (none)) "negative cap get none")
        true))

fn runTests -> Bool
  (and (testBasic) (testEvict) (testRefreshEvict) (testUpdate) (testCapZero) (testCapNegative) (testModel))
