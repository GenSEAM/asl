(module asl-target-js/browserBundleTest
  :x [runTests]
  :i [(asl-target-js/browser :a br) (asl-ir/types :a ty) (asl-json/json :a j) (asl-tools/fleet/run :a run)
      (asl-target-js/tests/fixtures/browserChecker :a bc)])

fn fixture name: String -> String
  (str "asl/packages/asl-target-js/tests/fixtures/" name ".asl")

fn ! bunOnPath! -> (Option String)
  (let [(d (run/runOneLimited (run/job (list "/bin/sh" "-c" "command -v bun") "/" (run/childEnv (list))) (run/limits 10 4)))
        (path (stringTrim d.out))]
    (if (and (= d.exit 0) (stringStartsWith? path "/")) (some path) (none)))

; (:m :ref JS-BROWSER-BUNDLE :do "driver run by bun: process, require, fetch and WebSocket are removed (Bun is read-only, so the bundle text is checked for it) before the bundle is imported, then the exported checker functions run and their values print as one JSON line")
fn driverText -> String
  (stringJoin
    ["for (const k of ['process', 'require', 'fetch', 'WebSocket']) { try { globalThis[k] = undefined; } catch (e) {} if (globalThis[k] !== undefined) { try { delete globalThis[k]; } catch (e) {} } }"
     "const denied = ['process', 'require', 'fetch', 'WebSocket'].filter((k) => globalThis[k] !== undefined);"
     "const m = await import('./bundle.mjs');"
     "const out = { denied, emails: [m['emailOk?']('a@b.co'), m['emailOk?']('nope')].map(String), score: String(m.passwordScore('hunter7!!')), describe: m.describe('a@b.co', 'hunter7!!') };"
     "console.log(JSON.stringify(out));"
     ""]
    "\n")

fn codes ds: (List ty/IrDiag) -> String
  (stringJoin (map (fn [(d ty/IrDiag)] -> String d.code) ds) ",")

fn messages ds: (List ty/IrDiag) -> String
  (stringJoin (map (fn [(d ty/IrDiag)] -> String d.message) ds) "; ")

fn ! testRefusals! -> Bool
  (do
    (match (br/browserBundle! (fixture "browserHostOnly"))
      ((ok _) (assert false "a host-only builtin is refused at build"))
      ((err ds) (do (assert (= (codes ds) "ERR_BROWSER_HOST_ONLY") (str "host-only builtin gets the named code: " (codes ds)))
                    (assert (stringContains? (messages ds) ":builtin \"fileReadString\"") (str "and names the builtin: " (messages ds))))))
    (match (br/browserBundle! "asl/packages/asl-target-js/tests/fixtures/jsForeign/main.asl")
      ((ok _) (assert false "a JS import is refused in browser mode"))
      ((err ds) (do (assert (stringContains? (codes ds) "ERR_BROWSER_HOST_ONLY") (str "a JS import is host-only: " (codes ds)))
                    (assert (stringContains? (messages ds) "foreign js ./lib/hash.mjs") (str "and names its module: " (messages ds))))))
    true)

; (:m :ref JS-BROWSER-BUNDLE :do "a bundle with a relative or node: import line left in it is found by bundleImports, one without is empty, and the inline page form escapes a closing script tag")
fn testScan! js: String -> Bool
  (do
    (assert (listEmpty? (br/bundleImports js)) "the real bundle holds no import line")
    (assert (= (listLength (br/bundleImports (str "import './x.mjs';\n" js))) 1) "a relative import left in a bundle is found")
    (assert (= (listLength (br/bundleImports (str js "import fs from 'node:fs';\n"))) 1) "a node: import left in a bundle is found")
    (assert (not (stringContains? (br/inlineScriptHtml "const s = '</script>';") "'</script>'")) "a closing script tag inside the text is escaped")
    (assert (stringStartsWith? (br/inlineScriptHtml js) "<script type=\"module\">") "inline form is one module script")
    true)

fn ! runTests -> Bool
  (do
    (testRefusals!)
    (match (br/browserBundle! (fixture "browserChecker"))
      ((err ds) (do (assert false (str "the checker bundles for the browser: " (messages ds))) false))
      ((ok js)
        (do
          (testScan! js)
          (assert (not (stringContains? js "node:")) "the bundle names no node: module")
          (assert (not (stringContains? js "Bun")) "the bundle names no Bun global")
          (assert (not (stringContains? js "require(")) "the bundle calls no require")
          (match (bunOnPath!)
            ((none) (do (assert false "bun is on PATH for the browser gate") false))
            ((some bun)
              (let [(root (str (optionOr (envGet "TMPDIR") "/tmp") "/asl_jsb_test_" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs))))]
                (do
                  (assert (ok? (dirCreate root)) "scratch dir")
                  (assert (ok? (fileWrite (str root "/bundle.mjs") js)) "bundle written")
                  (assert (ok? (fileWrite (str root "/driver.mjs") (driverText))) "driver written")
                  (let [(o (run/runGuarded (list bun (str root "/driver.mjs")) root (run/childEnv (list)) (run/limits 60 8)))]
                    (do
                      (assert (= o.exitCode 0) (str "driver exits 0 with process, require, fetch removed: " o.exitCode " " o.stderr))
                      (match (j/jsonParse (stringTrim o.stdout))
                        ((err e) (assert false (str "driver prints one JSON line: " e " " o.stdout)))
                        ((ok d)
                          (do
                            (assert (= (j/jsonEmit (optionOr (j/jsonGet d "denied") (j/jnull))) "[]") "no host global was left reachable")
                            (assert (= (j/jsonEmit (optionOr (j/jsonGet d "emails") (j/jnull))) (str "[\"" (str (bc/emailOk? "a@b.co")) "\",\"" (str (bc/emailOk? "nope")) "\"]")) "emailOk matches the native run")
                            (assert (= (j/jsonEmit (optionOr (j/jsonGet d "score") (j/jnull))) (str "\"" (stringFromInt64 (bc/passwordScore "hunter7!!")) "\"")) "passwordScore matches the native run")
                            (assert (= (j/jsonEmit (optionOr (j/jsonGet d "describe") (j/jnull))) (j/jsonEmit (j/jstr (bc/describe "a@b.co" "hunter7!!")))) "describe matches the native run")))))
                      (assert (ok? (pathRemove root)) "scratch dir removed")
                      true)))))))))
