(module asl-target-js/tests/jsForeignTest
  :x [runTests]
  :i [(asl-parser/ast :a a) (asl-checker/check :a c) (asl-checker/types :a cty) (asl-ir/link :a lk) (asl-ir/types :a ty)
      (asl-target-js/emit :a em) (asl-target-js/node :a nd) (asl-tools/fleet/run :a run)])

; (:m :ref VS-JS-EXTERN :do "an ASL program compiled to JS calls JS modules through (foreign \"js\" module export sig): relative files of the project, node: builtins, npm names from the project's node_modules and a .ts file; it awaits promises, wraps throws into (err \"Name: message\"), passes ASL lambdas as callbacks and JS objects back as handles; node runs under the fleet runner with a timeout and leaves no process behind")

fn project -> String
  "asl/packages/asl-target-js/tests/fixtures/jsForeign"

fn diagsOf src: String -> (List cty/Diagnostic)
  (match (a/parseForTypeCheck src)
    ((ok forms) (c/checkModuleSource forms (mapEmpty) "probe.asl" src))
    ((err e) (list (cty/Diagnostic :code "parse" :message e.msg :msg e.msg :line 1 :col 1 :path "probe.asl"))))

fn messagesOf src: String -> String
  (stringJoin (map (fn [(d cty/Diagnostic)] -> String (str d.code " " d.message)) (diagsOf src)) "; ")

fn probe decl: String -> String
  (str "(module probe :x [go] :i [])\nenum Json\n  (jnull)\n" decl "\nfn ! go -> Int64\n  1\n")

fn ! expectCode label: String src: String code: String -> Bool
  (do (assert (listContains? (map (fn [(d cty/Diagnostic)] -> String d.code) (diagsOf src)) code) (str label ": wants " code ", got " (messagesOf src)))
      true)

fn ! testChecker -> Bool
  (let [(good (probe "fn ! render opts: Json cb: (fn [Json] -> Unit) -> (Result Json String)\n  (foreign \"js\" \"@remotion/renderer\" \"renderMedia\" \"json fn:onProgress -> json\")\nfn ! open n: Int64 -> (Result Handle String)\n  (foreign \"js\" \"fx\" \"open\" \"int -> handle\")\nfn ! uuid -> (Result String String)\n  (foreign \"js\" \"node:crypto\" \"randomUUID\" \" -> str\")\nfn ! each n: Int64 cb: (fn [Json] -> Unit) -> (Result Int64 String)\n  (foreign \"js\" \"fx\" \"awaitEach\" \"int afn -> int\")"))]
    (do (assert (= (messagesOf good) "") (str "well-formed JS imports check clean: " (messagesOf good)))
        (expectCode "no !" (probe "fn uuid -> (Result String String)\n  (foreign \"js\" \"node:crypto\" \"randomUUID\" \" -> str\")") "ERR_FOREIGN_EFFECT")
        (expectCode "fn:Field needs json first" (probe "fn ! r s: String cb: (fn [Json] -> Unit) -> (Result Json String)\n  (foreign \"js\" \"fx\" \"r\" \"str fn:onProgress -> json\")") "ERR_FOREIGN_SIG")
        (expectCode "three literals" (probe "fn ! uuid -> (Result String String)\n  (foreign \"js\" \"node:crypto\" \"randomUUID\")") "ERR_FOREIGN_SIG")
        (assert (stringContains? (messagesOf (probe "fn ! uuid -> (Result String String)\n  (foreign \"js\" \"node:crypto\" \"randomUUID\")")) "a JS import takes four string literals") (str "a malformed JS import gets its own wording: " (messagesOf (probe "fn ! uuid -> (Result String String)\n  (foreign \"js\" \"node:crypto\" \"randomUUID\")"))))
        (expectCode "afn:Field needs json first" (probe "fn ! r n: Int64 cb: (fn [Json] -> Unit) -> (Result Int64 String)\n  (foreign \"js\" \"fx\" \"r\" \"int afn:onStep -> int\")") "ERR_FOREIGN_SIG")
        (expectCode "unknown kind" (probe "fn ! uuid -> (Result String String)\n  (foreign \"js\" \"node:crypto\" \"randomUUID\" \" -> f32\")") "ERR_FOREIGN_SIG")
        (expectCode "export name" (probe "fn ! uuid -> (Result String String)\n  (foreign \"js\" \"node:crypto\" \"random-uuid\" \" -> str\")") "ERR_FOREIGN_SIG")
        (expectCode "param count" (probe "fn ! uuid x: Int64 -> (Result String String)\n  (foreign \"js\" \"node:crypto\" \"randomUUID\" \" -> str\")") "ERR_FOREIGN_SIG")
        (expectCode "param type" (probe "fn ! hash x: Int64 -> (Result String String)\n  (foreign \"js\" \"./h.mjs\" \"sha\" \"str -> str\")") "ERR_FOREIGN_SIG")
        (expectCode "not a Result" (probe "fn ! uuid -> String\n  (foreign \"js\" \"node:crypto\" \"randomUUID\" \" -> str\")") "ERR_FOREIGN_SIG")
        (expectCode "result type" (probe "fn ! uuid -> (Result Int64 String)\n  (foreign \"js\" \"node:crypto\" \"randomUUID\" \" -> str\")") "ERR_FOREIGN_SIG")
        (expectCode "inside other code" (probe "fn ! uuid -> (Result String String)\n  (do (println 1) (foreign \"js\" \"node:crypto\" \"randomUUID\" \" -> str\"))") "ERR_FOREIGN_PLACE")
        true))

