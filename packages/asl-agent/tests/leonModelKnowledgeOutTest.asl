(module aslAgent/tests/leonModelKnowledgeOutTest
  :x [runTests]
  :i [])
; (:m :ref LEON-MODEL-KNOWLEDGE-OUT :do "the agent card no longer scrapes the gateway's Python for pools or env names or carries a default model, and the unused staticHint module is gone: the gateway owns models and pools, Leon names none")
fn ! runTests -> Bool
  (let [card (resultOr (fileReadString "asl/packages/asl-agent/src/card.asl") "")]
    (do
      (assert (not (stringEmpty? card)) "the card source is read")
      (assert (not (stringContains? card "os.environ")) "the card does not scrape os.environ from the gateway source")
      (assert (not (stringContains? card "bin/asl-gateway")) "the card does not read the gateway source")
      (assert (not (stringContains? card "gatewayPools")) "the card carries no gateway pools")
      (assert (not (stringContains? card "defaultModel")) "the card carries no default model")
      (assert (not (stringContains? card "ASL_ROOT_DIR")) "the card reads no env for its root")
      (assert (not (fileExists? "asl/packages/asl-agent/src/staticHint.asl")) "the unused staticHint module is deleted")
      true))
