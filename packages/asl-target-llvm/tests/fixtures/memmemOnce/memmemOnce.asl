(module memmemOnce
  :x [main]
  :i [])

fn ! main args: (List String) -> (Result Int64 String)
  (let [(text (stringJoin (list "ab" "cd" "ef") ","))
        (parts (stringSplit text ","))]
    (do (println (str (listLength parts) " " (stringContains? text "cd") " " (stringContains? text "zz")))
        (ok 0)))
