(module asl-forms/tests/memSetTest
  :x [runTests]
  :i [(asl-forms/memOp :a m)
      (asl-forms/vfs :a v)
      (asl-forms/kernel :a k)])

fn kw n: (List (Pair String String)) -> (Map String String)
  (fold (fn [(acc (Map String String)) (p (Pair String String))] -> (Map String String) (mapSet acc (pairFirst p) (pairSecond p))) (mapEmpty) n)

fn firstLine out: k/EditOutcome -> String
  (optionOr (listHead out.lines) "")

fn stagedOf root: String path: String -> String
  (match (v/vfsContext! root) ((ok ctx) (optionOr (v/stagedContent! ctx path) "")) ((err _) ""))

fn ! runTests -> Bool
  (let [(root (str (resultOr (realPath "/tmp") "/tmp") "/memSetTest" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs))))
        (memDir (k/joinPath (k/joinPath root ".asl") "mem"))
        (path (k/joinPath memDir "ledger.asn"))
        (mk (dirCreate memDir))
        (wr (fileWrite path "(:u :id A :state open :why \"x y\")\n(:u :id B :state open)\n"))
        (s1 (m/memStep! root 1 (kw (list (pair "op" "set") (pair "file" "ledger.asn") (pair "id" "A") (pair "field" "state") (pair "value" "claimed"))) (list) (list)))
        (t1 (stagedOf root path))
        (s2 (m/memStep! root 2 (kw (list (pair "op" "set") (pair "file" "ledger.asn") (pair "id" "B") (pair "field" ":labels") (pair "value" "(a b)"))) (list) (list)))
        (t2 (stagedOf root path))
        (s3 (m/memStep! root 3 (kw (list (pair "op" "set") (pair "file" "ledger.asn") (pair "id" "ZZ") (pair "field" "state") (pair "value" "x"))) (list) (list)))
        (s4 (m/memStep! root 4 (kw (list (pair "op" "set") (pair "file" "ledger.asn") (pair "id" "A") (pair "field" "state"))) (list) (list)))
        (s5 (m/memStep! root 5 (kw (list (pair "op" "set") (pair "file" "../x.asn") (pair "id" "A") (pair "field" "state") (pair "value" "x"))) (list) (list)))
        (s7 (m/memStep! root 7 (kw (list (pair "op" "set") (pair "file" "ledger.asn") (pair "id" "A") (pair "field" "why") (pair "value" "\"z\""))) (list) (list)))
        (t7 (stagedOf root path))
        (s6 (m/memStep! root 6 (kw (list (pair "op" "set") (pair "file" "ledger.asn") (pair "id" "A") (pair "field" "state") (pair "value" "(unclosed"))) (list) (list)))]
    (do
      (assert (and (ok? mk) (ok? wr)) "the ledger fixture is written under .asl/mem")
      (assert (and (= s1.errCount 0) (stringContains? (firstLine s1) ":staged true")) "set stages a field change")
      (assert (and (stringContains? t1 ":state claimed") (stringContains? t1 ":why \"x y\"") (stringContains? t1 "(:u :id B :state open)"))
              "set changes only :state of row A and leaves the other fields and rows")
      (assert (and (= s2.errCount 0) (stringContains? t2 ":state claimed") (stringContains? t2 ":labels") (stringContains? t2 "a b"))
              "a second set in the same transaction sees the first staged edit and appends a missing field")
      (assert (and (= s3.errCount 1) (stringContains? (firstLine s3) "ERR_NOT_FOUND")) "set on an unknown id is ERR_NOT_FOUND")
      (assert (and (= s4.errCount 1) (stringContains? (firstLine s4) "ERR_MISSING_ARG")) "set without :value is ERR_MISSING_ARG")
      (assert (and (= s5.errCount 1) (stringContains? (firstLine s5) "ERR_BOUNDARY_VIOLATION")) "set refuses a path outside .asl/mem")
      (assert (and (= s6.errCount 1) (stringContains? (firstLine s6) "ERR_INVALID_ARG")) "set refuses a :value that is not valid ASN")
      (assert (and (= s7.errCount 0) (stringContains? t7 ":why \"z\"") (stringContains? t7 ":state claimed"))
              "a second set on the same row keeps the first staged change")
      true))
