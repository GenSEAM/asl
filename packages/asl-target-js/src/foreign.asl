(module asl-target-js/foreign
  :x [JsStub Coloring stubsOf coloring callbackDiags stubText importsText bridgeText specifierFor]
  :i [(asl-ir/types :a ty) (asl-ir/blocks :a bl) (asl-checker/foreign :a ff)])

; (:m :ref VS-JS-EXTERN :do "a fn whose whole body is (foreign \"js\" module export sig) lowers, like the C form, to a stub holding opBuiltin foreign over constant strings; here each stub becomes an async JS function over a static import of the export, converting its arguments by kind and catching what it throws into (err \"Name: message\")")
(schema JsStub
  (:f name String)
  (:f params (List String))
  (:f module String)
  (:f export String)
  (:f args (List String))
  (:f ret String)
  (:f alias String))


fn instrsOf f: ty/SsaFunction -> (List ty/SsaInstr)
  (fold (fn [(acc (List ty/SsaInstr)) (b ty/SsaBlock)] -> (List ty/SsaInstr) (listAppend acc b.instrs)) (list) f.blocks)

fn constStrings m: ty/SsaModule f: ty/SsaFunction -> (Map String String)
  (fold (fn [(acc (Map String String)) (i ty/SsaInstr)] -> (Map String String)
          (match i.op
            ((ty/opConst c) (match c ((ty/constStr idx) (match (listGet m.strings idx) ((some s) (mapSet acc i.dest s)) ((none) acc))) (_ acc)))
            (_ acc)))
        (mapEmpty) (instrsOf f))

fn foreignArgs f: ty/SsaFunction -> (Option (List String))
  (fold (fn [(acc (Option (List String))) (i ty/SsaInstr)] -> (Option (List String))
          (match i.op ((ty/opBuiltin name xs) (if (= name "foreign") (some xs) acc)) (_ acc)))
        (none) (instrsOf f))

fn stubOf m: ty/SsaModule f: ty/SsaFunction -> (Option (Result JsStub String))
  (match (foreignArgs f)
    ((none) (none))
    ((some xs)
      (let [(consts (constStrings m f))
            (texts (map (fn [(x String)] -> String (optionOr (mapGet consts x) "")) xs))]
        (if (not (and (= (listLength texts) 4) (= (optionOr (listHead texts) "") "js")))
          (none)
          (match (ff/parseJsSig (optionOr (listGet texts 3) ""))
            ((err e) (some (err (str f.name ": " e))))
            ((ok sig) (some (ok (JsStub :name f.name :params (bl/paramNames f.params) :module (optionOr (listGet texts 1) "")
                                        :export (optionOr (listGet texts 2) "") :args (pairFirst sig) :ret (pairSecond sig) :alias "")))))))))

fn stubsOf m: ty/SsaModule -> (Result (List JsStub) (List String))
  (let [(found (fold (fn [(acc (List (Result JsStub String))) (f ty/SsaFunction)] -> (List (Result JsStub String))
                       (match (stubOf m f) ((some r) (cons r acc)) ((none) acc)))
                     (list) m.functions))
        (bad (fold (fn [(acc (List String)) (r (Result JsStub String))] -> (List String) (match r ((err e) (cons e acc)) ((ok _) acc))) (list) found))
        (good (fold (fn [(acc (List JsStub)) (r (Result JsStub String))] -> (List JsStub) (match r ((ok s) (cons s acc)) ((err _) acc))) (list) found))]
    (if (listEmpty? bad)
      (ok (map (fn [(p (Pair Int64 JsStub))] -> JsStub (let [(s JsStub (pairSecond p))] (JsStub :name s.name :params s.params :module s.module :export s.export :args s.args :ret s.ret :alias (str "$j" (stringFromInt64 (pairFirst p)))))) (enumerate good)))
      (err (listReverse bad))))

; (:m :ref NODE-GLUE :do "a JS call resolves after its caller returns, so a function that can reach a stub through direct calls is async and awaits; a function that only calls closures (map, fold) stays synchronous, so a callback JS calls runs before the JS call returns, and gets an async twin (name$$a) only where an async function, or a call passing a closure of one, needs it; a closure of an async function is marked, and a synchronous closure call of a marked one traps instead of returning a pending Promise; a module without stubs is emitted exactly as before")
(schema Coloring
  (:f async (Map String Bool))
  (:f hofs (Map String Bool))
  (:f twins (Map String Bool)))

fn asyncVars set: (Map String Bool) f: ty/SsaFunction -> (Map String Bool)
  (fold (fn [(acc (Map String Bool)) (i ty/SsaInstr)] -> (Map String Bool)
          (match i.op ((ty/opMakeClosure callee _) (if (mapHas? set callee) (mapSet acc i.dest true) acc)) (_ acc)))
        (mapEmpty) (instrsOf f))

