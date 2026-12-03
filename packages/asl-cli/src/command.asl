(module asl-cli/command
  :x [main dispatch! route! remote! asnEcho testFiles! readStdin! ownPrelude? preludeHostAbsent profileFlag profiled? unprofiled runProfileTokens profileSplit profileEnv! profileCmd!]
  :i [(asl/packages/asl-cli/src/system :a sys) (asl-target-llvm/cpuProfileView :a cpv) (asl/packages/asl-cli/src/agentHelp :a agentHelp) (asl/packages/asl-cli/src/cacheGc :a cg) (asl/packages/asl-cli/src/lensCmd :a lens) (asl/packages/asl-cli/src/consiliumCmd :a consilium) (asl/packages/asl-cli/src/verify :a verify) (asl/packages/asl-cli/src/pack :a pack) (asl/packages/asl-cli/src/target :a target) (asl/packages/asl-cli/src/build :a build) (asl/packages/asl-cli/src/repairCmd :a repairC) (asl/packages/asl-cli/src/nativeCli :a nc) (asl/packages/asl-cli/src/heal :a healCli) (asl/packages/asl-gates/src/suiteRunner :a runner) (asl/packages/asl-cli/src/release :a rel) (asl/packages/asl-remote/src/target :a rt) (asl-know/know :a kn)])

(schema Open
  (:f closer String)
  (:f pos Int64)
  (:f opener String))

fn helpText -> String
  (str "AgentSlang (ASL) Unified Toolchain & Runtime\n"
       "\n"
       "Human CLI Usage:\n"
       "  asl <command> [args...]\n"
       "\n"
       "Commands:\n"
       "  check <file|--all>  Balance, then asl-host check for .asl (names, arity, enums); --all: every tracked file, bare is refused\n"
       "  heal <file>         Repair generated ASL with the named heal rules; a file that already checks is unchanged\n"
       "  test <file|dir|--all> Run suites, --all runs every suite and bare is refused; --changed [BASE] selects impacts (default main), --dry-run lists without execution; FILE takes --only NAME (one test fn), --keep-going (every failure), --wall S, --max-rss MB, --stats (a :testRun receipt)\n"
       "  mutate <file> --symbol S --test T  Mutants of fn S (comparison, literal, operand, and/or, not, if-condition changes) run against T built over a hidden copy; FILE is never written; --max N (50), --wall S, --ops a,b, --jobs 1|2; exit 1 when one survived\n"
       "  repair <file...>    Repair unbalanced delimiters in place; --check reports without writing; does not re-indent\n"
       "  parse <file>        Count top-level forms on asl-host\n"
       "  eval [--native] <expr> Host evaluates expressions and echoes (:keyword ...) as ASN data; --native evaluates a single Int64 expression only\n"
       "  build <file>        Not implemented until R1 (ERR_UNIMPLEMENTED)\n"
       "  pack [options]      Assemble, package and compile target distribution bundles\n"
       "  intel <subcmd>      Unified Code Intelligence: coupling, impact, outline, query, deadcode, vacuity, graph, complexity\n"
       "  graph [opts]        Alias to 'intel graph' (whole-repo call graph, connectivity, architectural hotspots)\n"
       "  complexity [target] Alias to 'intel complexity' (cyclomatic complexity, expressions, purity)\n"
       "  coupling [opts]     Alias to 'intel coupling' (short-range cohesion, inter-package DAG, fictions)\n"
       "  audit <subcmd>      Run workspace audit (gates, consistency, coupling, foreign, steps, naming, closure)\n"
       "  engine [cmd]        Resident ASL engine runtime, supervisor, and process management (start, stop, status, ping)\n"
       "  run-bounded --wall S [--detach] [--log F] -- CMD  Run CMD in its own process group, kill the whole tree at S seconds or past 64 descendants, print one (:bounded :exit :verdict :wallMs) line and exit with the child code (124 timeout, 125 runaway); --detach survives the caller\n"
       "  version             Display toolchain version\n"
       "  human [cmd ...]     Same as asl cmd; asl human help [cmd] prints this guide or the command usage\n"
       "  help                Display the agent brief\n"
       "\n"
       "Agent Plane Usage:\n"
       "  Agents interact exclusively via pure Dyck-1 ASN S-expressions:\n"
       "    asl '(:tools)'                      Introspect machine-readable tool schema\n"
       "    asl '(:intel :op <op> ...)'         Unified Code Intelligence query (:coupling :impact :outline :query)\n"
       "    asl '(:op ...)'                     Execute single pure-ASN operation\n"
       "    asl '(:op1 ...) (:op2 ...)'         Compound multi-operation batch\n"
       "    asl -f FILE                         Run the forms in FILE, as asl '<forms>' would\n"
       "    asl - <<'ASN'                       Run forms from stdin; a quoted heredoc keeps single quotes")

fn ! preludeEnv -> (List String)
  (let [(prelude (optionOr (envGet "ASL_CLI_USER_PRELUDE") ""))]
    (if (stringEmpty? prelude) (list) (list (str "ASL_PRELUDE=" prelude))))

; (:m :ref CLI-HOST-FALLBACK :do "a prelude override that names this tree's own prelude (asl/prelude/prelude.asl or its build copy asl/host/out/prelude.asl, by real path) or holds the same bytes changes nothing the native checker would see, so it is no override: a launcher variable that leaked into a nested call (node2, 2026-11-14: every merge refused) is then served natively instead of being sent to the retired host")
fn ! ownPrelude? ctx: sys/Context path: String -> Bool
  (let [(real (resultOr (realPath path) path))
        (own (str ctx.root "/asl/prelude/prelude.asl"))]
    (or (listAny? (fn [(p String)] -> Bool (= (resultOr (realPath p) p) real)) (list own (str ctx.root "/asl/host/out/prelude.asl")))
      (match (fileReadString path)
        ((err _) false)
        ((ok text) (match (fileReadString own) ((err _) false) ((ok mine) (= text mine)))))))

; (:m :ref CLI-HOST-FALLBACK :do "a real user prelude ran only on the stage-0 host; with the host retired the override cannot be honoured, and checking with the workspace prelude instead would answer a question the user did not ask, so the verb fails with the structured error and names the two variables without printing their values")
fn preludeHostAbsent cmd: String -> String
  (str "(:" cmd " :status :failed :error ERR_HOST_ABSENT :message \"asl " cmd " cannot honour the prelude override: a prelude other than the workspace's own ran only on the stage-0 host, which was permanently retired by HL-DELETE; unset ASL_PRELUDE and ASL_CLI_USER_PRELUDE to use the workspace prelude\")")

fn rest args: (List String) -> (List String)
  (optionOr (listTail args) (list))

fn first args: (List String) -> String
  (optionOr (listHead args) "")

