(module asl-target-js/cloudflareWorker
  :x [WorkerBuild WorkerConfig defaultWorkerConfig workerEntryText wranglerTomlText buildCloudflareWorker!]
  :i [(asl-ir/link :a lk) (asl-ir/types :a ty) (asl-target-js/emit :a em)])

; (:m :ref CF-WORKER-TARGET :do "Cloudflare Workers emitter adapter over asl-target-js: emits pure ES2020 main.mjs plus zero-node:* worker.mjs exporting default fetch(request, env, ctx) and a ready-to-deploy wrangler.toml.")

(schema WorkerConfig
  (:f name String)
  (:f compatibilityDate String)
  (:f d1Binding String)
  (:f d1DatabaseName String)
  (:f d1DatabaseId String))

(schema WorkerBuild
  (:f dir String)
  (:f entryFile String)
  (:f wranglerFile String)
  (:f project String))

fn defaultWorkerConfig name: String -> WorkerConfig
  (WorkerConfig
    :name (if (stringEmpty? (stringTrim name)) "asl-worker" (stringTrim name))
    :compatibilityDate "2026-11-01"
    :d1Binding ""
    :d1DatabaseName ""
    :d1DatabaseId "")

; (:m :ref CF-WORKER-TARGET :do "Cloudflare Worker module wrapper: zero node:* imports, passes request method/url/body JSON to ASL handleFetch(reqJson) or main() and returns a standard Response")
fn workerEntryText -> String
  (stringJoin
    ["import * as m from './main.mjs';"
     "export default {"
     "  async fetch(request, env, ctx) {"
     "    const url = new URL(request.url);"
     "    const body = request.method === 'GET' || request.method === 'HEAD' ? '' : await request.text();"
     "    const payload = JSON.stringify({ method: request.method, path: url.pathname, query: url.search, body });"
     "    try {"
     "      const fn = typeof m.handleFetch === 'function' ? m.handleFetch : m.main;"
     "      const out = await fn(payload);"
     "      const text = typeof out === 'string' ? out : JSON.stringify(out ?? { ok: true });"
     "      return new Response(text, { status: 200, headers: { 'Content-Type': 'application/json; charset=utf-8' } });"
     "    } catch (e) {"
     "      const msg = e instanceof m.AslTrap ? e.message : String(e && e.message ? e.message : e);"
     "      return new Response(JSON.stringify({ ok: false, error: msg }), { status: 500, headers: { 'Content-Type': 'application/json; charset=utf-8' } });"
     "    }"
     "  }"
     "};"
     ""]
    "\n")

fn wranglerTomlText cfg: WorkerConfig -> String
  (let [(base (str "name = \"" cfg.name "\"\n"
                   "main = \"worker.mjs\"\n"
                   "compatibility_date = \"" cfg.compatibilityDate "\"\n"))]
    (if (stringEmpty? (stringTrim cfg.d1Binding))
      base
      (str base
           "\n[[d1_databases]]\n"
           "binding = \"" cfg.d1Binding "\"\n"
           "database_name = \"" cfg.d1DatabaseName "\"\n"
           "database_id = \"" cfg.d1DatabaseId "\"\n")))

fn ! isDir? p: String -> Bool
  (match (fileStat p) ((ok st) st.isDir) ((err _) false))

fn ! dirsUp! dir: String -> (Result Unit String)
  (fold (fn [(acc (Result Unit String)) (p String)] -> (Result Unit String)
          (cond ((err? acc) acc) ((isDir? p) acc) (else (dirCreate p))))
        (ok ())
        (map (fn [(n Int64)] -> String (str "/" (stringJoin (listTake (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit dir "/")) n) "/")))
             (range 1 (+ 1 (listLength (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit dir "/")))))))

fn ! buildCloudflareWorker! entry: String projectDir: String outDir: String cfg: WorkerConfig -> (Result WorkerBuild String)
  (match (realPath projectDir)
    ((err e) (err (str "ERR_CF_PROJECT: " projectDir ": " e)))
    ((ok project)
      (match (lk/linkEntry! entry)
        ((err ds) (err (stringJoin (map (fn [(d ty/IrDiag)] -> String (str d.code ": " d.message)) ds) "\n")))
        ((ok m)
          (match (em/emitJsModuleFor m project)
            ((err ds) (err (stringJoin (map (fn [(d ty/IrDiag)] -> String (str d.code ": " d.message)) ds) "\n")))
            ((ok js)
              (let [(steps (list (dirsUp! outDir)
                                 (fileWrite (str outDir "/main.mjs") js)
                                 (fileWrite (str outDir "/worker.mjs") (workerEntryText))
                                 (fileWrite (str outDir "/wrangler.toml") (wranglerTomlText cfg))))
                    (bad (listFind err? steps))]
                (match bad
                  ((some (err e)) (err (str "ERR_CF_OUT: " outDir ": " e)))
                  (_ (ok (WorkerBuild :dir outDir :entryFile (str outDir "/worker.mjs") :wranglerFile (str outDir "/wrangler.toml") :project project)))))))))))
