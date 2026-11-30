(module aslAgent/tests/specReceiptsTest
  :x [runTests]
  :i [(aslAgent/runLoop :a rl) (aslAgent/loopState :a s)
      (aslAgent/providers :a pv) (aslAgent/gates :a g)
      (aslAgent/context :a ctx) (aslAgent/exec :a ex)
      (aslAgent/tests/gitInitKit :a kit) (asl-json/json :a j)
      (aslAgent/core :a c)])

fn fakeTurn prompt: String system: String -> pv/Turn
  (pv/Turn :provider (pv/scriptProvider "specReceiptsTest" (list) 0) :reply (ok none) :meta (pv/emptyMeta))

fn fakeAdvice prompt: String system: String -> (Result (Option String) String)
  (ok none)

fn fakeId -> String
  "specReceiptsTest"

fn fakeNow -> Float64
  1.0

fn fakeSleep ms: Int64 -> Bool
  true

fn ! tempRoot label: String -> String
  (let [path (str (optionOr (envGet "TMPDIR") "/tmp") "/specReceiptsTest_" label "_" (stringFromInt64 (procSelf)))]
    (do (dirCreate path) (resultOr (realPath path) path)))

fn ! fileText path: String -> String
  (resultOr (fileReadString path) "")

fn ! repo label: String -> String
  (let [root (tempRoot label)
        _ (fileWrite (str root "/subject.txt") "before\n")]
    (do (kit/initGitRepo! root "specReceiptsTest" "spec-receipts@example.invalid") root))

fn rec1 -> (List (Pair String ex/Val))
  (list (pair "id" (ex/vStr "r1")) (pair "op" (ex/vStr "gate")) (pair "status" (ex/vStr "ok"))
        (pair "exit" (ex/vInt 0)) (pair "cmd" (ex/vStr "./bin/asl test fooTest.asl")))

fn rec2 -> (List (Pair String ex/Val))
  (list (pair "id" (ex/vStr "r2")) (pair "op" (ex/vStr "write")) (pair "status" (ex/vStr "ok"))
        (pair "file" (ex/vStr "subject.txt")))

fn capturingGrader journal: String -> (fn [String String String] -> (Result (Option String) String))
  (fn [role system text]
    (do
      (ok? (fileAppend journal "(:graderServed :model \"grader-1\")\n"))
      (ok? (fileAppend journal text))
      (ok (some "(:verdict :met true)"))))

fn envWith root: String journal: String grade: (fn [String String String] -> (Result (Option String) String)) -> s/LoopEnv
  (s/LoopEnv :provider fakeTurn :task "make subject.txt say after" :modeHint (some "implement") :owns (list) :gates (list)
    :rootDir root :budget 4 :inputTokenBudget 0 :journalPath journal :maxRetries 0 :sessionId (some "specReceiptsTest")
    :base (some "") :contextTokens (some 24000) :model (some "writer-1")
    :gateTimeout (some 10) :wallBudget none :resume none :intent (some "patch") :plan false :specCheck true :commit false
    :next fakeTurn :advise fakeAdvice :review fakeAdvice :grade grade :newId fakeId :now fakeNow :sleep fakeSleep)

fn receiptsBody root: String recs: (List ex/Val) -> (fn [s/LoopEnv rl/LoopRun] -> (Pair rl/LoopRun s/Step))
  (fn [env run]
    (let [state run.state
          _ (fileWrite (str root "/subject.txt") "after\n")
          next0 (rl/withHeadState state 1 0 true (some "patch") (list) (mapEmpty) "ok" none none state.runStarted)
          next1 (with next0 :allReceipts recs)
          next2 (with next1 :writtenFiles (list "subject.txt"))]
      (pair (rl/withState run next2) (stop))))

fn ! runTests -> Bool
  (let [root (repo "receipts")
        journal (str root "/receipts.asn")
        recs (list (ex/vRecs (list (rec1))) (ex/vRecs (list (rec2))))
        line1 (ctx/digestLine (s/execRecJson (rec1)))
        line2 (ctx/digestLine (s/execRecJson (rec2)))
        _result (rl/runLoopWith! (envWith root journal (capturingGrader journal)) (receiptsBody root recs))
        prompt (fileText journal)
        _cleaned (pathRemove root)]
    (do
      (assert (stringContains? prompt line1) "the spec check prompt carries the gate receipt digest line")
      (assert (stringContains? prompt line2) "the spec check prompt carries the write receipt digest line")
      true))
