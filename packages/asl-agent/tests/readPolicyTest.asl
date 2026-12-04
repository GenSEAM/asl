(module aslAgent/tests/readPolicyTest
  :x [runTests]
  :i [(aslAgent/readPolicy :a rdp) (aslAgent/loop :a lp)])

; (:m :ref READSTREAK-POLICY :do "one policy decides hint, plan and stop from :agentLoop rows scaled by the unit kind; the floor equals the workspace rows; a stop hands back the files read and the intended edit")
fn cfg rows: String -> String
  (str "(:aslConfig :agentLoop (" rows "))")

fn journalText -> String
  (str "(:op :turn 1 :name \"read\" :file \"a.asl\" :status ok)\n(:op :turn 2 :name \"read\" :file \"b.asl\" :status ok)\n"
       "(:op :turn 3 :name \"read\" :file \"a.asl\" :status ok)\n(:op :turn 3 :name \"read\" :file \"gone.asl\" :status err :error ERR_X)\n"
       "(:turn 4 :signal :readIntent :text \"a.asl: rename f\")\n")

fn ! runTests -> Bool
  (let [(repoCfg (resultOr (fileReadString ".asl.config.asn") ""))
        (floor (rdp/readFloor))
        (fromRepo (rdp/readPolicyIn repoCfg "implement" ""))
        (small (rdp/readPolicyIn (cfg "") "implement" ""))
        (audit (rdp/readPolicyIn (cfg ":readKindScale \"audit 3 research 3\"") "audit" ""))
        (viaIntent (rdp/readPolicyIn (cfg ":readKindScale \"audit 3 research 3\"") "" "research"))
        (tuned (rdp/readPolicyIn (cfg ":readStreakNudge 3 :readPlanAt 5 :readStreakEscalate 8 :readKindScale \"scout 2\"") "scout" ""))
        (bad (rdp/readPolicyIn (cfg ":readStreakNudge 0 :readStreakEscalate 500 :stalledTurnCap 201") "implement" ""))
        (edge (rdp/readPolicyIn (cfg ":readStreakNudge 1 :readStreakEscalate 200") "implement" ""))
        (squeezed (rdp/readPolicyIn (cfg ":readStreakNudge 2 :readStreakEscalate 4") "implement" ""))
        (journal (journalText))]
    (do
      (assert (and (= fromRepo.hintAt floor.hintAt) (and (= fromRepo.planAt floor.planAt) (and (= fromRepo.stopAt floor.stopAt) (and (= fromRepo.refusedAt floor.refusedAt) (= fromRepo.notFoundAt floor.notFoundAt))))) "the workspace :agentLoop rows equal the floor")
      (assert (= small.scale 1) "a write unit keeps scale 1")
      (assert (= (rdp/readPolicyIn (cfg "") "audit" "").scale 1) "without a :readKindScale row no kind is scaled")
      (assert (and (= (rdp/readPolicyIn repoCfg "scout" "").scale 3) (= (rdp/readPolicyIn repoCfg "review" "").scale 3) (= (rdp/readPolicyIn repoCfg "research" "").scale 3)) "the workspace rows scale scout, review and research by 3")
      (assert (= (rdp/readPolicyIn repoCfg "audit" "").stopAt (* 3 floor.stopAt)) "the workspace kind scale gives an audit three times the stop")
      (assert (and (> audit.stopAt small.stopAt) (> audit.planAt small.planAt) (> audit.hintAt small.hintAt)) "a read-heavy kind has higher hint, plan and stop")
      (assert (= viaIntent.scale 3) "the intent names the kind when the mode does not")
      (assert (and (= tuned.hintAt 6) (= tuned.planAt 10) (= tuned.stopAt 16)) "configured rows move the thresholds and the configured kind scale applies")
      (assert (and (= bad.hintAt floor.hintAt) (= bad.stopAt floor.stopAt) (= bad.refusedAt floor.refusedAt)) "rows outside 1..200 fall back to the floor")
      (assert (and (= edge.hintAt 1) (= edge.stopAt 200)) "the range ends are accepted")
      (assert (and (< squeezed.hintAt squeezed.planAt) (< squeezed.planAt squeezed.stopAt)) "hint, plan and stop stay ordered under a tight stop")
      (assert (= (rdp/readAction small 0 5) "") "below the hint nothing fires")
      (assert (= (rdp/readAction small (- small.hintAt 1) small.hintAt) "hint") "the hint fires at hintAt")
      (assert (= (rdp/readAction small (- small.planAt 1) small.planAt) "plan") "the plan request fires at planAt")
      (assert (= (rdp/readAction small 0 small.stopAt) "stop") "the stop fires at stopAt")
      (assert (= (rdp/readAction small small.hintAt (+ small.hintAt 1)) "") "a count already past the hint does not fire it again")
      (assert (= (rdp/readAction small 0 (+ small.hintAt 2)) "hint") "a count that jumps past the hint still fires it once")
      (assert (= (rdp/readAction small 0 (+ small.stopAt 3)) "stop") "the stop holds after stopAt")
      (assert (= (rdp/readAction audit 0 small.stopAt) "") "an audit is not stopped at the write unit's stop")
      (assert (= (rdp/readCount 4 false 9) 4) "without a red gate only the read-only tail counts")
      (assert (= (rdp/readCount 4 true 9) 9) "a red gate counts the longer read streak")
      (assert (= (lp/loopBoundary true small.stopAt small.stopAt "" false 1.0 10.0 0 0.0 0.5 2 20 0 8 0 0) "readStreak") "loopBoundary stops on the policy stop")
      (assert (= (rdp/intendedEdit (list (pair "read" "x") (pair "note" "intend: a.asl: rename f"))) "a.asl: rename f") "the intended edit is the text after intend:")
      (assert (= (rdp/intendedEdit (list (pair "note" "just thinking"))) "") "a plain note is no intent")
      (assert (= (rdp/journalReads journal) (list "a.asl" "b.asl")) "the reads are the distinct successful read files in order")
      (assert (= (rdp/journalIntent journal) "a.asl: rename f") "the intent is the last readIntent row")
      (assert (stringContains? (rdp/checkpointForm journal) "(:read (\"a.asl\" \"b.asl\") :intent \"a.asl: rename f\")") "the checkpoint names reads and intent")
      (assert (stringStartsWith? (rdp/noopReceipt journal 8 "last") "ERR_AGENT_NOOP: (:noop :turn 8 :read (\"a.asl\" \"b.asl\") :intent \"a.asl: rename f\" :last \"last\")") "the no-op receipt is structured and keeps the error prefix")
      (assert (stringContains? (rdp/hintText (list "m.asl") 6 small) "the run stops at 12") "the hint names the stop")
      (assert (stringContains? (rdp/planText 9 small) "intend: FILE") "the plan request names the note form")
      true))
