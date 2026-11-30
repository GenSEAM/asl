(module asl/bench/tests/startupCostTest
  :x [runTests]
  :i [(asl/bench/startupCost :a sc)])

fn runTests -> Bool
  (let [(rep (sc/fixtureRows))
        (rows rep.rows)
        (totals rep.totals)
        (evalNames (list "shim" "hostExec" "prelude" "checkCache" "compile" "eval" "exit"))
        (suiteNames (list "shim" "hostExec" "prelude" "checkCache" "compile" "run" "exit"))
        (lockText (resultOr (fileReadString "asl/bench/startupCost.lock.asn") ""))]
    (do
      (assert (> (listLength rows) 0) "bench fixture prints phase rows")
      (assert (listAll? (fn [(n Str)] (sc/hasPhase? rows "evalCold" n)) evalNames) "evalCold prints every phase")
      (assert (listAll? (fn [(n Str)] (sc/hasPhase? rows "evalWarm" n)) evalNames) "evalWarm prints every phase")
      (assert (listAll? (fn [(n Str)] (sc/hasPhase? rows "suiteWarm" n)) suiteNames) "suiteWarm prints every phase")
      (assert (sc/hasTotal? totals "evalCold") "evalCold prints a total")
      (assert (sc/hasTotal? totals "evalWarm") "evalWarm prints a total")
      (assert (sc/hasTotal? totals "suiteWarm") "suiteWarm prints a total")
      (assert (not (stringEmpty? lockText)) "lock file exists")
      (assert (listAll? (fn [(n Str)] (stringContains? lockText (stringConcat ":name \"" (stringConcat n "\"")))) (list "shim" "hostExec" "prelude" "checkCache" "compile" "eval" "run" "exit")) "lock holds every phase")
      (assert (stringContains? lockText ":evalMs 100") "lock holds the eval target")
      (assert (stringContains? lockText ":suiteMs 300") "lock holds the suite target")
      (assert (stringContains? lockText ":adopted 2026-11-29") "lock holds the adoption date")
      true))
