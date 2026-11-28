(module asl-utils/frequencies
  :x [frequencies]
  :i [])

fn frequencies xs: (List String) -> (List (Pair String Int64))
  (let [(counts (fold (fn [(m (Map String Int64)) (x String)] -> (Map String Int64)
                        (mapSet m x (+ 1 (optionOr (mapGet m x) 0))))
                      (mapEmpty) xs))
        (order (fold (fn [(acc (List String)) (x String)] -> (List String)
                       (if (listContains? acc x) acc (cons x acc)))
                     (list) xs))]
    (map (fn [(k String)] -> (Pair String Int64)
           (pair k (optionOr (mapGet counts k) 0)))
         (listReverse order)))