fn ! compiled! entry: String -> String
  (match (lk/linkEntry! entry)
    ((err ds) (str "link failed: " (stringJoin (map (fn [(d ty/IrDiag)] -> String d.message) ds) "; ")))
    ((ok m) (match (em/emitJsModuleFor m "/abs/project")
              ((ok js) js)
              ((err ds) (str "emit failed: " (stringJoin (map (fn [(d ty/IrDiag)] -> String d.message) ds) "; "))))))

fn ! testLowering -> Bool
  (let [(js (compiled! (str (project) "/main.asl")))
        (plain (compiled! "asl/packages/asl-target-js/tests/fixtures/hello.asl"))]
    (do (assert (stringContains? js "import { sha256 as $j") (str "an import lowers to a static named import at module top: " (optionOr (stringSlice js 0 400) js)))
        (assert (stringContains? js "from \"file:///abs/project/lib/hash.mjs\";") "a relative module resolves against the project dir")
        (assert (stringContains? js "from \"fx\";") "an npm name stays bare for node to resolve")
        (assert (stringContains? js "from \"node:crypto\";") "a node: builtin stays as written")
        (assert (stringContains? js "async function f_jsForeign$2fmain$2emain(") "a function reaching a JS import becomes async")
        (assert (stringContains? js "(await f_jsForeign$2fmain$2esha256(") "its calls to async functions await")
        (assert (not (stringContains? plain "async function")) "a module without JS imports keeps every function synchronous")
        (assert (not (stringContains? plain "$js")) "and carries no bridge")
        (assert (stringContains? js "$$a(") "a closure-calling function reached from async code gets an async twin")
        (assert (stringContains? js "$js.mark(") "a closure of an async function is marked")
        (assert (stringContains? (compiled! (str (project) "/badCallback.asl")) "ERR_JS_ASYNC_CALLBACK") (str "a callback that reaches a JS import is refused as a sync fn callback: " (optionOr (stringSlice (compiled! (str (project) "/badCallback.asl")) 0 300) "")))
        true))

fn expected -> (List String)
  ["sha256 ok ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
   "later ok {\"doubled\":42,\"tag\":\"later\"}"
   "boom err FixtureError: boom: x"
   "reject err RangeError: late y"
   "twice ok abab"
   "uuid ok 36"
   "event {\"step\":1,\"of\":3}"
   "event {\"step\":2,\"of\":3}"
   "event {\"step\":3,\"of\":3}"
   "progress ok {\"frames\":3,\"output\":\"/tmp/out.mp4\"}"
   "frame {\"renderedFrames\":1}"
   "frame {\"renderedFrames\":2}"
   "render ok {\"outputLocation\":\"/tmp/r.mp4\",\"frames\":2}"
   "counter +5 ok 15"
   "counter +1 ok 16"
   "mapped ca978112,3e23e816"
   "ev {\"i\":1}"
   "ev {\"i\":2}"
   "ev {\"i\":3}"
   "js returned"
   "sync ok 3"
   "aev {\"i\":1} 0b549edd"
   "aev {\"i\":2} 38f38fbe"
   "awaited"
   "afn ok 2"
   "trapcb err AslTrap: ERR_FIXTURE: cb failed"
   "swallow err AslTrap: ERR_FIXTURE: swallowed"
   "afntrap err AslTrap: ERR_FIXTURE: late"]

