(module asl-stats/tests/rngTest
  :x [runTests]
  :i [(asl-stats/rng :a rg)])

fn near? a: Float64 b: Float64 eps: Float64 -> Bool
  (< (abs (- a b)) eps)

fn ! draws! n: Int64 r: rg/Rng -> (List Int64)
  (if (<= n 0) (list)
    (let [(p (rg/rngNext r))]
      (cons (pairFirst p) (draws! (- n 1) (pairSecond p)))))

fn ! floats! n: Int64 r: rg/Rng -> (List Float64)
  (if (<= n 0) (list)
    (let [(p (rg/rngFloat r))]
      (cons (pairFirst p) (floats! (- n 1) (pairSecond p)))))

fn ! normals! n: Int64 r: rg/Rng -> (List Float64)
  (if (<= n 0) (list)
    (let [(p (rg/rngNormal r))]
      (cons (pairFirst p) (normals! (- n 1) (pairSecond p)))))

fn ! gammas! a: Float64 n: Int64 r: rg/Rng -> (List Float64)
  (if (<= n 0) (list)
    (match (rg/gammaDraw a r)
      ((err e) (do (assert false e) (list)))
      ((ok p) (cons (pairFirst p) (gammas! a (- n 1) (pairSecond p))))))

fn ! betas! a: Float64 b: Float64 n: Int64 r: rg/Rng -> (List Float64)
  (if (<= n 0) (list)
    (match (rg/betaDraw a b r)
      ((err e) (do (assert false e) (list)))
      ((ok p) (cons (pairFirst p) (betas! a b (- n 1) (pairSecond p))))))

fn allNear? xs: (List Float64) ys: (List Float64) eps: Float64 -> Bool
  (and (= (listLength xs) (listLength ys))
       (listAll? (fn [(p (Pair Float64 Float64))] -> Bool (near? (pairFirst p) (pairSecond p) eps)) (zip xs ys)))

fn ! testXoshiro! -> Bool
  (do
    (assert (= (draws! 6 (rg/rngFromState 1 2 3 4)) (list 11520 0 1509978240 1215971899390074240 1216172134540287360 607988272756665600)) "xoshiro256** from state 1 2 3 4 gives the published outputs 11520 0 1509978240 ...")
    (assert (= (rg/lsr -1 1) 9223372036854775807) "lsr of -1 by 1 is Int64 max")
    (assert (= (rg/lsr -9223372036854775808 63) 1) "lsr of Int64 min by 63 is 1")
    true)

fn ! testSeed! -> Bool
  (let [(r (rg/rngSeed 42))]
    (do
      (assert (= (list r.s0 r.s1 r.s2 r.s3) (list -4767286540954276203 2949826092126892291 5139283748462763858 6349198060258255764)) "splitmix64 expansion of seed 42 (python oracle)")
      (assert (= (draws! 3 r) (list 1546998764402558742 6990951692964543102 -5902157311460992607)) "the first three draws of seed 42 (python oracle)")
      (assert (= (draws! 50 r) (draws! 50 (rg/rngSeed 42))) "a fixed seed reproduces every draw bit for bit")
      (assert (not (= (draws! 5 r) (draws! 5 (rg/rngSeed 43)))) "a different seed gives a different stream")
      (assert (allNear? (floats! 3 r) (list 0.08386297105988216 0.3789802506626686 0.6800434110281394) 1.0e-15) "floats are the top 53 bits times 2^-53")
      (assert (listAll? (fn [(x Float64)] -> Bool (and (>= x 0.0) (< x 1.0))) (floats! 500 r)) "500 floats stay in [0,1)")
      true))

fn mean xs: (List Float64) -> Float64
  (/ (fold (fn [(a Float64) (b Float64)] -> Float64 (+ a b)) 0.0 xs) (int64ToFloat64 (listLength xs)))