fn joinsAsync? set: (Map String Bool) hofs: (Map String Bool) f: ty/SsaFunction -> Bool
  (let [(vars (asyncVars set f))]
    (listAny? (fn [(i ty/SsaInstr)] -> Bool
                (match i.op
                  ((ty/opCall callee xs) (or (mapHas? set callee) (and (mapHas? hofs callee) (listAny? (fn [(x String)] -> Bool (mapHas? vars x)) xs))))
                  ((ty/opCallClosure k _) (mapHas? vars k))
                  (_ false)))
              (instrsOf f)))

fn callsClosures? hofs: (Map String Bool) f: ty/SsaFunction -> Bool
  (listAny? (fn [(i ty/SsaInstr)] -> Bool
              (match i.op ((ty/opCallClosure _ _) true) ((ty/opCall callee _) (mapHas? hofs callee)) (_ false)))
            (instrsOf f))

fn grownBy m: ty/SsaModule set: (Map String Bool) keep: (fn [(Map String Bool) ty/SsaFunction] -> Bool) -> (Map String Bool)
  (let [(next (fold (fn [(acc (Map String Bool)) (f ty/SsaFunction)] -> (Map String Bool)
                      (if (and (not (mapHas? acc f.name)) (keep acc f)) (mapSet acc f.name true) acc))
                    set m.functions))]
    (if (= (mapSize next) (mapSize set)) set (grownBy m next keep)))

fn hofsOf m: ty/SsaModule -> (Map String Bool)
  (grownBy m (mapEmpty) (fn [(acc (Map String Bool)) (f ty/SsaFunction)] -> Bool (callsClosures? acc f)))

fn twinCallees c: (Map String Bool) hofs: (Map String Bool) f: ty/SsaFunction -> (List String)
  (fold (fn [(acc (List String)) (i ty/SsaInstr)] -> (List String)
          (match i.op ((ty/opCall callee _) (if (and (mapHas? hofs callee) (not (mapHas? c callee))) (cons callee acc) acc)) (_ acc)))
        (list) (instrsOf f))

fn twinsOf m: ty/SsaModule set: (Map String Bool) hofs: (Map String Bool) stubs: (Map String Bool) -> (Map String Bool)
  (let [(seed (fold (fn [(acc (Map String Bool)) (f ty/SsaFunction)] -> (Map String Bool)
                      (if (and (mapHas? set f.name) (not (mapHas? stubs f.name)))
                        (fold (fn [(a (Map String Bool)) (g String)] -> (Map String Bool) (mapSet a g true)) acc (twinCallees set hofs f))
                        acc))
                    (mapEmpty) m.functions))]
    (growTwins m set hofs seed))

fn growTwins m: ty/SsaModule set: (Map String Bool) hofs: (Map String Bool) acc: (Map String Bool) -> (Map String Bool)
  (let [(next (fold (fn [(a (Map String Bool)) (f ty/SsaFunction)] -> (Map String Bool)
                      (if (mapHas? acc f.name)
                        (fold (fn [(b (Map String Bool)) (g String)] -> (Map String Bool) (mapSet b g true)) a (twinCallees set hofs f))
                        a))
                    acc m.functions))]
    (if (= (mapSize next) (mapSize acc)) acc (growTwins m set hofs next)))

fn coloring m: ty/SsaModule stubs: (List JsStub) -> Coloring
  (if (listEmpty? stubs)
    (Coloring :async (mapEmpty) :hofs (mapEmpty) :twins (mapEmpty))
    (let [(names (fold (fn [(acc (Map String Bool)) (s JsStub)] -> (Map String Bool) (mapSet acc s.name true)) (mapEmpty) stubs))
          (hofs (hofsOf m))
          (set (grownBy m names (fn [(acc (Map String Bool)) (f ty/SsaFunction)] -> Bool (joinsAsync? acc hofs f))))]
      (Coloring :async set :hofs hofs :twins (twinsOf m set hofs names))))

; (:m :ref NODE-GLUE :do "a closure of an async function passed where a stub takes a synchronous fn callback would run after the JS call returns; it is refused when the program is compiled, the first point that sees the call graph, and the afn kind is the way to pass one")
fn callbackDiags m: ty/SsaModule stubs: (List JsStub) c: Coloring -> (List String)
  (fold (fn [(acc (List String)) (f ty/SsaFunction)] -> (List String)
          (let [(vars (asyncVars c.async f))]
            (fold (fn [(a (List String)) (i ty/SsaInstr)] -> (List String)
                    (match i.op
                      ((ty/opCall callee xs)
                        (match (listFind (fn [(s JsStub)] -> Bool (= s.name callee)) stubs)
                          ((some s) (fold (fn [(b (List String)) (p (Pair String String))] -> (List String)
                                            (if (and (mapHas? vars (pairFirst p)) (= (optionOr (listHead (stringSplit (pairSecond p) ":")) "") "fn"))
                                              (cons (str "ERR_JS_ASYNC_CALLBACK: " f.name " passes a function that reaches a JS import as the synchronous " (pairSecond p) " callback of " s.export "; JS would not wait for it, declare that argument afn") b)
                                              b))
                                          a (zip xs s.args)))
                          ((none) a)))
                      (_ a)))
                  acc (instrsOf f))))
        (list) m.functions)