; (:m :ref HL-FIXWAVE :do "version! used to shell out to ctx.hostBin --version whenever sys/executable? ctx.hostBin was true, and otherwise print a message naming asl/host/build.sh as how to build asl-host -- a lie after HL-DELETE (build.sh builds libaslrt.a only, never a host) and, worse, a live host touch whenever ctx.hostBin happened to point at something executable (the nativeCliTest.asl witness-stub fix caught this: warmCli!'s plain 'asl version' call hit the stub and returned its exit 97). asl's own version is a native-CLI fact, not something a (possibly absent, possibly stale) second binary needs to confirm, so this prints it and nothing else")
fn ! version! ctx: sys/Context -> Int64
  (do (sys/say! (rel/versionLine! ctx.root (resultOr (realPath ".") "."))) 0)

fn retired! cmd: String pointer: String -> Int64
  (do (sys/say! (str "(:" cmd " :status :failed :error ERR_RETIRED :message \"asl " cmd " ran bin/asl-core, which is retired; " pointer "\")")) 2)

fn ! forms! ctx: sys/Context args: (List String) -> Int64
  (let [(entry (str ctx.root "/asl/packages/asl-forms/src/main.asl"))
        (selfBin (str ctx.root "/bin/asl"))]
    (if (sys/isFile? entry)
      (match (sys/captureWith! (cons selfBin (cons "run" (cons entry args))) (none)
                            (list (str "SCRIPT_DIR=" ctx.scriptDir) (str "ROOT_DIR=" ctx.root)))
        ((err e) (do (sys/sayErr! e) 1))
        ((ok out)
          (let [(text (sys/stripTrailingNewlines out.stdout))]
            (do
              (sys/say! text)
              (if (stringEmpty? out.stderr) true (sys/sayErr! (sys/stripTrailingNewlines out.stderr)))
              out.exitCode))))
      (do (sys/sayErr! "Error: the asl-forms package entry was not found") 1)))

fn ! delegate! ctx: sys/Context name: String args: (List String) missing: String -> Int64
  (match (sys/findCommand! ctx name)
    ((some path) (sys/execv! (cons path args) (list)))
    ((none) (do (sys/sayErr! missing) 1)))

fn ! tool! ctx: sys/Context name: String args: (List String) -> Int64
  (delegate! ctx name args (str "Error: " name " binary or tool not found"))

fn ! intel! ctx: sys/Context args: (List String) -> Int64
  (let [(entry (str ctx.root "/asl/packages/asl-intel/src/main.asl"))
        (selfBin (str ctx.root "/bin/asl"))]
    (if (sys/isFile? entry)
      (sys/runWith! (cons selfBin (cons "run" (cons entry args))) (list (str "ASL_INTEL_WORKSPACE=" ctx.root)))
      (do (sys/sayErr! "Error: the intel package entry was not found") 1)))

fn pySpace? c: String -> Bool
  (listContains? (list " " "\t" "\n" "\r" "\u{b}" "\u{c}" "\u{1c}" "\u{1d}" "\u{1e}" "\u{1f}" "\u{85}" "\u{a0}") c)

fn dropSpace chars: (List String) -> (List String)
  (match (listHead chars) ((some c) (if (pySpace? c) (dropSpace (rest chars)) chars)) ((none) chars))

fn pyStrip chars: (List String) -> (List String)
  (listReverse (dropSpace (listReverse (dropSpace chars))))

fn closerOf c: String -> String
  (cond ((= c "(") ")") ((= c "[") "]") ((= c "{") "}") (else ""))

fn scan chars: (List String) i: Int64 stack: (List Open) inStr: Bool escaped: Bool -> (Pair String (Pair Bool (List Open)))
  (match (listHead chars)
    ((none) (pair "" (pair inStr stack)))
    ((some c)
      (let [(more (rest chars))]
        (cond
          (inStr
            (cond
              (escaped (scan more (+ i 1) stack true false))
              ((= c "\\") (scan more (+ i 1) stack true true))
              ((= c "\"") (scan more (+ i 1) stack false false))
              (else (scan more (+ i 1) stack true false))))
          ((= c "\"") (scan more (+ i 1) stack true false))
          ((not (stringEmpty? (closerOf c))) (scan more (+ i 1) (cons (Open :closer (closerOf c) :pos i :opener c) stack) false false))
          ((or (= c ")") (or (= c "]") (= c "}")))
            (match (listHead stack)
              ((none) (pair (str "unexpected " c " at byte " (stringFromInt64 i)) (pair false stack)))
              ((some top)
                (if (!= top.closer c)
                  (pair (str "unexpected " c " at byte " (stringFromInt64 i)) (pair false stack))
                  (let [(popped (optionOr (listTail stack) (list)))]
                    (if (and (listEmpty? popped) (not (listEmpty? (pyStrip more))))
                      (pair (str "text after the form at byte " (stringFromInt64 (+ i 1))) (pair false popped))
                      (scan more (+ i 1) popped false false)))))))
          (else (scan more (+ i 1) stack false false))))))

fn letter? c: String -> Bool
  (let [(b (stringToBytes c))] (and (= (bytesLength b) 1) (or (and (>= (bytesGet b 0) 65) (<= (bytesGet b 0) 90)) (and (>= (bytesGet b 0) 97) (<= (bytesGet b 0) 122)))))

fn nameChar? c: String -> Bool
  (or (letter? c) (listContains? (list "0" "1" "2" "3" "4" "5" "6" "7" "8" "9" "_" "." "-") c))

fn afterName chars: (List String) -> (List String)
  (match (listHead chars) ((some c) (if (nameChar? c) (afterName (rest chars)) chars)) ((none) chars))

fn keywordHead? chars: (List String) -> Bool
  (and (= (first chars) "(")
       (and (= (first (rest chars)) ":")
            (and (letter? (first (rest (rest chars))))
                 (let [(next (first (afterName (rest (rest (rest chars))))))]
                   (or (= next ")") (pySpace? next))))))

fn asnEcho text: String -> (Pair String Int64)
  (let [(chars (pyStrip (stringChars text)))
        (result (scan chars 0 (list) false false))
        (found (pairFirst result))
        (openString (pairFirst (pairSecond result)))
        (stack (pairSecond (pairSecond result)))
        (problem (cond
                   ((not (stringEmpty? found)) found)
                   (openString "unterminated string")
                   ((not (listEmpty? stack)) (match (listHead stack) ((some top) (str "unclosed " top.opener " at byte " (stringFromInt64 top.pos))) ((none) "")))
                   ((not (keywordHead? chars)) "the head is not a keyword")
                   (else "")))]
    (if (stringEmpty? problem)
      (pair (stringJoin chars "") 0)
      (pair (str "(:eval :status :failed :error ERR_ASN_SYNTAX :message \"" problem "\")") 2)))

fn ! crawler! ctx: sys/Context args: (List String) -> Int64
  (let [(entry (str ctx.root "/asl/packages/asl-crawler/src/crawler.asl"))
        (selfBin (str ctx.root "/bin/asl"))]
    (if (sys/isFile? entry)
      (sys/execv! (cons selfBin (cons "run" (cons entry args))) (list))
      (do (sys/sayErr! "Error: the crawler package entry was not found") 1)))

