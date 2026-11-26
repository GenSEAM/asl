(module tags
  :x [main fill shade]
  :i [])

enum Shade
  (light level: Int64)
  (dark)

fn fill i: Int64 n: Int64 m: (Map Int64 Int64) -> (Map Int64 Int64)
  (if (= i n) m
    (fill (+ i 1) n (mapSet m (mod (* i 7) 97) i)))

fn shade i: Int64 -> Shade
  (if (= (mod i 3) 0) (dark) (light i))

fn depth s: Shade -> Int64
  (match s
    ((light l) l)
    ((dark) -1))

fn ! main args: (List String) -> (Result Unit String)
  (let [(n (optionOr (stringToInt64 (optionOr (listHead args) "1000")) 1000))
        (m (fill 0 n (mapEmpty)))
        (p (pair (mapGetOr m 3 -1) (mapGetOr m 1000 -2)))]
    (do (println (str (mapSize m) " " (pairFirst p) " " (pairSecond p) " " (depth (shade 4)) " " (depth (shade 3))))
        (println (str p))
        (ok ())))
