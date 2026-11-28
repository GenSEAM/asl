(module asl-foreign/js
  :x [JsRuntimeConfig defaultJsConfig resolveJsRuntime! resolveJsRuntimeIn pathDirs findNamed notFoundOnPath
      cleanupNote capErrText
      buildEvalPayload buildCallPayload parseRunnerReply jsRunnerSource
      jsEval! jsCall! jsSdkCall!]
  :i [(asl-proc/process :a proc)
      (asl-proc/coreProcess :a cp)
      (asl-json/json :a js)])

; (:m :ref JS-FOREIGN-RUNTIME :do "Near-first-class JS/TS and npm SDK runtime for ASL over Bun (with Node.js fallback). Payloads travel on stdin, never in argv; the ephemeral 0600 O_EXCL .mjs runner is removed on every path and a failed removal is reported in the result. Error text from the JS side (exception message or stderr) is passed through verbatim, capped at 400 bytes, not redacted: do not throw secrets from JS.")

(schema JsRuntimeConfig
  (:f workDir String)
  (:f runtime String)
  (:f timeoutMs Int64))

fn defaultJsConfig workDir: String -> JsRuntimeConfig
  (JsRuntimeConfig :workDir (if (stringEmpty? (stringTrim workDir)) "." workDir) :runtime "auto" :timeoutMs 30000)

fn firstExisting paths: (List String) -> (Option String)
  (match (listHead paths)
    ((none) (none))
    ((some p)
      (if (fileExists? p)
        (some p)
        (firstExisting (optionOr (listTail paths) (list))))))

; (:m :ref JS-FOREIGN-RUNTIME :do "first PATH directory holding an entry called name; PATH order decides, no fixed install locations")
fn findNamed name: String dirs: (List String) -> (Option String)
  (firstExisting (map (fn [(d String)] -> String (str d "/" name)) dirs))

fn runtimeArgs bin: String -> (List String)
  (if (or (= bin "bun") (stringEndsWith? bin "/bun")) (list "run") (list))

fn notFoundOnPath what: String dirs: (List String) -> String
  (str what " not found on PATH (searched: " (stringJoin dirs ":") ")")

fn notOnPath what: String dirs: (List String) -> String
  (str "ERR_JS_RUNTIME: " (notFoundOnPath what dirs))

; (:m :ref JS-FOREIGN-RUNTIME :do "the non-empty directories of a PATH text, in order; shared with asl-pack foreignDeps so one search serves every tool")
fn pathDirs pathText: String -> (List String)
  (filter (fn [(d String)] -> Bool (not (stringEmpty? d))) (stringSplit pathText ":"))

; (:m :ref JS-FOREIGN-RUNTIME :do "resolves bun first (native TS + fast ESM startup) then node, both by searching the PATH directories in pathText; an explicit runtime path in the config wins and is not searched")
fn resolveJsRuntimeIn pref: String pathText: String -> (Result (Pair String (List String)) String)
  (let [(p (stringLower (stringTrim pref)))
        (dirs (pathDirs pathText))]
    (cond
      ((or (stringEmpty? p) (= p "auto"))
        (match (findNamed "bun" dirs)
          ((some b) (ok (pair b (list "run"))))
          ((none)
            (match (findNamed "node" dirs)
              ((some n) (ok (pair n (list))))
              ((none) (err (notOnPath "neither bun nor node" dirs)))))))
      ((= p "bun")
        (match (findNamed "bun" dirs)
          ((some b) (ok (pair b (list "run"))))
          ((none) (err (notOnPath "bun" dirs)))))
      ((= p "node")
        (match (findNamed "node" dirs)
          ((some n) (ok (pair n (list))))
          ((none) (err (notOnPath "node" dirs)))))
      (else (ok (pair (stringTrim pref) (runtimeArgs (stringTrim pref)))))))

fn ! resolveJsRuntime! pref: String -> (Result (Pair String (List String)) String)
  (resolveJsRuntimeIn pref (optionOr (envGet "PATH") ""))

