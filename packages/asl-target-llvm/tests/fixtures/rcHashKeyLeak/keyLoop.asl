(module rcHashKeyLeak
  :x [main]
  :i [])

fn keyAdd acc: (HashMap String Bool) k: String -> (HashMap String Bool)
  (if (hashMapHas? acc k) acc (hashMapSet acc k true))

fn keysFrom text: String i: Int64 n: Int64 acc: (HashMap String Bool) -> (HashMap String Bool)
  (if (>= i n) acc (keysFrom text (+ i 1) n (keyAdd acc (optionOr (stringSlice text i (+ i 3)) ""))))

fn probes text: String m: (HashMap String Bool) i: Int64 n: Int64 hits: Int64 -> Int64
  (if (>= i n) hits (probes text m (+ i 1) n (+ hits (if (hashMapGetOr m (optionOr (stringSlice text i (+ i 3)) "") false) 1 0))))

fn joined text: String i: Int64 n: Int64 acc: String -> String
  (if (>= i n) acc (joined text (+ i 1) n (stringConcat acc (optionOr (stringSlice text i (+ i 2)) ""))))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(text (stringJoin (map (fn [(i Int64)] -> String (str "k" (mod i 50) "-")) (range 0 (+ 200 (listLength args)))) ""))
        (n (stringLength text))
        (keys (keysFrom text 0 n (hashMapEmpty)))]
    (do (println "keys" (hashMapLength keys) "hits" (probes text keys 0 n 0) "joined" (stringLength (joined text 0 n "")))
        (ok 0)))
