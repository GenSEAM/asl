(module asl-know/layerLogTest
  :x [runTests]
  :i [(asl-know/layerLog :a ll)])

fn journal h: String cards: String -> String
  (str "(:session :id \"x\" :task \"t\")\n(:turn 1 :sent \"Task: abcdefghij\")\n(:usage :in 1000 :cached 700 :out 5 :model \"m\")\n"
       "(:turn 1 :prefixHash \"" h "\" :attractors (" cards "))\n(:turn 2 :sent \"more\")\n(:usage :in 1200 :cached 900 :out 5 :model \"m\")\n"
       "(:turn 2 :prefixHash \"" h "\" :attractors ())\n")

fn ! runTests -> Bool
  (let [(a (journal "111" "rawWrite stepOnly"))
        (b (journal "222" ""))
        (mixed (str (journal "111" "") "(:turn 3 :prefixHash \"999\" :attractors ())\n"))
        (none "(:turn 1 :sent \"Task: abcdefghij\")\n(:usage :in 1000 :cached 700 :out 5 :model \"m\")\n")
        (ra (ll/runRow "a" a))
        (rm (ll/runRow "m" mixed))
        (rn (ll/runRow "n" none))]
    (do
      (assert (= (ll/hashesOf a) (list "111" "111")) "every prefixHash row of a run is read")
      (assert (= (ll/cardsOf a) (list "rawWrite" "stepOnly")) "turn-card ids are listed once in order")
      (assert (stringContains? ra " :stable true ") "a run whose hashes agree is stable")
      (assert (stringContains? rm " :stable false ") "a run whose hash changes mid-run is unstable")
      (assert (stringContains? rn " :stable none ") "a run without prefixHash rows is stable none, not true")
      (assert (stringContains? ra " :turns 2 :in1 1000 :cached1 700 :sentBytes 16 :sysTokEst 995 ") "turn-1 tokens, task bytes and the L0 estimate are exact")
      (assert (= (optionOr (ll/intAfter "(:usage :in 42 :cached 7)" ":cached") -1) 7) "intAfter reads the integer after a key")
      (assert (= (optionOr (ll/intAfter "(:usage :in x)" ":in") -1) -1) "intAfter on a non-number is none")
      (let [(s (ll/summaryRow (list ra rn) (ll/distinct (list "111" "111" "222"))))]
        (do
          (assert (stringContains? s " :prefixStable false)") "two distinct hashes across runs are not stable")
          (assert (stringContains? s " :runs 2 :withSysEst 2 ") "summary counts runs")
          true))))