fn outputLine value: String -> String
  (if (stringEndsWith? value "\n") (optionOr (stringSlice value 0 (- (stringLength value) 1)) "") value)

fn ! cliResult! cmd: String args: (List String) res: (Result String String) -> Int64
  (match res
    ((ok out) (do (sys/say! (outputLine out)) 0))
    ((err e)
     (let [(sub (optionOr (listHead args) ""))
           (usageOnStdout (and (= cmd "lens") (and (or (= sub "info") (= sub "describe")) (listEmpty? (optionOr (listTail args) (list))))))]
       (do (if usageOnStdout (sys/say! (outputLine e)) (sys/sayErr! (outputLine e))) 1))))

fn ! engine! ctx: sys/Context args: (List String) -> Int64
  (let [(entry (str ctx.root "/asl/packages/asl-engine/src/cli.asl"))
        (selfBin (str ctx.root "/bin/asl"))]
    (if (sys/isFile? entry)
      (sys/execv! (cons selfBin (cons "run" (cons entry args))) (list (str "ASL_ENGINE_ENTRY=" entry)))
      (do (sys/sayErr! "Error: the asl-engine package entry was not found") 1)))

; (:m :ref BOUNDED-RUN-CLI :do "asl run-bounded forwards to the asl/tools/fleet/boundedRun.asl entry, which calls fleet/run.asl, so a bounded child starts only through that module")
fn ! runBounded! ctx: sys/Context args: (List String) -> Int64
  (let [(entry (str ctx.root "/asl/tools/fleet/boundedRun.asl"))
        (selfBin (str ctx.root "/bin/asl"))]
    (if (sys/isFile? entry)
      (sys/execv! (cons selfBin (cons "run" (cons entry args))) (list))
      (do (sys/sayErr! "Error: asl/tools/fleet/boundedRun.asl was not found") 1)))

fn ! mesh! ctx: sys/Context args: (List String) -> Int64
  (let [(entry (str ctx.root "/asl/tools/mesh/cmd.asl"))
        (selfBin (str ctx.root "/bin/asl"))]
    (if (sys/isFile? entry)
      (sys/execv! (cons selfBin (cons "run" (cons entry args))) (list (str "ROOT_DIR=" ctx.root)))
      (do (sys/sayErr! "Error: the mesh tool entry was not found") 1)))

fn ! toolRun! ctx: sys/Context entryRel: String args: (List String) -> Int64
  (let [(entry (str ctx.root entryRel))]
    (if (sys/isFile? entry)
      (sys/execv! (cons (str ctx.root "/bin/asl") (cons "run" (cons entry args))) (list))
      (do (sys/sayErr! (str "Error: the tool entry " entryRel " was not found")) 1)))

; (:m :ref LEON-INTEL-KNOW-OP :do "asl know SUB ARGS runs asl-know/src/know.asl in-process: q words, index GROUP, gen, check, missing or ratchet; the workspace root is inserted after SUB, as the knowledge tool expects")
fn ! know! ctx: sys/Context args: (List String) -> Int64
  (let [(mapped (if (listEmpty? args) (list) (cons (first args) (cons ctx.root (rest args)))))]
    (match (kn/main mapped)
      ((ok code) code)
      ((err e) (do (sys/sayErr! e) 1))))

fn ! train! ctx: sys/Context args: (List String) -> Int64
  (let [(entry (str ctx.root "/tools/fleet/train.asl"))]
    (if (sys/isFile? entry)
      (sys/execv! (cons (str ctx.root "/bin/asl") (cons "run" (cons entry args))) (list))
      (do (sys/sayErr! "Error: the train tool entry tools/fleet/train.asl was not found") 1)))


; (:m :ref VCS-CLI-ENTRY :do "asl vcs OP ARGS runs asl/tools/vcs/vcsMain.asl: the backend-neutral commit, status, diff, log and head ops; commit stages only named paths and refuses on a commitGuard block or partial check")
fn ! vcs! ctx: sys/Context args: (List String) -> Int64
  (let [(entry (str ctx.root "/asl/tools/vcs/vcsMain.asl"))]
    (if (sys/isFile? entry)
      (sys/execv! (cons (str ctx.root "/bin/asl") (cons "run" (cons entry (if (or (listContains? args "--asl-root") (listEmpty? args)) args (cons (first args) (cons "--asl-root" (cons ctx.root (rest args)))))))) (list))
      (do (sys/sayErr! "Error: the vcs tool entry asl/tools/vcs/vcsMain.asl was not found") 1)))

fn ! shim! ctx: sys/Context mode: String args: (List String) -> Int64
  (let [(entry (str ctx.root "/asl/packages/asl-utils/src/timeout.asl"))]
    (if (sys/isFile? entry)
      (sys/execv! (cons (str ctx.root "/bin/asl") (cons "run" (cons entry (cons mode args)))) (list))
      (do (sys/sayErr! "Error: the asl-utils entry asl/packages/asl-utils/src/timeout.asl was not found") 1)))

fn ! eval! ctx: sys/Context args: (List String) -> Int64
  (if (= (first args) "--native")
    (let [(cwdReal (resultOr (realPath ".") "."))
          (rootReal (resultOr (realPath ctx.root) ctx.root))]
      (if (or (listEmpty? (rest args)) (not (sys/executable? ctx.hostBin)) (!= cwdReal rootReal))
        (do (sys/sayErr! (str "usage: asl eval --native EXPR (requires asl-host and the workspace root " ctx.root ")")) 2)
        (sys/execv! (list ctx.hostBin "run" (str ctx.root "/asl/tools/nativeTest.asl") "eval" (stringJoin (rest args) " ")) (list))))
  (let [(expr (stringJoin args " "))]
    (if (not (sys/executable? ctx.hostBin))
      (do (sys/say! (sys/hostAbsent "eval")) 2)
      (let [(trimmed (sys/trimLeft expr))]
        (if (stringStartsWith? trimmed "(:")
          (let [(r (asnEcho trimmed))] (do (sys/say! (pairFirst r)) (pairSecond r)))
          (sys/execv! (list ctx.hostBin "eval" expr) (list)))))))

fn ! browserUrl -> String
  (str "http://127.0.0.1:" (optionOr (envGet "ASL_GATEWAY_PORT") "8765") "/api/asl/browser")

fn ! curl! argv: (List String) -> Int64
  (match (sys/onPath! "curl")
    ((none) (do (sys/say! "(:browser :status :failed :error ERR_TOOL_ABSENT :message \"curl is not on PATH; asl browser reaches the gateway through curl\")") 1))
    ((some path)
      (let [(rc (sys/run! (cons path argv)))]
        (if (!= rc 0) rc (do (sys/say! "") 0)))))

fn browserArgs args: (List String) target: String browser: String payload: String -> (Result (Pair String (Pair String String)) Int64)
  (match (listHead args)
    ((none) (ok (pair target (pair browser payload))))
    ((some a)
      (cond
        ((= a "--target") (if (< (listLength args) 2) (err 1) (browserArgs (rest (rest args)) (first (rest args)) browser payload)))
        ((= a "--browser") (if (< (listLength args) 2) (err 1) (browserArgs (rest (rest args)) target (first (rest args)) payload)))
        (else (browserArgs (rest args) target browser (if (stringEmpty? payload) a (str payload " " a)))))))