fn ! isDir? p: String -> Bool
  (match (fileStat p) ((ok st) st.isDir) ((err _) false))

fn ! isFile? p: String -> Bool
  (match (fileStat p) ((ok st) st.isFile) ((err _) false))

fn ! darwin? -> Bool
  (isDir? "/System/Library/CoreServices")

fn ! pidsRunning! needle: String -> (List String)
  (let [(d (run/runOneLimited (run/job (list "/bin/ps" "-A" "-o" "pid=,args=") "/" (run/childEnv (list))) (run/limits 10 4)))]
    (filter (fn [(l String)] -> Bool (and (stringContains? l needle) (not (stringContains? l "/bin/ps")))) (stringLines d.out)))

fn ! testRun nodeBin: String work: String -> Bool
  (match (nd/buildNode! (str (project) "/main.asl") (project) (str work "/main"))
    ((err e) (do (assert false (str "the fixture builds for node: " e)) false))
    ((ok b)
      (let [(o (nd/runNode! nodeBin b 60))
            (lines (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines o.stdout)))]
        (do (assert (= o.exitCode 0) (str "the program exits 0 under node: " o.exitCode " " o.stderr))
            (assert (isFile? (str work "/main/package.json")) "the out dir holds a package.json")
            (assert (stringContains? (resultOr (fileReadString (str work "/main/package.json")) "") "\"type\": \"module\"") "of type module")
            (assert b.usesTs "a .ts import is noticed")
            (map (fn [(p (Pair String String))] -> Unit (assert (= (pairFirst p) (pairSecond p)) (str "line wants " (pairFirst p) ", got " (pairSecond p))))
                 (zip (expected) lines))
            (assert (= (listLength lines) (listLength (expected))) (str "every expected line and no more: " o.stdout o.stderr))
            true))))

fn ! testTimeout nodeBin: String work: String -> Bool
  (match (nd/buildNode! (str (project) "/hang.asl") (project) (str work "/hang"))
    ((err e) (do (assert false (str "the hang fixture builds: " e)) false))
    ((ok b)
      (let [(t0 (monotonicNs))
            (o (nd/runNode! nodeBin b 3))
            (ms (/ (- (monotonicNs) t0) 1000000))]
        (do (assert o.timedOut (str "a JS call that never settles ends at the call timeout: exit " o.exitCode " " o.stderr))
            (assert (< ms 30000) (str "the timeout is the bound, not a hang: " ms " ms"))
            (assert (listEmpty? (pidsRunning! (str work "/hang/run.mjs"))) (str "no node process is left after the timeout: " (stringJoin (pidsRunning! (str work "/hang/run.mjs")) "; ")))
            true))))

fn ! testTsMode -> Bool
  (do (assert (= (nd/tsMode 22 22) "default") "node 22.22 strips types by default")
      (assert (= (nd/tsMode 22 10) "flag") "node 22.10 needs --experimental-strip-types")
      (assert (= (nd/tsMode 20 11) "absent") "node 20 cannot strip types")
      true)

; (:m :ref NODE-GLUE :do "a run that fails an assert stops before its own cleanup, so each run first removes the scratch dirs of earlier runs whose process is gone; a dir of a live run is left alone")
fn ! sweepStale! -> Int64
  (let [(live (map (fn [(p run/Proc)] -> String (stringFromInt64 p.pid)) (run/procSnapshot)))
        (names (resultOr (dirList "/tmp") (list)))
        (stale (filter (fn [(n String)] -> Bool
                         (and (stringStartsWith? n "asl-target-js-foreign-")
                              (not (listContains? live (optionOr (listGet (stringSplit n "-") 4) "")))))
                       names))]
    (fold (fn [(k Int64) (n String)] -> Int64 (if (ok? (pathRemove (str "/tmp/" n))) (+ k 1) k)) 0 stale))

