(module flat :x [main] :i [])

(enum Shape (:c circle [(r Int64)] "round") (:c square [(s Int64)] "box"))

(schema Body
  (:f pos Int64)
  (:f vel Int64))

fn shapeValue s: Shape -> Int64
  (match s
    ((circle r) r)
    ((square q) (* q 2)))

fn sizeOf xs: (List Int64) -> Int64
  (fold (fn [(a Int64) (x Int64)] -> Int64 (+ a x)) 0 xs)

fn mix i: Int64 n: Int64 acc: Int64 -> Int64
  (if (= i n) acc
    (let [(pair (cons i (cons (mod i 97) (list))))
          (body (Body :pos (mod i 100003) :vel (mod i 13)))
          (shape (if (= (mod i 2) 0) (circle (mod i 29)) (square (mod i 31))))
          (k (mod i 17))
          (f (fn [(x Int64)] -> Int64 (+ x k)))
          (total (f (+ body.pos (+ body.vel (+ (shapeValue shape) (sizeOf pair))))))]
      (mix (+ i 1) n (mod (+ acc total) 1000003))))

fn single i: Int64 -> Int64
  (let [(one (cons i (list)))]
    (+ (sizeOf one) 1))

fn kept i: Int64 -> Int64
  (let [(b (Body :pos i :vel 2))
        (both (list b b))]
    (+ b.pos (+ (sizeOf (map (fn [(x Body)] -> Int64 x.pos) both)) (listLength both))))

fn ! main -> (Result Int64 String)
  (do (println (stringFromInt64 (mix 0 3000 0)))
      (println (stringFromInt64 (+ (single 4) (kept 5))))
      (ok 0))
