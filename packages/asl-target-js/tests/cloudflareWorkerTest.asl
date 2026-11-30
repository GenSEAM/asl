(module asl-target-js/cloudflareWorkerTest
  :x [runTests]
  :i [(asl-target-js/cloudflareWorker :a cf) (asl-json/json :a j) (asl-tools/fleet/run :a run)])

; (:m :ref CF-WORKER-TARGET :do "unit tests for Cloudflare Worker adapter: pure ES2020 fetch export without node:* imports and wrangler.toml generation with/without D1 binding")
fn runPure -> Bool
  (let [(wText (cf/workerEntryText))
        (c0 (cf/defaultWorkerConfig "genseam-api"))
        (t0 (cf/wranglerTomlText c0))
        (c1 (cf/WorkerConfig :name "genseam-api" :compatibilityDate "2026-11-01" :d1Binding "DB" :d1DatabaseName "genseam-growth" :d1DatabaseId "db-123" :envNames (list)))
        (t1 (cf/wranglerTomlText c1))]
    (do
      (assert (stringContains? wText "export default {") "worker wrapper exports default object")
      (assert (stringContains? wText "async fetch(request, env, ctx)") "worker wrapper implements Cloudflare fetch handler")
      (assert (not (stringContains? wText "node:")) "worker wrapper contains zero node:* imports")
      (assert (stringContains? t0 "name = \"genseam-api\"") "wrangler.toml includes worker name")
      (assert (not (stringContains? t0 "[[d1_databases]]")) "wrangler.toml omits D1 block when binding is empty")
      (assert (stringContains? t1 "[[d1_databases]]") "wrangler.toml includes D1 block when binding is set")
      (assert (stringContains? t1 "database_name = \"genseam-growth\"") "wrangler.toml includes D1 database_name")
      true))

fn secretFree? text: String -> Bool
  (let [(t (stringLower text))]
    (and (not (stringContains? t "secret"))
         (and (not (stringContains? t "token"))
              (and (not (stringContains? t "password"))
                   (and (not (stringContains? t "api_key"))
                        (and (not (stringContains? t "bearer"))
                             (not (stringContains? t "/users/"))))))))

fn ! outText! dir: String name: String -> String
  (match (fileReadString (str dir "/" name))
    ((ok t) t)
    ((err e) (str "UNREADABLE " e)))

; (:m :ref CF-WORKER-TARGET :do "builds the hello fixture twice into two directories: main.mjs, worker.mjs and wrangler.toml must be byte-identical between builds and carry no secret-like text, token, bearer or absolute home path")
fn ! runBuild! -> Bool
  (let [(root (str (optionOr (envGet "TMPDIR") "/tmp") "/asl_cf_test_" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs))))
        (entry "asl/packages/asl-target-js/tests/fixtures/hello.asl")
        (proj "asl/packages/asl-target-js/tests/fixtures")
        (cfg (cf/WorkerConfig :name "genseam-api" :compatibilityDate "2026-11-01" :d1Binding "DB" :d1DatabaseName "genseam-growth" :d1DatabaseId "db-123" :envNames (list)))]
    (let [(b1 (cf/buildCloudflareWorker! entry proj (str root "/a") cfg))
          (b2 (cf/buildCloudflareWorker! entry proj (str root "/b") cfg))]
      (do
        (assert (ok? b1) "worker build succeeds on the hello fixture")
        (assert (ok? b2) "second worker build succeeds")
        (let [(texts (map (fn [(n String)] -> (Pair String String) (pair (outText! (str root "/a") n) (outText! (str root "/b") n))) (list "main.mjs" "worker.mjs" "wrangler.toml")))]
          (do
            (assert (all? (fn [(p (Pair String String))] -> Bool (= (pairFirst p) (pairSecond p))) texts) "emitted worker files are byte-stable across builds")
            (assert (all? (fn [(p (Pair String String))] -> Bool (and (not (stringContains? (pairFirst p) "UNREADABLE")) (secretFree? (pairFirst p)))) texts) "emitted worker files hold no secret-like text or home path")
            (assert (ok? (pathRemove root)) "cf test dir removed")
            true)))))

fn ! bunOnPath! -> (Option String)
  (let [(d (run/runOneLimited (run/job (list "/bin/sh" "-c" "command -v bun") "/" (run/childEnv (list))) (run/limits 10 4)))
        (path (stringTrim d.out))]
    (if (and (= d.exit 0) (stringStartsWith? path "/")) (some path) (none)))

