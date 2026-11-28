(module asl-target-js/cloudflareWorkerTest
  :x [runTests]
  :i [(asl-target-js/cloudflareWorker :a cf)])

; (:m :ref CF-WORKER-TARGET :do "unit tests for Cloudflare Worker adapter: pure ES2020 fetch export without node:* imports and wrangler.toml generation with/without D1 binding")

fn runPure -> Bool
  (let [(wText (cf/workerEntryText))
        (c0 (cf/defaultWorkerConfig "genseam-api"))
        (t0 (cf/wranglerTomlText c0))
        (c1 (cf/WorkerConfig :name "genseam-api" :compatibilityDate "2026-11-01" :d1Binding "DB" :d1DatabaseName "genseam-growth" :d1DatabaseId "db-123"))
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
        (cfg (cf/WorkerConfig :name "genseam-api" :compatibilityDate "2026-11-01" :d1Binding "DB" :d1DatabaseName "genseam-growth" :d1DatabaseId "db-123"))]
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

fn ! runTests -> Bool
  (do
    (runPure)
    (runBuild!)
    true)
