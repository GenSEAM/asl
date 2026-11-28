(module asl-utils/takeWhile
  :x [takeWhile]
  :i [])

; (:m :ref PREFIX-SCAN :do "takeWhile walks the list once, keeping items while pred holds and stopping at the first failure; the loop is tail-recursive and accumulates in reverse, so a 100000-element prefix does not grow the stack")

fn twLoop xs: (List T) pred: (fn [T] -> Bool) acc: (List T) -> (List T)
  (match (listHead xs)
    ((none) (listReverse acc))
    ((some v)
      (if (pred v)
        (match (listTail xs)
          ((none) (listReverse (cons v acc)))
          ((some rest) (twLoop rest pred (cons v acc))))
        (listReverse acc))))

fn takeWhile xs: (List T) pred: (fn [T] -> Bool) -> (List T)
  (twLoop xs pred (list))
