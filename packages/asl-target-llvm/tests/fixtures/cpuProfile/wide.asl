fn spin1 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin1 (+ i 1) n (^ (mod (+ (* x 48271) 1) 2147483645) i)))

fn site1 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site1 (- c 1) n (spin1 0 n x)) 3) 1) 2147483645))

fn spin2 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin2 (+ i 1) n (^ (mod (+ (* x 48271) 2) 2147483643) i)))

fn site2 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site2 (- c 1) n (spin2 0 n x)) 3) 2) 2147483643))

fn spin3 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin3 (+ i 1) n (^ (mod (+ (* x 48271) 3) 2147483641) i)))

fn site3 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site3 (- c 1) n (spin3 0 n x)) 3) 3) 2147483641))

fn spin4 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin4 (+ i 1) n (^ (mod (+ (* x 48271) 4) 2147483639) i)))

fn site4 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site4 (- c 1) n (spin4 0 n x)) 3) 4) 2147483639))

fn spin5 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin5 (+ i 1) n (^ (mod (+ (* x 48271) 5) 2147483637) i)))

fn site5 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site5 (- c 1) n (spin5 0 n x)) 3) 5) 2147483637))

fn spin6 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin6 (+ i 1) n (^ (mod (+ (* x 48271) 6) 2147483635) i)))

fn site6 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site6 (- c 1) n (spin6 0 n x)) 3) 6) 2147483635))

fn spin7 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin7 (+ i 1) n (^ (mod (+ (* x 48271) 7) 2147483633) i)))

fn site7 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site7 (- c 1) n (spin7 0 n x)) 3) 7) 2147483633))

fn spin8 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin8 (+ i 1) n (^ (mod (+ (* x 48271) 8) 2147483631) i)))

fn site8 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site8 (- c 1) n (spin8 0 n x)) 3) 8) 2147483631))

fn spin9 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin9 (+ i 1) n (^ (mod (+ (* x 48271) 9) 2147483629) i)))

fn site9 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site9 (- c 1) n (spin9 0 n x)) 3) 9) 2147483629))

fn spin10 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin10 (+ i 1) n (^ (mod (+ (* x 48271) 10) 2147483627) i)))

fn site10 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site10 (- c 1) n (spin10 0 n x)) 3) 10) 2147483627))

fn spin11 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin11 (+ i 1) n (^ (mod (+ (* x 48271) 11) 2147483625) i)))

fn site11 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site11 (- c 1) n (spin11 0 n x)) 3) 11) 2147483625))

fn spin12 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin12 (+ i 1) n (^ (mod (+ (* x 48271) 12) 2147483623) i)))

fn site12 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site12 (- c 1) n (spin12 0 n x)) 3) 12) 2147483623))

fn spin13 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin13 (+ i 1) n (^ (mod (+ (* x 48271) 13) 2147483621) i)))

fn site13 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site13 (- c 1) n (spin13 0 n x)) 3) 13) 2147483621))

fn spin14 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin14 (+ i 1) n (^ (mod (+ (* x 48271) 14) 2147483619) i)))

fn site14 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site14 (- c 1) n (spin14 0 n x)) 3) 14) 2147483619))

fn spin15 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin15 (+ i 1) n (^ (mod (+ (* x 48271) 15) 2147483617) i)))

fn site15 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site15 (- c 1) n (spin15 0 n x)) 3) 15) 2147483617))

fn spin16 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin16 (+ i 1) n (^ (mod (+ (* x 48271) 16) 2147483615) i)))

fn site16 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site16 (- c 1) n (spin16 0 n x)) 3) 16) 2147483615))

fn spin17 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin17 (+ i 1) n (^ (mod (+ (* x 48271) 17) 2147483613) i)))

fn site17 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site17 (- c 1) n (spin17 0 n x)) 3) 17) 2147483613))

fn spin18 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin18 (+ i 1) n (^ (mod (+ (* x 48271) 18) 2147483611) i)))

fn site18 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site18 (- c 1) n (spin18 0 n x)) 3) 18) 2147483611))

fn spin19 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin19 (+ i 1) n (^ (mod (+ (* x 48271) 19) 2147483609) i)))

fn site19 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site19 (- c 1) n (spin19 0 n x)) 3) 19) 2147483609))

fn spin20 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin20 (+ i 1) n (^ (mod (+ (* x 48271) 20) 2147483607) i)))

fn site20 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site20 (- c 1) n (spin20 0 n x)) 3) 20) 2147483607))

fn spin21 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin21 (+ i 1) n (^ (mod (+ (* x 48271) 21) 2147483605) i)))

fn site21 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site21 (- c 1) n (spin21 0 n x)) 3) 21) 2147483605))

fn spin22 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin22 (+ i 1) n (^ (mod (+ (* x 48271) 22) 2147483603) i)))

fn site22 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site22 (- c 1) n (spin22 0 n x)) 3) 22) 2147483603))

fn spin23 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin23 (+ i 1) n (^ (mod (+ (* x 48271) 23) 2147483601) i)))

