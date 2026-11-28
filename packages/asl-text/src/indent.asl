(module asl-text/indent
  :x [indent]
  :i [])

fn indent s: String n: Int64 -> String
  (if (< n 1) s
    (let [(pad (stringRepeat " " n))
          (lines (stringSplit s "\n"))]
      (stringJoin
        (map (fn [line] (if (stringEmpty? line) line (str pad line))) lines)
        "\n")))
