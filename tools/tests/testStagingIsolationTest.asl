(module tools/tests/testStagingIsolationTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a fr)])

; (:m :do "two foreign workspaces whose modules share one name but differ in content, staged and run together from this checkout, each pass on their own content; a module deleted between two runs of one workspace no longer links; a staged suite reads a relative fixture")
fn ! fixtureRoot! tag: String -> String
  (str "/tmp/aslTestStagingIsolation" tag "_" (stringFromInt64 (monotonicNs)))

fn ! repoRoot! -> String
  (resultOr (realPath ".") ".")

fn moduleShared ws: String value: String -> String
  (str "(module " ws "/shared\n  :x [value]\n  :i [(asl-json/json :a j)])\n\nfn value -> Int64\n  " value "\n")

fn moduleExtra ws: String -> String
  (str "(module " ws "/extra\n  :x [extra]\n  :i [])\n\nfn extra -> Int64\n  1\n")

fn testSource ws: String value: String useExtra: Bool -> String
  (str "(module " ws "/theTest\n  :x [runTests]\n  :i [(" ws "/shared :a s)" (if useExtra (str " (" ws "/extra :a e)") "") "])\n\n"
       "fn ! runTests -> Bool\n  (do (assert (= (s/value) " value ") \"own content\")\n"
       "      (assert (= (resultOr (fileSize \"data/rows.bin\") 0) 4096) \"relative fixture readable\")\n"
       (if useExtra "      (assert (= (e/extra) 1) \"extra\")\n" "")
       "      true)\n")

fn ! writeWs! root: String ws: String value: String useExtra: Bool -> Bool
  (let [(made (dirCreate root))
        (dd (dirCreate (str root "/data")))
        (a (fileWrite (str root "/.asl.config.asn") (str "(:asl-config :workspace \"" ws "\"\n  :testData (\"data/rows.bin\"))\n")))
        (b (fileWrite (str root "/shared.asl") (moduleShared ws value)))
        (c (fileWrite (str root "/extra.asl") (moduleExtra ws)))
        (d (fileWrite (str root "/data/rows.bin") (stringRepeat "r" 4096)))
        (e (fileWrite (str root "/.gitignore") "data/\n"))
        (f (fileWrite (str root "/theTest.asl") (testSource ws value useExtra)))
        (g (fr/runOneLimited (fr/job (list "git" "init" "-q") root (fr/childEnv (list))) (fr/limits 60 0)))]
    (and (ok? made) (and (ok? a) (and (ok? b) (and (ok? c) (and (ok? d) (and (ok? f) (= g.exit 0))))))))

fn ! aslTest! testPath: String -> fr/Job
  (fr/job (list (str (repoRoot!) "/bin/asl") "test" testPath) (repoRoot!) (fr/childEnv (list)))

fn ! rmTree! root: String -> Bool
  (let [(d (fr/runOneLimited (fr/job (list "rm" "-rf" "--" root) "/" (fr/childEnv (list))) (fr/limits 60 0)))] (= d.exit 0))

fn ! twoWorkspacesTogether! -> Bool
  (let [(rA (fixtureRoot! "A"))
        (rB (fixtureRoot! "B"))
        (okA (writeWs! rA "isoa" "11" false))
        (okB (writeWs! rB "isob" "22" false))
        (both (fr/runPoolLimited (list (aslTest! (str rA "/theTest.asl")) (aslTest! (str rB "/theTest.asl"))) 2 (fr/limits 900 64)))
        (cA (rmTree! rA))
        (cB (rmTree! rB))]
    (do
      (assert (and okA okB) "fixtures written")
      (assert (listAll? (fn [(d fr/Done)] -> Bool (= d.exit 0)) both) (str "both workspaces pass together with their own content and relative fixtures: " (stringJoin (map (fn [(d fr/Done)] -> String (str d.exit " " d.out)) both) " | ")))
      (assert (and cA cB) "fixtures removed")
      true))

fn ! staleModule! -> Bool
  (let [(root (fixtureRoot! "S"))
        (okW (writeWs! root "isos" "33" true))
        (run1 (fr/runOneLimited (aslTest! (str root "/theTest.asl")) (fr/limits 900 64)))
        (rm (pathRemove (str root "/extra.asl")))
        (w2 (fileWrite (str root "/theTest.asl") (testSource "isos" "33" false)))
        (stage (str (repoRoot!) "/.asl/cache/nativeTest/outsidePkg/" (bytesSha256 (stringToBytes (resultOr (realPath root) root)))))
        (run2 (fr/runOneLimited (aslTest! (str root "/theTest.asl")) (fr/limits 900 64)))
        (staleFiles (fr/runOneLimited (fr/job (list "find" stage "-name" "extra.asl") "/" (fr/childEnv (list))) (fr/limits 60 4)))
        (c (rmTree! root))]
    (do
      (assert okW "fixture written")
      (assert (= run1.exit 0) (str "first run passes: " run1.out))
      (assert (and (ok? rm) (ok? w2)) "module deleted")
      (assert (= run2.exit 0) (str "second run passes: " run2.out))
      (assert (stringEmpty? (stringTrim staleFiles.out)) (str "the deleted module is gone from staging: " staleFiles.out))
      (assert c "fixture removed")
      true))

fn ! runTests -> Bool
  (and (twoWorkspacesTogether!) (staleModule!))
