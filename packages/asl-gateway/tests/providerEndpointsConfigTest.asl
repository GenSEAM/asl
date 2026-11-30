(module aslGateway/tests/providerEndpointsConfigTest
  :x [runTests]
  :i [(aslGateway/config :a cfg)])

fn runTests -> Bool
  (let [(rowText "(:gateway :endpoints (:gemini \"https://gem.example/v1\" :groq \"https://groq.example/v1\" :openrouter \"https://or.example/v1\" :ollama \"https://ol.example/v1\" :openai \"https://oa.example/v1\"))")
        (emptyText "(:gateway)")]
    (do
      (assert (= (cfg/providerEndpointFromText rowText "gemini") "https://gem.example/v1") "a row overrides gemini")
      (assert (= (cfg/providerEndpointFromText rowText "groq") "https://groq.example/v1") "a row overrides groq")
      (assert (= (cfg/providerEndpointFromText rowText "openrouter") "https://or.example/v1") "a row overrides openrouter")
      (assert (= (cfg/providerEndpointFromText rowText "ollama") "https://ol.example/v1") "a row overrides ollama")
      (assert (= (cfg/providerEndpointFromText rowText "openai") "https://oa.example/v1") "a row overrides openai")
      (assert (= (cfg/providerEndpointFromText emptyText "gemini") "https://generativelanguage.googleapis.com/v1beta/openai") "an absent row gives the gemini default")
      (assert (= (cfg/providerEndpointFromText emptyText "groq") "https://api.groq.com/openai/v1") "an absent row gives the groq default")
      (assert (= (cfg/providerEndpointFromText emptyText "openrouter") "https://openrouter.ai/api/v1") "an absent row gives the openrouter default")
      (assert (= (cfg/providerEndpointFromText emptyText "ollama") "https://ollama.com/v1") "an absent row gives the ollama default")
      (assert (= (cfg/providerEndpointFromText emptyText "openai") "https://openrouter.ai/api/v1") "an absent row gives the openai default")
      (assert (= (cfg/providerEndpointFromText emptyText "unknown") "") "an unknown name has no endpoint")
      true))
