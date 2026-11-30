(module asl-agent/tests/contextFromGatewayTest
  :x [runTests]
  :i [(asl-agent/context :a x) (asl-json/json :a j)])

fn gatewayText budget: String -> String
  (str "(:model :id \"mimo\" :name \"mimo\" " budget ")\n")

fn testServedBudget -> Bool
  (do
    (assert (= (x/contextTokensForIn (some "mimo") (j/jnull) false (gatewayText ":contextBudget 64000")) 64000)
      "a served entry with :contextBudget 64000 sizes the next turn to 64000")
    (assert (= (x/contextTokensForIn (some "mimo") (j/jnull) false (gatewayText "")) 8000)
      "an entry with no budget falls back to the config default 8000")
    true)

fn runTests -> Bool
  (testServedBudget)
