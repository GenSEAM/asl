(module asl-text/tests/ordinalTest :x [runTests] :i [(asl-text/ordinal :a ord)])

fn testBasic -> Bool
  (do (assert (= (ord/ordinal 0) "0th") "0 is 0th")
      (assert (= (ord/ordinal 1) "1st") "1 is 1st")
      (assert (= (ord/ordinal 2) "2nd") "2 is 2nd")
      (assert (= (ord/ordinal 3) "3rd") "3 is 3rd")
      (assert (= (ord/ordinal 4) "4th") "4 is 4th")
      (assert (= (ord/ordinal 5) "5th") "5 is 5th")
      (assert (= (ord/ordinal 10) "10th") "10 is 10th")
      true)

fn testTeens -> Bool
  (do (assert (= (ord/ordinal 11) "11th") "11 is 11th")
      (assert (= (ord/ordinal 12) "12th") "12 is 12th")
      (assert (= (ord/ordinal 13) "13th") "13 is 13th")
      (assert (= (ord/ordinal 14) "14th") "14 is 14th")
      (assert (= (ord/ordinal 111) "111th") "111 is 111th")
      (assert (= (ord/ordinal 112) "112th") "112 is 112th")
      (assert (= (ord/ordinal 113) "113th") "113 is 113th")
      true)

fn testLarger -> Bool
  (do (assert (= (ord/ordinal 21) "21st") "21 is 21st")
      (assert (= (ord/ordinal 22) "22nd") "22 is 22nd")
      (assert (= (ord/ordinal 23) "23rd") "23 is 23rd")
      (assert (= (ord/ordinal 101) "101st") "101 is 101st")
      (assert (= (ord/ordinal 102) "102nd") "102 is 102nd")
      (assert (= (ord/ordinal 103) "103rd") "103 is 103rd")
      (assert (= (ord/ordinal 1000) "1000th") "1000 is 1000th")
      true)

fn testNegative -> Bool
  (do (assert (= (ord/ordinal -1) "-1st") "-1 is -1st")
      (assert (= (ord/ordinal -2) "-2nd") "-2 is -2nd")
      (assert (= (ord/ordinal -3) "-3rd") "-3 is -3rd")
      (assert (= (ord/ordinal -4) "-4th") "-4 is -4th")
      (assert (= (ord/ordinal -11) "-11th") "-11 is -11th")
      (assert (= (ord/ordinal -12) "-12th") "-12 is -12th")
      (assert (= (ord/ordinal -13) "-13th") "-13 is -13th")
      (assert (= (ord/ordinal -21) "-21st") "-21 is -21st")
      (assert (= (ord/ordinal -102) "-102nd") "-102 is -102nd")
      (assert (= (ord/ordinal -111) "-111th") "-111 is -111th")
      (assert (= (ord/ordinal -1000) "-1000th") "-1000 is -1000th")
      (assert (= (ord/ordinal 1000000) "1000000th") "1000000 is 1000000th")
      true)

fn runTests -> Bool
  (and (testBasic) (testTeens) (testLarger) (testNegative))
