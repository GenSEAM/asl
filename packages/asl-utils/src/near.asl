(module asl-utils/near
  :x [nearestIndex nearest nearestWithin?]
  :i [])

fn dist a: Int64 b: Int64 -> Int64
  (if (< a b) (- b a) (- a b))

fn nearestIdx xs: (List Int64) x: Int64 i: Int64 best: Int64 bestD: Int64 -> Int64
  (match (listHead xs)
    ((none) best)
    ((some v)
      (let [(d (dist v x))]
        (if (or (= best -1) (< d bestD))
          (nearestIdx (optionOr (listTail xs) (list)) x (+ i 1) i d)
          (nearestIdx (optionOr (listTail xs) (list)) x (+ i 1) best bestD)))))

fn nearestIndex xs: (List Int64) x: Int64 -> Int64
  (nearestIdx xs x 0 -1 0)

fn nearestVal xs: (List Int64) x: Int64 best: Int64 bestD: Int64 -> (Option Int64)
  (match (listHead xs)
    ((none) (if (= bestD -1) (none) (some best)))
    ((some v)
      (let [(d (dist v x))]
        (if (or (= bestD -1) (< d bestD))
          (nearestVal (optionOr (listTail xs) (list)) x v d)
          (nearestVal (optionOr (listTail xs) (list)) x best bestD)))))

fn nearest xs: (List Int64) x: Int64 -> (Option Int64)
  (nearestVal xs x 0 -1)

fn nearestWithin? xs: (List Int64) x: Int64 tol: Int64 -> Bool
  (match (nearest xs x)
    ((none) false)
    ((some v) (<= (dist v x) tol)))
