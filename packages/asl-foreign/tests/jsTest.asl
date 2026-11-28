(module asl-foreign/jsTest
  :x [runTests]
  :i [(asl-foreign/js :a jsrt)
      (asl-json/json :a js)])

; (:m :ref JS-FOREIGN-RUNTIME :do "gate tests for asl-foreign/js: payload serialization, reply parsing and error cap, PATH-based runtime resolution, cleanup reporting, and live execution (eval, SDK-style call, structured timeout) on whichever of bun or node PATH holds; a missing runtime fails the live part with ERR_JS_RUNTIME, it is never skipped")

fn intOf j: js/Json key: String -> Int64
  (match (js/jsonGet j key) ((some (js/jint n)) n) (_ -1))

fn strOf j: js/Json key: String -> String
  (match (js/jsonGet j key) ((some (js/jstr s)) s) (_ ""))

fn errText r: (Result js/Json String) -> String
  (match r ((err e) e) ((ok _) ""))

fn ! tempDir! -> String
  (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/asl_js_test_" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs))))]
    (do (assert (ok? (dirCreate dir)) "test temp dir created")
        dir))

fn ! putFile! path: String text: String -> Bool
  (do (assert (ok? (fileWrite path text)) "test fixture file written")
      true)

fn ! dropDir! dir: String -> Bool
  (do (assert (ok? (pathRemove dir)) "test temp dir removed")
      true)

fn runPureChecks -> Bool
  (let [(pEval (jsrt/buildEvalPayload "return args.x * 2;" (js/jobj [(pair "x" (js/jint 21))])))
        (pCall (jsrt/buildCallPayload "cloudflare" true (js/jobj (list)) "d1.database.query" (js/jobj [(pair "sql" (js/jstr "SELECT 1"))])))
        (rOk (jsrt/parseRunnerReply "{\"ok\":true,\"value\":{\"sum\":42}}" "" 0))
        (rErr (jsrt/parseRunnerReply "{\"ok\":false,\"error\":\"Method not found: bad.op\"}" "" 1))
        (rBadJson (jsrt/parseRunnerReply "not-json" "" 1))
        (rStderr (jsrt/parseRunnerReply "" (stringRepeat "s" 1000) 3))
        (rLongMsg (jsrt/parseRunnerReply (str "{\"ok\":false,\"error\":\"" (stringRepeat "m" 1000) "\"}") "" 1))]
    (do
      (assert (stringContains? pEval "\"mode\":\"eval\"") "eval payload encodes mode")
      (assert (stringContains? pCall "\"pkg\":\"cloudflare\"") "call payload encodes pkg")
      (assert (stringContains? pCall "\"method\":\"d1.database.query\"") "call payload encodes nested methodPath")
      (assert (match rOk ((ok j) (= (intOf j "sum") 42)) ((err _) false)) "parseRunnerReply extracts ok value")
      (assert (match rErr ((err e) (and (stringContains? e "ERR_JS_THROW:") (stringContains? e "Method not found: bad.op"))) ((ok _) false)) "parseRunnerReply surfaces ERR_JS_THROW with the JS message")
      (assert (match rBadJson ((err e) (stringContains? e "ERR_JS_JSON:")) ((ok _) false)) "parseRunnerReply surfaces ERR_JS_JSON")
      (assert (let [(e (errText rStderr))] (and (stringContains? e "ERR_JS_THROW:") (stringContains? e "[capped]") (< (stringLength e) 460))) "stderr in ERR_JS_THROW is capped at 400 bytes")
      (assert (let [(e (errText rLongMsg))] (and (stringContains? e "ERR_JS_THROW:") (stringContains? e "[capped]") (< (stringLength e) 460))) "JS error message in ERR_JS_THROW is capped at 400 bytes")
      (assert (= (jsrt/capErrText "  short  ") "short") "capErrText leaves short text whole")
      true))

