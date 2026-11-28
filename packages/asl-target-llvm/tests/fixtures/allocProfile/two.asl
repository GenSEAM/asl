(schema Small
  (:f a Int64))

(schema Wide
  (:f a Int64)
  (:f b Int64)
  (:f c Int64)
  (:f d Int64)
  (:f e Int64)
  (:f f Int64))

fn makeSmall i: Int64 -> Small
  (Small :a i)

fn makeWide i: Int64 -> Wide
  (Wide :a i :b i :c i :d i :e i :f i)

fn smallLoop i: Int64 n: Int64 acc: Int64 -> Int64
  (if (= i n) acc (smallLoop (+ i 1) n (+ acc (makeSmall i).a)))

fn wideLoop i: Int64 n: Int64 acc: Int64 -> Int64
  (if (= i n) acc (wideLoop (+ i 1) n (+ acc (makeWide i).f)))

fn label i: Int64 -> String
  (stringFromInt64 i)

fn textLoop i: Int64 n: Int64 acc: Int64 -> Int64
  (if (= i n) acc (textLoop (+ i 1) n (+ acc (stringLength (label i)))))

fn main
  (let [(n (argInt args 0 1000))]
    (println (str (smallLoop 0 (* n 2) 0) " " (wideLoop 0 n 0) " " (textLoop 0 n 0))))
