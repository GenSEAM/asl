(module strEq
  :x [main]
  :i [])

; (:m :ref TYPED-STR-EQ :do "the shape the checker and lowering run on every call they resolve: a name compared with a chain of String literals until one matches, so most compares fail on the length or the first bytes")
fn classify name: String -> Int64
  (cond
        ((= name "mapSet") 1)
        ((= name "mapGet") 2)
        ((= name "mapHas?") 3)
        ((= name "listHead") 4)
        ((= name "listTail") 5)
        ((= name "cons") 6)
        ((= name "stringLength") 7)
        ((= name "stringSlice") 8)
        ((= name "str") 9)
        ((= name "println") 10)
        ((= name "fold") 11)
        ((= name "filter") 12)
        ((= name "map") 13)
        ((= name "range") 14)
        ((= name "pair") 15)
        ((= name "pairFirst") 16)
        ((= name "pairSecond") 17)
        ((= name "some") 18)
        ((= name "none") 19)
        ((= name "ok") 20)
        ((= name "err") 21)
        ((= name "optionOr") 22)
        ((= name "resultOr") 23)
        ((= name "stringJoin") 24)
        ((= name "stringSplit") 25)
        ((= name "stringContains?") 26)
        ((= name "listAppend") 27)
        ((= name "listLength") 28)
        ((= name "listReverse") 29)
        ((= name "mapKeys") 30)
        ((= name "mapValues") 31)
        ((= name "hashMapGet") 32)
        ((= name "hashMapSet") 33)
        ((= name "bytesGet") 34)
        ((= name "bytesSet") 35)
        ((= name "fileReadString") 36)
        ((= name "fileWrite") 37)
        ((= name "envGet") 38)
        ((= name "procSelf") 39)
        ((= name "monotonicNs") 40)
        (else 0))

fn names -> (List String)
  (list "mapSet" "mapGet" "mapHas?" "listHead" "listTail" "cons" "stringLength" "stringSlice" "str" "println" "fold" "filter" "map" "range" "pair" "pairFirst" "pairSecond" "some" "none" "ok" "err" "optionOr" "resultOr" "stringJoin" "stringSplit" "stringContains?" "listAppend" "listLength" "listReverse" "mapKeys" "mapValues" "hashMapGet" "hashMapSet" "bytesGet" "bytesSet" "fileReadString" "fileWrite" "envGet" "procSelf" "monotonicNs" "unknownName" "x" "mapSetX")

fn ! sweep i: Int64 n: Int64 ns: (List String) acc: Int64 -> Int64
  (if (= i n) acc
    (sweep (+ i 1) n ns (fold (fn [(a Int64) (s String)] -> Int64 (+ a (classify s))) acc ns)))

fn ! pairs -> Int64
  (let [(xs (list "a" "ab" "abc" "" "abc" "abd" "abcd"))
        (ys (map (fn [(s String)] -> String (str s "")) xs))]
    (fold (fn [(acc Int64) (x String)] -> Int64 (fold (fn [(a Int64) (y String)] -> Int64 (+ (* a 2) (if (= x y) 1 0))) acc ys)) 0 xs))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(mode (optionOr (listHead args) "check"))
        (n (optionOr (stringToInt64 (optionOr (listGet args 1) "0")) 0))]
    (cond ((= mode "sweep") (do (println (sweep 0 n (names) 0)) (ok 0)))
          (else (do (println (str (pairs) " " (if (= "same" (str "sa" "me")) "eq" "ne") " " (if (!= "a" "b") "ne" "eq") " " (sweep 0 1 (names) 0))) (ok 0)))))
