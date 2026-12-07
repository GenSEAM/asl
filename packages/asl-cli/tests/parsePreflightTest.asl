(module asl-cli/tests/parsePreflightTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a fr) (asl/packages/asl-cli/src/nativeRefresh :a nr) (asl/packages/asl-cli/src/system :a sys)])

; (:m :do "a scratch git tree holds a clean module, a test and then one module the test does not import with an extra closing paren. The changed-source scan names exactly that file at line:col with its indentFix hint, a clean tree and a broken file under corpus/invalid give no row; refreshKeyed! on that tree for a test argv exits 2 and never calls the builder; the forms pin path with a broken tree starts no rebuild while the same call on a clean tree starts one; and asl test run from the scratch tree exits non-zero with the preflight rows although the test passes on its own. Children go through fleet/run with a timeout, the scratch tree is removed at the end")
fn ! sh! cmd: String cwd: String secs: Int64 -> fr/Done
  (fr/runOneLimited (fr/job (list "/bin/sh" "-c" cmd) cwd (list (str "PATH=" (optionOr (envGet "PATH") "/usr/bin:/bin")) (str "HOME=" (optionOr (envGet "HOME") "/tmp")))) (fr/limits secs 400))

fn briefText -> String
  "(module t/ppBrief :x [f] :i [])\n\nfn f -> Int64\n  1\n"

fn testText -> String
  "(module t/ppTest :x [runTests] :i [])\n\nfn one -> Int64\n  1\n\nfn ! runTests -> Bool\n  (do (assert (= (+ (one) 1) 2) \"two\") true)\n"

fn brokenText -> String
  "(module t/ppBad :x [g] :i [])\n\nfn g x: Int64 -> Int64\n  (+ x 1))\n"

fn ! rowsAbout rows: (List String) name: String -> Int64
  (listLength (filter (fn [(r String)] -> Bool (stringContains? r name)) rows))

