(module aslGateway/tests/reasoningCapTest
  :x [runTests]
  :i [(config :a c)
      (reasoningCap :a rc)])

; (:m :ref EMPTYLEN-REASONING-CAP :do "the pure reasoning-cap helpers: the answer headroom, the 2.5 chars per token streamed cut, and the load warning that names a no-op cap (cap plus headroom not below the row max_tokens) while a binding cap and cap 0 stay silent")
fn warnCfg cap: String maxTokens: String -> String
  (str "(:gateway :v 2 :providers ((:provider :id test :kind openai :base \"https://example.test/v1\" :keyEnv \"TEST_KEY\" :retry (:max 0 :emptyLength 1 :reasoningCap " cap ")))"
       " :models ((:model :id fl :provider test :name \"flash\" :effort low :reasoning true :stream true :maxTokens " maxTokens "))"
       " :intents ((:intent :id solo))"
       " :profiles ((:profile :id default :routes ((:intent solo :chain (fl)))))"
       " :uses ((:use :for default :profile default)))")

fn warningsOf cap: String maxTokens: String -> (List String)
  (match (c/gatewayProfilesLoadText! "/test" true (ok (warnCfg cap maxTokens)) "")
    ((ok t) (rc/reasoningCapWarnings t.models t.providers))
    ((err e) (list e)))

fn capWarned? ws: (List String) -> Bool
  (listAny? (fn [(w String)] -> Bool (stringContains? w "fl: :reasoningCap")) ws)

fn ! runTests -> Bool
  (do (assert (= (rc/reasoningAnswerHeadroom) 8192) "the answer headroom is 8192 tokens")
      (assert (= (rc/reasoningCapChars 6000) 15000) "cap 6000 cuts at 15000 chars, 2.5 per token")
      (assert (= (rc/reasoningCapChars 0) 0) "cap 0 cuts at 0 chars")
      (assert (capWarned? (warningsOf "12000" "16384")) "cap 12000 plus 8192 headroom is not below maxTokens 16384: load warns naming the alias")
      (assert (not (capWarned? (warningsOf "6000" "16384"))) "cap 6000 plus headroom is below maxTokens 16384: the cap binds, no warning")
      (assert (not (capWarned? (warningsOf "0" "16384"))) "cap 0 is off: no warning")
      true)
