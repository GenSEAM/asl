(module asl-utils/words
  :x [words unwords stringWords]
  :i [])

; (:m :do "words splits text on runs of whitespace (space, tab, newline, carriage return), dropping empty fields; unwords joins a list of words with a single space; stringWords is the same split built on stringReplace and stringSplit")
fn isSpace c: String -> Bool
  (or (= c " ") (= c "\t") (= c "\n") (= c "\r"))

fn wsLoop chars: (List String) cur: (List String) acc: (List String) -> (List String)
  (match (listHead chars)
    ((none) (listReverse (if (listEmpty? cur) acc (cons (stringJoin (listReverse cur) "") acc))))
    ((some c)
      (if (isSpace c)
        (wsLoop (optionOr (listTail chars) (list)) (list) (if (listEmpty? cur) acc (cons (stringJoin (listReverse cur) "") acc)))
        (wsLoop (optionOr (listTail chars) (list)) (cons c cur) acc))))

fn words text: String -> (List String)
  (wsLoop (stringChars text) (list) (list))

fn unwords ws: (List String) -> String
  (stringJoin ws " ")

fn swLoop ws: (List String) acc: (List String) -> (List String)
  (match (listHead ws)
    ((none) (listReverse acc))
    ((some w)
      (if (stringEmpty? w)
        (swLoop (optionOr (listTail ws) (list)) acc)
        (swLoop (optionOr (listTail ws) (list)) (cons w acc)))))

fn stringWords text: String -> (List String)
  (swLoop (stringSplit (stringReplace (stringReplace (stringReplace text "\t" " ") "\n" " ") "\r" " ") " ") (list))