fn ! runTests -> Bool
  (let [(here (resultOr (realPath ".") "."))
        (scratch (str (resultOr (realPath (optionOr (envGet "TMPDIR") "/tmp")) "/tmp") "/parsePreflight-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (nowNs))))
        (cache (str scratch "-cache"))
        (buildLog (str scratch "-build.log"))
        (startLog (str scratch "-start.log"))
        (made (sh! (str "mkdir -p '" scratch "' && cd '" scratch "' && git init -q . && git config user.email t@t && git config user.name t && printf '(:aslConfig :workspace \"pp\" :root true)\\n' > .asl.config.asn") here 60))
        (_ (fileWrite (str scratch "/brief.asl") (briefText)))
        (_ (fileWrite (str scratch "/t.asl") (testText)))
        (committed (sh! "git add -A && git commit -qm init" scratch 60))
        (clean (nr/parsePreflightWith! scratch false))
        (_ (fileWrite (str scratch "/bad.asl") (brokenText)))
        (_ (dirCreate (str scratch "/corpus")))
        (_ (dirCreate (str scratch "/corpus/invalid")))
        (_ (fileWrite (str scratch "/corpus/invalid/onPurpose.asl") (brokenText)))
        (_ (dirCreate (str scratch "/fixtures")))
        (_ (fileWrite (str scratch "/fixtures/f.asl") (brokenText)))
        (_ (dirCreate (str scratch "/conform")))
        (_ (fileWrite (str scratch "/conform/c.asl") (brokenText)))
        (rows (nr/parsePreflightWith! scratch false))
        (refreshRc (nr/refreshKeyed! scratch cache (list "test" "t.asl") (fn [(r String) (c String)] -> (Pair String String) (pair "" "")) (fn [(r String) (c String)] -> Int64 (do (fileAppend buildLog "build\n") 0))))
        (noBuild (nr/pinFallbackWith! scratch cache (list "(:read :file \"brief.asl\")") true (fn [(c String)] -> String (do (fileAppend startLog "start\n") ""))))
        (startedAfterBad (fileExists? startLog))
        (cli (sh! (str "env -u ASL_ROOT -u ASL_PRELUDE nice -n 10 \"" here "/bin/asl\" test t.asl") scratch 300))
        (_ (pathRemove (str scratch "/bad.asl")))
        (_ (pathRemove (str scratch "/corpus/invalid/onPurpose.asl")))
        (_ (pathRemove (str scratch "/fixtures/f.asl")))
        (_ (pathRemove (str scratch "/conform/c.asl")))
        (_ (fileWrite (str scratch "/brief.asl") (str (briefText) ")\n")))
        (modified (nr/parsePreflightWith! scratch false))
        (_ (fileWrite (str scratch "/brief.asl") (briefText)))
        (restored (nr/parsePreflightWith! scratch false))
        (control (nr/pinFallbackWith! scratch cache (list "(:read :file \"brief.asl\")") false (fn [(c String)] -> String (do (fileAppend startLog "start\n") ""))))
        (startedWhenClean (fileExists? startLog))
        (noGit (str scratch "-nogit"))
        (_ (dirCreate noGit))
        (_ (fileWrite (str noGit "/.asl.config.asn") "(:aslConfig :workspace \"ppng\" :root true)\n"))
        (_ (fileWrite (str noGit "/t.asl") (testText)))
        (outside (sh! (str "env -u ASL_ROOT -u ASL_PRELUDE nice -n 10 \"" here "/bin/asl\" test t.asl") noGit 1200))
        (hangStart (monotonicNs))
        (hung (sys/captureBounded! (list "/bin/sh" "-c" "exec sleep 30") (none) 400))
        (hangMs (/ (- (monotonicNs) hangStart) 1000000))
        (fast (sys/captureBounded! (list "/bin/sh" "-c" "echo hi") (none) 20000))
        (_ (sh! (str "rm -rf '" scratch "' '" cache "' '" buildLog "' '" startLog "' '" noGit "'") here 60))]
    (do (assert (and (= made.exit 0) (= committed.exit 0)) (str "the scratch git tree is made: " made.out committed.out))
        (assert (listEmpty? clean) (str "a clean tree has no preflight row: " (stringJoin clean " | ")))
        (assert (stringStartsWith? (optionOr (listHead rows) "") "bad.asl:4:") (str "the broken file the test does not import is named at its line: " (stringJoin rows " | ")))
        (assert (listAny? (fn [(r String)] -> Bool (stringStartsWith? r "(:indentFix :file \"bad.asl\"")) rows) (str "the indentFix hint follows: " (stringJoin rows " | ")))
        (assert (= (rowsAbout rows "onPurpose") 0) "a file under corpus/invalid is broken on purpose and is not scanned")
        (assert (= (rowsAbout rows "brief.asl") 0) "the untouched file has no row")
        (assert (stringContains? (stringJoin rows " | ") ":fix \"(:fix :file \\\"bad.asl\\\" :by :indent") (str "the stage command names the shown path, not the one read: " (stringJoin rows " | ")))
        (assert (= (rowsAbout rows "fixtures/f.asl") 0) "a file under fixtures is exempt by the shared negative list")
        (assert (> (rowsAbout rows "conform/c.asl") 0) (str "a conform directory is not a negative path: its broken file is named: " (stringJoin rows " | ")))
        (assert (and (stringContains? outside.out "assertion") (<= (- (listLength (stringSplit outside.out "(:parsePreflight :status :skipped")) 1) 1)) (str "outside a git tree the command runs and the skipped row is never repeated: " (optionOr (stringSlice outside.out 0 600) "")))
        (assert (and (err? hung) (< hangMs 10000)) (str "a git that does not answer is killed at its limit, not waited for: " (stringFromInt64 hangMs) " ms"))
        (assert (match fast ((ok c) (and (= c.exitCode 0) (= (stringTrim c.stdout) "hi"))) ((err _) false)) "a bounded capture inside its limit returns the output")
        (assert (and (= refreshRc 2) (not (fileExists? buildLog))) (str "refresh of a test argv on a broken tree exits 2 and builds nothing: rc " (stringFromInt64 refreshRc)))
        (assert (and (= noBuild 0) (not startedAfterBad)) "the pin path on a broken tree serves the old CLI and starts no rebuild")
        (assert (and (not (= cli.exit 0)) (stringContains? cli.out "bad.asl:4:") (stringContains? cli.out "(:indentFix :file \"bad.asl\"") (stringContains? cli.out "ERR_PARSE_PREFLIGHT")) (str "asl test fails on the unimported broken file with its place and hint: exit " (stringFromInt64 cli.exit) " " (optionOr (stringSlice cli.out 0 600) "")))
        (assert (stringStartsWith? (optionOr (listHead modified) "") "brief.asl:5:") (str "a tracked file changed to a stray paren is named: " (stringJoin modified " | ")))
        (assert (listEmpty? restored) "the repaired tree is clean again")
        (assert (and (= control 0) startedWhenClean) "the same pin call on a clean tree starts the rebuild")
        (assert (not (fileExists? scratch)) "the scratch tree is removed")
        (println (str "(:preflight :cliMs " (stringFromInt64 cli.ms) ")"))
        true))