fn ! testDraws! -> Bool
  (let [(r (rg/rngSeed 42))]
    (do
      (assert (allNear? (normals! 3 r) (list -0.303263064678738 1.3438117634372808 0.3834617912676943) 1.0e-9) "normals of seed 42 match the python Box-Muller oracle")
      (assert (allNear? (gammas! 2.5 3 r) (list 1.750229907953055 7.524247262571115 3.8591678421538815) 1.0e-9) "gamma(2.5) draws of seed 42 match the oracle")
      (assert (allNear? (gammas! 0.5 3 r) (list 0.7428777669905297 1.1789992763525554 0.016186327781303623) 1.0e-9) "gamma(0.5) draws take the shape+1 boost and match the oracle")
      (assert (allNear? (betas! 2.0 3.0 3 r) (list 0.13501141924065524 0.6303497723364194 0.49317196011764836) 1.0e-9) "beta(2,3) draws of seed 42 match the oracle")
      (assert (near? (mean (betas! 2.0 3.0 4000 r)) 0.4 0.02) "the mean of 4000 beta(2,3) draws is near 2/5")
      (assert (near? (mean (gammas! 3.0 4000 r)) 3.0 0.15) "the mean of 4000 gamma(3) draws is near 3")
      (assert (near? (mean (normals! 4000 r)) 0.0 0.06) "the mean of 4000 normals is near 0")
      (assert (stringStartsWith? (match (rg/gammaDraw 0.0 r) ((err e) e) ((ok _) "")) "statsRange") "a non-positive gamma shape is statsRange")
      (assert (stringStartsWith? (match (rg/betaDraw 1.0 -2.0 r) ((err e) e) ((ok _) "")) "statsRange") "a negative beta parameter is statsRange")
      (let [(tiny (betas! 0.001 0.001 300 r))]
        (do (assert (not (listAny? isNan? tiny)) "beta(0.001, 0.001) draws are never NaN: the gamma draws underflow, their logs do not")
            (assert (listAll? (fn [(x Float64)] -> Bool (and (>= x 0.0) (<= x 1.0))) tiny) "every tiny-shape beta draw is inside [0, 1]")
            (assert (near? (mean tiny) 0.5120148474893873 1.0e-9) (str "beta(0.001, 0.001) from seed 42, 300 draws: mean 0.5120148474893873 (measured 2026-11-13; over 12 seeds the mean of 300 draws is 0.453 to 0.533, sd 0.026, so this stream sits 0.5 sd from a fair coin), got " (stringFromFloat64 (mean tiny))))))
      true))

fn ones xs: (List Float64) -> Int64
  (listLength (filter (fn [(x Float64)] -> Bool (> x 0.5)) xs))

fn sides xs: (List Float64) -> String
  (stringJoin (map (fn [(x Float64)] -> String (if (> x 0.5) "1" "0")) xs) "")

; (:m :ref STATSLOWS-LOWS :do "an all-zero xoshiro state draws u = 0 forever: the gamma(1.5) loop returns d = 7/6 and the boost u is clamped to 1e-300, so log gamma(0.5) is log(7/6) + log(1e-300)/0.5, finite; without the clamp it is -inf")
fn ! testClamp! -> Bool
  (let [(zero (rg/rngFromState 0 0 0 0))
        (lg (rg/logGammaDraw 0.5 zero))
        (v (match lg ((ok p) (pairFirst p)) ((err _) 0.0)))]
    (do
      (assert (= (pairFirst (rg/rngFloat zero)) 0.0) "the all-zero state draws exactly 0.0")
      (assert (ok? lg) "logGammaDraw on the zero stream is ok")
      (assert (near? v -1381.3969051166 1.0e-9) (str "log gamma(0.5) with u = 0 is log(7/6) + log(1e-300)/0.5 = -1381.3969051166, got " (stringFromFloat64 v)))
      true))

