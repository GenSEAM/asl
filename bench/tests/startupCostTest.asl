(module asl/bench/tests/startupCostTest
  :x [runTests live]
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
      (assert (listAll? (fn [(n Str)] (> (sc/lockInstr lockText n) 0)) (sc/instrNames)) "lock holds a positive instruction count for every instrRow")
      (assert (> (sc/lockBandPct lockText) 0) "lock declares the regression band in percent")
      (assert (listAll? (fn [(n Str)] (stringContains? lockText (str "(:instrRow :name \"" n "\" :instr"))) (sc/instrNames)) "instrRow rows carry the :name :instr prefix the parser reads")
      (assert (stringContains? lockText ":method \"/usr/bin/time -l") "lock states the instruction-count method")
      (assert (not (sc/overBand 115 100 15)) "a value at the band edge passes")
      (assert (sc/overBand 116 100 15) "a value past the band fails")
      (assert (sc/overBand -1 100 15) "an unavailable counter fails, never reads as zero")
      (assert (= (listLength (sc/violations (map (fn [(n Str)] (sc/InstrRow :name n :instr (sc/lockInstr lockText n))) (sc/instrNames)) lockText)) 0) "rows equal to the lock violate nothing")
      (assert (= (sc/violations (list (sc/InstrRow :name "warmBuild" :instr (* 2 (sc/lockInstr lockText "warmBuild")))) lockText) (list "warmBuild")) "mutant: a doubled warmBuild row is reported")
      (live lockText)))

fn live lockText: Str -> Bool
  (if (sc/isDarwin?)
    (let [(bad (sc/violations (sc/measureLiveRows) lockText))]
      (do
        (assert (= (listLength bad) 0) (str "live instruction counts within the lock band, over: " (stringJoin bad " ")))
        true))
    (do (println "(:skip :live instr :why \"no /usr/bin/time -l instructions retired off Darwin\")") true))
