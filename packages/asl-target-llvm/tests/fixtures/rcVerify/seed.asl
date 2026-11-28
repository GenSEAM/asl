(module rcVerifySeed
  :x [main]
  :i [])

schema Point
  x: Int64
  y: Int64
  name: String

fn pointAt i: Int64 -> Point
  (Point :x i :y (* i 2) :name (str "p" (stringFromInt64 i)))

fn keep i: Int64 acc: (List Point) -> (List Point)
  (if (= i 0) acc (keep (- i 1) (cons (pointAt i) acc)))

fn weigh ps: (List Point) -> Int64
  (fold (fn [(a Int64) (q Point)] -> Int64 (+ a (stringLength q.name))) 0 ps)

; (:m :ref GCR-RCVERIFY :do "the seed target: p is unique and its one drop in main frees it; the test duplicates or removes that drop, or dups p after keep has built a thousand live Points of p's class, so without the quarantine p's cell is a live Point by then")
fn ! main args: (List String) -> (Result Int64 String)
  (let [(p (pointAt (+ 7 (listLength args))))
        (n (+ p.x (+ p.y (stringLength p.name))))
        (kept (keep 1000 (list)))
        (c (weigh kept))]
    (if (and (= n 23) (= c 3893)) (ok 0) (err (str "wrong: " (stringFromInt64 n) " " (stringFromInt64 c)))))
