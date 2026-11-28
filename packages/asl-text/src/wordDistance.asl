(module asl-text/wordDistance :x [wordDistance] :i [])

fn initialRow bs: (List String) -> (List Int64)
  (cons 0 (map (fn [p] (+ (pairFirst p) 1)) (enumerate bs)))

fn min3 a: Int64 b: Int64 c: Int64 -> Int64
  (let [(m (if (<= a b) a b))]
    (if (<= m c) m c))

fn nextRow aItem: String bs: (List String) prevRow: (List Int64) rowIdx: Int64 -> (List Int64)
  (let [(init (pair rowIdx (pair prevRow (cons rowIdx (list)))))]
    (let [(final (fold (fn [st p]
                         (let [(prevLeft (pairFirst st))
                               (prevTail (pairFirst (pairSecond st)))
                               (accRev (pairSecond (pairSecond st)))
                               (pDiag (optionOr (listHead prevTail) 0))
                               (pUp (optionOr (listHead (optionOr (listTail prevTail) (list))) 0))
                               (bItem (pairSecond p))
                               (cost (if (= aItem bItem) 0 1))
                               (curr (min3 (+ prevLeft 1) (+ pUp 1) (+ pDiag cost)))]
                           (pair curr (pair (optionOr (listTail prevTail) (list)) (cons curr accRev)))))
                       init
                       (enumerate bs)))]
      (listReverse (pairSecond (pairSecond final)))))

fn wordDistance a: (List String) b: (List String) -> Int64
  (let [(r0 (initialRow b))]
    (let [(finalRow (fold (fn [row p] (nextRow (pairSecond p) b row (+ (pairFirst p) 1))) r0 (enumerate a)))]
      (optionOr (listLast finalRow) 0)))