; (:m :ref JS-FOREIGN-RUNTIME :do "minimal zero-dependency ESM runner executed by bun or node; reads one JSON envelope from stdin and writes one JSON envelope to stdout")
fn jsRunnerSource -> String
  (str "import { createRequire } from 'node:module';\n"
       "import { pathToFileURL } from 'node:url';\n"
       "import path from 'node:path';\n"
       "const chunks = [];\n"
       "for await (const c of process.stdin) chunks.push(c);\n"
       "const req = JSON.parse(Buffer.concat(chunks).toString('utf8'));\n"
       "async function resolvePkg(spec) {\n"
       "  if (spec.startsWith('.') || spec.startsWith('/')) {\n"
       "    return import(pathToFileURL(path.resolve(process.cwd(), spec)).href);\n"
       "  }\n"
       "  try { return await import(spec); } catch {\n"
       "    const r = createRequire(path.join(process.cwd(), 'package.json'));\n"
       "    return import(pathToFileURL(r.resolve(spec)).href);\n"
       "  }\n"
       "}\n"
       "try {\n"
       "  let out;\n"
       "  if (req.mode === 'eval') {\n"
       "    const fn = new Function('args', 'return (async () => { ' + req.code + ' })();');\n"
       "    out = await fn(req.args);\n"
       "  } else if (req.mode === 'call') {\n"
       "    const mod = await resolvePkg(req.pkg);\n"
       "    let root = mod.default !== undefined ? mod.default : mod;\n"
       "    if (typeof root === 'function' && req.instantiate) {\n"
       "      root = req.ctorOpts === null ? new root() : new root(req.ctorOpts);\n"
       "    }\n"
       "    const parts = String(req.method || '').split('.').filter(Boolean);\n"
       "    let parent = root, target = root;\n"
       "    for (const seg of parts) {\n"
       "      parent = target;\n"
       "      target = target?.[seg];\n"
       "    }\n"
       "    if (typeof target !== 'function') throw new Error('Method not found: ' + req.method);\n"
       "    out = Array.isArray(req.args) ? await target.apply(parent, req.args) : await target.call(parent, req.args);\n"
       "  } else {\n"
       "    throw new Error('Unknown mode: ' + req.mode);\n"
       "  }\n"
       "  process.stdout.write(JSON.stringify({ ok: true, value: out === undefined ? null : out }));\n"
       "} catch (e) {\n"
       "  process.stdout.write(JSON.stringify({ ok: false, error: String(e && e.message ? e.message : e) }));\n"
       "  process.exitCode = 1;\n"
       "}\n")

fn buildEvalPayload code: String args: js/Json -> String
  (js/jsonEmit
    (js/jobj
      [(pair "mode" (js/jstr "eval"))
       (pair "code" (js/jstr code))
       (pair "args" args)]))

fn buildCallPayload pkgSpec: String instantiate: Bool ctorOpts: js/Json methodPath: String args: js/Json -> String
  (js/jsonEmit
    (js/jobj
      [(pair "mode" (js/jstr "call"))
       (pair "pkg" (js/jstr pkgSpec))
       (pair "instantiate" (js/jbool instantiate))
       (pair "ctorOpts" ctorOpts)
       (pair "method" (js/jstr methodPath))
       (pair "args" args)]))

; (:m :ref JS-FOREIGN-RUNTIME :do "JS-side error text reaches the caller capped at 400 bytes (cut on a codepoint boundary); it is not redacted")
fn capErrText s: String -> String
  (let [(t (stringTrim s))]
    (if (<= (stringLength t) 400)
      t
      (str (optionOr (stringSliceUtf8 t 0 400) (optionOr (stringSlice t 0 400) "")) "...[capped]")))

fn parseRunnerReply stdout: String stderr: String exitCode: Int64 -> (Result js/Json String)
  (let [(trimmed (stringTrim stdout))]
    (if (stringEmpty? trimmed)
      (err (str "ERR_JS_THROW: exit=" (stringFromInt64 exitCode) " " (capErrText stderr)))
      (match (js/jsonParse trimmed)
        ((err e) (err (str "ERR_JS_JSON: " (capErrText e))))
        ((ok j)
          (let [(okFlag (match (js/jsonGet j "ok") ((some (js/jbool b)) b) (_ false)))]
            (if okFlag
              (match (js/jsonGet j "value")
                ((some v) (ok v))
                ((none) (ok (js/jnull))))
              (let [(msg (match (js/jsonGet j "error")
                           ((some (js/jstr s)) s)
                           (_ stderr)))]
                (err (str "ERR_JS_THROW: " (capErrText msg))))))))))

