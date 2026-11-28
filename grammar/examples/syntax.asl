(module asl/grammar/examples/syntax
  :x [Shape Point area origin moveBy firstEven safeDiv describe double doubled grade runTests]
  :i [])

; (:m :ref HELP-SYNTAX-TOPIC :do "canonical syntax card: (:help :topic syntax) prints this file whole, so the card cannot drift from the language, and syntaxTopicTest checks and runs it")

(enum Shape (:c circle [(r Int64)] "A circle of radius r") (:c square [(side Int64)] "A square of side length side"))

(schema Point (:f x Int64) (:f y Int64))

fn origin -> Point
  (Point :x 0 :y 0)

fn moveBy p: Point dx: Int64 -> Point
  (with p :x (+ p.x dx))

fn area s: Shape -> Int64
  (match s
    ((circle r) (* 3 (* r r)))
    ((square side) (* side side)))

fn firstEven xs: (List Int64) -> (Option Int64)
  (listHead (filter (fn [x] (= (mod x 2) 0)) xs))

fn safeDiv a: Int64 b: Int64 -> (Result Int64 String)
  (if (= b 0) (err "division by zero") (ok (/ a b)))

fn describe xs: (List Int64) -> String
  (let [(first (optionOr (firstEven xs) -1))
        (half (resultOr (safeDiv first 2) 0))]
    (str "first even " (stringFromInt64 first) ", half " (stringFromInt64 half)))

fn double n: Int64 -> Int64
  (* n 2)

fn doubled xs: (List Int64) -> (List Int64)
  (map (fn [x] (double x)) xs)

fn grade n: Int64 -> String
  (cond
    ((>= n 90) "high")
    ((>= n 50) "mid")
    (else "low"))

fn ! runTests -> Bool
  (do (assert (= (area (circle 2)) 12) "a circle of radius 2 has area 12")
      (assert (= (area (square 3)) 9) "a square of side 3 has area 9")
      (assert (= (moveBy (origin) 4).x 4) "with copies the record and sets x")
      (assert (= (optionOr (firstEven (list 1 3 4)) -1) 4) "firstEven finds 4")
      (assert (none? (firstEven (list 1 3))) "no even number gives none")
      (assert (= (describe (list 1 6)) "first even 6, half 3") "optionOr and resultOr unwrap")
      (refute (ok? (safeDiv 1 0)) "division by zero is an err")
      (assert (= (doubled (list 1 2)) (list 2 4)) "a lambda maps over a list")
      (assert (= (grade 70) "mid") "cond takes the first true branch")
      true)
