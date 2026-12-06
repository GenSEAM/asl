(module asl-utils/distinct
  :x [distinctBy distinctStrings]
  :i [])

fn dbLoop xs: (List T) key: (fn [T] -> K) seen: (List K) acc: (List T) -> (List T)
  (match (listHead xs)
    ((none) (listReverse acc))
    ((some v)
      (let [(k (key v))]
        (if (listContains? seen k)
          (dbLoop (optionOr (listTail xs) (list)) key seen acc)
          (dbLoop (optionOr (listTail xs) (list)) key (cons k seen) (cons v acc))))))

fn distinctBy xs: (List T) key: (fn [T] -> K) -> (List T)
  (dbLoop xs key (list) (list))

fn distinctStrings xs: (List String) -> (List String)
  (distinctBy xs (fn [(s String)] -> String s))
