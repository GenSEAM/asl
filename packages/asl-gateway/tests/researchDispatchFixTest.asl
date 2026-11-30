(module asl-forms/tests/researchDispatchFixTest
  :x [runTests]
  :i [(asl-forms/delegate :a d) (asl-json/json :a j) (aslGateway/pyText :a pt) (asl-tools/fleet/run :a fr)])

; (:m :do "gates for agy plugin.json creation and claude-* effort omission on agy research CLI dispatch")
fn ! chmodX! path: String -> Bool
  (ok? (fr/shellOut (str "/bin/chmod 755 " path) 5000))

fn agyStubScript -> String
  "#!/bin/sh\ndir=\"\"\nwhile [ $# -gt 0 ]; do\n  if [ \"$1\" = \"--add-dir\" ] && [ -z \"$dir\" ]; then dir=\"$2\"; shift 2; continue; fi\n  shift\ndone\nif [ ! -f \"$dir/.agents/plugins/aslGateway/plugin.json\" ]; then echo \"missing plugin.json\" >&2; exit 2; fi\nif [ ! -f \"$dir/.agents/plugins/aslGateway/agents/aslGateway.md\" ]; then echo \"missing aslGateway.md\" >&2; exit 3; fi\nprintf '{\"response\":\"agy-ok\"}'\n"

fn ! runTests -> Bool
  (let [(base (str "/tmp/aslResearchDispFix." (stringFromInt64 (procSelf))))
        (_ (pathRemove base))
        (made (dirCreate base))
        (stub (str base "/agy-stub"))
        (w1 (fileWrite stub (agyStubScript)))
        (ch (chmodX! stub))
        (dispRes (d/researchDispatchWith "agy" (j/jstr "claude-opus-5-5-medium") (j/jstr "low") "audit prompt" (mapFromPairs (list (pair "AGY_BIN" stub)))))
        (claudeArgv (d/researchCliArgv! "agy" (j/jstr "claude-opus-5-5-medium") (j/jstr "low") "p"))
        (flashArgv (d/researchCliArgv! "agy" (j/jstr "gemini-3.8-flash") (j/jstr "high") "p"))
        (cleaned (pathRemove base))]
    (do
      (assert (and (ok? made) (ok? w1) ch) "agy stub script created")
      (assert (match dispRes ((ok obj) (pt/pyEq (optionOr (pt/jget obj "text") (j/jnull)) (j/jstr "agy-ok"))) ((err _) false))
        "agy research dispatch writes both plugin.json and aslGateway.md before invoking agy")
      (assert (not (listContains? claudeArgv "--effort"))
        "agy dispatch omits --effort for claude-* models whose effort is in the model id")
      (assert (listContains? flashArgv "--effort")
        "agy dispatch retains --effort for non-claude models")
      (assert (ok? cleaned) "temp dir cleaned")
      true))
