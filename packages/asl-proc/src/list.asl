(module asl-proc/list
  :x [listPids! descendantPids!]
  :i [])

fn numericName? name: String -> Bool
  (and (not (stringEmpty? name))
       (listAll? (fn [(c String)] -> Bool (and (>= (charCode c) 48) (<= (charCode c) 57))) (stringChars name)))

fn ! listPids! -> (Result (List Int64) String)
  (match (dirList "/proc")
    ((err e) (err e))
    ((ok names)
      (ok (fold (fn [(acc (List Int64)) (n String)] -> (List Int64)
                  (if (numericName? n)
                    (match (stringToInt64 n)
                      ((some p) (cons p acc))
                      ((none) acc))
                    acc))
                (list) names))))

fn ! ppidOf! pid: Int64 -> (Result (Option Int64) String)
  (match (fileReadString (str "/proc/" (stringFromInt64 pid) "/stat"))
    ((err _) (ok (none)))
    ((ok s)
      (let [(parts (stringSplit s ")"))
            (tail (optionOr (listLast parts) ""))
            (toks (filter (fn [(t String)] -> Bool (not (stringEmpty? t))) (stringSplit (stringTrim tail) " ")))]
        (match (listGet toks 1)
          ((some p) (match (stringToInt64 p)
                      ((some v) (ok (some v)))
                      ((none) (ok (none)))))
          ((none) (ok (none)))))))

fn childrenOf parent: Int64 pairs: (List (Pair Int64 Int64)) -> (List Int64)
  (fold (fn [(acc (List Int64)) (pr (Pair Int64 Int64))] -> (List Int64)
          (if (= (pairSecond pr) parent) (cons (pairFirst pr) acc) acc))
        (list) pairs)

fn collectDescendants root: Int64 pairs: (List (Pair Int64 Int64)) -> (List Int64)
  (let [(kids (childrenOf root pairs))]
    (fold (fn [(acc (List Int64)) (k Int64)] -> (List Int64)
            (listAppend acc (cons k (collectDescendants k pairs))))
          (list) kids))

fn ! descendantPids! root: Int64 -> (Result (List Int64) String)
  (match (listPids!)
    ((err e) (err e))
    ((ok pids)
      (let [(pairs (fold (fn [(acc (List (Pair Int64 Int64))) (p Int64)] -> (List (Pair Int64 Int64))
                           (match (ppidOf! p)
                             ((ok (some pp)) (cons (pair p pp) acc))
                             (_ acc)))
                         (list) pids))]
        (ok (collectDescendants root pairs)))))