fn ! runTests -> Bool
  (do
    (assert (testChecker) "the checker accepts JS imports and refuses malformed ones")
    (assert (testLowering) "JS imports lower to static imports and async functions")
    (assert (testTsMode) "the TypeScript mode follows the node version")
    (match (nd/nodeOnPath!)
      ((none) (do (assert (not (darwin?)) "node is installed on this mac, so its absence is a failure here")
                  (println "(:skip :suite jsForeignTest :reason nodeAbsent)")
                  true))
      ((some nodeBin)
        (let [(_ (sweepStale!)) (work (str "/tmp/asl-target-js-foreign-" (procSelf) "-" (monotonicNs)))]
        (do (assert (testRun nodeBin work) "the fixture runs under node with every expected line")
            (assert (testTimeout nodeBin work) "a call that never settles is killed at the timeout")
            (assert (testBridge nodeBin work) "the boundary refuses what it cannot carry exactly")
            (assert (ok? (pathRemove work)) "the scratch dir is removed")
            (assert (not (isDir? work)) "and is gone")
            true)))))

fn bridgeScript -> String
  (stringJoin
    ["const m = await import(process.argv[2]);"
     "const b = m.jsBridge;"
     "const t = (name, f) => { try { console.log(`${name} ok ${String(f())}`); } catch (e) { console.log(`${name} throws ${e.constructor.name}`); } };"
     "class Foo {}"
     "t('plain', () => b.fromJs(new Foo(), 'json'));"
     "t('handle', () => b.toJs({ v: 1 }, 'handle'));"
     "t('handleBack', () => b.toJs(b.fromJs(m, 'handle'), 'handle') === m);"
     "t('unsafeInt', () => b.fromJs(2 ** 53 + 2, 'int'));"
     "t('safeInt', () => b.fromJs(2 ** 53 - 1, 'int'));"
     "t('unsafeOut', () => typeof b.toJs(2n ** 53n, 'int'));"
     "t('safeOut', () => typeof b.toJs(2n ** 53n - 1n, 'int'));"
     "t('negOut', () => typeof b.toJs(-(2n ** 53n), 'int'));"
     "t('int64', () => b.fromJs(2n ** 63n, 'int'));"
     "t('int64max', () => b.fromJs(2n ** 63n - 1n, 'int'));"
     "t('unsafeJson', () => b.fromJs(2 ** 53 + 2, 'json').name);"
     "t('proto', () => { const o = b.toJs(b.fromJs(JSON.parse('{\"__proto__\": {\"x\": 1}}'), 'json'), 'json'); return [Object.getPrototypeOf(o) === Object.prototype, Object.keys(o).join(','), o.x === undefined].join(' '); });"
     ""]
    "\n")

fn bridgeExpected -> (List String)
  ["plain throws TypeError"
   "handle throws TypeError"
   "handleBack ok true"
   "unsafeInt throws TypeError"
   "safeInt ok 9007199254740991"
   "unsafeOut ok bigint"
   "safeOut ok number"
   "negOut ok bigint"
   "int64 throws RangeError"
   "int64max ok 9223372036854775807"
   "unsafeJson ok jfloat"
   "proto ok true __proto__ true"]

fn ! testBridge nodeBin: String work: String -> Bool
  (let [(script (str work "/bridge.mjs"))
        (_ (assert (ok? (fileWrite script (bridgeScript))) "writes the boundary probe"))
        (o (run/runGuarded (list nodeBin script (str work "/main/main.mjs")) work (run/childEnv (list)) (run/limits 30 4)))
        (lines (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines o.stdout)))]
    (do (assert (= o.exitCode 0) (str "the boundary probe runs: " o.exitCode " " o.stderr))
        (map (fn [(p (Pair String String))] -> Unit (assert (= (pairFirst p) (pairSecond p)) (str "boundary wants " (pairFirst p) ", got " (pairSecond p))))
             (zip (bridgeExpected) lines))
        (assert (= (listLength lines) (listLength (bridgeExpected))) (str "every boundary line: " o.stdout o.stderr))
        true))
