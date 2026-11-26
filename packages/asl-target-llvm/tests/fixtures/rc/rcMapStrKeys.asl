(module rcMapStrKeys
  :x [main]
  :i [])

fn keyAt i: Int64 -> String
  (str "k" (mod (* i 7919) 1009))

fn fill i: Int64 n: Int64 m: (Map String Int64) -> (Map String Int64)
  (if (>= i n) m (fill (+ i 1) n (mapSet m (keyAt i) i)))

fn bump i: Int64 n: Int64 m: (Map String Int64) -> (Map String Int64)
  (if (>= i n) m (bump (+ i 1) n (mapSet m (keyAt i) (+ (mapGetOr m (keyAt i) 0) 1))))

fn drop i: Int64 n: Int64 m: (Map String Int64) -> (Map String Int64)
  (if (>= i n) m (drop (+ i 1) n (mapRemove m (keyAt i))))

fn total i: Int64 n: Int64 m: (Map String Int64) acc: Int64 -> Int64
  (if (>= i n) acc (total (+ i 1) n m (+ acc (mapGetOr m (keyAt i) 0))))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(m1 (bump 0 5000 (fill 0 1009 (mapEmpty))))
        (snap m1)
        (m2 (drop 0 300 (bump 0 2000 m1)))]
    (do (println (str (mapSize snap) " " (total 0 1009 snap 0) " " (mapSize m2) " " (total 0 1009 m2 0)))
        (ok 0)))
