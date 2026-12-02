(module aslGateway/tests/serverServedErrorTest
  :x [runTests]
  :i [(aslGateway/server :a gs)
      (aslGateway/chat :a ch)])

fn headerOf hs: (List (Pair String String)) k: String -> (Option String)
  (match (listHead hs)
    ((none) none)
    ((some p) (if (= (pairFirst p) k) (some (pairSecond p)) (headerOf (optionOr (listTail hs) (list)) k))))

fn ! runTests -> Bool
  (let [(okOut (ch/outHttp (ch/httpOk 200 (list) "ok")))
        (errOut (ch/outHttp (ch/httpError 500 "boom" (list) "body")))
        (okServed (gs/withServedModel okOut "alias/model"))
        (errServed (gs/withServedModel errOut "alias/model"))]
    (do
      (assert (match okServed
                ((ch/outHttp (ch/httpOk _ hs _)) (= (headerOf hs "x-asl-served-model") (some "alias/model")))
                (_ false))
              "an httpOk reply still carries x-asl-served-model")
      (assert (match errServed
                ((ch/outHttp (ch/httpError _ _ hs _)) (= (headerOf hs "x-asl-served-model") (some "alias/model")))
                (_ false))
              "an httpError reply carries x-asl-served-model")
      (assert (match errServed
                ((ch/outHttp (ch/httpError 500 "boom" _ "body")) true)
                (_ false))
              "the httpError status, reason and body are unchanged")
      true))
