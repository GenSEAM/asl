(module aslAgent/tests/contextDedupeLoopTest
  :x [runTests]
  :i [(aslAgent/core :a c) (asl-json/json :a j)
      (aslHarness/tests/agentLoopRecorderKit :a rk) (aslAgent/tests/gitInitKit :a gk)])

; (:m :ref LEON-CONTEXT-DEDUPE :do "the live loop: the third identical reply with nothing written takes a fresh look, so the next prompt is the brief plus the witness and no earlier turn; a second streak after that stops the run")

fn ! recorded! tag: String replies: (List String) -> rk/RecordedRun
  (let [root (rk/freshRecorderRoot! tag)
        wroteS (fileWrite (str root "/subject.txt") "alpha\nbeta\n")
        wroteCfg (fileWrite (str root "/.asl.config.asn") "(:aslConfig :agentLoop (:specCheck false))")
        repo (gk/initGitRepoWith! root "dedupe" "dedupe@example.invalid" (list "subject.txt"))
        run (rk/runRecordedAgentLoopWithReplies! root (str "dedupe" tag) replies (list "subject.txt") "fix subject" 20 8000)
        cleaned (pathRemove root)]
    run)

fn sentOf run: rk/RecordedRun turn: Int64 -> String
  (optionOr (listHead (filter (fn [l] (stringStartsWith? l (str "(:turn " (stringFromInt64 turn) " :sent "))) run.sentLines)) "")

fn ! runTests -> Bool
  (let [again "(:step :op \"gitLog\" :path \".\" :limit 20)"
        loop (recorded! "Loop" (list again again again "(:step :op \"gitLog\" :path \".\" :limit 5)" "(:done)"))
        stop (recorded! "Stop" (list again again again again again again again again again again))]
    (do
      (assert (stringContains? loop.journal "(:turn 3 :signal :freshLook :sig \"") "the loop takes a fresh look at the third identical reply")
      (assert (stringContains? (sentOf loop 4) "(:witness :times 3 :turn 3") "turn 4 starts from the witness")
      (assert (not (stringContains? (sentOf loop 4) "(:turn 1 :sent")) "turn 4 holds no earlier turn")
      (assert (not (stringContains? loop.journal "(:turn 2 :signal :freshLook")) "two identical replies are not yet a streak")
      (assert (stringContains? stop.journal "(:turn 9 :signal :repeatReply") "a third streak, after two fresh looks, stops the run")
      (assert (stringContains? stop.journal ":signal :repeatFailure") "and ends it as repeatFailure")
      true))