; (:m :ref STATSLOWS-LOWS :do "a tiny-shape beta stream is pinned to its seed: from seed 2026 the side (above or below 1/2) of each of the first 40 draws and the count above 1/2 among 300 are exact, so a mirrored ratio or a reordered draw flips them; the 300-draw means for seeds 42 and 2026 are pinned to 1e-9 in testDraws!, and a boost that draws u before g (same law, other stream) passes the beta(2,3) oracle and the zero-stream clamp while the pin goes red")
fn ! testTinySeeded! -> Bool
  (let [(tiny (betas! 0.001 0.001 300 (rg/rngSeed 2026)))
        (k (ones tiny))
        (s (sides (listTake tiny 40)))]
    (do
      (assert (= k 150) (str "beta(0.001, 0.001) from seed 2026: 150 of 300 draws above 1/2, got " (stringFromInt64 k)))
      (assert (= s "1010010010000101100001100011000000000110") (str "beta(0.001, 0.001) from seed 2026: sides of the first 40 draws, got " s))
      (assert (near? (mean tiny) 0.49978918471704586 1.0e-9) (str "beta(0.001, 0.001) from seed 2026, 300 draws: mean 0.49978918471704586, got " (stringFromFloat64 (mean tiny))))
      (assert (= k (ones (betas! 0.001 0.001 300 (rg/rngSeed 2026)))) "the same seed gives the same count")
      true))

fn firstOf seed: Int64 salt: Int64 -> Int64
  (pairFirst (rg/rngNext (rg/rngStream seed salt)))

fn ! pairsUpTo! n: Int64 i: Int64 j: Int64 acc: (List (Pair Int64 Int64)) -> (List (Pair Int64 Int64))
  (if (>= i n) acc
    (if (>= j n) (pairsUpTo! n (+ i 1) 0 acc)
      (pairsUpTo! n i (+ j 1) (cons (pair i j) acc))))

fn distinctCount xs: (List Int64) -> Int64
  (listLength (mapKeys (fold (fn [(m (Map Int64 Bool)) (x Int64)] -> (Map Int64 Bool) (mapSet m x true)) (mapEmpty) xs)))

fn ! firstsOfSeed! seed: Int64 j: Int64 acc: (List Int64) -> (List Int64)
  (if (>= j 64) acc (firstsOfSeed! seed (+ j 1) (cons (firstOf seed j) acc)))

fn ! firstsOfSalt! salt: Int64 i: Int64 acc: (List Int64) -> (List Int64)
  (if (>= i 64) acc (firstsOfSalt! salt (+ i 1) (cons (firstOf i salt) acc)))

fn arrOf r: (Result (Pair F64Array rg/Rng) String) -> F64Array
  (match r ((err e) (f64ArrayGenerate 0 (fn [(i Int64)] -> Float64 0.0))) ((ok p) (pairFirst p)))

fn ! corr! a: F64Array b: F64Array -> Float64
  (let [(n (int64ToFloat64 (f64ArrayLen a)))
        (ma (/ (f64ArraySum a) n))
        (mb (/ (f64ArraySum b) n))
        (sab (f64ArraySum (f64ArrayGenerate (f64ArrayLen a) (fn [(i Int64)] -> Float64 (* (- (f64ArrayGet a i) ma) (- (f64ArrayGet b i) mb))))))
        (saa (f64ArraySum (f64ArrayGenerate (f64ArrayLen a) (fn [(i Int64)] -> Float64 (* (- (f64ArrayGet a i) ma) (- (f64ArrayGet a i) ma))))))
        (sbb (f64ArraySum (f64ArrayGenerate (f64ArrayLen a) (fn [(i Int64)] -> Float64 (* (- (f64ArrayGet b i) mb) (- (f64ArrayGet b i) mb))))))]
    (/ sab (sqrt (* saa sbb))))

fn ! sharedCount! xs: (List Int64) ys: (List Int64) -> Int64
  (listLength (filter (fn [(x Int64)] -> Bool (listContains? ys x)) xs))

