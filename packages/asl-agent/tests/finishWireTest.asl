(module aslAgent/tests/finishWireTest
  :x [runTests]
  :i [(aslAgent/core :a c) (asl-json/json :a j)
      (aslHarness/tests/agentLoopRecorderKit :a rk) (aslAgent/tests/gitInitKit :a gk)])

; (:m :ref LEON-FINISH-GATE :do "a patch finish with an empty diff gets a finishBlock turn, a second one is blocked too, the third finish goes on with the blocks journaled in finishWithBlocks")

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
  (let [intent "(:step :op \"intent\" :deliver \"patch\")"
        run (recorded! "Finish" (list intent "(:done)" "(:done)" "(:done)"))]
    (do
      (assert (stringContains? run.journal "(:turn 2 :signal :finishBlock :n ") "the first empty-diff done is blocked")
      (assert (stringContains? (sentOf run 3) "(:finishBlock :kind noEditOrUnrun") (str "the next prompt carries the block"))
      (assert (stringContains? run.journal "(:turn 3 :signal :finishBlock :n 1 :turns 1)") "the second empty-diff done is blocked again")
      (assert (stringContains? run.journal "(:turn 4 :signal :finishWithBlocks :n 1 :turns 2)") "after 2 block turns the finish goes on with the block in the receipt")
      (assert (not (stringContains? run.journal "(:turn 5 :signal :finishBlock")) "no third block turn")
      true))