fn ! browser! args: (List String) -> Int64
  (let [(sub (first args))]
    (cond
      ((or (= sub "targets") (or (= sub "list") (= sub "")))
        (curl! (list "-s" "--noproxy" "*" "-H" "Accept: application/asn+sexpr" (str (browserUrl) "/target/list"))))
      ((= sub "exec")
        (match (browserArgs (rest args) "" "" "")
          ((err code) code)
          ((ok parsed)
            (let [(target (pairFirst parsed)) (browserName (pairFirst (pairSecond parsed))) (payload (pairSecond (pairSecond parsed)))]
              (if (stringEmpty? payload)
                (do (sys/sayErr! "Error: missing action payload for asl browser exec") 1)
                (curl! (list "-s" "--noproxy" "*" "-X" "POST" "-H" "Content-Type: application/asn+sexpr" "-d" payload
                             (str (browserUrl) "/exec" (cond ((not (stringEmpty? target)) (str "?target=" target)) ((not (stringEmpty? browserName)) (str "?browser=" browserName)) (else ""))))))))))
      (else (do (sys/sayErr! "Usage: asl browser <targets|exec> [options]") 1))))

fn ! cockpit! ctx: sys/Context args: (List String) -> Int64
  (do (sys/say! "[Cockpit] Opening Sovereign Cockpit at http://127.0.0.1:8765/cockpit")
      (match (sys/onPath! "open")
        ((some path) (sys/run! (list path "http://127.0.0.1:8765/cockpit")))
        ((none) 0)))

fn intelAudit? sub: String -> Bool
  (listContains? (list "coupling" "deadcode" "vacuity" "sweep" "graph" "complexity" "stubs" "vitality" "trace" "full" "all" "system") sub)

; (:m :ref MERGECHECK-CLI-AUDITS-OWN-TREE :do "the auditor code is this CLI's (ctx.root) but the audited tree is the one pointed at, --root or the cwd: auditMain discovers it, so ROOT_DIR is not forced to the CLI's own tree")
fn ! audit! ctx: sys/Context args: (List String) -> Int64
  (let [(given (first args))
        (sub (if (stringEmpty? given) "consistency" given))]
    (if (intelAudit? sub)
      (intel! ctx (cons sub (rest args)))
      (let [(entry (str ctx.root "/asl/packages/asl-gates/src/auditMain.asl"))
            (selfBin (str ctx.root "/bin/asl"))]
        (if (sys/isFile? entry)
          (sys/execv! (cons selfBin (cons "run" (cons entry (cons sub (rest args))))) (list))
          (do (sys/sayErr! "Error: the asl-gates audit entry was not found") 1)))))

fn asnQuote v: String -> String
  (str "\"" (stringReplace (stringReplace v "\\" "\\\\") "\"" "\\\"") "\"")

fn blank? s: String -> Bool
  (let [(b (stringToBytes s))] (= (bytesLength b) (fold (fn [(n Int64) (i Int64)] -> Int64 (if (or (= (bytesGet b i) 32) (and (>= (bytesGet b i) 9) (<= (bytesGet b i) 13))) (+ n 1) n)) 0 (range 0 (bytesLength b)))))

fn ! webDelegate! ctx: sys/Context op: String field: String args: (List String) -> Int64
  (forms! ctx (list (str "(:" op " :" field " " (asnQuote (stringJoin args " ")) ")")))

fn ! docCmd! ctx: sys/Context args: (List String) -> Int64
  (let [(arg (first args))]
    (if (blank? arg)
      (do (sys/say! "(:receipt :doc :rejected :error-code \":ERR_MISSING_ARG\" :message \"doc requires SYMBOL (path#name) or FILE\")") 1)
      (webDelegate! ctx "doc" (if (stringContains? arg "#") "symbol" "file") (list arg))))

fn afterEquals a: String -> String
  (match (stringIndexOf a "=") ((some i) (optionOr (stringSlice a (+ i 1) (stringLength a)) "")) ((none) a))

fn eqFlag? a: String names: (List String) -> Bool
  (listAny? (fn [(n String)] -> Bool (stringStartsWith? a (str n "="))) names)

fn noteFields args: (List String) prev: String fields: (List String) -> (List String)
  (match (listHead args)
    ((none) fields)
    ((some a)
      (let [(claim (optionOr (listGet fields 0) "")) (kind (optionOr (listGet fields 1) "")) (scope (optionOr (listGet fields 2) "")) (date (optionOr (listGet fields 3) ""))
            (byPrev (cond
                      ((listContains? (list "--claim" "--fact" "--text") prev) (list a kind scope date))
                      ((listContains? (list "--kind" "--topic") prev) (list claim a scope date))
                      ((= prev "--scope") (list claim kind a date))
                      ((= prev "--date") (list claim kind scope a))
                      (else fields)))
            (c2 (optionOr (listGet byPrev 0) "")) (k2 (optionOr (listGet byPrev 1) "")) (s2 (optionOr (listGet byPrev 2) "")) (d2 (optionOr (listGet byPrev 3) ""))
            (byArg (cond
                     ((eqFlag? a (list "--claim" "--fact" "--text")) (list (afterEquals a) k2 s2 d2))
                     ((eqFlag? a (list "--kind" "--topic")) (list c2 (afterEquals a) s2 d2))
                     ((eqFlag? a (list "--scope")) (list c2 k2 (afterEquals a) d2))
                     ((eqFlag? a (list "--date")) (list c2 k2 s2 (afterEquals a)))
                     (else byPrev)))]
        (noteFields (rest args) a byArg))))

fn ! note! ctx: sys/Context args: (List String) -> Int64
  (let [(sub (first args))]
    (cond
      ((= sub "write")
        (let [(f (noteFields (rest args) "" (list "" "observation" "workspace" "")))
              (claim (optionOr (listGet f 0) "")) (date (optionOr (listGet f 3) ""))]
          (if (blank? claim)
            (do (sys/say! "(:receipt :note :rejected :error-code \":ERR_MISSING_ARG\" :message \"note write requires a non-empty --claim\")") 1)
            (forms! ctx (list (str "(:note :action :write :kind " (asnQuote (optionOr (listGet f 1) "")) " :scope " (asnQuote (optionOr (listGet f 2) "")) " :claim " (asnQuote claim)
                                   (if (stringEmpty? date) "" (str " :date " (asnQuote date))) ")"))))))
      ((= sub "list") (forms! ctx (list "(:note :action :list)")))
      ((and (= sub "query") (not (stringEmpty? (first (rest args)))))
        (forms! ctx (list (str "(:note :action :query :query " (asnQuote (first (rest args))) ")"))))
      ((stringEmpty? sub) (forms! ctx (list "(:note :action :list)")))
      (else (retired! "note" "use asl note list, asl note query TEXT or asl note write --claim TEXT"))))

