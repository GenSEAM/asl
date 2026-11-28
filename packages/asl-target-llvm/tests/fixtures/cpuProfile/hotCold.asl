fn hotLoop i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (hotLoop (+ i 1) n (^ (mod (+ (* x 48271) 11) 2147483647) i)))

fn coldLoop i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (coldLoop (+ i 1) n (^ (mod (+ (* x 48271) 7) 2147483629) i)))

fn hot k: Int64 n: Int64 x: Int64 -> Int64
  (if (= k 0) x (mod (+ (* (hot (- k 1) n (hotLoop 0 n x)) 3) 1) 2147483647))

fn cold k: Int64 n: Int64 x: Int64 -> Int64
  (if (= k 0) x (mod (+ (* (cold (- k 1) n (coldLoop 0 n x)) 5) 2) 2147483629))

fn work n: Int64 -> Int64
  (^ (hot 70 n 1) (cold 30 n 2))

fn main
  (let [(n (argInt args 0 1000))]
    (println (str (work n))))