fn ! runResolveChecks! -> Bool
  (let [(root (tempDir!))
        (bunDir (str root "/bunDir"))
        (nodeDir (str root "/nodeDir"))
        (emptyDir (str root "/emptyDir"))]
    (do
      (assert (ok? (dirCreate bunDir)) "bun dir created")
      (assert (ok? (dirCreate nodeDir)) "node dir created")
      (assert (ok? (dirCreate emptyDir)) "empty dir created")
      (putFile! (str bunDir "/bun") "")
      (putFile! (str nodeDir "/node") "")
      (let [(both (jsrt/resolveJsRuntimeIn "auto" (str emptyDir ":" nodeDir ":" bunDir)))
            (nodeOnly (jsrt/resolveJsRuntimeIn "" (str emptyDir ":" nodeDir)))
            (explicitNode (jsrt/resolveJsRuntimeIn "node" (str bunDir ":" nodeDir)))
            (none (jsrt/resolveJsRuntimeIn "auto" (str emptyDir ":" (str root "/missing"))))
            (explicit (jsrt/resolveJsRuntimeIn "/custom/place/deno" emptyDir))
            (explicitBun (jsrt/resolveJsRuntimeIn "/custom/place/bun" emptyDir))
            (noBun (jsrt/resolveJsRuntimeIn "bun" nodeDir))]
        (do
          (assert (match both ((ok p) (and (= (pairFirst p) (str bunDir "/bun")) (= (pairSecond p) (list "run")))) ((err _) false)) "auto prefers bun anywhere on PATH over node and adds run")
          (assert (match nodeOnly ((ok p) (and (= (pairFirst p) (str nodeDir "/node")) (listEmpty? (pairSecond p)))) ((err _) false)) "auto falls back to node found on PATH")
          (assert (match explicitNode ((ok p) (= (pairFirst p) (str nodeDir "/node"))) ((err _) false)) "runtime node resolves node on PATH")
          (assert (match none ((err e) (and (stringContains? e "ERR_JS_RUNTIME:") (stringContains? e "searched:") (stringContains? e emptyDir) (stringContains? e (str root "/missing")))) ((ok _) false)) "no runtime error names the searched directories")
          (assert (match explicit ((ok p) (and (= (pairFirst p) "/custom/place/deno") (listEmpty? (pairSecond p)))) ((err _) false)) "explicit runtime path wins without a PATH search")
          (assert (match explicitBun ((ok p) (= (pairSecond p) (list "run"))) ((err _) false)) "explicit bun path gets run")
          (assert (match noBun ((err e) (stringContains? e "bun not found on PATH")) ((ok _) false)) "runtime bun errors when only node is on PATH")
          (assert (= (jsrt/cleanupNote (str root "/bunDir/bun")) "") "cleanupNote is empty when the removal works")
          (assert (stringContains? (jsrt/cleanupNote (str root "/bunDir/bun")) "ERR_JS_CLEANUP") "cleanupNote reports a failed removal")
          (dropDir! root)))))

fn ! runLiveChecks! -> Bool
  (let [(rt (jsrt/resolveJsRuntime! "auto"))]
    (do
      (assert (ok? rt) "ERR_JS_RUNTIME: live tests need bun or node on PATH, none found")
      (let [(root (tempDir!))
            (cfg (jsrt/defaultJsConfig root))
            (evalRes (jsrt/jsEval! cfg "return { doubled: args.n * 2, label: args.tag };" (js/jobj [(pair "n" (js/jint 21)) (pair "tag" (js/jstr "asl-js"))])))
            (modPath (str root "/mockSdk.mjs"))
            (modSrc "export default class MockSdk { constructor(opts){ this.prefix = (opts && opts.prefix) || 'cf'; this.d1 = { database: { query: async (q) => ({ ok: true, prefix: this.prefix, sql: q.sql }) } }; } }\n")]
        (do
          (assert (match evalRes ((ok j) (= (intOf j "doubled") 42)) ((err _) false)) "live jsEval! executes async JS and returns parsed JSON")
          (putFile! modPath modSrc)
          (let [(callRes (jsrt/jsCall! cfg modPath true (js/jobj [(pair "prefix" (js/jstr "genseam"))]) "d1.database.query" (js/jobj [(pair "sql" (js/jstr "SELECT 1"))])))
                (badRes (jsrt/jsCall! cfg modPath true (js/jobj (list)) "d1.missing.fn" (js/jobj (list))))
                (throwRes (jsrt/jsEval! cfg "throw new Error('boom');" (js/jobj (list))))
                (slowRes (jsrt/jsEval! (with cfg :timeoutMs 400) "await new Promise(r => setTimeout(r, 8000)); return 1;" (js/jobj (list))))]
            (do
              (assert (match callRes ((ok j) (= (strOf j "prefix") "genseam")) ((err _) false)) "live jsCall! instantiates default SDK class and dispatches nested async method")
              (assert (match badRes ((err e) (stringContains? e "ERR_JS_THROW:")) ((ok _) false)) "live jsCall! returns ERR_JS_THROW on missing SDK method")
              (assert (stringContains? (errText throwRes) "boom") "live jsEval! carries the thrown message")
              (assert (stringContains? (errText slowRes) "ERR_JS_TIMEOUT:") "live timeout maps the structured process timeout to ERR_JS_TIMEOUT")
              (assert (not (stringContains? (errText slowRes) "ERR_JS_CLEANUP")) "runner file is removed after a timeout")
              (dropDir! root)))))))

fn ! runTests -> Bool
  (do
    (runPureChecks)
    (runResolveChecks!)
    (runLiveChecks!)
    true)