fn suiteName? n: String -> Bool
  (or (stringEndsWith? n "Test.asl") (stringEndsWith? n "_test.asl"))

fn aslName? n: String -> Bool
  (stringEndsWith? n ".asl")

; (:m :ref TEST-RUNNER-SELECT :do "a dot file is never a suite: the hidden selection copy .STEM.only.PID.asl asl test --only writes beside a file, left by a killed runner, is not discovered")
fn ! walk! dir: String dirReal: String suites: Bool acc: (List String) -> (List String)
  (match (dirList dir)
    ((err _) acc)
    ((ok names)
      (fold (fn [(found (List String)) (n String)] -> (List String)
              (let [(p (str dir "/" n))]
                (match (realPath p)
                  ((err _) found)
                  ((ok real)
                    (cond
                      ((!= real (str dirReal "/" n)) found)
                      ((and (stringStartsWith? n ".") (sys/isFile? p)) found)
                      ((sys/isDir? p) (walk! p real suites found))
                      ((and (sys/isFile? p) (if suites (suiteName? n) (aslName? n))) (cons p found))
                      (else found))))))
            acc names)))

fn ! findFiles! dir: String suites: Bool -> (List String)
  (match (realPath dir)
    ((err _) (list))
    ((ok real) (listSort (walk! (if (stringEndsWith? dir "/") (optionOr (stringSlice dir 0 (- (stringLength dir) 1)) dir) dir) real suites (list)))))

fn ! testFiles! args: (List String) acc: (List String) -> (Result (List String) Int64)
  (match (listHead args)
    ((none) (ok acc))
    ((some a)
      (cond
        ((stringEmpty? a)
          (do (sys/say! "(:test :status :failed :error ERR_EMPTY_PATH :message \"asl test: empty path argument\")") (err 2)))
        ((stringStartsWith? a "-")
          (do (sys/say! (str "(:test :status :failed :error ERR_UNKNOWN_ARG :message \"asl test takes files and directories; unknown option " a "\")")) (err 2)))
        ((sys/isDir? a)
          (let [(suites (findFiles! a true))
                (found (if (and (listEmpty? suites) (sys/isDir? (str a "/tests"))) (findFiles! (str a "/tests") false) suites))]
            (if (listEmpty? found)
              (do (sys/say! (str "(:test :status :failed :error ERR_NO_TESTS :message \"no test files under " a "\")")) (err 1))
              (testFiles! (rest args) (listAppend acc found)))))
        (else (testFiles! (rest args) (listAppend acc (list a)))))))

fn ! trace! ctx: sys/Context extra: (List String) code: Int64 -> Int64
  (let [(rc (intel! ctx (cons "trace" (cons "--summary" extra))))]
    code)

fn ! changedTest! ctx: sys/Context args: (List String) -> Int64
  (let [(restArgs (filter (fn [(a String)] -> Bool (and (!= a "--changed") (!= a "--dry-run"))) (optionOr (listTail args) (list))))
        (dryRun (listContains? args "--dry-run"))]
    (if (> (listLength restArgs) 1)
      (do (sys/say! "(:changed :status :failed :error ERR_USAGE :message \"asl test --changed [BASE] [--dry-run]\")") 2)
      (let [(base (optionOr (listHead restArgs) "main"))
            (argv (listAppend (list ctx.hostBin "run" (str ctx.root "/asl/packages/asl-cli/src/sweep.asl") "changed" ctx.hostBin base) (if dryRun (list "--dry-run") (list))))]
        (if (not (sys/executable? ctx.hostBin))
          (do (sys/say! (sys/hostAbsent "test")) 2)
          (sys/run! argv)))))

fn ! test! ctx: sys/Context args: (List String) -> Int64
  (if (listContains? args "--changed")
    (changedTest! ctx args)
    (if (= (optionOr (listHead args) "") "--native")
    (let [(suites (optionOr (listTail args) (list)))
          (cwdReal (resultOr (realPath ".") "."))
          (rootReal (resultOr (realPath ctx.root) ctx.root))]
      (cond
        ((or (listEmpty? suites) (!= cwdReal rootReal))
          (do (sys/say! (str "(:test :status :failed :error ERR_USAGE :message \"asl test --native SUITE... runs from the workspace root " ctx.root "\")")) 2))
        ((not (sys/executable? ctx.hostBin)) (do (sys/say! (sys/hostAbsent "test")) 2))
        (else (sys/execv! (cons ctx.hostBin (cons "run" (cons (str ctx.root "/asl/tools/nativeTest.asl") suites)))
                          (list)))))
    (let [(split (profileSplit args))
          (files (filter (fn [(a String)] -> Bool (and (!= a "--trace") (!= a "--all"))) (pairSecond split)))
          (profileR (profileEnv! (pairFirst split)))
          (profile (resultOr profileR (list)))
          (all (listContains? args "--all"))
          (tracing (or (listContains? args "--trace") (= (optionOr (envGet "ASL_TRACE") "0") "1")))
          (host ctx.hostBin)]
      (cond
        ((err? profileR) (do (sys/sayErr! (match profileR ((err e) e) ((ok _) ""))) 2))
        ((and all (not (listEmpty? files))) (do (sys/say! "(:test :status :failed :error ERR_USAGE :message \"asl test --all takes no paths\")") 2))
        ((and (listEmpty? files) (not all)) (do (sys/say! "(:test :status :failed :error ERR_BARE_SWEEP :message \"asl test needs paths or --all; a bare asl test would sweep every suite\")") 2))
        ((not (sys/executable? host)) (do (sys/say! (sys/hostAbsent "test")) 2))
        ((listEmpty? files)
          (let [(rc (sys/run! (list host "run" (str ctx.root "/asl/packages/asl-cli/src/sweep.asl") "test" host)))]
            (if tracing (trace! ctx (list) rc) rc)))
        (else
          (match (testFiles! files (list))
            ((err code) code)
            ((ok paths)
              (let [(dirs (filter (fn [(a String)] -> Bool (sys/isDir? a)) files))
                    (selection (runner/selectDirectorySuites! ctx.root paths dirs))
                    (frozen (pairSecond selection))
                    (selected (pairFirst selection))
                    (note (if (listEmpty? dirs) true (sys/say! (str "(:test :frozen " (stringFromInt64 (listLength frozen)) ")"))))]
                (if (listEmpty? selected)
                  0
                  (if tracing
                    (trace! ctx (list "--target" (first files))
                            (sys/runWith! (cons host (cons "test" selected)) (listAppend profile (preludeEnv))))
                    (sys/execv! (cons host (cons "test" selected))
                                (listAppend profile (preludeEnv)))))))))))))

; (:m :ref ALLOC-SITE-PROFILE :do "--alloc-profile right after FILE (or before it) builds the run or test natively in RC mode allocProfile; the flag travels to nativeTest as ASL_ALLOC_PROFILE=1 on the child, like ASL_ENGINE_ENTRY, and is not a setting")
fn profileFlag -> String
  "--alloc-profile"

