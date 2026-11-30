(module asl-text/humanBytes
  :x [formatBytes parseBytes]
  :i [])

fn powInt base: Int64 exp: Int64 -> Int64
  (if (<= exp 0) 1 (* base (powInt base (- exp 1))))

fn isDigit c: String -> Bool
  (match (stringToInt64 c)
    ((some d) (and (>= d 0) (<= d 9)))
    ((none) false))

fn allDigits s: String -> Bool
  (if (stringEmpty? s) false
    (listAll? isDigit (stringChars s)))

fn splitNumUnit s: String -> (Pair String String)
  (let [(sp (stringIndexOf s " "))]
    (match sp
      ((some i)
       (let [(num (optionOr (stringSlice s 0 i) s))
             (unit (optionOr (stringSlice s (+ i 1) (stringLength s)) ""))]
         (pair num (stringTrim unit))))
      ((none) (pair s ""))))

fn splitFrac num: String -> (Pair String String)
  (let [(dot (stringIndexOf num "."))]
    (match dot
      ((some i)
       (let [(ip (optionOr (stringSlice num 0 i) num))
             (fp (optionOr (stringSlice num (+ i 1) (stringLength num)) ""))]
         (pair ip fp)))
      ((none) (pair num ""))))

fn parseUnit unit: String -> (Option (Pair Int64 String))
  (if (= unit "") (some (pair 1 "B"))
    (if (= unit "B") (some (pair 1 "B"))
      (if (= unit "kB") (some (pair 1000 "kB"))
        (if (= unit "MB") (some (pair 1000000 "MB"))
          (if (= unit "GB") (some (pair 1000000000 "GB"))
            (if (= unit "TB") (some (pair 1000000000000 "TB"))
              (if (= unit "PB") (some (pair 1000000000000000 "PB"))
                (if (= unit "KiB") (some (pair 1024 "KiB"))
                  (if (= unit "MiB") (some (pair 1048576 "MiB"))
                    (if (= unit "GiB") (some (pair 1073741824 "GiB"))
                      (if (= unit "TiB") (some (pair 1099511627776 "TiB"))
                        (if (= unit "PiB") (some (pair 1125899906842624 "PiB"))
                          (none)))))))))))))

fn parseDecimal num: String -> (Result (Pair Int64 Int64) String)
  (let [(parts (splitFrac num))
        (ip (pairFirst parts))
        (fp (pairSecond parts))]
    (if (not (allDigits ip))
      (err (str "parseBytes: bad integer part in " num))
      (if (not (or (stringEmpty? fp) (allDigits fp)))
        (err (str "parseBytes: bad fraction part in " num))
        (match (stringToInt64 ip)
          ((none) (err (str "parseBytes: bad integer part in " num)))
          ((some iv)
           (match (stringToInt64 (if (stringEmpty? fp) "0" fp))
             ((none) (err (str "parseBytes: bad fraction part in " num)))
             ((some fv) (ok (pair iv fv)))))))))

fn bitLen n: Int64 -> Int64
  (if (< n 2) 1 (+ 1 (bitLen (/ n 2))))

fn mulDivBits a: Int64 b: Int64 c: Int64 i: Int64 q: Int64 r: Int64 -> Int64
  (if (< i 0) q
    (let [(q2 (* q 2))
          (r2 (* r 2))
          (q3 (if (>= r2 c) (+ q2 1) q2))
          (r3 (if (>= r2 c) (- r2 c) r2))
          (bit (mod (/ b (powInt 2 i)) 2))
          (r4 (if (= bit 1) (+ r3 a) r3))
          (q4 (if (and (= bit 1) (>= r4 c)) (+ q3 1) q3))
          (r5 (if (and (= bit 1) (>= r4 c)) (- r4 c) r4))]
      (mulDivBits a b c (- i 1) q4 r5)))

fn mulDivFloor a: Int64 b: Int64 c: Int64 -> Int64
  (mulDivBits a b c (- (bitLen b) 1) 0 0)

fn scaleExact q: Int64 u: Int64 f: Int64 p: Int64 -> (Result Int64 String)
  (if (> p 18)
    (err "parseBytes: too many fraction digits")
    (if (and (> q 0) (> q (/ 9223372036854775807 u)))
      (err "parseBytes: overflow")
      (let [(base (* q u))
            (div (powInt 10 p))
            (add (mulDivFloor f u div))]
        (if (> add (- 9223372036854775807 base))
          (err "parseBytes: overflow")
          (ok (+ base add))))))

fn parseBytes s: String -> (Result Int64 String)
  (let [(t (stringTrim s))
        (parts (splitNumUnit t))
        (num (pairFirst parts))
        (unit (pairSecond parts))]
    (if (stringEmpty? num)
      (err "parseBytes: empty number")
      (match (parseUnit unit)
        ((none) (err (str "parseBytes: unknown unit " unit)))
        ((some uv)
         (let [(u (pairFirst uv))]
           (match (parseDecimal num)
             ((err e) (err e))
             ((ok d)
              (let [(q (pairFirst d))
                    (f (pairSecond d))
                    (p (stringLength (pairSecond (splitFrac num))))]
                (scaleExact q u f p)))))))))

fn unitFor n: Int64 binary: Bool -> (Pair Int64 String)
  (if binary
    (if (>= n 1125899906842624) (pair 1125899906842624 "PiB")
      (if (>= n 1099511627776) (pair 1099511627776 "TiB")
        (if (>= n 1073741824) (pair 1073741824 "GiB")
          (if (>= n 1048576) (pair 1048576 "MiB")
            (if (>= n 1024) (pair 1024 "KiB")
              (pair 1 "B"))))))
    (if (>= n 1000000000000000) (pair 1000000000000000 "PB")
      (if (>= n 1000000000000) (pair 1000000000000 "TB")
        (if (>= n 1000000000) (pair 1000000000 "GB")
          (if (>= n 1000000) (pair 1000000 "MB")
            (if (>= n 1000) (pair 1000 "kB")
              (pair 1 "B")))))))

fn fracDigits rem: Int64 unit: Int64 p: Int64 -> String
  (if (<= p 0) ""
    (let [(r10 (* rem 10))
          (d (/ r10 unit))
          (nr (mod r10 unit))]
      (str d (fracDigits nr unit (- p 1)))))

fn formatBytes n: Int64 precision: Int64 binary: Bool -> String
  (if (< n 0) "0 B"
    (let [(uv (unitFor n binary))
          (unit (pairFirst uv))
          (name (pairSecond uv))
          (q (/ n unit))
          (rem (mod n unit))
          (p (if (< precision 0) 0 precision))]
      (if (= unit 1)
        (str n " B")
        (if (<= p 0)
          (str q " " name)
          (str q "." (fracDigits rem unit p) " " name)))))
