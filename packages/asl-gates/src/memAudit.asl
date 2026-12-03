(module asl-gates/memAudit
  :x [Violation FileReport ledgerRows rowLabels scanText reportFile auditRoot! reportLine]
  :i [])

(schema Violation (:f file String) (:f id String) (:f label String))

(schema FileReport (:f file String) (:f rows Int64) (:f violations (List Violation)))

fn stEnum -> (List String)
  (list "idea" "planned" "queued" "running" "blocked" "done" "dropped" "superseded")

fn pEnum -> (List String)
  (list "p0" "p1" "p2" "p3")

; (:m :do "a line opening with ( starts a column-0 row, indented lines continue it")
fn ledgerRows text: String -> (List String)
  (let [(acc (fold (fn [(a (Pair (List String) String)) (line String)] -> (Pair (List String) String)
                     (if (stringStartsWith? line "(")
                       (if (stringEmpty? (pairSecond a))
                         (pair (pairFirst a) line)
                         (pair (cons (pairSecond a) (pairFirst a)) line))
                       (if (or (stringEmpty? (pairSecond a)) (stringStartsWith? line ";"))
                         a
                         (pair (pairFirst a) (str (pairSecond a) "\n" line)))))
                   (pair (list) "")
                   (stringLines text)))
        (all (if (stringEmpty? (pairSecond acc)) (pairFirst acc) (cons (pairSecond acc) (pairFirst acc))))]
    (listReverse all))

fn valueAfter flat: String key: String -> (Option String)
  (match (stringIndexOf flat key)
    ((some i) (let [(rest (optionOr (stringSlice flat (+ i (stringLength key)) (stringLength flat)) ""))
                    (t1 (optionOr (listHead (stringSplit rest " ")) ""))
                    (t2 (optionOr (listHead (stringSplit t1 ")")) ""))]
                (some t2)))
    ((none) (none)))

fn digits? s: String -> Bool
  (and (not (stringEmpty? s))
       (listAll? (fn [(c String)] -> Bool (stringContains? "0123456789" c)) (stringChars s)))

fn isoDate? v: String -> Bool
  (and (= (stringLength v) 12)
       (stringStartsWith? v "\"")
       (stringEndsWith? v "\"")
       (digits? (optionOr (stringSlice v 1 5) ""))
       (= (optionOr (stringSlice v 5 6) "") "-")
       (digits? (optionOr (stringSlice v 6 8) ""))
       (= (optionOr (stringSlice v 8 9) "") "-")
       (digits? (optionOr (stringSlice v 9 11) "")))

fn flag cond: Bool label: String -> (List String)
  (if cond (list label) (list))

fn rowId row: String -> String
  (optionOr (valueAfter (stringReplace row "\n" " ") " :id ") "")

; (:m :do "labels for one row; the header row (:ledger ...) only needs an :id")
fn rowLabels row: String -> (List String)
  (let [(flat (stringReplace row "\n" " "))
        (header (stringStartsWith? row "(:ledger"))
        (hasStatus (stringContains? flat " :status "))
        (st (optionOr (valueAfter flat " :st ") ""))
        (p (optionOr (valueAfter flat " :p ") ""))
        (at (optionOr (valueAfter flat " :at ") ""))
        (parts (list (flag (none? (valueAfter flat " :id ")) "missingId")
                     (flag hasStatus "statusKey")
                     (flag (and (not header) (not hasStatus) (not (listContains? (stEnum) st))) "badSt")
                     (flag (and (not header) (not (listContains? (pEnum) p))) "badP")
                     (flag (and (not header) (not (isoDate? at))) "bareDate")
                     (flag (> (stringLength row) 2000) "tooLong")))]
    (listFlatMap (fn [(x (List String))] -> (List String) x) parts))

fn scanText file: String text: String -> (List Violation)
  (let [(acc (fold (fn [(a (Pair (List String) (List Violation))) (row String)] -> (Pair (List String) (List Violation))
                     (let [(id (rowId row))
                           (own (map (fn [(l String)] -> Violation (Violation :file file :id id :label l)) (rowLabels row)))
                           (dup (if (and (not (stringEmpty? id)) (listContains? (pairFirst a) id))
                                  (list (Violation :file file :id id :label "duplicateId"))
                                  (list)))]
                       (pair (cons id (pairFirst a)) (listAppend (pairSecond a) (listAppend own dup)))))
                   (pair (list) (list))
                   (ledgerRows text)))]
    (pairSecond acc))

fn reportFile file: String text: String -> FileReport
  (FileReport :file file :rows (listLength (ledgerRows text)) :violations (scanText file text))

fn reportLine r: FileReport -> String
  (str "(:memAudit :file \"" r.file "\" :rows " (stringFromInt64 r.rows)
       " :violations " (stringFromInt64 (listLength r.violations)) ")")

; (:m :do "tracked tier only: the ledger directory, never work/")
fn auditRoot! root: String -> (List FileReport)
  (let [(dir (str root "/.asl/mem/ledger"))
        (names (listSort (filter (fn [(n String)] -> Bool (stringEndsWith? n ".asn")) (resultOr (dirList dir) (list)))))]
    (map (fn [(n String)] -> FileReport
           (reportFile (str ".asl/mem/ledger/" n) (resultOr (fileReadString (str dir "/" n)) "")))
         names))
