(module asl-target-js/cloudflareWorker
  :x [WorkerBuild WorkerConfig defaultWorkerConfig workerEntryText hostBridgeText wranglerTomlText buildCloudflareWorker!]
  :i [(asl-ir/link :a lk) (asl-ir/types :a ty) (asl-ir/blocks :a bl) (asl-target-js/emit :a em)])

; (:m :ref CF-WORKER-TARGET :do "Cloudflare Workers emitter adapter over asl-target-js: emits pure ES2020 main.mjs plus zero-node:* worker.mjs exporting default fetch(request, env, ctx) and a ready-to-deploy wrangler.toml.")
(schema WorkerConfig
  (:f name String)
  (:f compatibilityDate String)
  (:f d1Binding String)
  (:f d1DatabaseName String)
  (:f d1DatabaseId String)
  (:f envNames (List String)))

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
    :d1DatabaseId ""
    :envNames (list))

; (:m :ref CF-WORKER-TARGET :do "Cloudflare Worker module wrapper: zero node:* imports, passes request method/url/body JSON and the host bridge to ASL handleFetch(reqJson, host) or main(); a (Response :status :headers :body) record becomes that HTTP response, a string stays a 200 JSON body, a bad status or body traps as 500")
fn workerEntryText -> String
  (stringJoin
    ["import * as m from './main.mjs';"
     "import { host, bindEnv } from './cfHost.mjs';"
     "const JSON_TYPE = 'application/json; charset=utf-8';"
     "const text = (s) => (typeof s === 'string' ? s : s && s.b instanceof Uint8Array ? new TextDecoder('utf-8').decode(s.b) : null);"
     "const isResponse = (o) => o !== null && typeof o === 'object' && typeof o.$schema === 'string' && /(^|\\.)Response$/.test(o.$schema) && 'status' in o && 'headers' in o && 'body' in o;"
     "const walk = (t, out) => {"
     "  if (!t || t.name !== 'preludeNode') return out;"
     "  walk(t.fields[3], out);"
     "  const k = text(t.fields[0]), v = text(t.fields[1]);"
     "  if (k === null || v === null) throw new Error('ERR_CF_RESPONSE: header names and values must be strings');"
     "  out.push([k, v]);"
     "  return walk(t.fields[4], out);"
     "};"
     "const headerPairs = (h) => (h && h.name === 'preludeMapOf' ? walk(h.fields[1], []) : h && typeof h === 'object' && Object.getPrototypeOf(h) === Object.prototype ? Object.entries(h) : (() => { throw new Error('ERR_CF_RESPONSE: headers must be a (Map String String)'); })());"
     "const toResponse = (out) => {"
     "  if (isResponse(out)) {"
     "    const status = Number(out.status);"
     "    if (!Number.isInteger(status) || status < 200 || status > 599) throw new Error('ERR_CF_RESPONSE: status ' + String(out.status) + ' is outside 200..599');"
     "    const body = text(out.body);"
     "    if (body === null) throw new Error('ERR_CF_RESPONSE: body must be a string');"
     "    const headers = new Headers();"
     "    for (const [k, v] of headerPairs(out.headers)) headers.set(k, v);"
     "    if (!headers.has('content-type')) headers.set('Content-Type', JSON_TYPE);"
     "    return new Response(status === 204 || status === 205 || status === 304 ? null : body, { status, headers });"
     "  }"
     "  const t = typeof out === 'string' ? out : JSON.stringify(out ?? { ok: true });"
     "  return new Response(t, { status: 200, headers: { 'Content-Type': JSON_TYPE } });"
     "};"
     "export default {"
     "  async fetch(request, env, ctx) {"
     "    const url = new URL(request.url);"
     "    const body = request.method === 'GET' || request.method === 'HEAD' ? '' : await request.text();"
     "    const payload = JSON.stringify({ method: request.method, path: url.pathname, query: url.search, body });"
     "    try {"
     "      bindEnv(env);"
     "      const fn = typeof m.handleFetch === 'function' ? m.handleFetch : m.main;"
     "      return toResponse(await fn(payload, host));"
     "    } catch (e) {"
     "      const msg = e instanceof m.AslTrap ? e.message : String(e && e.message ? e.message : e);"
     "      return new Response(JSON.stringify({ ok: false, error: msg }), { status: 500, headers: { 'Content-Type': JSON_TYPE } });"
     "    }"
     "  }"
     "};"
     ""]
    "\n")

