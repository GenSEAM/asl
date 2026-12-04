(module asl-cli/tests/stageRootConfigTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a fr)])

; (:m :ref LINK-DUP-MODULE-RACE :do "the staged package's :root true config stays one file for the life of the mirror: a restage never replaces it, not even with the package's own non-root config for a moment, because in that moment a concurrent run of the same digest resolved a package name to the release root and linked it twice")
fn ! fixtureRoot! -> String
  (str "/tmp/aslStageRootConfigTest_" (stringFromInt64 (monotonicNs)))

fn ! repoRoot! -> String
  (resultOr (realPath ".") ".")

fn ! testSource -> String
  (str
    "(module stagerootcfgfixture/theTest\n"
    "  :x [runTests]\n"
    "  :i [(stagerootcfgfixture/a :a oa)])\n"
    "\n"
    "fn ! runTests -> Bool\n"
    "  (do (assert (= (oa/valueA) 7) \"a resolves\") true)\n")

fn ! runStaged! testPath: String -> fr/Done
  (fr/runOneLimited (fr/job (list (str (repoRoot!) "/bin/asl") "test" testPath) (repoRoot!) (fr/childEnv (list))) (fr/limits 900 64))

fn ! inode! path: String -> String
  (let [(d (fr/runOneLimited (fr/job (list "ls" "-i" "--" path) "/" (fr/childEnv (list))) (fr/limits 30 4)))]
    (if (= d.exit 0) (optionOr (listHead (stringSplit (stringTrim d.out) " ")) "") ""))

fn ! pin! path: String link: String -> Bool
  (let [(d (fr/runOneLimited (fr/job (list "ln" "-f" "--" path link) "/" (fr/childEnv (list))) (fr/limits 30 4)))]
    (= d.exit 0))

fn ! testRootConfigStable! -> Bool
  (let [(root (fixtureRoot!))
        (made (dirCreate root))
        (wCfg (fileWrite (str root "/.asl.config.asn") "(:asl-config :workspace \"stagerootcfgfixture\")\n"))
        (wA (fileWrite (str root "/a.asl") "(module stagerootcfgfixture/a\n  :x [valueA]\n  :i [])\n\nfn valueA -> Int64\n  7\n"))
        (wTest (fileWrite (str root "/theTest.asl") (testSource)))
        (gitInit (fr/runOneLimited (fr/job (list "git" "init" "-q") root (fr/childEnv (list))) (fr/limits 60 0)))
        (cfg (str (repoRoot!) "/.asl/cache/nativeTest/outsidePkg/" (bytesSha256 (stringToBytes (resultOr (realPath root) root))) "/stagerootcfgfixture/.asl.config.asn"))
        (testPath (str root "/theTest.asl"))
        (run1 (runStaged! testPath))
        (pinned (pin! cfg (str cfg ".probe")))
        (i1 (inode! (str cfg ".probe")))
        (text1 (resultOr (fileReadString cfg) ""))
        (run2 (runStaged! testPath))
        (i2 (inode! cfg))
        (text2 (resultOr (fileReadString cfg) ""))
        (removed (fr/runOneLimited (fr/job (list "rm" "-rf" "--" root (str cfg ".probe")) "/" (fr/childEnv (list))) (fr/limits 60 0)))]
    (do
      (assert (and (ok? made) (and (ok? wCfg) (and (ok? wA) (and (ok? wTest) (= gitInit.exit 0))))) "fixture written")
      (assert (= run1.exit 0) (str "first run passes: " run1.out))
      (assert (and pinned (not (stringEmpty? i1))) "the staged config exists and is pinned by a hard link")
      (assert (stringContains? text1 ":root true") (str "the staged config is the synthesized root one: " text1))
      (assert (= run2.exit 0) (str "second run passes: " run2.out))
      (assert (= i1 i2) (str "a restage leaves the staged root config in place: inode " i1 " then " i2))
      (assert (= text1 text2) "the staged root config is unchanged by a restage")
      (assert (= removed.exit 0) "fixture directory is removed")
      true))

fn ! runTests -> Bool
  (testRootConfigStable!)
