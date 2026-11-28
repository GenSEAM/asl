(module asl-utils/dropWhile
  :x [dropWhile]
  :i [])

; (:m :ref DROP-WHILE :do "dropWhile walks the list once, discarding items while pred holds and returns the rest unchanged")

fn dropWhile xs: (List T) pred: (fn [T] -> Bool) -> (List T)
  (match (listHead xs)
    ((some h) (if (pred h)
                (dropWhile (optionOr (listTail xs) (list)) pred)
                xs))
    ((none) xs))
