(module rcPairSlice
  :x [main]
  :i [])

fn digits -> String
  "0123456789abcdef"

; (:m :do "two-byte slices through the defaulted front (sliceOr) and the Option front (strrt.slice), compared with a literal and sliced again")
fn walk i: Int64 n: Int64 acc: Int64 -> Int64
  (if (>= i n) acc
    (let [(a (optionOr (stringSlice (digits) (mod i 15) (+ (mod i 15) 2)) ""))
          (b (match (stringSlice (digits) (mod (+ i 3) 15) (+ (mod (+ i 3) 15) 2)) ((some p) p) ((none) "")))]
      (walk (+ i 1) n (+ acc (+ (+ (charCode (optionOr (stringSlice a 1 2) "")) (* 7 (charCode (optionOr (stringSlice b 0 1) "")))) (if (= a "ab") 1000 0))))))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(n (optionOr (stringToInt64 (argStr args 0 "1000")) 1000))]
    (do (println (walk 0 n 0))
        (ok 0)))
