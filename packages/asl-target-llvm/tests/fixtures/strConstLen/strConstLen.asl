(module strConstLen
  :x [main]
  :i [])

fn ! main args: (List String) -> (Result Int64 String)
  (do (println "  %r = call tailcc %Val @prelude$2EarenaRun(%Val %f)")
      (println "  %r = call tailcc %Val @prelude$2ElistAppend(%Val %a, %Val %b)")
      (println "  %r = call tailcc %Val @prelude$2ElistReverse(%Val %a)")
      (ok 0))
