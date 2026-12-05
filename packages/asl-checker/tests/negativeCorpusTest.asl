(module asl-checker/tests/negativeCorpusTest
  :x [runTests]
  :i [(asl-checker/check :a c) (asl-checker/types :a ty)])

fn diagnosticTable -> (List String)
  (list "rule-1" "ERR_BAD_NUMBER" "type" "ERR_UNTYPED_PARAM")

fn corpus -> (List (Pair (List String) String))
  (list
    (pair (list "rule-1" "ERR_UNKNOWN_SYMBOL")
          "(module test/unknown :x [runTests]) (df runTests [] -> Bool (do (nonExistentSymbolTarget) true))")
    (pair (list "ERR_BAD_NUMBER")
          "(module test/badnum :x [f]) (df f [] -> Int64 0xZZ)")
    (pair (list "type" "rule-6" "ERR_TYPE_MISMATCH")
          "(module test/mismatch :x [f]) (df f [] -> Int64 \"s\")")
    (pair (list "ERR_UNTYPED_PARAM")
          "(module test/untyped :x [f]) (df f [x] -> Int64 0)"))

fn codesOf src: String -> (List String)
  (map (fn [(d ty/Diagnostic)] -> String d.code) (c/checkSource src (mapEmpty) "corpus.asl"))

fn rowRejected? row: (Pair (List String) String) -> Bool
  (not (listEmpty? (codesOf (pairSecond row))))

fn rowHasCode? row: (Pair (List String) String) -> Bool
  (listAny? (fn [(code String)] -> Bool (listContains? (pairFirst row) code)) (codesOf (pairSecond row)))

fn testEveryRowRejected -> Bool
  (fold (fn [(acc Bool) (row (Pair (List String) String))] -> Bool
          (do (assert (rowRejected? row) (str "corpus row must be rejected: " (pairSecond row))) acc))
        true (corpus))

fn testEveryRowHasItsCode -> Bool
  (fold (fn [(acc Bool) (row (Pair (List String) String))] -> Bool
          (do (assert (rowHasCode? row) (str "corpus row must emit its code; got " (stringJoin (codesOf (pairSecond row)) ","))) acc))
        true (corpus))

fn testEveryCodeHasRow -> Bool
  (fold (fn [(acc Bool) (code String)] -> Bool
          (do (assert (listAny? (fn [(row (Pair (List String) String))] -> Bool (listContains? (pairFirst row) code)) (corpus))
                      (str "diagnostic " code " has no corpus row")) acc))
        true (diagnosticTable))

fn testNoAcceptedButWrong -> Bool
  (let [(accepted (filter (fn [(row (Pair (List String) String))] -> Bool (not (rowRejected? row))) (corpus)))]
    (do (assert (listEmpty? accepted) (str "accepted-but-wrong rows: " (stringFromInt64 (listLength accepted)))) true))

fn runTests -> Bool
  (do
    (assert (testEveryRowRejected) "every planted defect is rejected")
    (assert (testEveryRowHasItsCode) "every planted defect emits its code")
    (assert (testEveryCodeHasRow) "every diagnostic code has a corpus row")
    (assert (testNoAcceptedButWrong) "no planted defect is accepted")
    true)
