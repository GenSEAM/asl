(module rcLoopEmit
  :x [main]
  :i [])

fn lineOf i: Int64 -> String
  (str "row " i " of the loop\n")

; (:m :do "the hexyl rows shape: a let-bound line printed in a do, then a tail call whose argument keeps the line only when not emitting")
fn rows i: Int64 n: Int64 emit: Bool acc: String -> String
  (if (>= i n) acc
    (let [(line (lineOf i))]
      (do (if emit (print line) ())
          (rows (+ i 1) n emit (if emit acc (str acc line))))))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(n (optionOr (stringToInt64 (argStr args 0 "1000")) 1000))
        (out (rows 0 n (> n 0) ""))]
    (do (print out)
        (ok 0)))