fn site23 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site23 (- c 1) n (spin23 0 n x)) 3) 23) 2147483601))

fn spin24 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin24 (+ i 1) n (^ (mod (+ (* x 48271) 24) 2147483599) i)))

fn site24 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site24 (- c 1) n (spin24 0 n x)) 3) 24) 2147483599))

fn spin25 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin25 (+ i 1) n (^ (mod (+ (* x 48271) 25) 2147483597) i)))

fn site25 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site25 (- c 1) n (spin25 0 n x)) 3) 25) 2147483597))

fn spin26 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin26 (+ i 1) n (^ (mod (+ (* x 48271) 26) 2147483595) i)))

fn site26 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site26 (- c 1) n (spin26 0 n x)) 3) 26) 2147483595))

fn spin27 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin27 (+ i 1) n (^ (mod (+ (* x 48271) 27) 2147483593) i)))

fn site27 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site27 (- c 1) n (spin27 0 n x)) 3) 27) 2147483593))

fn spin28 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin28 (+ i 1) n (^ (mod (+ (* x 48271) 28) 2147483591) i)))

fn site28 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site28 (- c 1) n (spin28 0 n x)) 3) 28) 2147483591))

fn spin29 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin29 (+ i 1) n (^ (mod (+ (* x 48271) 29) 2147483589) i)))

fn site29 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site29 (- c 1) n (spin29 0 n x)) 3) 29) 2147483589))

fn spin30 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin30 (+ i 1) n (^ (mod (+ (* x 48271) 30) 2147483587) i)))

fn site30 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site30 (- c 1) n (spin30 0 n x)) 3) 30) 2147483587))

fn spin31 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin31 (+ i 1) n (^ (mod (+ (* x 48271) 31) 2147483585) i)))

fn site31 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site31 (- c 1) n (spin31 0 n x)) 3) 31) 2147483585))

fn spin32 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin32 (+ i 1) n (^ (mod (+ (* x 48271) 32) 2147483583) i)))

fn site32 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site32 (- c 1) n (spin32 0 n x)) 3) 32) 2147483583))

fn spin33 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin33 (+ i 1) n (^ (mod (+ (* x 48271) 33) 2147483581) i)))

fn site33 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site33 (- c 1) n (spin33 0 n x)) 3) 33) 2147483581))

fn spin34 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin34 (+ i 1) n (^ (mod (+ (* x 48271) 34) 2147483579) i)))

fn site34 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site34 (- c 1) n (spin34 0 n x)) 3) 34) 2147483579))

fn spin35 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin35 (+ i 1) n (^ (mod (+ (* x 48271) 35) 2147483577) i)))

fn site35 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site35 (- c 1) n (spin35 0 n x)) 3) 35) 2147483577))

fn spin36 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin36 (+ i 1) n (^ (mod (+ (* x 48271) 36) 2147483575) i)))

fn site36 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site36 (- c 1) n (spin36 0 n x)) 3) 36) 2147483575))

fn spin37 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin37 (+ i 1) n (^ (mod (+ (* x 48271) 37) 2147483573) i)))

fn site37 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site37 (- c 1) n (spin37 0 n x)) 3) 37) 2147483573))

fn spin38 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin38 (+ i 1) n (^ (mod (+ (* x 48271) 38) 2147483571) i)))

fn site38 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site38 (- c 1) n (spin38 0 n x)) 3) 38) 2147483571))

fn spin39 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin39 (+ i 1) n (^ (mod (+ (* x 48271) 39) 2147483569) i)))

fn site39 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site39 (- c 1) n (spin39 0 n x)) 3) 39) 2147483569))

fn spin40 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin40 (+ i 1) n (^ (mod (+ (* x 48271) 40) 2147483567) i)))

fn site40 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site40 (- c 1) n (spin40 0 n x)) 3) 40) 2147483567))

fn spin41 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin41 (+ i 1) n (^ (mod (+ (* x 48271) 41) 2147483565) i)))

fn site41 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site41 (- c 1) n (spin41 0 n x)) 3) 41) 2147483565))

fn spin42 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin42 (+ i 1) n (^ (mod (+ (* x 48271) 42) 2147483563) i)))

fn site42 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site42 (- c 1) n (spin42 0 n x)) 3) 42) 2147483563))

fn spin43 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin43 (+ i 1) n (^ (mod (+ (* x 48271) 43) 2147483561) i)))

fn site43 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site43 (- c 1) n (spin43 0 n x)) 3) 43) 2147483561))

fn spin44 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin44 (+ i 1) n (^ (mod (+ (* x 48271) 44) 2147483559) i)))

fn site44 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site44 (- c 1) n (spin44 0 n x)) 3) 44) 2147483559))

fn spin45 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin45 (+ i 1) n (^ (mod (+ (* x 48271) 45) 2147483557) i)))

fn site45 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site45 (- c 1) n (spin45 0 n x)) 3) 45) 2147483557))

fn spin46 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin46 (+ i 1) n (^ (mod (+ (* x 48271) 46) 2147483555) i)))