; (:m :ref PROF-SAMPLE :do "--profile cpu builds the run or test in RC mode cpuProfile (ASL_CPU_PROFILE=1 on the child); the full table goes to --profile-out F (default TMPDIR/aslCpuProfile.asn), folded stacks to F.folded, and stderr shows one page chosen by --top --page --min-pct --min-samples --fn --sort; view flags count only next to a profile flag")
fn profileWidth args: (List String) at: Int64 -> Int64
  (let [(a (optionOr (listGet args at) ""))]
    (cond
      ((= a (profileFlag)) 1)
      ((and (= a "--profile") (= (optionOr (listGet args (+ at 1)) "") "cpu")) 2)
      ((and (= a "--profile-out") (some? (listGet args (+ at 1)))) 2)
      ((and (cpv/viewFlag? a) (some? (listGet args (+ at 1)))) 2)
      (else 0)))

fn wantsProfile? tokens: (List String) -> Bool
  (or (listContains? tokens (profileFlag)) (or (listContains? tokens "--profile") (listContains? tokens "--profile-out")))

fn leadingProfile args: (List String) at: Int64 -> Int64
  (let [(w (profileWidth args at))]
    (if (= w 0) 0 (+ w (leadingProfile args (+ at w)))))

fn runProfileTokens args: (List String) -> (List String)
  (let [(before (leadingProfile args 0))
        (after (leadingProfile args (+ before 1)))
        (tokens (listAppend (listTake args before) (listTake (listDrop args (+ before 1)) after)))]
    (if (wantsProfile? tokens) tokens (list)))

fn profiled? args: (List String) -> Bool
  (not (listEmpty? (runProfileTokens args)))

fn unprofiled args: (List String) -> (List String)
  (let [(before (leadingProfile args 0))
        (after (leadingProfile args (+ before 1)))]
    (if (not (profiled? args))
      args
      (match (listGet args before)
        ((none) (list))
        ((some file) (cons file (listDrop args (+ before (+ 1 after))))))))

fn profileSplitAll args: (List String) -> (Pair (List String) (List String))
  (if (listEmpty? args)
    (pair (list) (list))
    (let [(w (profileWidth args 0))
          (rest (profileSplitAll (listDrop args (if (= w 0) 1 w))))]
      (if (= w 0)
        (pair (pairFirst rest) (cons (first args) (pairSecond rest)))
        (pair (listAppend (listTake args w) (pairFirst rest)) (pairSecond rest)))))

fn profileSplit args: (List String) -> (Pair (List String) (List String))
  (let [(split (profileSplitAll args))]
    (if (wantsProfile? (pairFirst split)) split (pair (list) args)))

fn valueAfter tokens: (List String) flag: String -> (Option String)
  (match (listIndexOf tokens flag)
    ((none) (none))
    ((some i) (listGet tokens (+ i 1))))

fn ! absolute f: String -> String
  (if (stringStartsWith? f "/") f (str (resultOr (realPath ".") ".") "/" f))

; (:m :ref FIX-NT :do "an invalid view flag next to --profile is an error naming the flag, never the default page: a profile run that prints a page the user did not ask for reads as a measurement of the request")
fn ! profileEnv! tokens: (List String) -> (Result (List String) String)
  (let [(cpu (or (listContains? tokens "--profile") (listContains? tokens "--profile-out")))
        (out (match (valueAfter tokens "--profile-out")
               ((none) (str (optionOr (envGet "TMPDIR") "/tmp") "/aslCpuProfile.asn"))
               ((some f) (absolute f))))
        (viewR (cpv/viewOf tokens))]
    (match viewR
      ((err e) (err (str "asl: " e)))
      ((ok view) (ok (listAppend (if (listContains? tokens (profileFlag)) (list "ASL_ALLOC_PROFILE=1") (list))
                                 (if cpu
                                   (cons "ASL_CPU_PROFILE=1" (cons (str "ASL_CPU_PROFILE_OUT=" out) (cpv/viewEnv view)))
                                   (list)))))))

; (:m :ref PROF-SAMPLE :do "asl profile show F [--page K] [--top N] [--min-pct P] [--min-samples S] [--fn TEXT] [--sort self|total] pages a saved cpu table without a rerun, printing the same page text the profiled run printed")
fn ! profileCmd! args: (List String) -> Int64
  (let [(usage "usage: asl profile show FILE [--page K] [--top N] [--min-pct P] [--min-samples S] [--fn TEXT] [--sort self|total]")]
    (cond
      ((or (listEmpty? args) (!= (first args) "show")) (do (sys/sayErr! usage) 2))
      ((< (listLength args) 2) (do (sys/sayErr! usage) 2))
      (else
        (let [(file (optionOr (listGet args 1) ""))]
          (match (cpv/viewOf (listDrop args 2))
            ((err e) (do (sys/sayErr! (str "asl profile show: " e)) 2))
            ((ok v) (match (fileReadString file)
                      ((err e) (do (sys/sayErr! (str "asl profile show: cannot read " file ": " e)) 2))
                      ((ok text) (do (print (cpv/showText text (absolute file) v)) 0)))))))))

fn ! runFile! ctx: sys/Context args: (List String) -> Int64
  (cond
    ((listEmpty? args) (do (sys/say! "usage: asl run FILE [ARGS]   load FILE and call its main; exit 0 iff main returns (ok ...)") 2))
    ((or (= (first args) "--help") (= (first args) "-h")) (do (sys/say! "usage: asl run FILE [ARGS]   load FILE and call its main; exit 0 iff main returns (ok ...)") 0))
    ((not (sys/executable? ctx.hostBin)) (do (sys/say! (sys/hostAbsent "run")) 2))
    ((err? (profileEnv! (runProfileTokens args))) (do (sys/sayErr! (match (profileEnv! (runProfileTokens args)) ((err e) e) ((ok _) ""))) 2))
    (else
      (let [(argv (runArgv ctx (unprofiled args)))]
        (sys/execv! argv (listAppend (resultOr (profileEnv! (runProfileTokens args)) (list)) (if (listContains? argv (str ctx.root "/asl/tools/nativeTest.asl")) (list) (preludeEnv)))))))

fn ! runArgv ctx: sys/Context args: (List String) -> (List String)
  (let [(file (first args))
        (host ctx.hostBin)
        (native (str ctx.root "/asl/tools/nativeTest.asl"))
        (rootPrefix (str ctx.root "/"))
        (cwdReal (resultOr (realPath ".") "."))
        (rootReal (resultOr (realPath ctx.root) ctx.root))]
    (cond
      ((not (sys/isFile? native)) (cons host (cons "run" args)))
      ((stringStartsWith? file rootPrefix)
        (listAppend (list "/bin/sh" "-c" "cd -- \"$0\" && exec \"$@\"" ctx.root host "run" native "run" (optionOr (stringSlice file (stringLength rootPrefix) (stringLength file)) "")) (rest args)))
      ((and (= cwdReal rootReal) (not (stringStartsWith? file "/")))
        (cons host (cons "run" (cons native (cons "run" args)))))
      (else
        (match (if (stringStartsWith? file "/") (workspaceOf! (parentDir file)) (none))
          ((some ws)
            (listAppend (list "/bin/sh" "-c" "cd -- \"$0\" && ASL_ROOT=\"$1\" && export ASL_ROOT && shift && exec \"$@\"" ws ctx.root host "run" native "run" (optionOr (stringSlice file (+ (stringLength ws) 1) (stringLength file)) "")) (rest args)))
          ((none)
            (do (sys/sayErr! (str "NATIVE-BYPASS " file " :reason " (if (stringStartsWith? file "/") "absolute-path-outside-workspace" "relative-path-from-non-root-cwd")))
                (cons host (cons "run" args))))))))

