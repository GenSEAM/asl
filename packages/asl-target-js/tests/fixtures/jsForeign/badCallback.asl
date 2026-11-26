(module jsForeign/badCallback
  :x [main]
  :i [(asl-json/json :a j)])

fn ! sha256 text: String -> (Result String String)
  (foreign "js" "./lib/hash.mjs" "sha256" "str -> str")

fn ! emitThen n: Int64 onEvent: (fn [j/Json] -> Unit) -> (Result Int64 String)
  (foreign "js" "fx" "emitThen" "int fn -> int")

fn ! main -> Int64
  (match (emitThen 1 (fn [(e j/Json)] -> Unit (println (resultOr (sha256 "x") "?"))))
    ((ok _) 0)
    ((err _) 1))