; (:m :ref CF-WORKER-TARGET :do "driver run by bun against the emitted worker.mjs with a mock env.DB that records every prepare(sql).bind(...params).run(); prints one JSON document of the responses and recorded statements")
fn driverText -> String
  (stringJoin
    ["import worker from './lead/worker.mjs';"
     "import plain from './plain/worker.mjs';"
     "import { d1Exec, d1Query, envGet, bindEnv } from './lead/cfHost.mjs';"
     "const calls = [];"
     "const DB = { prepare(sql) { return { bind(...params) { return { async run() { calls.push({ sql, params }); return { meta: { changes: 1, last_row_id: 7 } }; }, async all() { calls.push({ sql, params }); return { results: [{ id: 1 }] }; } }; } }; } };"
     "const env = { DB, SITE: 'genseam' };"
     "const send = async (w, method, path, body) => { const r = await w.fetch(new Request('https://x.test' + path, { method, body }), env, {}); return { status: r.status, cors: r.headers.get('access-control-allow-origin'), type: r.headers.get('content-type'), body: await r.text() }; };"
     "const lead = (email) => JSON.stringify({ email, name: 'Ada' });"
     "const out = {};"
     "out.options = await send(worker, 'OPTIONS', '/api/leads');"
     "out.invalid = await send(worker, 'POST', '/api/leads', lead('nope'));"
     "out.callsAfterInvalid = calls.length;"
     "out.valid = await send(worker, 'POST', '/api/leads', lead('ada@example.com'));"
     "out.calls = calls.slice();"
     "out.missing = await send(worker, 'GET', '/nothing');"
     "out.site = await send(worker, 'GET', '/api/site');"
     "out.plain = await send(plain, 'GET', '/');"
     "bindEnv(env);"
     "const rej = async (f) => { try { await f(); return 'resolved'; } catch (e) { return String(e.message).split(':')[0]; } };"
     "out.undeclared = await rej(() => d1Exec('OTHER', 'SELECT 1', []));"
     "out.notArray = await rej(() => d1Query('DB', 'SELECT 1', 'x'));"
     "out.undeclaredEnv = await rej(async () => envGet('HOME'));"
     "out.callsAfterRejects = calls.length;"
     "console.log(JSON.stringify(out));"
     ""]
    "\n")

fn at doc: j/Json path: (List String) -> j/Json
  (fold (fn [(acc j/Json) (k String)] -> j/Json (match (j/jsonGet acc k) ((some v) v) ((none) (j/jstr "MISSING"))))
        doc path)

fn atStr doc: j/Json path: (List String) -> String
  (match (at doc path) ((j/jstr s) s) ((j/jint n) (stringFromInt64 n)) (other (j/jsonEmit other)))

fn ! build! root: String sub: String entry: String -> Bool
  (match (cf/buildCloudflareWorker! (str "asl/packages/asl-target-js/tests/fixtures/" entry) "asl/packages/asl-target-js/tests/fixtures" (str root "/" sub)
            (cf/WorkerConfig :name "genseam-api" :compatibilityDate "2026-11-01" :d1Binding "DB" :d1DatabaseName "genseam-growth" :d1DatabaseId "db-123" :envNames (list "SITE")))
    ((ok _) true)
    ((err e) (do (assert false (str "worker " sub " builds: " e)) false)))

