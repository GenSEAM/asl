(module asl-cli/nativeRefreshWaitTest :x [runTests] :i [(asl-tools/fleet/run :a run) (asl/packages/asl-cli/src/nativeCli :a nc)])

; (:m :ref AGENTEFF-03 :do "each case removes its scratch root before its first assert, so a red run leaves at most one empty directory")
; (:m :ref AGENTEFF-03 :do "part one asserts the ASL read class (readOnly?, the write family only while no toolchain root moved), which aslNativeBuild refresh and the CLI gate use to pin a stale head; part two runs each launcher (bin/asl, asl/bin/asl) copied into a scratch root with a fake builder and two fake CLIs and asserts the launcher itself classifies nothing (FOREIGN-GROWTH-MAIN)")
fn ! put! path: String text: String -> Bool
  (ok? (fileWrite path text))

fn ! exe! path: String text: String -> Bool
  (and (put! path text) (ok? (fileChmod path 493)))

fn ! slurp path: String -> String
  (resultOr (fileReadString path) "")

fn ! more! path: String -> Bool
  (do (sleepMs 1100) (ok? (fileAppend path "x\n")))

fn headOf cache: String r: String -> String
  (str cache "/head" (stringReplace r "/" "_"))

; (:m :ref FOREIGN-GROWTH-MAIN :do "the fake builder logs every call and, for a foreground refresh or --if-cold, points the head at the new CLI the way a real rebuild does")
fn builderText r: String cache: String -> String
  (str "#!/bin/sh\necho \"$*\" >> '" r "/builder.log'\n[ \"$1\" != guard ] || exit 0\n"
       "printf '%s\\n' '" cache "/cli-new' > '" (headOf cache r) ".part' && mv -f '" (headOf cache r) ".part' '" (headOf cache r) "'\n")

; (:m :ref AGENTEFF-03 :do "asl/bin/asl bounds its whole rebuild by ASL_NATIVE_BUILD_WAIT and the background rebuild inherits the row of the read that started it: reads get 120 s, the argvs that must wait get 1 s so they give up behind the blocked rebuild")
fn ! envFor cache: String waitS: String -> (List String)
  (listAppend (list (str "ASL_NATIVE_CLI_CACHE=" cache) (str "ASL_NATIVE_BUILD_WAIT=" waitS))
    (filter (fn [(row String)] -> Bool (not (or (stringStartsWith? row "ASL_NATIVE_BUILD_WAIT=") (or (stringStartsWith? row "ASL_NATIVE_CLI_CACHE=") (or (stringStartsWith? row "ASL_ROOT=") (stringStartsWith? row "ASL_PRELUDE="))))))
            (run/childEnv (list))))

fn ! call! r: String launcher: String cache: String args: (List String) -> run/Done
  (run/runOneLimited (run/job (cons (str r "/" launcher) args) r (envFor cache "120")) (run/limits 60 16))

fn served? d: run/Done which: String -> Bool
  (and (= d.exit 0) (stringContains? d.out (str "served " which " ")))

fn readArgs -> (List String)
  (list "(:read :file \"a.asl\" :symbol main)" "(:query :text \"x\" :in \"asl\")" "(:observe :dim status)" "(:tree :path \".\" :depth 1)" "(:help :op read)" "(:tools)"
        "(:intel :outline :file \"a.asl\")" "(:intel :op outline :file \"a.asl\")" "(:mem :op list)" "(:mem :op get :file \"plan.asn\" :id A-1)" "(:mem :op query :text \"x\")"
        "(:read :file \"a.asl\") (:tree)")

fn waitArgs -> (List (List String))
  (list (list "test" "x.asl") (list "check" "x.asl") (list "audit" "gates") (list "--fresh" "(:tree)") (list "(:read :file \"a.asl\") (:run :cmd \"x\")")
        (list "(:read :file \"a.asl\" :gates (\"x\"))") (list "(:mem :op put :row \"(:u)\")") (list "(:mem :op get :id A :op put)") (list "(:intel :op sweep)") (list "(:test :file \"x.asl\")")
        (list "(:tree)" "check"))

