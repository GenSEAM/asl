(module asl-utils/tests/strBufTest
  :x [runTests]
  :i [(asl-utils/strBuf :a sb)])

fn appendChars b: sb/StrBuf n: Int64 i: Int64 -> sb/StrBuf
  (if (>= i n) b
    (appendChars (sb/appendChar b "x") n (+ i 1)))

fn concatChars s: String n: Int64 i: Int64 -> String
  (if (>= i n) s
    (concatChars (stringConcat s "x") n (+ i 1)))

fn testEmpty -> Bool
  (do (assert (= (sb/finish (sb/newBuf)) "") "empty buffer finishes empty")
      true)

fn testOrder -> Bool
  (let [(b (sb/append (sb/appendChar (sb/append (sb/newBuf) "ab") "c") "de"))]
    (do (assert (= (sb/finish b) "abcde") "append and appendChar keep insertion order")
        (assert (= (sb/finish b) (sb/finish b)) "finish is repeatable and does not consume the buffer")
        true))

fn testMillion -> Bool
  (let [(b (appendChars (sb/newBuf) 1000000 0))
        (s (sb/finish b))]
    (do (assert (= (stringLength s) 1000000) "1M appends give 1M chars")
        (assert (= (optionOr (stringSlice s 0 1) "") "x") "first char is x")
        (assert (= (optionOr (stringSlice s 999999 1000000) "") "x") "last char is x")
        true))

fn testLinear -> Bool
  (let [(n 20000)
        (t0 (monotonicNs))
        (b (appendChars (sb/newBuf) n 0))
        (t1 (monotonicNs))
        (s (concatChars "" n 0))
        (t2 (monotonicNs))
        (bufNs (- t1 t0))
        (catNs (- t2 t1))]
    (do (assert (= (stringLength (sb/finish b)) n) "buffer holds n chars")
        (assert (= (stringLength s) n) "concat loop holds n chars")
        (assert (> catNs (* 5 (max bufNs 1)))
                "StrBuf appends are linear while a stringConcat loop is quadratic")
        true))

fn runTests -> Bool
  (and (testEmpty) (testOrder) (testMillion) (testLinear))
