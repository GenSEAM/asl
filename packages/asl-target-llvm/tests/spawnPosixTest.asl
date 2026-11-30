(module asl-target-llvm/tests/spawnPosixTest
  :x [runTests]
  :i [(asl-ir/types :a ty)
      (asl-ir/link :a lk)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/libc :a libc)
      (asl-target-llvm/sysRoute :a rt)
      (asl-target-llvm/tests/rcTest :a rc)])

; (:m :ref SPAWN-POSIX :do "processSpawn must start its child with posix_spawn, never fork: a forked parent pays a copy-on-write fault on every page it writes after each child starts; the child still gets stdout and stderr apart, stdin at end of file and its own process group, and a failed spawn is an err that names posix_spawn")
fn fixture -> String
  (stringJoin (list
    "(module spawnFixture :x [main] :i [])"
    ""
    "fn ! main"
    "  (match (processSpawn \"echo out; echo err >&2; cat; echo stdin-eof; test \\\"$(ps -o pgid= -p $$ | tr -d ' ')\\\" = \\\"$$\\\" && echo own-group; exit 3\")"
    "    ((err e) (println (str \"spawnErr \" e)))"
    "    ((ok h) (match (processWait h 10000)"
    "              ((err e) (println (str \"waitErr \" e)))"
    "              ((ok r) (println (str \"exit \" r.exitCode \" stdout \" (stringReplace r.stdout \"\\n\" \"|\") \" stderr \" (stringReplace r.stderr \"\\n\" \"|\")))))))"
    "") "\n")

fn ! hostTriple -> String
  (let [(k (stringReplace (rc/sh "uname -s").stdout "\n" ""))
        (m (stringReplace (rc/sh "uname -m").stdout "\n" ""))]
    (cond
      ((and (= k "Darwin") (= m "arm64")) "darwin-arm64")
      ((and (= k "Linux") (= m "x86_64")) "linux-x86_64")
      ((and (= k "Linux") (or (= m "aarch64") (= m "arm64"))) "linux-aarch64")
      (else "")))

fn diagText ds: (List ty/IrDiag) -> String
  (stringJoin (map (fn [(d ty/IrDiag)] -> String (str d.code " " d.message)) ds) "; ")

fn ! emitted facts: libc/TripleFacts -> String
  (match (lk/lowerSourceWith (fixture) (resultOr (fileReadString (lk/preludePath)) ""))
    ((err ds) (str "lower: " (diagText ds)))
    ((ok m) (match (rt/routeModule facts m)
              ((err ds) (str "route: " (diagText ds)))
              ((ok routed) (match (llvm/emitLlvmProgramFor facts routed.result "main")
                             ((err ds) (str "emit: " (diagText ds)))
                             ((ok ll) ll))))))

fn defineOf ll: String marker: String -> String
  (optionOr (listHead (filter (fn [(c String)] -> Bool (stringContains? (optionOr (listHead (stringLines c)) "") marker))
                              (stringSplit ll "\ndefine "))) "")

; (:m :ref SPAWN-POSIX :do "a triple whose table lacks the posix_spawnattr_t row must be refused while routing, with a message naming the triple, not run with a guessed size")
fn withoutAttrRow facts: libc/TripleFacts -> libc/TripleFacts
  (libc/TripleFacts :triple facts.triple :verified facts.verified :errnoAccessor facts.errnoAccessor :consts facts.consts :variadic facts.variadic
    :structs (filter (fn [(p (Pair String libc/StructFacts))] -> Bool (not (= (pairFirst p) "posix_spawnattr_t"))) facts.structs))

fn ! runTests -> Bool
  (match (libc/libcFacts (hostTriple))
    ((none) (do (assert false (str "unsupported host triple: " (hostTriple))) false))
    ((some facts)
     (let [(ll (emitted facts))
           (spawnDef (defineOf ll "processSpawn"))
           (made (rc/sh "mktemp -d"))
           (work (stringReplace made.stdout "\n" ""))
           (written (fileWrite (str work "/spawn.ll") ll))
           (lib (match (rc/runtimes!) ((ok l) l.plain) ((err e) (str "no-runtime-" e))))
           (linked (rc/sh (str "/usr/bin/clang -Wno-override-module -x ir " work "/spawn.ll -x none " lib " -lm -o " work "/spawn")))
           (plain (rc/sh (str work "/spawn")))
           (limited (rc/sh (str "ulimit -u 1; exec " work "/spawn")))
           (removed (rc/sh (str "rm -rf " work)))]
       (do (let [(refused (emitted (withoutAttrRow facts)))]
             (assert (and (stringContains? refused "posix_spawnattr_t") (stringContains? refused facts.triple)) (str "a triple without a posix_spawnattr_t row is refused naming the triple; got " refused)))
           (refute (stringEmpty? spawnDef) (str "the program defines processSpawn; emit gave: " (optionOr (stringSlice ll 0 200) ll)))
           (assert (stringContains? spawnDef "@posix_spawn(") "processSpawn starts its child through posix_spawn")
           (refute (stringContains? spawnDef "@fork(") "processSpawn never forks the parent")
           (assert (= made.exitCode 0) "mktemp -d makes a work directory")
           (assert (ok? written) "the fixture IR is written")
           (assert (= linked.exitCode 0) (str "the fixture links against the runtime; " linked.stderr))
           (assert (= plain.stdout "exit 3 stdout out|stdin-eof|own-group| stderr err|\n") (str "the child gets stdout and stderr apart, stdin at end of file, its own group and its exit code; got " plain.stdout plain.stderr))
           (assert (stringStartsWith? limited.stdout "spawnErr ") (str "a spawn the process limit refuses is an err; got " limited.stdout limited.stderr))
           (assert (stringContains? limited.stdout "posix_spawn") (str "the err names posix_spawn; got " limited.stdout))
           (assert (= removed.exitCode 0) "the work directory is removed")
           true))))
