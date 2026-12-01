(module asl-gates/tests/strictRowsTest
  :x [runTests]
  :i [(asl-gates/strictRows :a sr)])

fn ! runTests -> Bool
  (let [(clean "(:u :id A :f \"a.b.c\")\n(:u :id B :n 4)\n")
        (dirty "(:u :id A :f a.b.c)\n(:u :id B :n 4)\n(:u :id C :sha 4f3ce9719)\n")
        (known "(:known :file \"x.asn\" :bad 2)\n(:known :file \"y.asn\" :bad 5)\n")]
    (do
      (assert (= (sr/badRowCount clean) 0) "quoted tokens are strict rows")
      (assert (= (sr/badRowCount dirty) 2) "a bare dotted token and a bare digit-leading sha are two bad rows")
      (assert (and (= (sr/knownBad known "x.asn") 2) (= (sr/knownBad known "y.asn") 5) (= (sr/knownBad known "z.asn") 0)) "the baseline row gives the known count, absent files 0")
      (assert (listEmpty? (sr/strictFindings "x.asn" dirty known)) "a file at its known count passes")
      (assert (listEmpty? (sr/strictFindings "w.asn" clean known)) "a clean file not in the baseline passes")
      (assert (stringContains? (optionOr (listHead (sr/strictFindings "w.asn" dirty known)) "") "w.asn: 2 rows fail the strict reader, known 0") "a new file with bad rows is a finding naming the file and counts")
      (assert (stringContains? (optionOr (listHead (sr/strictFindings "y.asn" dirty known)) "") "known 5; lower or drop") "a file that improved must lower its baseline row (ratchet only shrinks)")
      (assert (stringContains? (optionOr (listHead (sr/strictFindings "x.asn" (str dirty "(:u :id D :g e.f)\n") known)) "") "3 rows fail") "a file that got worse than its baseline is a finding")
      true))
