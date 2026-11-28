(module rcFormatLeak
  :x [main]
  :i [])

fn loop i: Int64 n: Int64 acc: Int64 -> Int64
  (if (= i n) acc (do (println (str "line " (stringFromInt64 i))) (loop (+ i 1) n (+ acc i))))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(total (loop 0 1000 0))]
    (do (print "sum" total)
        (println "")
        (eprintln "done" (listLength args))
        (ok 0)))
