(module asl-json/tests/jsonStrictTest
  :x [runTests]
  :i [(asl-json/json :a j)])

fn dupKeyErr src: String key: String -> Bool
  (match (j/jsonParse src)
    ((ok _) false)
    ((err e) (and (stringContains? e "ERR_JSON_DUPLICATE_KEY") (stringContains? e key))))

fn bigRoundTrip s: String -> Bool
  (match (j/jsonParse s)
    ((ok v)
     (and (= (j/jsonEmit v) s)
          (match v ((j/jbig t) (= t s)) (_ false))))
    ((err _) false))

fn maxIntIsJint -> Bool
  (match (j/jsonParse "9223372036854775807")
    ((ok v) (match v ((j/jint i) (= i 9223372036854775807)) (_ false)))
    ((err _) false))

fn minIntIsJint -> Bool
  (match (j/jsonParse "-9223372036854775808")
    ((ok v) (match v ((j/jint _) (= (j/jsonEmit v) "-9223372036854775808")) (_ false)))
    ((err _) false))

fn rejected s: String -> Bool
  (match (j/jsonParse s) ((ok _) false) ((err _) true))

fn lenientLastWins -> Bool
  (match (j/jsonParseLenient "{\"response\": \"a\", \"response\": \"b\"}")
    ((ok v) (match v
              ((j/jobj kvs) (and (= (listLength kvs) 2)
                                 (match (listLast kvs) ((some p) (= (pairFirst p) "response")) (_ false))))
              (_ false)))
    ((err _) false))

fn runTests -> Bool
  (do
    (assert (dupKeyErr "{\"a\":1,\"a\":2}" "a") "duplicate key err names the key")
    (assert (dupKeyErr "{\"x\":{\"b\":1,\"b\":2}}" "b") "nested duplicate key err names the key")
    (assert (lenientLastWins) "the lenient parse keeps a repeated key in source order so last-wins reads it")
    (assert (bigRoundTrip "12345678901234567890") "big positive integer round-trips byte for byte")
    (assert (bigRoundTrip "-9223372036854775809") "big negative integer round-trips byte for byte")
    (assert (maxIntIsJint) "Int64 max stays jint")
    (assert (minIntIsJint) "Int64 min stays jint")
    (assert (rejected "[1,]") "trailing comma in array stays rejected")
    (assert (rejected "[01]") "leading zero stays rejected")
    (assert (rejected "\"\\ud800\"") "lone surrogate stays rejected")
    (assert (rejected "1 2") "trailing junk stays rejected")
    true)
