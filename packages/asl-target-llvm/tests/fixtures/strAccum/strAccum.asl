(module strAccum
  :x [main]
  :i [])

fn digit i: Int64 -> String
  (stringFromInt64 (mod i 10))

fn grow acc: String i: Int64 n: Int64 -> String
  (if (= i n) acc (grow (str acc (digit i)) (+ i 1) n))

fn growMany acc: String i: Int64 n: Int64 -> String
  (if (= i n) acc (growMany (str acc "<" (digit i) ">") (+ i 1) n))

fn checksum s: String i: Int64 n: Int64 h: Int64 -> Int64
  (if (>= i n) h (checksum s (+ i 997) n (mod (+ (* h 31) (stringLength (optionOr (stringSlice s i (+ i 1)) ""))) 1000003)))

fn tail s: String k: Int64 -> String
  (optionOr (stringSlice s (- (stringLength s) k) (stringLength s)) "?")

fn shared base: String -> String
  (let [(a (str base "x"))
        (b (str base "y"))]
    (str base "|" a "|" b))

fn keepBoth g: String -> String
  (let [(h (str g "!"))]
    (str (stringLength g) " " (stringLength h) " " (tail g 3) " " (tail h 3)))

fn inList g: String -> String
  (let [(xs (list g))
        (h (str g "+"))]
    (str (stringLength (optionOr (listHead xs) "")) " " (tail h 2)))

fn mixed acc: String -> String
  (str acc 42 " " true " " 1.5)

fn self acc: String -> String
  (str acc acc)

fn folded n: Int64 -> String
  (fold (fn [(a String) (x Int64)] -> String (str a (digit x))) "" (range 0 n))

fn foldedInt n: Int64 -> String
  (fold (fn [(a String) (x Int64)] -> String (str a x)) "" (range 0 n))

fn report -> (List String)
  (let [(g (grow "" 0 100))
        (m (mapSet (mapEmpty) g 7))
        (literal "0123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789")]
    (list (shared "base")
          (keepBoth (grow "s" 0 40))
          (inList (grow "" 0 30))
          (mixed (grow "" 0 3))
          (str 5 "a" (grow "" 0 2))
          (self (grow "" 0 4))
          (growMany "" 0 4)
          (str (= g literal) " " (optionOr (mapGet m literal) -1) " " (stringLength g))
          (str (stringLength (folded 1000)) " " (tail (folded 1000) 4))
          (str (stringLength (foldedInt 100)) " " (tail (foldedInt 100) 4))
          (str (stringLength (grow "" 0 0)) "." (str (grow "" 0 0) "") "." (str "" ""))
          (str (str "lit" "x") " " (str "lit" "y") " " (grow "lit" 0 3) " " (grow "lit" 0 3) " " "lit")))

fn ! check -> Int64
  (do (println (stringJoin (report) "\n"))
      0)

fn rounds k: Int64 total: Int64 -> Int64
  (if (<= k 0) total (rounds (- k 1) (+ total (stringLength (stringJoin (report) "\n")))))

fn ! repeat n: Int64 -> Int64
  (do (println (str (rounds n 0)))
      0)

fn ! accum n: Int64 -> Int64
  (let [(s (grow "" 0 n))]
    (do (println (str (stringLength s) " " (checksum s 0 (stringLength s) 0)))
        0))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(mode (optionOr (listHead args) "check"))
        (n (optionOr (stringToInt64 (optionOr (listGet args 1) "0")) 0))]
    (ok (cond ((= mode "accum") (accum n)) ((= mode "repeat") (repeat n)) (else (check)))))