fn parentDir path: String -> String
  (let [(parts (stringSplit path "/"))]
    (stringJoin (optionOr (listSlice parts 0 (- (listLength parts) 1)) (list)) "/"))

fn ! workspaceOf! dir: String -> (Option String)
  (cond
    ((stringEmpty? dir) (none))
    ((sys/isFile? (str dir "/.asl.config.asn")) (some dir))
    (else (workspaceOf! (parentDir dir))))

fn ! check! ctx: sys/Context args: (List String) -> Int64
  (cond
    ((and (listContains? args "--all") (> (listLength args) 1)) (do (sys/say! "(:check :status :failed :error ERR_USAGE :message \"asl check --all takes no paths\")") 2))
    ((listEmpty? args) (do (sys/say! "(:check :status :failed :error ERR_BARE_SWEEP :message \"asl check needs paths or --all; a bare asl check would sweep every file\")") 2))
    (else (checkOrSweep! ctx args)))

fn ! checkOrSweep! ctx: sys/Context args: (List String) -> Int64
  (if (= args (list "--all"))
    (if (not (sys/executable? ctx.hostBin))
      (do (sys/say! (sys/hostAbsent "check")) 2)
      (sys/execv! (list ctx.hostBin "run" (str ctx.root "/asl/packages/asl-cli/src/sweep.asl") "check" ctx.hostBin) (list)))
    (let [(preludeEnv (preludeEnv))
          (override (optionOr (envGet "ASL_CLI_USER_PRELUDE") ""))]
      (cond
        ((or (listEmpty? preludeEnv) (ownPrelude? ctx override)) (verify/checkFiles! ctx args))
        ((and (not (sys/executable? ctx.hostBin)) (listAny? (fn [(a String)] -> Bool (stringEndsWith? a ".asl")) args)) (do (sys/say! (preludeHostAbsent "check")) 2))
        (else
          (let [(aslArgs (filter (fn [(a String)] -> Bool (stringEndsWith? a ".asl")) args))
                (otherArgs (filter (fn [(a String)] -> Bool (not (stringEndsWith? a ".asl"))) args))
                (otherRc (verify/checkFiles! ctx otherArgs))]
            (if (!= otherRc 0)
              otherRc
              (if (listEmpty? aslArgs)
                0
                (sys/runWith! (cons ctx.hostBin (cons "check" aslArgs)) preludeEnv))))))))

fn ! parse! ctx: sys/Context args: (List String) -> Int64
  (if (not (sys/executable? ctx.hostBin))
    (do (sys/say! "(:parse :status :failed :error ERR_HOST_ABSENT :message \"asl parse needs the stage-0 host; build it with sh asl/host/build.sh or set ASL_HOST\")") 2)
    (sys/execv! (cons ctx.hostBin (cons "parse" args)) (list)))

; (:m :ref CLI-AGENT-HELP :do "asl human help prints the human usage, asl human help CMD is CMD --help, and asl human CMD ARGS runs CMD ARGS, so pipelines name the same commands under one prefix")
fn ! human! ctx: sys/Context args: (List String) -> Int64
  (cond
    ((or (listEmpty? args) (= (first args) "-h") (= (first args) "--help")) (do (sys/say! (helpText)) 0))
    ((= (first args) "help") (if (listEmpty? (rest args)) (do (sys/say! (helpText)) 0) (dispatch! ctx (first (rest args)) (list "--help"))))
    (else (dispatch! ctx (first args) (rest args))))

fn ! dispatch! ctx: sys/Context cmd: String args: (List String) -> Int64
  (cond
    ((or (= cmd "") (or (= cmd "-h") (or (= cmd "--help") (= cmd "help")))) (do (sys/say! (agentHelp/agentBrief! ctx.root)) 0))
    ((= cmd "human") (human! ctx args))
    ((or (= cmd "-v") (or (= cmd "--version") (= cmd "version"))) (version! ctx))
    ((= cmd "eval") (eval! ctx args))
    ((= cmd "browser") (browser! args))
    ((= cmd "cockpit") (cockpit! ctx args))
    ((= cmd "intel") (intel! ctx args))
    ((= cmd "cache") (cg/cacheCmd! ctx args))
    ((= cmd "lens") (cliResult! "lens" args (lens/runLensCommand args)))
    ((= cmd "consilium") (cliResult! "consilium" args (consilium/runConsiliumCommand args)))
    ((= cmd "mesh") (mesh! ctx args))
    ((= cmd "train") (train! ctx args))
    ((= cmd "vcs") (vcs! ctx args))
    ((= cmd "timeout") (shim! ctx "timeout" args))
    ((or (= cmd "relay") (or (= cmd "rla") (= cmd "gateway"))) (tool! ctx "asl-gateway" args))
    ((or (= cmd "web") (= cmd "search")) (webDelegate! ctx "search" "query" args))
    ((= cmd "research") (webDelegate! ctx "research" "topic" args))
    ((or (= cmd "crawler") (= cmd "crawl")) (crawler! ctx args))
    ((= cmd "coupling") (intel! ctx (cons "coupling" args)))
    ((= cmd "graph") (intel! ctx (cons "graph" args)))
    ((= cmd "complexity") (intel! ctx (cons "complexity" args)))
    ((or (= cmd "vitality") (= cmd "full")) (intel! ctx (cons "vitality" args)))
    ((= cmd "stubs") (intel! ctx (cons "stubs" args)))
    ((= cmd "trace") (intel! ctx (cons "trace" args)))
    ((or (= cmd "target") (= cmd "codegen")) (target/targetCommand! ctx args))
    ((and (= cmd "launch") (not (sys/executable? ctx.hostBin))) (do (sys/say! (sys/hostAbsent "launch")) 2))
    ((= cmd "launch") (sys/execv! (listAppend (list ctx.hostBin "run" (str ctx.root "/asl/packages/asl-harness/src/launch.asl")) args) (list (str "ASL_ROOT=" ctx.root))))
    ((= cmd "audit") (audit! ctx args))
    ((= cmd "pack") (pack/packCommand! ctx args))
    ((= cmd "engine") (engine! ctx args))
    ((= cmd "run-bounded") (runBounded! ctx args))
    ((= cmd "note") (note! ctx args))
    ((= cmd "know") (know! ctx args))
    ((= cmd "test") (test! ctx args))
    ((or (stringStartsWith? cmd "(") (stringStartsWith? cmd ":")) (forms! ctx (cons cmd args)))
    ((= cmd "rpc") (forms! ctx args))
    ((= cmd "run") (runFile! ctx args))
    ((= cmd "check") (check! ctx args))
    ((= cmd "heal") (cliResult! "heal" args (healCli/runHealCommand! args)))
    ((= cmd "repair") (repairC/runRepairCommand! args))
    ((= cmd "build") (build/buildCommand! ctx args))
    ((= cmd "parse") (parse! ctx args))
    ((= cmd "lint") (if (or (listContains? args "--perf") (listContains? args "--loud")) (toolRun! ctx "/asl/packages/asl-lint/src/perfMain.asl" args) (retired! "lint" "asl check FILE runs balance and asl-host check")))
    ((= cmd "perf") (toolRun! ctx "/asl/tools/fleet/perf.asl" args))
    ((= cmd "gate") (retired! "gate" "asl audit gates runs the gate suites"))
    ((= cmd "mem") (retired! "mem" "asl '(:observe :dim memory)' reports the ledgers"))
    ((= cmd "tool") (retired! "tool" "asl '(:tools)' lists the operations"))
    ((= cmd "doc") (docCmd! ctx args))
    (else (do (sys/say! (str "(:asl :status :failed :error ERR_UNKNOWN_COMMAND :message \"unknown command " cmd "; see asl human help\")")) 2)))

