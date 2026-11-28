(module rcVerifyClean
  :x [main]
  :i [])

schema Point
  x: Int64
  y: Int64
  name: String

fn build i: Int64 n: Int64 acc: (List Int64) -> (List Int64)
  (if (= i n) acc (build (+ i 1) n (cons i acc)))

fn pointAt i: Int64 -> Point
  (Point :x i :y (* i 2) :name (str "p" (stringFromInt64 i)))

fn total ps: (List Point) -> Int64
  (fold (fn [(a Int64) (p Point)] -> Int64 (+ a (+ p.x p.y))) 0 ps)

fn moved p: Point -> Point
  (Point :x (+ p.x 1) :y p.y :name p.name)

fn tally xs: (List Int64) -> (Map String Int64)
  (fold (fn [(m (Map String Int64)) (x Int64)] -> (Map String Int64) (let [(k (str "k" (stringFromInt64 (mod x 7))))] (mapSet m k (+ (optionOr (mapGet m k) 0) 1)))) (mapEmpty) xs)

; (:m :ref GCR-RCVERIFY :do "a clean program for the verify build: lists, records rebuilt in place, closures, strings and a map, checked by value so the verdict is the exit code; println is avoided since its formatted text is never dropped (asl_rt_format_write borrows it)")
fn ! main args: (List String) -> (Result Int64 String)
  (let [(xs (build 0 1000 (list)))
        (ps (map moved (map pointAt xs)))
        (names (stringJoin (map (fn [(p Point)] -> String p.name) (listTake ps 3)) ","))
        (counts (tally xs))
        (sum (+ (listLength xs) (total ps)))]
    (if (and (= sum 1500500) (and (= names "p999,p998,p997") (= (optionOr (mapGet counts "k3") 0) 143)))
      (ok 0)
      (err (str "wrong: " (stringFromInt64 sum) " " names))))
