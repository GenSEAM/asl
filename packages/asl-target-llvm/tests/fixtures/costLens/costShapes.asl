(module costShapes :x [main] :i [])

schema Point
  x: Int64
  y: Int64

fn makePoint a: Int64 -> Point
  (Point :x a :y (+ a 1))

fn applyTwice f: (fn [Int64] -> Int64) a: Int64 -> Int64
  (+ (f a) 1)

fn depth n: Int64 -> Int64
  (if (<= n 0) 0 (+ 1 (depth (- n 1))))

fn grow xs: (List Int64) -> (List Int64)
  (fold (fn [(acc (List Int64)) (x Int64)] -> (List Int64) (listAppend acc (list x))) (list) xs)

fn twice xs: (List Int64) -> (List (List Int64))
  (list xs xs)

fn second xs: (List Int64) -> Int64
  (optionOr (listGet xs 1) 0)

fn ! main -> (Result Int64 String)
  (let [(p (makePoint 3))
        (a (+ (listLength (twice (list 1))) (second (list 4 5))))
        (b (+ p.y (applyTwice (fn [(v Int64)] -> Int64 (* v 2)) 4)))
        (c (+ (depth 5) (listLength (grow (list 1 2 3)))))]
    (ok (+ a (+ b c))))
