(module asl-utils/tests/rationalTest :x [runTests] :i [(asl-utils/rational :a r)])

fn makeIs n: Int64 d: Int64 en: Int64 ed: Int64 -> Bool
  (match (r/make n d)
    ((ok v) (and (= v.num en) (= v.den ed)))
    ((err _) false))

fn addIs an: Int64 ad: Int64 bn: Int64 bd: Int64 en: Int64 ed: Int64 -> Bool
  (match (r/make an ad)
    ((ok a)
     (match (r/make bn bd)
       ((ok b)
        (match (r/add a b)
          ((ok v) (and (= v.num en) (= v.den ed)))
          ((err _) false)))
       ((err _) false)))
    ((err _) false))

fn subIs an: Int64 ad: Int64 bn: Int64 bd: Int64 en: Int64 ed: Int64 -> Bool
  (match (r/make an ad)
    ((ok a)
     (match (r/make bn bd)
       ((ok b)
        (match (r/sub a b)
          ((ok v) (and (= v.num en) (= v.den ed)))
          ((err _) false)))
       ((err _) false)))
    ((err _) false))

fn mulIs an: Int64 ad: Int64 bn: Int64 bd: Int64 en: Int64 ed: Int64 -> Bool
  (match (r/make an ad)
    ((ok a)
     (match (r/make bn bd)
       ((ok b)
        (match (r/mul a b)
          ((ok v) (and (= v.num en) (= v.den ed)))
          ((err _) false)))
       ((err _) false)))
    ((err _) false))

fn divIs an: Int64 ad: Int64 bn: Int64 bd: Int64 en: Int64 ed: Int64 -> Bool
  (match (r/make an ad)
    ((ok a)
     (match (r/make bn bd)
       ((ok b)
        (match (r/div a b)
          ((ok v) (and (= v.num en) (= v.den ed)))
          ((err _) false)))
       ((err _) false)))
    ((err _) false))

fn divFails an: Int64 ad: Int64 bn: Int64 bd: Int64 -> Bool
  (match (r/make an ad)
    ((ok a)
     (match (r/make bn bd)
       ((ok b) (err? (r/div a b)))
       ((err _) false)))
    ((err _) false))

fn cmpIs an: Int64 ad: Int64 bn: Int64 bd: Int64 e: Int64 -> Bool
  (match (r/make an ad)
    ((ok a)
     (match (r/make bn bd)
       ((ok b)
        (match (r/compare a b)
          ((ok c) (= c e))
          ((err _) false)))
       ((err _) false)))
    ((err _) false))

fn floorIs n: Int64 d: Int64 e: Int64 -> Bool
  (match (r/make n d)
    ((ok v) (= (r/floor v) e))
    ((err _) false))

fn ceilIs n: Int64 d: Int64 e: Int64 -> Bool
  (match (r/make n d)
    ((ok v) (= (r/ceil v) e))
    ((err _) false))

fn addOverflows an: Int64 ad: Int64 bn: Int64 bd: Int64 -> Bool
  (match (r/make an ad)
    ((ok a)
     (match (r/make bn bd)
       ((ok b) (err? (r/add a b)))
       ((err _) false)))
    ((err _) false))

fn mulOverflows an: Int64 ad: Int64 bn: Int64 bd: Int64 -> Bool
  (match (r/make an ad)
    ((ok a)
     (match (r/make bn bd)
       ((ok b) (err? (r/mul a b)))
       ((err _) false)))
    ((err _) false))

fn testMake -> Bool
  (do (assert (makeIs 2 4 1 2) "2/4 normalises to 1/2")
      (assert (makeIs 1 -2 -1 2) "1/-2 normalises to -1/2")
      (assert (makeIs 0 5 0 1) "0/5 normalises to 0/1")
      (assert (err? (r/make 1 0)) "zero denominator is an err")
      true)

fn testAdd -> Bool
  (do (assert (addIs 1 2 1 3 5 6) "1/2 + 1/3 = 5/6")
      (assert (addIs 1 2 1 2 1 1) "1/2 + 1/2 = 1")
      (assert (addIs 1 2 -1 3 1 6) "1/2 + -1/3 = 1/6")
      true)

fn testSub -> Bool
  (do (assert (subIs 1 2 1 3 1 6) "1/2 - 1/3 = 1/6")
      (assert (subIs 1 2 1 2 0 1) "1/2 - 1/2 = 0")
      (assert (subIs 1 3 1 2 -1 6) "1/3 - 1/2 = -1/6")
      true)

fn testMul -> Bool
  (do (assert (mulIs 2 3 3 4 1 2) "2/3 * 3/4 = 1/2")
      (assert (mulIs 2 3 -3 4 -1 2) "2/3 * -3/4 = -1/2")
      (assert (mulIs 0 1 5 7 0 1) "0 * 5/7 = 0")
      true)

fn testDiv -> Bool
  (do (assert (divIs 1 2 3 4 2 3) "1/2 / 3/4 = 2/3")
      (assert (divIs 1 2 -3 4 -2 3) "1/2 / -3/4 = -2/3")
      (assert (divFails 1 2 0 1) "division by zero is an err")
      true)

fn testCompare -> Bool
  (do (assert (cmpIs 1 2 1 3 1) "1/2 > 1/3")
      (assert (cmpIs 1 3 1 2 -1) "1/3 < 1/2")
      (assert (cmpIs 2 4 1 2 0) "2/4 = 1/2")
      (assert (cmpIs -1 2 1 3 -1) "-1/2 < 1/3")
      true)

fn testFloorCeil -> Bool
  (do (assert (floorIs 7 2 3) "floor 7/2 = 3")
      (assert (floorIs -7 2 -4) "floor -7/2 = -4")
      (assert (floorIs 6 3 2) "floor 6/3 = 2")
      (assert (ceilIs 7 2 4) "ceil 7/2 = 4")
      (assert (ceilIs -7 2 -3) "ceil -7/2 = -3")
      (assert (ceilIs 6 3 2) "ceil 6/3 = 2")
      true)

fn testOverflow -> Bool
  (do (assert (addOverflows 9223372036854775807 1 1 1) "max + 1 overflows")
      (assert (addOverflows -9223372036854775808 1 -1 1) "min - 1 overflows")
      (assert (mulOverflows 9223372036854775807 1 2 1) "max * 2 overflows")
      (assert (mulOverflows -9223372036854775808 1 -1 1) "min * -1 overflows")
      (assert (addIs 9223372036854775806 1 1 1 9223372036854775807 1) "max - 1 + 1 = max")
      (assert (mulOverflows 3 1 -3074457345618258603 1) "3 * -3074457345618258603 overflows")
      (assert (mulOverflows -3074457345618258603 1 -3 1) "-3074457345618258603 * -3 overflows")
      (assert (mulIs 3 1 3074457345618258602 1 9223372036854775806 1) "3 * 3074457345618258602 = max - 1")
      (assert (mulIs -3074457345618258602 1 -3 1 9223372036854775806 1) "-3074457345618258602 * -3 = max - 1")
      true)

fn runTests -> Bool
  (and (testMake) (and (testAdd) (and (testSub) (and (testMul) (and (testDiv) (and (testCompare) (and (testFloorCeil) (testOverflow))))))))
