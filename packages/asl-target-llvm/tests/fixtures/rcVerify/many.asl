(module rcVerifyMany
  :x [main]
  :i [])

schema Cell
  k: Int64
  tag: Int64

; (:m :ref RCVERIFY-HISTOGRAM :do "thirty alloc sites, site N allocating N cells, so with every drop removed the histogram has more than 20 sites with distinct counts to rank and cut")
fn c1 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c1 (- n 1) (cons (Cell :k n :tag 1) acc)))

fn c2 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c2 (- n 1) (cons (Cell :k n :tag 2) acc)))

fn c3 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c3 (- n 1) (cons (Cell :k n :tag 3) acc)))

fn c4 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c4 (- n 1) (cons (Cell :k n :tag 4) acc)))

fn c5 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c5 (- n 1) (cons (Cell :k n :tag 5) acc)))

fn c6 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c6 (- n 1) (cons (Cell :k n :tag 6) acc)))

fn c7 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c7 (- n 1) (cons (Cell :k n :tag 7) acc)))

fn c8 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c8 (- n 1) (cons (Cell :k n :tag 8) acc)))

fn c9 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c9 (- n 1) (cons (Cell :k n :tag 9) acc)))

fn c10 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c10 (- n 1) (cons (Cell :k n :tag 10) acc)))

fn c11 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c11 (- n 1) (cons (Cell :k n :tag 11) acc)))

fn c12 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c12 (- n 1) (cons (Cell :k n :tag 12) acc)))

fn c13 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c13 (- n 1) (cons (Cell :k n :tag 13) acc)))

fn c14 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c14 (- n 1) (cons (Cell :k n :tag 14) acc)))

fn c15 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c15 (- n 1) (cons (Cell :k n :tag 15) acc)))

fn c16 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c16 (- n 1) (cons (Cell :k n :tag 16) acc)))

fn c17 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c17 (- n 1) (cons (Cell :k n :tag 17) acc)))

fn c18 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c18 (- n 1) (cons (Cell :k n :tag 18) acc)))

fn c19 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c19 (- n 1) (cons (Cell :k n :tag 19) acc)))

fn c20 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c20 (- n 1) (cons (Cell :k n :tag 20) acc)))

fn c21 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c21 (- n 1) (cons (Cell :k n :tag 21) acc)))

fn c22 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c22 (- n 1) (cons (Cell :k n :tag 22) acc)))

fn c23 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c23 (- n 1) (cons (Cell :k n :tag 23) acc)))

fn c24 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c24 (- n 1) (cons (Cell :k n :tag 24) acc)))

fn c25 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c25 (- n 1) (cons (Cell :k n :tag 25) acc)))

fn c26 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c26 (- n 1) (cons (Cell :k n :tag 26) acc)))

fn c27 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c27 (- n 1) (cons (Cell :k n :tag 27) acc)))

fn c28 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c28 (- n 1) (cons (Cell :k n :tag 28) acc)))

fn c29 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c29 (- n 1) (cons (Cell :k n :tag 29) acc)))

fn c30 n: Int64 acc: (List Cell) -> (List Cell)
  (if (= n 0) acc (c30 (- n 1) (cons (Cell :k n :tag 30) acc)))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(total (fold (fn [(a Int64) (b Int64)] -> Int64 (+ a b)) (listLength args) (list (listLength (c1 1 (list))) (listLength (c2 2 (list))) (listLength (c3 3 (list))) (listLength (c4 4 (list))) (listLength (c5 5 (list))) (listLength (c6 6 (list))) (listLength (c7 7 (list))) (listLength (c8 8 (list))) (listLength (c9 9 (list))) (listLength (c10 10 (list))) (listLength (c11 11 (list))) (listLength (c12 12 (list))) (listLength (c13 13 (list))) (listLength (c14 14 (list))) (listLength (c15 15 (list))) (listLength (c16 16 (list))) (listLength (c17 17 (list))) (listLength (c18 18 (list))) (listLength (c19 19 (list))) (listLength (c20 20 (list))) (listLength (c21 21 (list))) (listLength (c22 22 (list))) (listLength (c23 23 (list))) (listLength (c24 24 (list))) (listLength (c25 25 (list))) (listLength (c26 26 (list))) (listLength (c27 27 (list))) (listLength (c28 28 (list))) (listLength (c29 29 (list))) (listLength (c30 30 (list))))))]
    (if (= total 465) (ok 0) (err (str "wrong: " (stringFromInt64 total)))))
