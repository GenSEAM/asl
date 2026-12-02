(module ws/asl/tools/observe/tests/coverageSuiteTest
  :x [runTests]
  :i [(ws/asl/tools/observe/common :a c)
      (ws/asl/tools/observe/observe :a o)])

fn libText -> String
  "(module ws/fx/lib\n  :x [alpha beta gamma]\n  :i [])\n\nfn alpha -> Int64\n  1\n\nfn beta -> Int64\n  2\n\nfn gamma -> Int64\n  3\n\nfn hidden -> Int64\n  4\n"

fn aText -> String
  "(module ws/tests/aTest\n  :x [runTests]\n  :i [(ws/fx/lib :a l)])\n\nfn runTests -> Bool\n  (do (assert (= (l/alpha) 1) \"a\") (assert (= (+ (l/beta) (l/hidden)) 6) \"b\") true)\n"

fn bText -> String
  "(module ws/tests/bTest\n  :x [runTests]\n  :i [(ws/fx/lib :a l)])\n\nfn runTests -> Bool\n  (do (assert (= (+ (l/beta) (l/gamma)) 5) \"c\") true)\n"

fn ! setup! root: String -> Bool
  (let [(d1 (dirCreate root))
        (d2 (dirCreate (str root "/fx")))
        (d3 (dirCreate (str root "/tests")))]
    (and (ok? (fileWrite (str root "/fx/lib.asl") (libText)))
         (ok? (fileWrite (str root "/tests/aTest.asl") (aText)))
         (ok? (fileWrite (str root "/tests/bTest.asl") (bText)))))

fn ! runTests -> Bool
  (let [(root (str "/tmp/coverageSuiteTest-" (stringFromInt64 (procSelf))))
        (ready (setup! root))
        (env (list (pair "PATH" (optionOr (envGet "PATH") "/usr/bin:/bin")) (pair "HOME" root)))
        (ctx (c/Ctx :cwd root :env env :spawnEnv (none) :now 0 :date ""))
        (both (o/runObserve ctx (list "--dim" "coverage" "--path" "tests/aTest.asl" "--spec" "tests/bTest.asl")))
        (solo (o/runObserve ctx (list "--dim" "coverage" "--path" "tests/aTest.asl")))]
    (do
      (assert ready "fixtures written")
      (assert (= both.code 0) (str "exit 0 wanted, got " (stringFromInt64 both.code) " out " both.out " err " both.err))
      (assert (stringContains? both.out ":symbols (\"ws/fx/lib#alpha\" \"ws/fx/lib#beta\")") (str "reaches: " both.out both.err))
      (assert (stringContains? both.out ":overlap (\"ws/fx/lib#beta\")") (str "overlap: " both.out))
      (assert (stringContains? both.out ":uncovered (\"ws/fx/lib#alpha\")") (str "uncovered: " both.out))
      (assert (= solo.code 0) (str "solo exit: " solo.out solo.err))
      (assert (stringContains? solo.out ":symbols (\"ws/fx/lib#alpha\" \"ws/fx/lib#beta\")") (str "solo reaches: " solo.out solo.err))
      true))
