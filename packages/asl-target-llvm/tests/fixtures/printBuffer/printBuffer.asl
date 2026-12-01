(module printBuffer
  :x [main]
  :i [])

fn ! lines n: Int64 -> Int64
  (fold (fn [(acc Int64) (i Int64)] -> Int64 (do (println (str "line " i)) (+ acc 1))) 0 (range 0 n))

fn ! mix -> Int64
  (do (println "out1") (eprintln "err1") (print "out2 ") (println "end") (eprintln "err2") (print "tail") 0)

fn ! trapped -> Int64
  (do (println "before trap") (print "partial") (trap "E_FIXTURE" "fixture trap"))

fn ! failed -> (Result Int64 String)
  (do (println "before err") (print "partial") (err "fixture err"))

fn ! execed -> Int64
  (do (print "before exec ")
      (match (procExecv (list "/bin/echo" "child") (none))
        ((ok _) 0)
        ((err e) (do (eprintln "exec failed: " e) 3))))

fn ! prompted -> Int64
  (do (print "prompt> ")
      (match (fdRead 0 64)
        ((ok got) (do (println (str "got " (stringTrim got))) 0))
        ((err e) (do (eprintln "read failed: " e) 4))))

fn ! big n: Int64 -> Int64
  (do (print (stringRepeat "x" n)) (println "|") 0)

fn ! main args: (List String) -> (Result Int64 String)
  (let [(mode (optionOr (listHead args) "mix"))
        (n (optionOr (stringToInt64 (optionOr (listGet args 1) "0")) 0))]
    (cond ((= mode "lines") (ok (- (lines n) n)))
          ((= mode "trap") (ok (trapped)))
          ((= mode "err") (failed))
          ((= mode "exec") (ok (execed)))
          ((= mode "prompt") (ok (prompted)))
          ((= mode "big") (ok (big n)))
          (else (ok (mix)))))
