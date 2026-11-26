(module asl-target-js/node
  :x [NodeBuild buildNode! runNode! nodeOnPath! nodeVersion! tsMode runnerText packageJsonText]
  :i [(asl-ir/link :a lk) (asl-ir/types :a ty) (asl-target-js/emit :a em) (asl-target-js/foreign :a fj) (asl-tools/fleet/run :a run)])

; (:m :ref VS-JS-EXTERN :do "the run path of an ASL program that imports JS: an out dir holding the module, a package.json of type module and a runner that awaits main, with node_modules linked to the project's so bare npm names resolve the way they do inside the project")
(schema NodeBuild
  (:f dir String)
  (:f runner String)
  (:f project String)
  (:f usesTs Bool))

fn runnerText -> String
  (stringJoin
    ["import * as m from './main.mjs';"
     "m.setOutput((s) => process.stdout.write(s));"
     "try { const r = await m.main(); process.exitCode = Number(r ?? 0); }"
     "catch (e) { if (e instanceof m.AslTrap) { process.stderr.write(e.message + '\\n'); process.exitCode = 1; } else throw e; }"
     ""]
    "\n")

fn packageJsonText -> String
  "{\n  \"type\": \"module\",\n  \"private\": true\n}\n"

fn ! isDir? p: String -> Bool
  (match (fileStat p) ((ok st) st.isDir) ((err _) false))

fn ! dirsUp! dir: String -> (Result Unit String)
  (fold (fn [(acc (Result Unit String)) (p String)] -> (Result Unit String)
          (cond ((err? acc) acc) ((isDir? p) acc) (else (dirCreate p))))
        (ok ())
        (map (fn [(n Int64)] -> String (str "/" (stringJoin (listTake (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit dir "/")) n) "/")))
             (range 1 (+ 1 (listLength (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit dir "/")))))))

fn tsModule? spec: String -> Bool
  (or (stringEndsWith? spec ".ts") (or (stringEndsWith? spec ".mts") (stringEndsWith? spec ".cts")))

fn ! linkModules! project: String dir: String -> (Result Unit String)
  (let [(target (str project "/node_modules")) (link (str dir "/node_modules"))]
    (cond
      ((= project dir) (ok ()))
      ((not (isDir? target)) (ok ()))
      ((ok? (fileLstat link)) (ok ()))
      (else (pathSymlink target link))))

fn ! buildNode! entry: String projectDir: String outDir: String -> (Result NodeBuild String)
  (match (realPath projectDir)
    ((err e) (err (str "ERR_NODE_PROJECT: " projectDir ": " e)))
    ((ok project)
      (match (lk/linkEntry! entry)
        ((err ds) (err (stringJoin (map (fn [(d ty/IrDiag)] -> String (str d.code ": " d.message)) ds) "\n")))
        ((ok m)
          (match (em/emitJsModuleFor m project)
            ((err ds) (err (stringJoin (map (fn [(d ty/IrDiag)] -> String (str d.code ": " d.message)) ds) "\n")))
            ((ok js)
              (let [(usesTs (match (fj/stubsOf m) ((ok ss) (listAny? (fn [(s fj/JsStub)] -> Bool (tsModule? s.module)) ss)) ((err _) false)))
                    (steps (list (dirsUp! outDir)
                                 (fileWrite (str outDir "/main.mjs") js)
                                 (fileWrite (str outDir "/package.json") (packageJsonText))
                                 (fileWrite (str outDir "/run.mjs") (runnerText))
                                 (linkModules! project outDir)))
                    (bad (listFind err? steps))]
                (match bad
                  ((some (err e)) (err (str "ERR_NODE_OUT: " outDir ": " e)))
                  (_ (ok (NodeBuild :dir outDir :runner (str outDir "/run.mjs") :project project :usesTs usesTs)))))))))))

fn ! nodeOnPath! -> (Option String)
  (let [(d (run/runOneLimited (run/job (list "/bin/sh" "-c" "command -v node") "/" (run/childEnv (list))) (run/limits 10 4)))
        (path (stringTrim d.out))]
    (if (and (= d.exit 0) (stringStartsWith? path "/")) (some path) (none)))

fn ! nodeVersion! nodeBin: String -> (Option (Pair Int64 Int64))
  (let [(o (run/runGuarded (list nodeBin "--version") "/" (run/childEnv (list)) (run/limits 10 4)))
        (parts (stringSplit (stringReplace (stringTrim o.stdout) "v" "") "."))]
    (if (!= o.exitCode 0) (none)
      (match (pair (stringToInt64 (optionOr (listGet parts 0) "")) (stringToInt64 (optionOr (listGet parts 1) "")))
        ((pair (some a) (some b)) (some (pair a b)))
        (_ (none)))))

; (:m :ref VS-JS-EXTERN :do "node strips TypeScript types by default from 22.18 and 23.6, behind --experimental-strip-types from 22.6; an older node cannot run a .ts import and is refused by name rather than failing on syntax")
fn tsMode major: Int64 minor: Int64 -> String
  (cond
    ((or (> major 23) (or (and (= major 23) (>= minor 6)) (and (= major 22) (>= minor 18)))) "default")
    ((or (= major 23) (and (= major 22) (>= minor 6))) "flag")
    (else "absent"))

fn ! runNode! nodeBin: String b: NodeBuild timeoutS: Int64 -> run/ProcOut
  (let [(mode (if b.usesTs (match (nodeVersion! nodeBin) ((some v) (tsMode (pairFirst v) (pairSecond v))) ((none) "absent")) "default"))]
    (if (= mode "absent")
      (run/ProcOut :exitCode 2 :stdout "" :stderr (str "ERR_NODE_TS: " nodeBin " cannot strip TypeScript types; a .ts import needs node 22.6 or later\n"))
      (run/runGuarded (listAppend (cons nodeBin (if (= mode "flag") (list "--experimental-strip-types") (list))) (list b.runner))
                      b.dir (run/childEnv (list)) (run/limits timeoutS 8))))
