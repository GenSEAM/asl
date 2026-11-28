(module asl-forms/tests/researchDispatchFixTest
  :x [runTests]
  :i [(asl-forms/delegate :a d) (asl-json/json :a j) (aslGateway/pyText :a pt) (aslGateway/config :a cfg) (aslGateway/research :a rs) (asl-tools/fleet/run :a fr)])

; (:m :ref RESEARCH-ENGINE-FIX :do "gates for the agy plugin.json written by the shared cliDispatch writer and the per-call research :profile key")

fn ! chmodX! path: String -> Bool
  (ok? (fr/shellOut (str "/bin/chmod 755 " path) 5000))

fn agyStubScript -> String
  "#!/bin/sh\ndir=\"\"\nwhile [ $# -gt 0 ]; do\n  if [ \"$1\" = \"--add-dir\" ] && [ -z \"$dir\" ]; then dir=\"$2\"; shift 2; continue; fi\n  shift\ndone\nif [ ! -f \"$dir/.agents/plugins/aslGateway/plugin.json\" ]; then echo \"missing plugin.json\" >&2; exit 2; fi\nif [ ! -f \"$dir/.agents/plugins/aslGateway/agents/aslGateway.md\" ]; then echo \"missing aslGateway.md\" >&2; exit 3; fi\nprintf '{\"response\":\"agy-ok\"}'\n"

fn profileConfig -> String
  (str "(:gateway :v 2 :profile base\n"
       " :providers ((:provider :id synthetic :kind openai :base \"https://syn.test/v1\" :keyEnv SYN_TEST_KEY))\n"
       " :models ((:model :id m1 :provider synthetic :name \"hf:a\" :maxTokens 1000 :timeoutSec 60))\n"
       " :intents ((:intent :id research) (:intent :id audit))\n"
       " :profiles ((:profile :id base :routes ((:intent any :chain (m1)))) (:profile :id p :routes ((:intent research :chain (m1)) (:intent audit :chain (m1)))))\n"
       " :uses ((:use :for default :profile base)))\n")

fn ! testProfile! -> Bool
  (match (cfg/gatewayConfigParse! (profileConfig) "research-profile-test" "")
    ((err m) (do (assert false (str "config parse failed: " m)) false))
    ((ok tbl)
      (do
      (assert (match (rs/researchGatewayRoutes! tbl (d/researchProfileChoice "p" (none)) "") ((ok r) (= (pairFirst r) "p")) ((err _) false)) "the named profile is the one routed")
      (assert (match (rs/researchGatewayRoutes! tbl (d/researchProfileChoice "nope" (none)) "") ((err e) (pt/hasSubstr e.msg "unknown profile nope")) ((ok _) false)) "an unknown profile fails loudly and names itself")
        true)))

fn ! runTests -> Bool
  (let [(base (str "/tmp/aslResearchDispFix." (stringFromInt64 (procSelf))))
        (_ (pathRemove base))
        (made (dirCreate base))
        (stub (str base "/agy-stub"))
        (w1 (fileWrite stub (agyStubScript)))
        (ch (chmodX! stub))
        (dispRes (d/researchDispatchWith "agy" (j/jstr "claude-opus-5-5-medium") (j/jstr "low") "audit prompt" (mapFromPairs (list (pair "AGY_BIN" stub)))))
        (cleaned (pathRemove base))]
    (do
      (assert (and (ok? made) (ok? w1) ch) "agy stub script created")
      (assert (match dispRes ((ok obj) (pt/pyEq (optionOr (pt/jget obj "text") (j/jnull)) (j/jstr "agy-ok"))) ((err _) false))
        "agy research dispatch writes both plugin.json and aslGateway.md before invoking agy")
      (assert (match (d/researchProfileChoice "p" (some "pinned")) ((some n) (= n "p")) ((none) false)) "a (:research :profile p) key wins over the worktree pin")
      (assert (match (d/researchProfileChoice "" (some "pinned")) ((some n) (= n "pinned")) ((none) false)) "no :profile key keeps the worktree pin")
      (assert (let [(mode (j/jobj (list (pair "wallSeconds" (j/jint 600)) (pair "auditWallSeconds" (j/jint 180)))))
                    (clock (fn [(u Int64)] -> Int64 300000))]
                (and (= (d/researchPlanTimeoutSeconds mode true "extract this" 0 clock) 120)
                     (= (d/researchPlanTimeoutSeconds mode true "AUDIT. check" 0 clock) 300)
                     (= (d/researchPlanTimeoutSeconds mode false "extract this" 0 clock) 300)))
        "a CLI extraction call of a run with an audit pending is cut to the wall left minus the audit reserve; the audit call and a run without audit get the wall left")
      (assert (ok? cleaned) "temp dir cleaned")
      (testProfile!)))
