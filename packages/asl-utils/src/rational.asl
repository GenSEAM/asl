(module asl-utils/rational :x [make add sub mul div compare floor ceil toString] :i [])

(schema Rational (:f num Int64) (:f den Int64))

fn maxI64 -> Int64
  9223372036854775807

fn minI64 -> Int64
  -9223372036854775808

fn gcd a: Int64 b: Int64 -> Int64
  (if (= b 0)
    (if (= a (minI64)) a (if (< a 0) (- 0 a) a))
    (gcd b (mod a b)))

fn make n: Int64 d: Int64 -> (Result Rational String)
  (if (= d 0)
    (err "rational: zero denominator")
    (let [(g (gcd n d))
          (n2 (/ n g))
          (d2 (/ d g))]
      (if (< d2 0)
        (if (or (= n2 (minI64)) (= d2 (minI64)))
          (err "rational: overflow")
          (ok (Rational :num (- 0 n2) :den (- 0 d2))))
        (ok (Rational :num n2 :den d2)))))

fn addChecked a: Int64 b: Int64 -> (Option Int64)
  (cond
    ((and (> b 0) (> a (- (maxI64) b))) none)
    ((and (< b 0) (< a (- (minI64) b))) none)
    (else (some (+ a b))))

fn truncDiv a: Int64 b: Int64 -> Int64
  (let [(q (/ a b))]
    (if (and (not (= (mod a b) 0))
             (or (and (< a 0) (> b 0)) (and (> a 0) (< b 0))))
      (+ q 1)
      q))

fn mulChecked a: Int64 b: Int64 -> (Option Int64)
  (cond
    ((= a 0) (some 0))
    ((= b 0) (some 0))
    ((and (> a 0) (> b 0)) (if (> a (truncDiv (maxI64) b)) none (some (* a b))))
    ((and (> a 0) (< b 0)) (if (< b (truncDiv (minI64) a)) none (some (* a b))))
    ((and (< a 0) (> b 0)) (if (< a (truncDiv (minI64) b)) none (some (* a b))))
    (else (if (< a (truncDiv (maxI64) b)) none (some (* a b)))))

fn add x: Rational y: Rational -> (Result Rational String)
  (match (mulChecked x.num y.den)
    ((none) (err "rational: overflow"))
    ((some a)
     (match (mulChecked y.num x.den)
       ((none) (err "rational: overflow"))
       ((some b)
        (match (mulChecked x.den y.den)
          ((none) (err "rational: overflow"))
          ((some d)
           (match (addChecked a b)
             ((none) (err "rational: overflow"))
             ((some s) (make s d)))))))))

fn negate n: Int64 -> (Option Int64)
  (if (= n (minI64)) none (some (- 0 n)))

fn sub x: Rational y: Rational -> (Result Rational String)
  (match (negate y.num)
    ((none) (err "rational: overflow"))
    ((some ny) (add x (Rational :num ny :den y.den))))

fn mul x: Rational y: Rational -> (Result Rational String)
  (match (mulChecked x.num y.num)
    ((none) (err "rational: overflow"))
    ((some n)
     (match (mulChecked x.den y.den)
       ((none) (err "rational: overflow"))
       ((some d) (make n d)))))

fn div x: Rational y: Rational -> (Result Rational String)
  (if (= y.num 0)
    (err "rational: division by zero")
    (match (mulChecked x.num y.den)
      ((none) (err "rational: overflow"))
      ((some n)
       (match (mulChecked x.den y.num)
         ((none) (err "rational: overflow"))
         ((some d) (make n d))))))

fn compare x: Rational y: Rational -> (Result Int64 String)
  (match (mulChecked x.num y.den)
    ((none) (err "rational: overflow"))
    ((some a)
     (match (mulChecked y.num x.den)
       ((none) (err "rational: overflow"))
       ((some b) (ok (if (< a b) -1 (if (> a b) 1 0)))))))

fn floor x: Rational -> Int64
  (/ x.num x.den)

fn ceil x: Rational -> Int64
  (let [(q (/ x.num x.den))]
    (if (= (mod x.num x.den) 0) q (+ q 1)))

fn toString x: Rational -> String
  (str x.num "/" x.den)
