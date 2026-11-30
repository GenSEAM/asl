(module aslGateway/tests/temperatureNoneTest
  :x [runTests]
  :i [(chat :a ch)
      (upstream :a u)
      (config :a c)])


; (:m :ref GW-ANTHROPIC-NO-TEMP :do "a model row :temperature none sends no temperature in the request body, for an openai-kind and an anthropic-kind provider alike, even when the request carries one; rows without it keep the 0.2; config check accepts none and refuses other words")
fn tempOf data: String -> String
  (match (stringIndexOf data "\"temperature\": ")
    ((none) "none")
    ((some at)
      (let [(rest (optionOr (stringSlice data (+ at 15) (stringLength data)) ""))
            (cut (optionOr (listHead (stringSplit (optionOr (listHead (stringSplit rest ",")) "") "}")) ""))]
        (stringTrim cut))))

fn ! drive! step: ch/ChatStep labels: String failFirst: Bool fuel: Int64 -> String
  (if (<= fuel 0)
    (str labels "|outOfFuel")
    (match step
      ((ch/stepDone r) labels)
      ((ch/stepRaised kind msg) (str labels "|raised " kind))
      ((ch/stepEffect eff k)
       (match eff
         ((ch/effRealpath _) (drive! (k (ch/outPath "/tmp")) labels failFirst (- fuel 1)))
         ((ch/effIsDir _) (drive! (k (ch/outBool true)) labels failFirst (- fuel 1)))
         ((ch/effClock) (drive! (k (ch/outFloat 1.0)) labels failFirst (- fuel 1)))
         ((ch/effBreakerDown _) (drive! (k (ch/outFloat 0.0)) labels failFirst (- fuel 1)))
         ((ch/effBreakerDownAll _) (drive! (k (ch/outFloats (list 0.0))) labels failFirst (- fuel 1)))
         ((ch/effBucket _ _ _) (drive! (k (ch/outBool true)) labels failFirst (- fuel 1)))
         ((ch/effHttp _ m _ _ request _ _ _)
          (let [(seen (str labels "|http:" m ":" (tempOf request.data)))]
            (if (and failFirst (= (listLength (stringSplit labels "|http:")) 1))
              (drive! (k (ch/outHttp (ch/httpError 500 "boom" (list) "{}"))) seen failFirst (- fuel 1))
              (drive! (k (ch/outHttp (ch/httpOk 200 (list (pair "Content-Type" "application/json")) "{\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"fine\"},\"finish_reason\":\"stop\"}]}"))) seen failFirst (- fuel 1)))))
         (_ (drive! (k ch/outDone) labels failFirst (- fuel 1)))))))

fn cfg m1extra: String -> String
  (str "(:gateway :v 2 :providers ((:provider :id fp :kind openai :base \"http://127.0.0.1:1\" :keyEnv FP_KEY) (:provider :id ap :kind anthropic :base \"http://127.0.0.1:2\" :keyEnv FP_KEY)) :models ((:model :id m1 :provider fp :name \"n1\"" m1extra ") (:model :id m3 :provider ap :name \"n3\"" m1extra ")) :profiles ((:profile :id default :routes ((:intent any :chain (m1)))) (:profile :id anth :routes ((:intent any :chain (m3))))) :uses ((:use :for default :profile default)))\n")

fn ! run! m1extra: String body: String -> String
  (match (c/gatewayConfigParse! (cfg m1extra) "default" ".asl/mem/calibration/index.asn")
    ((err e) (str "config: " e))
    ((ok table)
      (match (u/upstreamSettings (mapEmpty))
        ((err _) "no settings")
        ((ok st)
          (drive! (ch/chatStart! (ch/ChatRequest :path "/v1/chat/completions" :headers (list) :body body)
                    (ch/ChatWorld :env (mapFromPairs (list (pair "FP_KEY" "k-TEMP-1"))) :rootDir "/tmp" :settings st :agyPromptMaxBytes 10000 :table (ok table)))
                  "" false 200)))))

fn explicitBody model: String -> String
  (str "{\"model\":\"" model "\",\"temperature\":0.2,\"messages\":[{\"role\":\"user\",\"content\":\"hi\"}]}")

fn ! runTests -> Bool
  (let [(oaNone (run! " :temperature none" (explicitBody "default")))
        (oaPlain (run! "" (explicitBody "default")))
        (anNone (run! " :temperature none" (explicitBody "anth")))
        (anPlain (run! "" (explicitBody "anth")))
        (okNone (c/gatewayConfigCheckText! (cfg " :temperature none") "src" ".asl/mem/calibration/index.asn"))
        (badWord (c/gatewayConfigCheckText! (cfg " :temperature hot") "src" ".asl/mem/calibration/index.asn"))
        (clash (c/gatewayConfigCheckText! (cfg " :temperature none :temperatureFixed 1.0") "src" ".asl/mem/calibration/index.asn"))]
    (do (assert (stringContains? oaNone "|http:n1:none") (str "openai row :temperature none sends no temperature although the request has one: " oaNone))
        (assert (stringContains? oaPlain "|http:n1:0.2") (str "openai row without the key keeps the request temperature: " oaPlain))
        (assert (stringContains? anNone "|http:n3:none") (str "anthropic row :temperature none sends no temperature: " anNone))
        (assert (stringContains? anPlain "|http:n3:0.2") (str "anthropic row without the key keeps 0.2: " anPlain))
        (assert (= (pairSecond okNone) 0) (str "config check accepts :temperature none: " (pairFirst okNone)))
        (assert (and (= (pairSecond badWord) 1) (stringContains? (pairFirst badWord) "temperature")) (str "config check refuses another word: " (pairFirst badWord)))
        (assert (and (= (pairSecond clash) 1) (stringContains? (pairFirst clash) "temperatureFixed")) (str "none with temperatureFixed is exclusive: " (pairFirst clash)))
        true))