; (:m :ref CF-WORKER-TARGET :do "end to end under bun with a mock env.DB: OPTIONS gives 204 with CORS headers, an invalid email 400 with no statement run, a valid one 201 with exactly one bound INSERT whose SQL holds placeholders and whose params are an array, an unknown path 404, env lookup reads a declared name, a string return stays 200, and undeclared bindings, non-array params and undeclared env names are refused by name")
fn ! runBun! -> Bool
  (match (bunOnPath!)
    ((none) (do (assert false "bun is on PATH for the worker gate") false))
    ((some bun)
      (let [(root (str (optionOr (envGet "TMPDIR") "/tmp") "/asl_cfw_test_" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs))))]
        (do
          (assert (and (build! root "lead" "cfHandler.asl") (build! root "plain" "cfPlain.asl")) "both fixtures build")
          (assert (ok? (fileWrite (str root "/package.json") "{\"type\":\"module\",\"private\":true}\n")) "package.json written")
          (assert (ok? (fileWrite (str root "/driver.mjs") (driverText))) "driver written")
          (let [(o (run/runGuarded (list bun (str root "/driver.mjs")) root (run/childEnv (list)) (run/limits 60 8)))]
            (do
              (assert (= o.exitCode 0) (str "driver exits 0: " o.exitCode " " o.stderr))
              (match (j/jsonParse (stringTrim o.stdout))
                ((err e) (do (assert false (str "driver prints one JSON document: " e " " o.stdout)) false))
                ((ok d)
                  (do
                    (assert (= (atStr d (list "options" "status")) "204") "OPTIONS gives 204")
                    (assert (= (atStr d (list "options" "cors")) "*") "OPTIONS carries the CORS header")
                    (assert (= (atStr d (list "options" "body")) "") "204 has no body")
                    (assert (= (atStr d (list "invalid" "status")) "400") "an invalid email gives 400")
                    (assert (= (atStr d (list "callsAfterInvalid")) "0") "an invalid email runs no statement")
                    (assert (= (atStr d (list "valid" "status")) "201") "a valid lead gives 201")
                    (assert (= (atStr d (list "valid" "cors")) "*") "201 carries CORS")
                    (assert (= (atStr d (list "valid" "type")) "application/json; charset=utf-8") "a response without content-type defaults to JSON")
                    (assert (= (match (at d (list "calls")) ((j/jarr xs) (listLength xs)) (_ -1)) 1) "exactly one statement ran")
                    (assert (= (atStr d (list "calls" "0" "sql")) "MISSING") "calls is an array, not an object")
                    (let [(c (match (at d (list "calls")) ((j/jarr xs) (optionOr (listHead xs) (j/jnull))) (_ (j/jnull))))]
                      (do
                        (assert (stringStartsWith? (atStr c (list "sql")) "INSERT INTO leads") "the statement is the INSERT")
                        (assert (stringContains? (atStr c (list "sql")) "VALUES (?, ?)") "the SQL holds placeholders")
                        (assert (not (stringContains? (atStr c (list "sql")) "ada@example.com")) "no param value is concatenated into the SQL")
                        (assert (= (atStr c (list "params")) "[\"ada@example.com\",\"Ada\"]") "params are a bound array")))
                    (assert (= (atStr d (list "missing" "status")) "404") "an unknown path gives 404")
                    (assert (= (atStr d (list "site" "body")) "genseam") "env lookup reads a declared name")
                    (assert (= (atStr d (list "plain" "status")) "200") "a string return stays 200")
                    (assert (= (atStr d (list "plain" "type")) "application/json; charset=utf-8") "a string return stays JSON")
                    (assert (= (atStr d (list "plain" "body")) "{\"plain\":true}") "a string return is the body as is")
                    (assert (= (atStr d (list "undeclared")) "ERR_CF_D1_BINDING") "an undeclared D1 binding is refused by name")
                    (assert (= (atStr d (list "notArray")) "ERR_CF_D1_PARAMS") "params that are not an array are refused")
                    (assert (= (atStr d (list "undeclaredEnv")) "ERR_CF_ENV_NAME") "an undeclared env name is refused")
                    (assert (= (atStr d (list "callsAfterRejects")) "1") "refused calls run no statement")
                    (assert (ok? (pathRemove root)) "cfw test dir removed")
                    true)))))))))

fn ! runBadNames! -> Bool
  (let [(cfg (cf/WorkerConfig :name "x" :compatibilityDate "2026-11-01" :d1Binding "D\"B" :d1DatabaseName "n" :d1DatabaseId "i" :envNames (list)))
        (r (cf/buildCloudflareWorker! "asl/packages/asl-target-js/tests/fixtures/cfPlain.asl" "asl/packages/asl-target-js/tests/fixtures" "/nonexistent/cfw" cfg))]
    (do
      (assert (match r ((err e) (stringStartsWith? e "ERR_CF_NAME")) (_ false)) "a binding name that is not an identifier is refused before anything is written")
      (assert (stringContains? (cf/hostBridgeText (cf/defaultWorkerConfig "x")) "const D1 = [];") "no binding declared means no D1 name resolves")
      true))

fn ! runTests -> Bool
  (do
    (runPure)
    (runBuild!)
    (runBadNames!)
    (runBun!)
    true)
