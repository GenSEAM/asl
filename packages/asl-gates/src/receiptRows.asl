(module asl-gates/receiptRows
  :x [Totals makeTotals receiptTotals zeroSuites allKilled?]
  :i [])

(schema Totals
  (:f status String)
  (:f suites Int64)
  (:f passedSuites Int64)
  (:f skippedSuites Int64)
  (:f executedAsserts Int64)
  (:f executedRefutes Int64)
  (:f declaredAsserts Int64))

fn makeTotals status: String suites: Int64 passedSuites: Int64 skippedSuites: Int64 executedAsserts: Int64 executedRefutes: Int64 declaredAsserts: Int64 -> Totals
  (Totals :status status :suites suites :passedSuites passedSuites :skippedSuites skippedSuites :executedAsserts executedAsserts :executedRefutes executedRefutes :declaredAsserts declaredAsserts)

fn firstToken s: String -> String
  (optionOr (listHead (filter (fn [(t String)] -> Bool (not (stringEmpty? t))) (stringSplit (stringTrim s) " "))) "")

fn intAfter text: String key: String -> Int64
  (let [(idx (optionOr (stringIndexOf text key) -1))]
    (if (< idx 0)
      0
      (let [(rest (optionOr (stringSlice text (+ idx (stringLength key)) (stringLength text)) ""))]
        (optionOr (stringToInt64 (firstToken rest)) 0))))

fn statusOf text: String -> String
  (let [(idx (optionOr (stringIndexOf text ":status ") -1))]
    (if (< idx 0)
      ""
      (firstToken (optionOr (stringSlice text (+ idx 8) (stringLength text)) ""))))

fn receiptTotals text: String -> Totals
  (makeTotals (statusOf text)
    (intAfter text ":suites ")
    (intAfter text ":passedSuites ")
    (intAfter text ":skippedSuites ")
    (intAfter text ":executedAsserts ")
    (intAfter text ":executedRefutes ")
    (intAfter text ":declaredAsserts "))

fn zeroSuites t: Totals -> Bool
  (= t.suites 0)

fn allKilled? t: Totals -> Bool
  (and (> t.suites 0) (= t.skippedSuites t.suites))
