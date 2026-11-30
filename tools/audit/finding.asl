(module asl-tools/audit/finding
  :x [Finding parseRow emitRow normaliseClaim keyOf dedupe merge]
  :i [(asl-tools/fleet/model :a fm) (asl-parser/reader :a rd)])

(schema Finding
  (:f lens String)
  (:f file String)
  (:f symbol String)
  (:f line Int64)
  (:f severity String)
  (:f claim String)
  (:f evidence String))

(schema NormSt (:f out String) (:f space Bool))

fn normaliseClaim s: String -> String
  (let [(st (fold (fn [(acc NormSt) (i Int64)] -> NormSt
                    (let [(c (optionOr (stringSlice s i (+ i 1)) ""))]
                      (if (stringContains? " \t\n\r" c)
                        (if (stringEmpty? acc.out) acc (with acc :space true))
                        (NormSt :out (stringConcat acc.out (stringConcat (if acc.space " " "") c)) :space false))))
                  (NormSt :out "" :space false)
                  (range 0 (stringLength s))))]
    (stringLower st.out))

fn parseRow text: String -> (Result Finding String)
  (match (fm/parseForms text)
    ((err e) (err e))
    ((ok forms)
      (match (listHead forms)
        ((none) (err "finding row is empty"))
        ((some form)
          (let [(items (fm/itemsOf form))]
            (if (!= (fm/atomText (optionOr (listHead items) (rd/sexprAtom ""))) ":finding")
              (err "finding row must start with :finding")
              (match (fm/intOf (fm/kvGet items ":line"))
                ((none) (err "finding row has no integer :line"))
                ((some line)
                  (ok (Finding
                        :lens (fm/textOf (optionOr (fm/kvGet items ":lens") (rd/sexprAtom "")))
                        :file (fm/textOf (optionOr (fm/kvGet items ":file") (rd/sexprAtom "")))
                        :symbol (fm/textOf (optionOr (fm/kvGet items ":symbol") (rd/sexprAtom "")))
                        :line line
                        :severity (fm/textOf (optionOr (fm/kvGet items ":severity") (rd/sexprAtom "")))
                        :claim (fm/textOf (optionOr (fm/kvGet items ":claim") (rd/sexprAtom "")))
                        :evidence (fm/textOf (optionOr (fm/kvGet items ":evidence") (rd/sexprAtom "")))))))))))))

fn emitRow f: Finding -> String
  (let [(a (stringConcat "(:finding :lens " (fm/asnQuote f.lens)))
        (b (stringConcat a (stringConcat " :file " (fm/asnQuote f.file))))
        (c (stringConcat b (stringConcat " :symbol " (fm/asnQuote f.symbol))))
        (d (stringConcat c (stringConcat " :line " (stringFromInt64 f.line))))
        (e (stringConcat d (stringConcat " :severity " (fm/asnQuote f.severity))))
        (g (stringConcat e (stringConcat " :claim " (fm/asnQuote f.claim))))
        (h (stringConcat g (stringConcat " :evidence " (fm/asnQuote f.evidence))))]
    (stringConcat h ")"))

fn keyOf f: Finding -> String
  (let [(a (stringConcat (fm/asnQuote f.lens) " "))
        (b (stringConcat a (stringConcat (fm/asnQuote f.file) " ")))
        (c (stringConcat b (stringConcat (fm/asnQuote f.symbol) " ")))]
    (stringConcat c (fm/asnQuote (normaliseClaim f.claim))))

fn dedupe fs: (List Finding) -> (List Finding)
  (listReverse
    (fold (fn [(acc (List Finding)) (f Finding)] -> (List Finding)
            (if (listContains? (map keyOf acc) (keyOf f)) acc (cons f acc)))
          (list) fs))

fn merge a: (List Finding) b: (List Finding) -> (List Finding)
  (dedupe (listAppend a b))