fn ! readStdin! acc: (List String) -> (Result String String)
  (match (fdRead 0 65536)
    ((err e) (err e))
    ((ok chunk) (if (stringEmpty? chunk) (ok (stringJoin (listReverse acc) "")) (readStdin! (cons chunk acc)))))

fn batchUsage! text: String -> Int64
  (do (sys/say! (str "(:batch :status :failed :error ERR_MISSING_ARG :message \"" text "\")")) 2)

fn quoteText s: String -> String
  (str "\"" (stringReplace (stringReplace (stringReplace s "\\" "\\\\") "\"" "\\\"") "\n" "\\n") "\"")

fn ! formsBody! args: (List String) -> (Result (List String) Int64)
  (cond
    ((= args (list "-"))
      (match (readStdin! (list))
        ((err e) (do (sys/sayErr! (str "asl -: stdin: " e)) (err 2)))
        ((ok text) (ok (list (sys/stripTrailingNewlines text))))))
    ((and (= (first args) "-f") (= (listLength args) 2))
      (match (fileReadString (first (rest args)))
        ((err _) (err (batchUsage! "usage: asl -f FILE, one readable file of forms and no other argument")))
        ((ok text) (ok (list (sys/stripTrailingNewlines text))))))
    (else (ok args)))

; (:m :ref REMOTE-TARGET :do "before any local dispatch: asl --on NODE:UNIT, or a remote .asl/target.asn in the cwd workspace, sends forms, test and check to tools/remote/on.asl, which runs them in that remote worktree; with no profile file and no --on it costs a few existence checks and changes nothing")
fn ! remote! ctx: sys/Context args: (List String) runner: (fn [(List String)] -> Int64) -> (Option Int64)
  (let [(lead (first args))
        (on (= lead "--on"))
        (profile (if (or on (= lead "--local")) (ok (none)) (rt/findProfile! (resultOr (realPath ".") "."))))
        (fail (fn [(e String)] -> Int64
                (do (sys/say! (str "(:asl :status :failed :error ERR_TARGET :message " (quoteText (stringReplace e "ERR_TARGET " "")) ")")) 2)))]
    (match profile
      ((err e) (some (fail e)))
      ((ok p)
        (if (and (not on) (none? p))
          (none)
          (match (formsBody! (if on (listDrop args 2) args))
            ((err code) (some code))
            ((ok body)
              (match (rt/routeOf (if on (listAppend (listTake args 2) body) body) p)
                ((err e) (some (fail e)))
                ((ok (none)) (if (= body args) (none) (some (fail "under a remote .asl/target.asn, asl - and asl -f take forms only, and the input is already read; run asl --local - for a local script"))))
                ((ok (some r)) (some (runner (rt/onArgv ctx.root r)))))))))))

fn ! entry! ctx: sys/Context args: (List String) -> Int64
  (match (remote! ctx args (fn [(a (List String))] -> Int64 (runFile! ctx a)))
    ((some code) code)
    ((none) (localEntry! ctx (rt/localArgs args))))

fn ! localEntry! ctx: sys/Context args: (List String) -> Int64
  (let [(cmd (first args))]
    (cond
      ((= cmd "-f")
        (if (or (!= (listLength args) 2) (not (sys/isFile? (first (rest args)))))
          (batchUsage! "usage: asl -f FILE, one readable file of forms and no other argument")
          (match (fileReadString (first (rest args)))
            ((err _) (batchUsage! "usage: asl -f FILE, one readable file of forms and no other argument"))
            ((ok text) (dispatch! ctx "rpc" (list (sys/stripTrailingNewlines text)))))))
      ((= cmd "-")
        (if (!= (listLength args) 1)
          (batchUsage! "usage: asl - reads forms from stdin and takes no other argument")
          (match (readStdin! (list))
            ((err e) (do (sys/sayErr! (str "asl -: stdin: " e)) 2))
            ((ok text) (dispatch! ctx "rpc" (list (sys/stripTrailingNewlines text)))))))
      (else
        (let [(r (route! ctx args))]
          (dispatch! ctx (pairFirst r) (pairSecond r))))))

fn ! route! ctx: sys/Context args: (List String) -> (Pair String (List String))
  (let [(cmd (first args))
        (trimmed (sys/trimLeft cmd))
        (lead (if (and (or (stringStartsWith? trimmed "(") (stringStartsWith? trimmed ":")) (!= trimmed cmd)) trimmed cmd))
        (asTest (and (sys/isFile? lead) (or (= (sys/baseName ctx.argv0) "asl-eval") (stringEndsWith? lead ".asl"))))]
    (if asTest
      (pair "test" (cons lead (rest args)))
      (pair lead (rest args))))

; (:m :ref INBOX-RELEASE-PIN :do "a workspace pin or minimum release (.asl.config.asn (:release :pin ...)) is checked before every command but the version flags: a mismatch warns on stderr and the command runs, :mode refuse stops it with exit 2")
fn ! pinRefused? ctx: sys/Context args: (List String) -> Bool
  (let [(cmd (first args))]
    (if (or (= cmd "-v") (or (= cmd "--version") (= cmd "version")))
      false
      (rel/pinCheck! ctx.root (resultOr (realPath ".") "."))))

fn ! main args: (List String) -> (Result Int64 String)
  (match (sys/context!)
    ((err e) (do (sys/sayErr! (str "(:asl :status :failed :error ERR_NO_WORKSPACE :message \"" e "\")")) (ok 2)))
    ((ok ctx) (do (nc/hostEntry! ctx args) (ok (if (pinRefused? ctx args) 2 (entry! ctx args))))))