fn ! shapes -> Bool
  (do (assert (listAll? (fn [(a String)] -> Bool (nc/readOnly? (list a))) (readArgs)) "every sample read argv is read class in ASL")
      (assert (and (nc/readOnly? (list "help")) (nc/readOnly? (list "--version")) (nc/readOnly? (list "intel" "outline" "a.asl"))) "the bare help, version and intel outline verbs are read class")
      (assert (not (listAny? (fn [(c (List String))] -> Bool (nc/readOnly? c)) (waitArgs))) "no test, check, audit, fresh, foreign-form or foreign-key argv is read class in ASL")
      (assert (not (nc/readOnly? (list "(:edit :file \"a\" :old \"b\" :new \"c\")"))) "an edit is not read class")
      (assert (nc/formsOnly? (list "(:edit :file \"a\" :old \"b\" :new \"c\") (:flush)")) "an edit stays in the forms family")
      (assert (not (nc/readOnly? (list "version" "x"))) "a verb with a trailing argument is not read class")
      (assert (not (nc/readOnly? (list))) "an empty argv is not read class")
      (assert (nc/readOnly? (list "(:mem :op get :id A) (:mem :op get :id B)")) "two forms each carry their own :op")
      true)

fn ! toolchain base: String -> Bool
  (let [(root (str base "/tc/root"))
        (dir (str base "/tc/cli"))
        (made (listAll? (fn [(d String)] -> Bool (ok? (dirCreate d)))
                (list (str base "/tc") root dir (str root "/asl") (str root "/asl/packages") (str root "/asl/packages/asl-parser") (str root "/asl/packages/asl-parser/src")
                      (str root "/asl/packages/asl-html") (str root "/asl/packages/asl-html/src")
                      (str dir "/src") (str dir "/src/asl") (str dir "/src/asl/packages") (str dir "/src/asl/packages/asl-parser") (str dir "/src/asl/packages/asl-parser/src")
                      (str dir "/src/asl/packages/asl-html") (str dir "/src/asl/packages/asl-html/src"))))
        (p "asl/packages/asl-parser/src/p.asl")
        (h "asl/packages/asl-html/src/h.asl")
        (wrote (and (put! (str root "/" p) "a\n") (put! (str dir "/src/" p) "a\n") (put! (str root "/" h) "a\n") (put! (str dir "/src/" h) "a\n") (put! (str dir "/deps") (str p "\n" h "\n"))))
        (same (nc/toolchainMoved? root dir))
        (outside (and (put! (str root "/" h) "b\n") (nc/toolchainMoved? root dir)))
        (inside (and (put! (str root "/" p) "b\n") (nc/toolchainMoved? root dir)))
        (noDeps (and (ok? (pathRemove (str dir "/deps"))) (nc/toolchainMoved? root dir)))
        (cleaned (pathRemove (str base "/tc")))]
    (do (assert (and made wrote) "the toolchain fixture was made")
        (assert (not same) "unchanged sources: no toolchain root moved")
        (assert (not outside) "a moved source outside the toolchain roots does not count")
        (assert inside "a moved parser source counts, so the write family waits")
        (assert noDeps "a missing deps list counts as moved")
        (assert (ok? cleaned) "the toolchain fixture was removed")
        true))

