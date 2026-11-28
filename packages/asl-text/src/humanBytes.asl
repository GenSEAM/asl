(module asl-text/humanBytes
  :x [humanBytes]
  :i [])

fn pickUnit n: Int64 -> Int64
  (if (>= n 1099511627776) 1099511627776
    (if (>= n 1073741824) 1073741824
      (if (>= n 1048576) 1048576 1024)))

fn unitName unit: Int64 -> String
  (if (= unit 1099511627776) "TiB"
    (if (= unit 1073741824) "GiB"
      (if (= unit 1048576) "MiB" "KiB")))

fn humanBytes n: Int64 -> String
  (if (< n 0) "0 B"
    (if (< n 1024) (str n " B")
      (let [(unit (pickUnit n))
            (name (unitName unit))
            (tenths (+ (* (/ n unit) 10) (/ (* (mod n unit) 10) unit)))]
        (str (/ tenths 10) "." (mod tenths 10) " " name))))
