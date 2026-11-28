(module asl-utils/partition
  :x [partition]
  :i [])

; (:m :ref PARTITION :do "partition walks the list once, consing each item onto the matching accumulator, then reverses both so each side keeps input order; the loop is tail-recursive so a 100000-element list does not grow the stack")

fn partLoop xs: (List T) pred: (fn [T] -> Bool) yes: (List T) no: (List T) -> (Pair (List T) (List T))
  (if (listEmpty? xs)
    (pair (listReverse yes) (listReverse no))
    (let [h (match (listHead xs) ((some v) v))
          t (match (listTail xs) ((some v) v))]
      (if (pred h)
        (partLoop t pred (cons h yes) no)
        (partLoop t pred yes (cons h no)))))

fn partition xs: (List T) pred: (fn [T] -> Bool) -> (Pair (List T) (List T))
  (partLoop xs pred (list) (list))