; (:m :ref FOREIGN-GROWTH-MAIN :do "the launchers classify no argv (READ-DURING-BUILDER-EDIT): on a suspect head a read-class form goes to the builder like any other argv and is served by the CLI it leaves, so a stale binary never answers its own freshness; bin/asl hands a leading --fresh on to refresh after --")
fn ! launcherCase root: String base: String launcher: String -> Bool
  (let [(r0 (str base "/" (stringReplace launcher "/" "-")))
        (made0 (ok? (dirCreate r0)))
        (r (resultOr (realPath r0) r0))
        (cache (str r "/cache"))
        (head (headOf cache r))
        (made (listAll? (fn [(d String)] -> Bool (ok? (dirCreate d)))
                (list (str r "/bin") (str r "/asl") (str r "/asl/bin") (str r "/asl/host") (str r "/asl/host/out") (str r "/asl/host/out/aslNativeBuild-fresh")
                      (str r "/src") (str r "/tests") cache (str cache "/cli-old") (str cache "/cli-new"))))
        (wrote (and (exe! (str r "/" launcher) (slurp (str root "/" launcher)))
                    (put! (str r "/.asl.config.asn") "(:workspace :nativeCli (\n  :formsPin true\n))\n")
                    (put! (str r "/src/in.asl") "a\n") (put! (str r "/tests/out.asl") "a\n")
                    (exe! (str cache "/cli-old/bin") "#!/bin/sh\necho \"served old $*\"\n") (put! (str cache "/cli-old/deps") "src/in.asl\n")
                    (exe! (str cache "/cli-new/bin") "#!/bin/sh\necho \"served new $*\"\n") (put! (str cache "/cli-new/deps") "src/in.asl\n")
                    (put! (str r "/asl/host/out/aslNativeBuild-fresh/deps") "src/in.asl\n")
                    (exe! (str r "/asl/host/out/aslNativeBuild") (builderText r cache))
                    (exe! (str r "/asl/host/build.sh") "exit 0\n")
                    (put! head (str cache "/cli-old\n"))))
        (aged (ok? (fileUtime (str r "/src/in.asl") (- (nowNs) 10000000000))))
        (movedOut (more! (str r "/tests/out.asl")))
        (outside (call! r launcher cache (list "(:read :file \"x\")")))
        (logOutside (slurp (str r "/builder.log")))
        (movedIn (ok? (fileAppend (str r "/src/in.asl") "x\n")))
        (read (call! r launcher cache (list "(:read :file \"a.asl\" :symbol main)")))
        (logRead (slurp (str r "/builder.log")))
        (reset (and (put! head (str cache "/cli-old\n")) (more! (str r "/src/in.asl")) (ok? (pathRemove (str r "/builder.log")))))
        (fresh (call! r launcher cache (list "--fresh" "(:tree)")))
        (logFresh (slurp (str r "/builder.log")))
        (cleaned (pathRemove r0))
        (tag (str launcher ": "))
        (asked (if (= launcher "bin/asl") (str "refresh " r " " cache " -- (:read :file \"a.asl\" :symbol main)") "--if-cold"))
        (askedFresh (if (= launcher "bin/asl") (str "refresh " r " " cache " -- --fresh (:tree)") "--if-cold"))]
    (do (assert (and made0 made wrote) (str tag "the scratch root, its fake CLIs and its fake builder were made"))
        (assert (and movedOut aged (= (stringTrim outside.out) "served old (:read :file \"x\")") (= outside.exit 0)) (str tag "an edit outside the deps list serves with no notice: " outside.out))
        (assert (stringEmpty? logOutside) (str tag "an edit outside the deps list calls no builder: " logOutside))
        (assert movedIn (str tag "a source the CLI was built from moved"))
        (assert (stringContains? logRead asked) (str tag "a read-class form on a suspect head goes to the builder, the launcher does not classify it: " logRead))
        (assert (and (= read.exit 0) (served? read "new") (not (stringContains? read.out ":cli :pinned"))) (str tag "and is served by the CLI the builder left, with no launcher notice: " read.out))
        (assert (and reset (stringContains? logFresh askedFresh)) (str tag "a leading --fresh reaches the builder: " logFresh))
        (assert (served? fresh "new") (str tag "and the CLI gets the argv after the builder ran: " fresh.out))
        (assert (and (ok? cleaned) (not (fileExists? r0))) (str tag "the scratch root was removed"))
        true))

fn ! runTests -> Bool
  (let [(root (resultOr (realPath ".") "."))
        (base (str root "/.asl/cache/nativeRefreshWait/" (stringFromInt64 (procSelf))))
        (made (and (ok? (dirCreate (str root "/.asl/cache/nativeRefreshWait"))) (ok? (dirCreate base))))
        (ok1 (shapes))
        (ok2 (toolchain base))
        (ok3 (launcherCase root base "bin/asl"))
        (ok4 (launcherCase root base "asl/bin/asl"))
        (cleaned (pathRemove base))]
    (do (assert made "the scratch dir was made")
        (assert (and (ok? cleaned) (not (fileExists? base))) "the scratch dir was removed")
        (and ok1 ok2 ok3 ok4)))
