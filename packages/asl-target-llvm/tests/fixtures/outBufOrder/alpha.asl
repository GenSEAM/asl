(module outBufOrder/alpha
  :x [markA markA2]
  :i [])

fn markA -> Bool
  (do (println "A1") true)

fn markA2 -> Bool
  (do (println "A2") true)
