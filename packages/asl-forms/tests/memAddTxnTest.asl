(module asl-forms/tests/memAddTxnTest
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

fn rowCount text: String -> Int64
  (- (listLength (stringSplit text "(:u")) 1)

fn ! runTests -> Bool
  (let [(root (str (resultOr (realPath "/tmp") "/tmp") "/memAddTxnTest" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs))))
        (memDir (k/joinPath (k/joinPath root ".asl") "mem"))
        (path (k/joinPath memDir "ledger.asn"))
        (mk (dirCreate memDir))
        (wr (fileWrite path "(:u :id A :state open)\n"))
        (a1 (m/memStep! root 1 (kw (list (pair "op" "add") (pair "file" "ledger.asn") (pair "row" "(:u :id B :do \"w\" :src \"s\" :p p1 :state open)"))) (list) (list)))
        (a2 (m/memStep! root 2 (kw (list (pair "op" "add") (pair "file" "ledger.asn") (pair "row" "(:u :id C :do \"w\" :src \"s\" :p p1 :state open)"))) (list) (list)))
        (t2 (stagedOf root path))
        (s3 (m/memStep! root 3 (kw (list (pair "op" "set") (pair "file" "ledger.asn") (pair "id" "B") (pair "field" "state") (pair "value" "claimed"))) (list) (list)))
        (t3 (stagedOf root path))
        (a4 (m/memStep! root 4 (kw (list (pair "op" "add") (pair "file" "ledger.asn") (pair "row" "(:u :id B :do \"w\" :src \"s\" :p p1 :state open)"))) (list) (list)))
        (a5 (m/memStep! root 5 (kw (list (pair "op" "add") (pair "file" "ledger.asn") (pair "row" "(:u :id A :do \"w\" :src \"s\" :p p1 :state open)"))) (list) (list)))
        (a6 (m/memStep! root 6 (kw (list (pair "op" "add") (pair "file" "ledger.asn") (pair "row" "(:u :state open)"))) (list) (list)))
        (a7 (m/memStep! root 7 (kw (list (pair "op" "add") (pair "file" "ledger.asn") (pair "row" "(:u :id"))) (list) (list)))
        (a8 (m/memStep! root 8 (kw (list (pair "op" "add") (pair "file" "../x.asn") (pair "row" "(:u :id Q)"))) (list) (list)))]
    (do
      (assert (and (ok? mk) (ok? wr)) "the ledger fixture is written under .asl/mem")
      (assert (and (= a1.errCount 0) (= a2.errCount 0) (= (rowCount t2) 3) (stringContains? t2 ":id B") (stringContains? t2 ":id C"))
              "two adds in one transaction both land: the second add sees the first staged row")
      (assert (and (= s3.errCount 0) (stringContains? t3 ":state claimed") (stringContains? t3 ":id C") (= (rowCount t3) 3))
              "a set after adds in the same transaction edits the staged row and keeps the others")
      (assert (and (= a4.errCount 1) (stringContains? (firstLine a4) "ERR_DUPLICATE_ID")) "add refuses an id staged earlier in the transaction")
      (assert (and (= a5.errCount 1) (stringContains? (firstLine a5) "ERR_DUPLICATE_ID")) "add refuses an id already on disk")
      (assert (and (= a6.errCount 1) (stringContains? (firstLine a6) "ERR_INVALID_ROW")) "add refuses a row without an id")
      (assert (and (= a7.errCount 1) (stringContains? (firstLine a7) "ERR_INVALID_ROW")) "add refuses a row that is not valid ASN")
      (assert (and (= a8.errCount 1) (stringContains? (firstLine a8) "ERR_BOUNDARY_VIOLATION")) "add refuses a path outside .asl/mem")
      true))
