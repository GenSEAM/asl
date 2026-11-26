(module rcStrFronts
  :x [main]
  :i [])

fn partAt i: Int64 -> String
  (str "ab" i)

fn foldJoin xs: (List String) sep: String -> String
  (match (listHead xs)
    ((none) "")
    ((some h) (fold (fn [(acc String) (x String)] -> String (stringConcat (stringConcat acc sep) x)) h (optionOr (listTail xs) (list)))))

fn churn i: Int64 n: Int64 ps: (List String) acc: Int64 -> Int64
  (if (>= i n) acc
    (let [(j (stringJoin ps ";"))
          (back (stringSplit j ";"))
          (r (stringReplace j ";" "--"))]
      (churn (+ i 1) n ps (+ acc (+ (stringLength j) (+ (listLength back) (stringLength r)))))))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(ps (map partAt (range 0 1000)))
        (ref (foldJoin ps ","))
        (refEmpty (foldJoin ps ""))]
    (do (println (str (= (stringJoin ps ",") ref) " " (= (stringJoin ps "") refEmpty)
                      " " (= (stringJoin (list "é" "ü" "ß") "→") "é→ü→ß")
                      " " (= (stringJoin (list "" "x" "" "") "|") "|x||")
                      " " (= (stringJoin (list "a") ",") "a") " " (= (stringJoin (list) ",") "")))
        (println (str (= (stringSplit ref ",") ps)
                      " " (listLength (stringSplit ",a,,b," ","))
                      " " (= (stringSplit "abc" ",") (list "abc"))
                      " " (= (stringSplit "a;;b;;;c" ";;") (list "a" "b" ";c"))
                      " " (= (stringSplit "" ",") (list ""))
                      " " (= (stringReplace "a.b.c" "." "::") "a::b::c")
                      " " (= (stringReplace ref "," "") refEmpty)))
        (println (str (= (stringSplit ",a,,b," ",") (list "" "a" "" "b" "")) " " (= (stringSplit "x→y→→z" "→") (list "x" "y" "" "z")) " " (= (stringSplit "ab" "abc") (list "ab")) " " (= (stringJoin (list "x") "→→") "x") " " (= (stringSplit "," ",") (list "" "")) " " (= (stringJoin (list "" "") ",") ",") " " (= (stringJoin (list "é") "-") "é") " " (= (stringSplit "x→" "→") (list "x" ""))))
        (println (str (stringLength ref) " " (stringLength refEmpty) " " (churn 0 200 ps 0)))
        (ok 0)))