fn site46 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site46 (- c 1) n (spin46 0 n x)) 3) 46) 2147483555))

fn spin47 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin47 (+ i 1) n (^ (mod (+ (* x 48271) 47) 2147483553) i)))

fn site47 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site47 (- c 1) n (spin47 0 n x)) 3) 47) 2147483553))

fn spin48 i: Int64 n: Int64 x: Int64 -> Int64
  (if (= i n)
    x
    (spin48 (+ i 1) n (^ (mod (+ (* x 48271) 48) 2147483551) i)))

fn site48 c: Int64 n: Int64 x: Int64 -> Int64
  (if (= c 0) x (mod (+ (* (site48 (- c 1) n (spin48 0 n x)) 3) 48) 2147483551))

fn run k: Int64 n: Int64 acc: Int64 -> Int64
  (cond
    ((= k 1) (run (+ k 1) n (^ acc (site1 4 n k))))
    ((= k 2) (run (+ k 1) n (^ acc (site2 4 n k))))
    ((= k 3) (run (+ k 1) n (^ acc (site3 4 n k))))
    ((= k 4) (run (+ k 1) n (^ acc (site4 4 n k))))
    ((= k 5) (run (+ k 1) n (^ acc (site5 4 n k))))
    ((= k 6) (run (+ k 1) n (^ acc (site6 4 n k))))
    ((= k 7) (run (+ k 1) n (^ acc (site7 4 n k))))
    ((= k 8) (run (+ k 1) n (^ acc (site8 4 n k))))
    ((= k 9) (run (+ k 1) n (^ acc (site9 4 n k))))
    ((= k 10) (run (+ k 1) n (^ acc (site10 4 n k))))
    ((= k 11) (run (+ k 1) n (^ acc (site11 4 n k))))
    ((= k 12) (run (+ k 1) n (^ acc (site12 4 n k))))
    ((= k 13) (run (+ k 1) n (^ acc (site13 4 n k))))
    ((= k 14) (run (+ k 1) n (^ acc (site14 4 n k))))
    ((= k 15) (run (+ k 1) n (^ acc (site15 4 n k))))
    ((= k 16) (run (+ k 1) n (^ acc (site16 4 n k))))
    ((= k 17) (run (+ k 1) n (^ acc (site17 4 n k))))
    ((= k 18) (run (+ k 1) n (^ acc (site18 4 n k))))
    ((= k 19) (run (+ k 1) n (^ acc (site19 4 n k))))
    ((= k 20) (run (+ k 1) n (^ acc (site20 4 n k))))
    ((= k 21) (run (+ k 1) n (^ acc (site21 4 n k))))
    ((= k 22) (run (+ k 1) n (^ acc (site22 4 n k))))
    ((= k 23) (run (+ k 1) n (^ acc (site23 4 n k))))
    ((= k 24) (run (+ k 1) n (^ acc (site24 4 n k))))
    ((= k 25) (run (+ k 1) n (^ acc (site25 4 n k))))
    ((= k 26) (run (+ k 1) n (^ acc (site26 4 n k))))
    ((= k 27) (run (+ k 1) n (^ acc (site27 4 n k))))
    ((= k 28) (run (+ k 1) n (^ acc (site28 4 n k))))
    ((= k 29) (run (+ k 1) n (^ acc (site29 4 n k))))
    ((= k 30) (run (+ k 1) n (^ acc (site30 4 n k))))
    ((= k 31) (run (+ k 1) n (^ acc (site31 4 n k))))
    ((= k 32) (run (+ k 1) n (^ acc (site32 4 n k))))
    ((= k 33) (run (+ k 1) n (^ acc (site33 4 n k))))
    ((= k 34) (run (+ k 1) n (^ acc (site34 4 n k))))
    ((= k 35) (run (+ k 1) n (^ acc (site35 4 n k))))
    ((= k 36) (run (+ k 1) n (^ acc (site36 4 n k))))
    ((= k 37) (run (+ k 1) n (^ acc (site37 4 n k))))
    ((= k 38) (run (+ k 1) n (^ acc (site38 4 n k))))
    ((= k 39) (run (+ k 1) n (^ acc (site39 4 n k))))
    ((= k 40) (run (+ k 1) n (^ acc (site40 4 n k))))
    ((= k 41) (run (+ k 1) n (^ acc (site41 4 n k))))
    ((= k 42) (run (+ k 1) n (^ acc (site42 4 n k))))
    ((= k 43) (run (+ k 1) n (^ acc (site43 4 n k))))
    ((= k 44) (run (+ k 1) n (^ acc (site44 4 n k))))
    ((= k 45) (run (+ k 1) n (^ acc (site45 4 n k))))
    ((= k 46) (run (+ k 1) n (^ acc (site46 4 n k))))
    ((= k 47) (run (+ k 1) n (^ acc (site47 4 n k))))
    ((= k 48) (run (+ k 1) n (^ acc (site48 4 n k))))
    (else acc))

fn main
  (let [(n (argInt args 0 1000))]
    (println (str (run 1 n 0))))
