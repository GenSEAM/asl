(module aslAgent/tests/servedContextTest
  :x [runTests]
  :i [(aslAgent/main :a m) (aslAgent/providers :a pv)])

; (:m :do "a served reply names both the alias that answered and the upstream HF model; the gateway row of the alias (synDs41Flash :contextBudget 120000) sizes the next turn. The widget case is the discriminator: its model name resolves no row, so only reading the alias first gets 120000 (the model-first mutant and the base both stay at 8000). The deepseek case is the measured cohort: 2026-12-02 node2 saw 292 of 495 sessions pinned at 8000 before the alias row was read")
fn gatewayText -> String
  (str "(:gateway :v 2 :models ("
       "(:model :id synDs41Flash :provider synthetic :name \"hf:deepseek-ai/DeepSeek-V4.1-Flash-1017\" :maxTokens 32768 :contextBudget 120000) "
       "(:model :id plainAlias :provider synthetic :name \"hf:acme/Widget-7B\" :maxTokens 32768)))\n")

fn metaOf fields: (List (Pair String String)) -> pv/TurnMeta
  (pv/TurnMeta :timing none :usage none :served (some fields) :finish none :truncated false)

fn ! runTests -> Bool
  (let [g (gatewayText)
        cohort (metaOf (list (pair "alias" "synDs41Flash") (pair "model" "hf:deepseek-ai/DeepSeek-V4.1-Flash-1017")))
        widget (metaOf (list (pair "alias" "synDs41Flash") (pair "model" "hf:acme/Widget-7B")))
        modelOnly (metaOf (list (pair "model" "hf:acme/Widget-7B")))
        plainMeta (metaOf (list (pair "alias" "plainAlias") (pair "model" "hf:acme/Widget-7B")))
        explicitMeta (metaOf (list (pair "alias" "synDs41Flash") (pair "model" "hf:deepseek-ai/DeepSeek-V4.1-Flash-1017") (pair "contextTokens" "5000")))]
    (do
      (assert (= (m/servedContextTokensIn cohort g false) (some 120000))
        "the synDs41Flash alias row sizes the deepseek cohort to 120000, not the 8000 it was pinned at")
      (assert (= (m/servedContextTokensIn widget g false) (some 120000))
        "the alias row's :contextBudget 120000 is read before the model name, which resolves no row")
      (assert (= (m/servedContextTokensIn modelOnly g false) (some 32000))
        "with no alias a model name that resolves no row stays small")
      (assert (= (m/servedContextTokensIn plainMeta g false) (some 32000))
        "an alias row with no budget and no family name stays small")
      (assert (= (m/servedContextTokensIn explicitMeta g false) (some 5000))
        "an explicit served :contextTokens wins over the alias row")
      (assert (= (m/servedContextTokensIn (pv/emptyMeta) g false) none)
        "a turn with no served fields yields no resize")
      true))