fn relative? spec: String -> Bool
  (or (stringStartsWith? spec "./") (stringStartsWith? spec "../"))

; (:m :ref VS-JS-EXTERN :do "a relative module names a file of the project, not of the output dir, so it is rewritten to the project's absolute file URL; npm names and node: builtins are left for node to resolve from the output dir, whose node_modules links to the project's")
; (:m :ref CF-WORKER-TARGET :do "the reserved module asl:cloudflare is the host bridge cfHost.mjs that the worker build writes beside main.mjs")
fn specifierFor projectDir: String spec: String -> String
  (cond
    ((= spec "asl:cloudflare") "./cfHost.mjs")
    ((and (relative? spec) (not (stringEmpty? projectDir)))
      (str "file://" (if (stringEndsWith? projectDir "/") projectDir (str projectDir "/")) (if (stringStartsWith? spec "./") (optionOr (stringSlice spec 2 (stringLength spec)) spec) spec)))
    (else spec))

fn importsText projectDir: String stubs: (List JsStub) -> String
  (stringJoin (map (fn [(s JsStub)] -> String (str "import { " s.export " as " s.alias " } from " (bl/quoted (specifierFor projectDir s.module)) ";\n")) stubs) "")

fn v name: String -> String
  (bl/mangle "v_" "$" name)

fn stubText s: JsStub -> String
  (str "async function " (bl/mangle "f_" "$" s.name) "(" (stringJoin (map v s.params) ", ") ") {\n"
       "  return $js.call((ctx) => " s.alias "(...$js.args([" (stringJoin (map v s.params) ", ") "], [" (stringJoin (map bl/quoted s.args) ", ") "], ctx)), " (bl/quoted s.ret) ");\n}\n")

