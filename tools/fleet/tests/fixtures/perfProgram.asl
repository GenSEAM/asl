(module perfProgram :x [main])

fn build n: Int64 acc: (List Int64) -> (List Int64)
  (if (= n 0) acc (build (- n 1) (cons n acc)))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(xs (build 20000 (list)))]
    (do (println (stringFromInt64 (listLength xs)))
        (ok (if (= (optionOr (listHead args) "") "fail") 3 0))))
