(module asl-utils/chunks
  :x [chunks]
  :i [])

; (:m :ref CHUNKS :do "chunks slices a list into consecutive runs of n by index through listSlice, the final run shorter when n does not divide the length; n below 1 gives the empty list; the loop is tail-recursive so a long list does not grow the stack")

fn chLoop xs: (List T) n: Int64 i: Int64 len: Int64 acc: (List (List T)) -> (List (List T))
  (if (>= i len) (listReverse acc)
    (match (listSlice xs i (min (+ i n) len))
      ((none) (listReverse acc))
      ((some c) (chLoop xs n (+ i n) len (cons c acc)))))

fn chunks xs: (List T) n: Int64 -> (List (List T))
  (if (<= n 0) (list) (chLoop xs n 0 (listLength xs) (list)))