; (:m :ref NODE-GLUE :do "the boundary converts by declared kind and refuses what it cannot carry exactly: an integer outside +-(2^53-1) stays a BigInt going out and is refused as int coming in, a bigint outside int64 is refused, a non-plain object is refused as json, a key such as __proto__ is set as an own property; callbacks record what they throw on the call, so a trap in a callback is the call's err even when the JS library swallows it")
fn bridgeText -> String
  (stringJoin
    ["const $js = (() => {"
     "class JsRef { constructor(v) { this.v = v; } toString() { return '#<JsHandle>'; } }"
     "const J = (name, ...fields) => new $.Variant('Json', name, fields);"
     "const dec = new TextDecoder('utf-8');"
     "const text = (s) => (s instanceof $.BStr ? dec.decode(s.b) : s);"
     "const SAFE = 2n ** 53n - 1n;"
     "const num = (n) => (n >= -SAFE && n <= SAFE ? Number(n) : n);"
     "const listArr = (l) => { const out = []; for (; l !== null; l = l.t) out.push(l.h); return out; };"
     "const kind = (want, got) => { throw new TypeError(`expected ${want}, got ${got === null ? 'null' : typeof got}`); };"
     "const own = (o, k, v) => Object.defineProperty(o, k, { value: v, enumerable: true, writable: true, configurable: true });"
     "const jsonToJs = (j) => {"
     "  if (!(j instanceof $.Variant) || !(j.type === 'Json' || j.type.endsWith('.Json'))) kind('Json', j);"
     "  const f = j.fields;"
     "  switch (j.name) {"
     "    case 'jnull': return null; case 'jbool': return f[0]; case 'jint': return num(f[0]);"
     "    case 'jfloat': case 'jnum': return f[0]; case 'jstr': return text(f[0]);"
     "    case 'jarr': return listArr(f[0]).map(jsonToJs);"
     "    case 'jobj': { const o = {}; for (const p of listArr(f[0])) own(o, text(p.fields[0]), jsonToJs(p.fields[1])); return o; }"
     "  }"
     "  return kind('Json', j);"
     "};"
     "const plain = (x) => { const p = Object.getPrototypeOf(x); return p === Object.prototype || p === null; };"
     "const int64 = (x) => { if (x < -(2n ** 63n) || x >= 2n ** 63n) throw new RangeError(`${x} leaves int64`); return x; };"
     "const jsToJson = (x, depth) => {"
     "  if (depth > 1000) throw new TypeError('value nests deeper than 1000 levels or is cyclic');"
     "  if (x === null || x === undefined) return J('jnull');"
     "  switch (typeof x) {"
     "    case 'boolean': return J('jbool', x);"
     "    case 'number': return Number.isSafeInteger(x) ? J('jint', BigInt(x)) : J('jfloat', x);"
     "    case 'bigint': return J('jint', int64(x));"
     "    case 'string': return J('jstr', x);"
     "  }"
     "  if (Array.isArray(x)) return J('jarr', $.list(...x.map((e) => jsToJson(e, depth + 1))));"
     "  if (typeof x.toJSON === 'function') return jsToJson(x.toJSON(), depth + 1);"
     "  if (typeof x === 'object' && plain(x)) return J('jobj', $.list(...Object.entries(x).filter(([, e]) => e !== undefined && typeof e !== 'function').map(([k, e]) => $.asl.pair(k, jsToJson(e, depth + 1)))));"
     "  throw new TypeError(`a ${x?.constructor?.name ?? typeof x} is not JSON; declare the result as handle`);"
     "};"
     "const mark = (f) => { f.$async = true; return f; };"
     "const callAny = (c, ...a) => (typeof c === 'function' ? c(...a) : $.callClosure(c, ...a));"
     "const arg1 = (a) => jsToJson(a.length === 0 ? null : a.length === 1 ? a[0] : a, 0);"
     "const callback = (x, k, ctx) => {"
     "  if (typeof x !== 'function') kind('an ASL function', x);"
     "  if (k === 'fn') {"
     "    if (x.$async === true) throw new TypeError('an ASL function that reaches a JS import cannot be a synchronous fn callback; declare it afn');"
     "    return (...a) => { try { $.callClosure(x, arg1(a)); return undefined; } catch (e) { ctx.errs.push(e); throw e; } };"
     "  }"
     "  return (...a) => { try { return Promise.resolve(callAny(x, arg1(a))).then(() => undefined, (e) => { ctx.errs.push(e); throw e; }); } catch (e) { ctx.errs.push(e); return Promise.reject(e); } };"
     "};"
     "const toJs = (x, k, ctx) => {"
     "  switch (k) {"
     "    case 'json': return jsonToJs(x);"
     "    case 'str': return text(x);"
     "    case 'int': return num(x);"
     "    case 'f64': case 'bool': return x;"
     "    case 'handle': return x instanceof JsRef ? x.v : kind('a JS handle', x);"
     "    case 'fn': case 'afn': return callback(x, k, ctx ?? { errs: [] });"
     "  }"
     "  return kind(k, x);"
     "};"
     "const fromJs = (x, k) => {"
     "  switch (k) {"
     "    case 'json': return jsToJson(x, 0);"
     "    case 'str': return typeof x === 'string' ? x : kind('string', x);"
     "    case 'int': if (typeof x === 'bigint') return int64(x); return Number.isSafeInteger(x) ? BigInt(x) : kind('a safe integer', x);"
     "    case 'f64': return typeof x === 'number' ? x : kind('number', x);"
     "    case 'bool': return typeof x === 'boolean' ? x : kind('boolean', x);"
     "    case 'unit': return $.UNIT;"
     "    case 'handle': return new JsRef(x);"
     "  }"
     "  return kind(k, x);"
     "};"
     "const args = (xs, ks, ctx) => {"
     "  const out = [], fields = [];"
     "  for (let i = 0; i < ks.length; i++) { const [base, field] = ks[i].split(':'); if (field !== undefined) fields.push([field, toJs(xs[i], base, ctx)]); else out.push(toJs(xs[i], base, ctx)); }"
     "  if (fields.length) { if (out[0] === null || typeof out[0] !== 'object' || Array.isArray(out[0])) throw new TypeError('a fn:Field callback needs a json object as the first argument'); for (const [k, f] of fields) own(out[0], k, f); }"
     "  return out;"
     "};"
     "const errText = (e) => (e instanceof $.AslTrap ? `AslTrap: ${e.message}` : e !== null && typeof e === 'object' ? `${e.name ?? 'Error'}: ${e.message ?? String(e)}` : `Error: ${String(e)}`);"
     "const call = async (thunk, k) => {"
     "  const ctx = { errs: [] };"
     "  try { const r = await thunk(ctx); return ctx.errs.length ? $.asl.err(errText(ctx.errs[0])) : $.asl.ok(fromJs(r, k)); }"
     "  catch (e) { return $.asl.err(errText(ctx.errs.length ? ctx.errs[0] : e)); }"
     "};"
     "return { JsRef, toJs, fromJs, args, call, mark, callAny };"
     "})();"
     ""]
    "\n")