fn nameOk? n: String -> Bool
  (and (not (stringEmpty? n))
       (all? (fn [(c String)] -> Bool (or (stringContains? "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz_" c) (stringContains? "0123456789" c))) (stringChars n)))

; (:m :ref CF-WORKER-TARGET :do "host bridge module cfHost.mjs: ASL imports d1Query, d1Exec and envGet from the reserved module asl:cloudflare; only bindings and names declared in the WorkerConfig resolve, SQL always runs as env[binding].prepare(sql).bind(...params) with params an array, and a missing env, binding or value traps by name")
fn hostBridgeText cfg: WorkerConfig -> String
  (let [(d1 (if (stringEmpty? (stringTrim cfg.d1Binding)) (list) (list cfg.d1Binding)))
        (names (listAppend d1 cfg.envNames))]
    (stringJoin
      [(str "const D1 = [" (stringJoin (map bl/quoted d1) ", ") "];")
       (str "const NAMES = [" (stringJoin (map bl/quoted names) ", ") "];")
       "let env = null;"
       "export const bindEnv = (e) => { env = e; };"
       "const bad = (code, msg) => { throw new Error(code + ': ' + msg); };"
       "const need = () => (env !== null && typeof env === 'object' ? env : bad('ERR_CF_ENV', 'no request env is bound'));"
       "const db = (name) => {"
       "  if (!D1.includes(name)) bad('ERR_CF_D1_BINDING', String(name) + ' is not a D1 binding declared in wrangler.toml');"
       "  const d = need()[name];"
       "  return d && typeof d.prepare === 'function' ? d : bad('ERR_CF_D1_BINDING', name + ' is declared but env has no D1 database under it');"
       "};"
       "const bound = (name, sql, params) => {"
       "  if (typeof sql !== 'string' || sql === '') bad('ERR_CF_D1_SQL', 'sql must be a non-empty string');"
       "  if (!Array.isArray(params)) bad('ERR_CF_D1_PARAMS', 'params must be an array bound to the statement placeholders');"
       "  return db(name).prepare(sql).bind(...params);"
       "};"
       "export const d1Query = async (name, sql, params) => { const r = await bound(name, sql, params).all(); return r && Array.isArray(r.results) ? r.results : []; };"
       "export const d1Exec = async (name, sql, params) => { const r = await bound(name, sql, params).run(); const meta = (r && r.meta) || {}; return { changes: meta.changes ?? 0, lastRowId: meta.last_row_id ?? null }; };"
       "export const envGet = (name) => {"
       "  if (!NAMES.includes(name)) bad('ERR_CF_ENV_NAME', String(name) + ' is not declared in the worker config');"
       "  const v = need()[name];"
       "  return typeof v === 'string' ? v : bad('ERR_CF_ENV_MISSING', name + ' is declared but env holds no string under it');"
       "};"
       "export const host = Object.freeze({ d1Query, d1Exec, envGet });"
       ""]
      "\n"))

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

fn badNames cfg: WorkerConfig -> (List String)
  (filter (fn [(n String)] -> Bool (not (nameOk? n)))
          (listAppend (if (stringEmpty? (stringTrim cfg.d1Binding)) (list) (list cfg.d1Binding)) cfg.envNames))

fn ! buildCloudflareWorker! entry: String projectDir: String outDir: String cfg: WorkerConfig -> (Result WorkerBuild String)
  (if (not (listEmpty? (badNames cfg)))
    (err (str "ERR_CF_NAME: binding and env names are letters, digits and _, got " (stringJoin (badNames cfg) ", ")))
    (buildChecked! entry projectDir outDir cfg))

fn ! buildChecked! entry: String projectDir: String outDir: String cfg: WorkerConfig -> (Result WorkerBuild String)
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
                                 (fileWrite (str outDir "/cfHost.mjs") (hostBridgeText cfg))
                                 (fileWrite (str outDir "/wrangler.toml") (wranglerTomlText cfg))))
                    (bad (listFind err? steps))]
                (match bad
                  ((some (err e)) (err (str "ERR_CF_OUT: " outDir ": " e)))
                  (_ (ok (WorkerBuild :dir outDir :entryFile (str outDir "/worker.mjs") :wranglerFile (str outDir "/wrangler.toml") :project project)))))))))))
