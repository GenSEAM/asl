(module asl-gates/tests/memAuditTest
  :x [runTests]
  :i [(asl-gates/memAudit :a ma)])

fn labels vs: (List ma/Violation) -> (List String)
  (map (fn [(v ma/Violation)] -> String v.label) vs)

fn one? vs: (List ma/Violation) label: String -> Bool
  (and (= (listLength vs) 1) (listContains? (labels vs) label))

fn clean -> String
  "(:ledger :id plan :purpose \"open rows\")\n(:u :id A :st done :p p1 :at \"2026-12-01\" :area mem :do \"x\")\n(:u :id B :st queued :p p0 :at \"2026-11-30\"\n  :area gates :do \"multi line\")\n"

fn ! runTests -> Bool
  (let [(d1 "0123456789")
        (d2 (str d1 d1)) (d3 (str d2 d2)) (d4 (str d3 d3)) (d5 (str d4 d4))
        (d6 (str d5 d5)) (d7 (str d6 d6)) (d8 (str d7 d7)) (d9 (str d8 d8))
        (pad (str d9 d6 d5))
        (vClean (ma/scanText "clean.asn" (clean)))
        (vStatus (ma/scanText "s.asn" "(:u :id A :status done :p p1 :at \"2026-12-01\" :do \"x\")\n"))
        (vDup (ma/scanText "d.asn" "(:u :id A :st done :p p1 :at \"2026-12-01\")\n(:u :id A :st idea :p p2 :at \"2026-12-02\")\n"))
        (vBare (ma/scanText "b.asn" "(:u :id A :st done :p p1 :at 2026-12-01 :do \"x\")\n"))
        (vLong (ma/scanText "l.asn" (str "(:u :id A :st done :p p1 :at \"2026-12-01\" :do \"" pad "\")\n")))
        (vBadSt (ma/scanText "e.asn" "(:u :id A :st open :p p1 :at \"2026-12-01\")\n"))
        (vBadP (ma/scanText "p.asn" "(:u :id A :st done :p p9 :at \"2026-12-01\")\n"))
        (tmp (str (optionOr (envGet "TMPDIR") "/tmp") "/memAudit." (stringFromInt64 (nowNs))))
        (made (and (ok? (dirCreate (str tmp "/.asl/mem/ledger"))) (ok? (dirCreate (str tmp "/.asl/mem/work")))
                   (ok? (fileWrite (str tmp "/.asl/mem/ledger/plan.asn") (clean)))
                   (ok? (fileWrite (str tmp "/.asl/mem/ledger/bad.asn") "(:u :id A :status done :p p1 :at \"2026-12-01\")\n"))
                   (ok? (fileWrite (str tmp "/.asl/mem/work/scratch.asn") "(:u :status x)\n"))))
        (reps (ma/auditRoot! tmp))
        (lines (map (fn [(r ma/FileReport)] -> String (ma/reportLine r)) reps))
        (cleaned (pathRemove tmp))]
    (do
      (assert (> (stringLength pad) 2999) "pad is over 3000 chars")
      (assert (listEmpty? vClean) "a clean ledger yields no violation")
      (assert (one? vStatus "statusKey") "a :status row yields one statusKey violation")
      (assert (one? vDup "duplicateId") "a duplicate id yields one duplicateId violation")
      (assert (one? vBare "bareDate") "an unquoted date yields one bareDate violation")
      (assert (one? vLong "tooLong") "a 3000-char row yields one tooLong violation")
      (assert (one? vBadSt "badSt") "a status outside the enum yields badSt")
      (assert (one? vBadP "badP") "a priority outside p0-p3 yields badP")
      (assert made "fixture tree built")
      (assert (= (listLength reps) 2) "only ledger files are audited, work tier ignored")
      (assert (listContains? lines "(:memAudit :file \".asl/mem/ledger/plan.asn\" :rows 3 :violations 0)") "clean file count line")
      (assert (listContains? lines "(:memAudit :file \".asl/mem/ledger/bad.asn\" :rows 1 :violations 1)") "bad file count line")
      (assert (ok? cleaned) "fixture removed")
      true))