; (:m :ref JS-FOREIGN-RUNTIME :do "removes a path and returns an empty note on success or a visible ERR_JS_CLEANUP note on failure; callers append the note to their result")
fn cleanupNote path: String -> String
  (match (pathRemove path)
    ((ok _) "")
    ((err e) (str "; ERR_JS_CLEANUP: runner " path " not removed: " e)))

fn ! writeRunnerPrivate! path: String -> (Result String String)
  (match (fileCreateExclusive path "")
    ((err e) (err (str "ERR_JS_IO: " e)))
    ((ok _)
      (match (fileChmod path 384)
        ((err e) (err (str "ERR_JS_IO: " e (cleanupNote path))))
        ((ok _)
          (match (fileWrite path (jsRunnerSource))
            ((err e) (err (str "ERR_JS_IO: " e (cleanupNote path))))
            ((ok _) (ok path)))))))

; (:m :ref JS-FOREIGN-RUNTIME :do "timeout comes from the structured asl-proc ProcessError timeout case, not from message text; a failed runner removal turns even an ok result into ERR_JS_CLEANUP rather than being dropped")
fn ! runPayload! cfg: JsRuntimeConfig payloadJson: String -> (Result js/Json String)
  (if (<= cfg.timeoutMs 0)
    (err "ERR_JS_ARG: timeoutMs must be positive")
    (match (resolveJsRuntime! cfg.runtime)
      ((err e) (err e))
      ((ok rt)
        (let [(bin (pairFirst rt))
              (prefixArgs (pairSecond rt))
              (runnerPath (str (optionOr (envGet "TMPDIR") "/tmp") "/asl_js_runner_" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs)) ".mjs"))]
          (match (writeRunnerPrivate! runnerPath)
            ((err e) (err e))
            ((ok _)
              (let [(c0 (proc/cmd bin (listAppend prefixArgs (list runnerPath))))
                    (c1 (proc/withCwd c0 (if (stringEmpty? (stringTrim cfg.workDir)) "." cfg.workDir)))
                    (c2 (proc/withTimeout c1 cfg.timeoutMs))
                    (c3 (proc/withStdin c2 payloadJson))
                    (res (match (proc/exec! c3)
                           ((err e)
                             (match e
                               ((cp/timeout ms) (err (str "ERR_JS_TIMEOUT: JS runtime exceeded " (stringFromInt64 ms) " ms")))
                               ((cp/notFound b) (err (str "ERR_JS_RUNTIME: executable not found: " b)))
                               ((cp/permissionDenied p) (err (str "ERR_JS_RUNTIME: permission denied: " p)))
                               ((cp/executionFailed code msg) (err (str "ERR_JS_RUNTIME: exit " (stringFromInt64 code) ": " (capErrText msg))))))
                           ((ok o) (parseRunnerReply o.stdout o.stderr o.exitCode))))
                    (note (cleanupNote runnerPath))]
                (if (stringEmpty? note)
                  res
                  (match res
                    ((err e) (err (str e note)))
                    ((ok _) (err (str "ERR_JS_CLEANUP:" note))))))))))))

fn ! jsEval! cfg: JsRuntimeConfig code: String args: js/Json -> (Result js/Json String)
  (if (stringEmpty? (stringTrim code))
    (err "ERR_JS_ARG: code must not be empty")
    (runPayload! cfg (buildEvalPayload code args)))

fn ! jsCall! cfg: JsRuntimeConfig pkgSpec: String instantiate: Bool ctorOpts: js/Json methodPath: String args: js/Json -> (Result js/Json String)
  (cond
    ((stringEmpty? (stringTrim pkgSpec)) (err "ERR_JS_ARG: pkgSpec must not be empty"))
    ((stringEmpty? (stringTrim methodPath)) (err "ERR_JS_ARG: methodPath must not be empty"))
    (else (runPayload! cfg (buildCallPayload pkgSpec instantiate ctorOpts methodPath args))))

; (:m :ref JS-FOREIGN-RUNTIME :do "convenience helper for official npm SDKs (e.g. cloudflare, stripe, @paddle/paddle-node-sdk) that read their own credentials from the environment when instantiated with empty opts; this module itself reads only PATH and TMPDIR")
fn ! jsSdkCall! workDir: String pkgSpec: String methodPath: String args: js/Json -> (Result js/Json String)
  (jsCall! (defaultJsConfig workDir) pkgSpec true (js/jobj (list)) methodPath args)
