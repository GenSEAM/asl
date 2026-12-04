(module aslAgent/tests/readPolicyLoopTest
  :x [runTests]
  :i [(aslHarness/tests/agentLoopRecorderKit :a rk) (aslAgent/tests/gitInitKit :a gk)])

; (:m :ref READSTREAK-POLICY :do "a read-only run climbs the ladder in order, a hint, then the request to state the edit, then a stop whose checkpoint names the files read and the edit the model said it would make")
fn readReply i: Int64 -> String
  (str "(:step :op \"read\" :file \"subject.txt\" :start " (stringFromInt64 (+ i 1)) " :end 1)")

fn ! runTests -> Bool
  (let [root (rk/freshRecorderRoot! "readPolicyLoop")
        wroteS (fileWrite (str root "/subject.txt") "green\nblue\nred\nplum\nteal\nrose\n")
        wroteCfg (fileWrite (str root "/.asl.config.asn") "(:aslConfig :agentLoop (:specCheck false :readStreakNudge 2 :readPlanAt 3 :readStreakEscalate 5))")
        repo (gk/initGitRepo! root "readPolicyLoop" "read-policy@example.invalid")
        replies (list (readReply 0) (readReply 1) "(:step :op \"note\" :text \"intend: subject.txt: change green to red\")" (readReply 3) (readReply 4) (readReply 5) (readReply 6))
        run (rk/runRecordedAgentLoopWithReplies! root "readPolicyLoop" replies (list "subject.txt") "fix subject" 20 8000)
        planSent (filter (fn [l] (stringContains? l "(:nudge :plan 3")) run.sentLines)
        hintSent (filter (fn [l] (stringContains? l "(:nudge :readOnly 2")) run.sentLines)
        cleaned (pathRemove root)]
    (do
      (assert (stringContains? run.journal ":signal :readNudge :rung hint :readOnly 2 :cap 5") "the hint fires first, at the configured hint count")
      (assert (stringContains? run.journal ":signal :readNudge :rung plan :readOnly 3 :cap 5") "the plan request fires at the configured plan count")
      (assert (not (listEmpty? hintSent)) "the hint reaches a prompt the model is sent")
      (assert (not (listEmpty? planSent)) "the plan request reaches a prompt the model is sent")
      (assert (stringContains? run.journal ":signal :readIntent :text \"subject.txt: change green to red\"") "the stated edit is journaled as the intent")
      (assert (stringContains? run.journal ":signal :readStreak :cause :readOnly") "the stop fires at the configured stop")
      (assert (stringContains? run.journal ":checkpoint (:read (\"subject.txt\") :intent \"subject.txt: change green to red\")") "the stop leaves a checkpoint of the reads and the intended edit")
      true))
