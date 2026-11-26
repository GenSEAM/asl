(module jsForeign/main
  :x [main]
  :i [(asl-json/json :a j)])

fn ! sha256 text: String -> (Result String String)
  (foreign "js" "./lib/hash.mjs" "sha256" "str -> str")

fn ! later n: Int64 -> (Result j/Json String)
  (foreign "js" "./lib/hash.mjs" "later" "int -> json")

fn ! boom why: String -> (Result Unit String)
  (foreign "js" "./lib/boom.mjs" "boom" "str -> unit")

fn ! rejectLater why: String -> (Result Unit String)
  (foreign "js" "./lib/boom.mjs" "rejectLater" "str -> unit")

fn ! twice s: String -> (Result String String)
  (foreign "js" "./lib/twice.ts" "twice" "str -> str")

fn ! randomUuid -> (Result String String)
  (foreign "js" "node:crypto" "randomUUID" " -> str")

fn ! progressRun opts: j/Json onProgress: (fn [j/Json] -> Unit) -> (Result j/Json String)
  (foreign "js" "fx" "progressRun" "json fn -> json")

fn ! renderLike opts: j/Json onProgress: (fn [j/Json] -> Unit) -> (Result j/Json String)
  (foreign "js" "fx" "renderLike" "json fn:onProgress -> json")

fn ! makeCounter start: Int64 -> (Result Handle String)
  (foreign "js" "fx" "makeCounter" "int -> handle")

fn ! counterAdd c: Handle k: Int64 -> (Result Int64 String)
  (foreign "js" "fx" "counterAdd" "handle int -> int")

fn ! emitThen n: Int64 onEvent: (fn [j/Json] -> Unit) -> (Result Int64 String)
  (foreign "js" "fx" "emitThen" "int fn -> int")

fn ! awaitEach n: Int64 cb: (fn [j/Json] -> Unit) -> (Result Int64 String)
  (foreign "js" "fx" "awaitEach" "int afn -> int")

fn ! swallow cb: (fn [j/Json] -> Unit) -> (Result Int64 String)
  (foreign "js" "fx" "swallow" "fn -> int")

fn ! short8 s: String -> String
  (optionOr (stringSlice s 0 8) s)

fn ! show label: String r: (Result String String) -> Unit
  (match r
    ((ok s) (println (str label " ok " s)))
    ((err e) (println (str label " err " e))))

fn ! unitText r: (Result Unit String) -> (Result String String)
  (match r ((ok _) (ok "()")) ((err e) (err e)))

fn ! jsonText r: (Result j/Json String) -> (Result String String)
  (match r ((ok v) (ok (j/jsonEmit v))) ((err e) (err e)))

fn ! intText r: (Result Int64 String) -> (Result String String)
  (match r ((ok n) (ok (stringFromInt64 n))) ((err e) (err e)))

fn ! counted label: String start: Int64 -> Unit
  (match (makeCounter start)
    ((ok c) (do (show (str label " +5") (intText (counterAdd c 5)))
                (show (str label " +1") (intText (counterAdd c 1)))))
    ((err e) (println (str label " err " e))))

fn ! main -> Int64
  (do
    (show "sha256" (sha256 "abc"))
    (show "later" (jsonText (later 21)))
    (show "boom" (unitText (boom "x")))
    (show "reject" (unitText (rejectLater "y")))
    (show "twice" (twice "ab"))
    (show "uuid" (match (randomUuid) ((ok u) (ok (stringFromInt64 (stringLength u)))) ((err e) (err e))))
    (show "progress" (jsonText (progressRun (j/jobj [(pair "steps" (j/jint 3)) (pair "output" (j/jstr "/tmp/out.mp4"))])
                                            (fn [(e j/Json)] -> Unit (println (str "event " (j/jsonEmit e)))))))
    (show "render" (jsonText (renderLike (j/jobj [(pair "frames" (j/jint 2)) (pair "outputLocation" (j/jstr "/tmp/r.mp4"))])
                                         (fn [(e j/Json)] -> Unit (println (str "frame " (j/jsonEmit e)))))))
    (counted "counter" 10)
    (println (str "mapped " (stringJoin (map (fn [(s String)] -> String (short8 (resultOr (sha256 s) "?"))) ["a" "b"]) ",")))
    (show "sync" (intText (emitThen 3 (fn [(e j/Json)] -> Unit (println (stringJoin (map (fn [(s String)] -> String (str "ev " s)) [(j/jsonEmit e)]) ""))))))
    (show "afn" (intText (awaitEach 2 (fn [(e j/Json)] -> Unit (println (str "aev " (j/jsonEmit e) " " (short8 (resultOr (sha256 (j/jsonEmit e)) "?"))))))))
    (show "trapcb" (intText (emitThen 1 (fn [(e j/Json)] -> Unit (trap "ERR_FIXTURE" "cb failed")))))
    (show "swallow" (intText (swallow (fn [(e j/Json)] -> Unit (trap "ERR_FIXTURE" "swallowed")))))
    (show "afntrap" (intText (awaitEach 1 (fn [(e j/Json)] -> Unit (match (sha256 "x") ((ok _) (trap "ERR_FIXTURE" "late")) ((err _) ()))))))
    0)
