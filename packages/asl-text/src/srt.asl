(module asl-text/srt
  :x [srtTime]
  :i [])

fn pad2 n: Int64 -> String
  (if (< n 10) (str "0" (stringFromInt64 n)) (stringFromInt64 n))

fn pad3 n: Int64 -> String
  (if (< n 10) (str "00" (stringFromInt64 n))
    (if (< n 100) (str "0" (stringFromInt64 n)) (stringFromInt64 n)))

fn srtTime ms: Int64 -> String
  (let [(t (if (< ms 0) 0 ms))
        (h (/ t 3600000))
        (m (/ (mod t 3600000) 60000))
        (s (/ (mod t 60000) 1000))
        (f (mod t 1000))]
    (str (pad2 h) ":" (pad2 m) ":" (pad2 s) "," (pad3 f)))
