(module jsForeign/hang
  :x [main]
  :i [])

fn ! hang -> (Result Unit String)
  (foreign "js" "./lib/hang.mjs" "hang" " -> unit")

fn ! main -> Int64
  (match (hang)
    ((ok _) 0)
    ((err e) (do (println e) 1)))
