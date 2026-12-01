(module asl-gates/strictRows
  :x [badRowCount knownBad strictFindings]
  :i [(asl-syntax/asl/asn :a asn) (asl-syntax/asl/paren :a prn) (asl-syntax/core/tree :a tr)])

; (:m :ref TASK-LEDGER :do "rows of a tracked .asl/mem ledger the strict ASN reader rejects: bare dotted or digit-leading tokens that the lenient (:mem) reader tolerates; a file that does not parse at all counts as one")
fn badRowCount text: String -> Int64
  (let [(root (prn/parseString text))
        (forms (prn/topLevelForms root))]
    (if (prn/hasErrors root)
      1
      (listLength (filter (fn [(el tr/TreeElement)] -> Bool (err? (asn/asnRead (optionOr (stringSlice text (tr/elementStart el) (tr/elementEnd el)) "")))) forms))))

fn knownBad known: String path: String -> Int64
  (let [(needle (str ":file \"" path "\" :bad "))
        (hit (listHead (filter (fn [(l String)] -> Bool (stringContains? l needle)) (stringSplit known "\n"))))]
    (match hit
      ((none) 0)
      ((some l)
        (let [(tail (optionOr (listGet (stringSplit l needle) 1) ""))]
          (optionOr (stringToInt64 (stringReplace tail ")" "")) 0)))))

fn strictFindings path: String text: String known: String -> (List String)
  (let [(bad (badRowCount text)) (k (knownBad known path))]
    (cond
      ((> bad k) (list (str path ": " (stringFromInt64 bad) " rows fail the strict reader, known " (stringFromInt64 k) "; quote bare dotted or digit-leading tokens")))
      ((< bad k) (list (str path ": only " (stringFromInt64 bad) " rows fail now, known " (stringFromInt64 k) "; lower or drop its row in .asl/mem/strictRowsKnown.asn")))
      (else (list))))