; (:m :ref NUM-LINALG-STATS :do "streams: rngStream seed salt chains splitmix64 on seed then salt, so all 4096 (seed, salt) pairs in 0..63 give distinct first outputs and the vtbot pair 1/8 differs from 2/7, which a linear 15485863 mix would collide; streams share no draw and are uncorrelated")
fn ! testStreams! -> Bool
  (let [(pairs (pairsUpTo! 64 0 0 (list)))
        (firsts (map (fn [(p (Pair Int64 Int64))] -> Int64 (firstOf (pairFirst p) (pairSecond p))) pairs))
        (s0 (rg/rngStream 42 0))
        (s1 (rg/rngStream 42 1))
        (f0 (arrOf (rg/rngFloats 2000 s0)))
        (f1 (arrOf (rg/rngFloats 2000 s1)))
        (n0 (arrOf (rg/rngNormals 2000 s0)))
        (n1 (arrOf (rg/rngNormals 2000 s1)))]
    (do
      (assert (= (listLength pairs) 4096) "4096 (seed, salt) pairs in 0..63")
      (assert (= (distinctCount firsts) 4096) "all 4096 (seed, salt) pairs in 0..63 give distinct first outputs")
      (assert (not (= (firstOf 1 8) (firstOf 2 7))) "the vtbot pair 1/8 differs from 2/7")
      (assert (= (distinctCount (firstsOfSeed! 0 0 (list))) 64) "seed 0 gives 64 distinct first outputs over salts 0..63")
      (assert (= (distinctCount (firstsOfSeed! 42 0 (list))) 64) "seed 42 gives 64 distinct first outputs over salts 0..63")
      (assert (= (distinctCount (firstsOfSalt! 0 0 (list))) 64) "salt 0 gives 64 distinct first outputs over seeds 0..63")
      (assert (= (distinctCount (firstsOfSalt! 63 0 (list))) 64) "salt 63 gives 64 distinct first outputs over seeds 0..63")
      (assert (= (firstOf 1 8) (firstOf 1 8)) "one seed and salt reproduce the stream")
      (assert (= (list s0.s0 s0.s1 s0.s2 s0.s3) (let [(r (rg/rngStream 42 0))] (list r.s0 r.s1 r.s2 r.s3))) "rngStream is a pure function of seed and salt")
      (assert (not (= (firstOf 0 0) (firstOf 0 1))) "salt 0 and 1 differ for seed 0")
      (assert (not (= (firstOf 0 0) (firstOf 1 0))) "seed 0 and 1 differ for salt 0")
      (assert (= (sharedCount! (draws! 1000 s0) (draws! 1000 s1)) 0) "streams (42,0) and (42,1) share no draw in 1000")
      (assert (< (abs (corr! f0 f1)) 0.1) "uniforms of (42,0) and (42,1) are uncorrelated (|r| < 0.1 for n = 2000, sd 0.022)")
      (assert (< (abs (corr! n0 n1)) 0.1) "normals of (42,0) and (42,1) are uncorrelated")
      (assert (and (< (abs (/ (f64ArraySum n0) 2000.0)) 0.12) (< (abs (/ (f64ArraySum n1) 2000.0)) 0.12)) "normal stream means near 0 (sd 0.022)")
      (assert (= (f64ArraySum (f64ArrayGenerate 2000 (fn [(i Int64)] -> Float64 (if (< (f64ArrayGet f0 i) 0.0) 1.0 (if (>= (f64ArrayGet f0 i) 1.0) 1.0 0.0))))) 0.0) "uniforms lie in [0,1)")
      (assert (= (f64ArrayGet (arrOf (rg/rngFloats 3 s0)) 1) (pairFirst (rg/rngFloat (pairSecond (rg/rngFloat s0))))) "rngFloats continues rngFloat order")
      (assert (= (f64ArrayLen (arrOf (rg/rngFloats 0 s0))) 0) "zero count gives an empty array")
      (assert (match (rg/rngNormals -1 s0) ((err e) (stringContains? e "statsRange")) ((ok r) false)) "negative count is an error")
      true))

fn ! runTests -> Bool
  (do
    (testXoshiro!)
    (testSeed!)
    (testDraws!)
    (testClamp!)
    (testTinySeeded!)
    (testStreams!)
    true)
