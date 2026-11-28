(module asl-cli/releaseTreeCliTest :x [runTests] :i [(asl-tools/fleet/run :a run)])

; (:m :ref FORMS-PINNED-CLI :do "a release install under .../.asl/releases/ with a foreign HOME runs its shipped CLI: no rebuildRefused, no lock wait, no builder call even when a dep is newer than the head; without a head it fails loud with ERR_NATIVE_ABSENT; every call is hard-bounded")
fn suiteWallS -> Int64
  300

fn ! put! path: String text: String -> Bool
  (ok? (fileWrite path text))

fn ! exe! path: String text: String -> Bool
  (and (put! path text) (ok? (fileChmod path 493)))

fn ! slurp path: String -> String
  (resultOr (fileReadString path) "")

fn ! call! r: String home: String args: (List String) -> run/Done
  (run/runOneLimited
    (run/job (cons (str r "/bin/asl") args) r
      (cons (str "HOME=" home)
        (filter (fn [(row String)] -> Bool (not (or (stringStartsWith? row "HOME=") (or (stringStartsWith? row "ASL_NATIVE_CLI_CACHE=") (or (stringStartsWith? row "ASL_ROOT=") (stringStartsWith? row "ASL_PRELUDE=")))))) (run/childEnv (list)))))
    (run/limits 40 16))

fn ! runTests -> Bool
  (let [(root (resultOr (realPath ".") "."))
        (base0 (str (optionOr (envGet "TMPDIR") "/tmp") "/releaseTree-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (nowNs))))
        (made0 (ok? (dirCreate base0)))
        (base (resultOr (realPath base0) base0))
        (owner (str base "/owner"))
        (foreign (str base "/foreign"))
        (r (str owner "/.asl/releases/v9"))
        (cache (str owner "/.asl/run/nativeCli"))
        (made (listAll? (fn [(d String)] -> Bool (ok? (dirCreate d)))
                (list foreign (str owner "/.asl") (str owner "/.asl/releases") r (str r "/bin") (str r "/asl") (str r "/asl/host") (str r "/asl/host/out") (str r "/asl/host/out/aslNativeBuild-fresh") (str r "/src")
                      (str owner "/.asl/run") cache (str cache "/cli-v9"))))
        (head (str cache "/head" (stringReplace r "/" "_")))
        (wrote (and (exe! (str r "/bin/asl") (slurp (str root "/bin/asl")))
                    (put! (str r "/.asl.config.asn") "(:workspace :nativeCli (\n  :formsPin true\n))\n")
                    (exe! (str cache "/cli-v9/bin") "#!/bin/sh\necho \"served release $*\"\n")
                    (put! (str cache "/cli-v9/deps") "src/in.asl\n")
                    (put! head (str cache "/cli-v9\n"))
                    (exe! (str r "/asl/host/out/aslNativeBuild") (str "#!/bin/sh\necho \"$*\" >> '" base "/builder.log'\nexit 2\n"))
                    (exe! (str r "/asl/host/build.sh") (str "echo build >> '" base "/builder.log'\nexit 0\n"))
                    (put! (str r "/asl/host/out/aslNativeBuild-fresh/deps") "src/in.asl\n")))
        (_ (sleepMs 1100))
        (newer (put! (str r "/src/in.asl") "newer than the head\n"))
        (checked (call! r foreign (list "check" "x.asl")))
        (tested (call! r foreign (list "test" "x.asl")))
        (forms (call! r foreign (list "(:read :file \"x\")")))
        (builderLog (slurp (str base "/builder.log")))
        (headGone (ok? (pathRemove head)))
        (absent (call! r foreign (list "check" "x.asl")))
        (builderLog2 (slurp (str base "/builder.log")))
        (cleaned (ok? (pathRemove base)))]
    (do (assert (and made0 made wrote newer) "the release-layout fixture was made")
        (assert (and (= checked.exit 0) (stringContains? checked.out "served release check x.asl") (not (stringContains? checked.out "rebuildRefused"))) (str "check in a release tree with a foreign HOME runs the shipped CLI: " checked.out))
        (assert (and (= tested.exit 0) (stringContains? tested.out "served release test x.asl")) (str "test does the same: " tested.out))
        (assert (and (= forms.exit 0) (stringContains? forms.out "served release")) (str "forms do the same: " forms.out))
        (assert (stringEmpty? builderLog) (str "no builder or build script ran for a release tree even with a dep newer than the head: " builderLog))
        (assert (and headGone (!= absent.exit 0) (stringContains? absent.out "ERR_NATIVE_ABSENT")) (str "a release tree without a head fails loud: " absent.out))
        (assert (stringEmpty? builderLog2) (str "and still never rebuilds: " builderLog2))
        (assert cleaned "the fixture was removed")
        true))
