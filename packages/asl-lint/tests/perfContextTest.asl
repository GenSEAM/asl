(module asl/packages/asl-lint/tests/perfContextTest
  :x [runTests RunTests]
  :i [(asl/packages/asl-lint/src/perfMain :a pm)])

; (:m :ref LINT-CONTEXT :do "lint --loud and --perf rows print the N source lines around each site with --context N, numbered and read from the row's own path; the saved table keeps the bare rows and a bad --context is named")
fn tmpFile -> String
  (str (optionOr (envGet "TMPDIR") "/tmp") "/perfContextTest." (procSelf) "." (monotonicNs) ".asl")

fn sampleText -> String
  "line one\nline two\nline three\nline four\nline five\n"

fn rowAt path: String line: Int64 -> String
  (str "(:perfLint :rule strAccInLoop :at \"" path ":" (stringFromInt64 line) ":1\" :fn \"f\" :why \"w\" :fix \"x\" :sev quadratic)")

fn ! testContext -> Bool
  (let [(file (tmpFile))
        (wrote (fileWrite file (sampleText)))
        (row (rowAt file 3))
        (one (pm/contextOf! 1 row))
        (two (pm/contextOf! 2 row))
        (zero (pm/contextOf! 0 row))
        (missing (pm/contextOf! 1 (rowAt "/nonexistent-perfContextTest/x.asl" 3)))
        (footer (pm/contextOf! 1 "(:perfLint :shown 0 :total 0 :page 1 :pages 1)"))]
    (do (assert (ok? wrote) "fixture written")
        (assert (= (listLength one) 3) "one line each side is three lines")
        (assert (stringContains? (optionOr (listGet one 0) "") "2| line two") "the line above is printed with its number")
        (assert (stringContains? (optionOr (listGet one 1) "") "3| line three") "the site line is printed")
        (assert (stringContains? (optionOr (listGet one 2) "") "4| line four") "the line below is printed")
        (assert (= (listLength two) 5) "two lines each side is five lines")
        (assert (listEmpty? zero) "no --context prints no context")
        (assert (listEmpty? missing) "an unreadable source prints no context")
        (assert (listEmpty? footer) "a footer row prints no context")
        (assert (ok? (pathRemove file)) "scratch removed")
        true))

fn opts context: Int64 -> pm/Opts
  (pm/Opts :kind "perf" :group "fn" :hotFile "" :hot (list) :top 20 :page 1 :rule "" :pathPart "" :minSev 0 :out "" :from "" :tests false :strict false :paths (list) :context context)

fn ! testFlags -> Bool
  (do (assert (stringEmpty? (pm/argError (list "--perf" "--context" "3" "asl/packages"))) "a whole --context passes")
      (assert (stringContains? (pm/argError (list "--perf" "--context" "abc")) "--context") "--context abc is named")
      (assert (stringContains? (pm/argError (list "--perf" "--context")) "--context") "--context without a value is named")
      (assert (stringContains? (pm/argError (list "--perf" "--context" "-1")) "--context") "a negative --context is named")
      (assert (stringContains? (pm/nextCommand (opts 2) "F") "--context 2") "next keeps --context")
      (assert (not (stringContains? (pm/nextCommand (opts 0) "F") "--context")) "no --context when off")
      true)

fn ! runTests -> Bool
  (do (assert (testContext) "context lines")
      (assert (testFlags) "context flags")
      true)

fn ! RunTests -> Bool
  (runTests)
