(module aslAgent/tests/replyTxnTest
  :x [runTests]
  :i [(aslAgent/main :a m)
      (aslAgent/core :a c)
      (aslHarness/tests/agentLoopRecorderKit :a rk)
      (aslAgent/tests/gitInitKit :a gk)])

; (:m :ref LEONFIX-04 :do "the gate of LEONFIX-04: a reply sends a definition, its call and its export as three separate edits of one module, exports first, so each edit alone is red (the export is ERR_UNDEFINED_EXPORT while the name is not on disk yet) and the reply used to land none of them; all edits of one reply to one module are now checked as one unit (one batch run), so the reply lands whole and no split code is returned")
fn lib -> String
  "(module lib\n  :x [foo])\n\nfn foo -> Int64\n  1\n"

fn editStep file: String old: String new: String -> String
  (str "(:step :op \"edit\" :file \"" file "\" :old \"" (c/escapeAsn old) "\" :new \"" (c/escapeAsn new) "\")")

fn initRepo! root: String -> Bool
  (and (ok? (fileWrite (str root "/lib.asl") (lib)))
    (gk/initGitRepoWith! root "replyTxnTest" "reply-txn-test@example.invalid" (list "lib.asl")))

fn readLib root: String -> String
  (resultOr (fileReadString (str root "/lib.asl")) "")

fn runTests -> Bool
  (let [root (rk/freshRecorderRoot! "replyTxn")
        ready (initRepo! root)
        exportFirst (editStep "lib.asl" ":x [foo]" ":x [foo helper]")
        definition (editStep "lib.asl" "fn foo -> Int64\n  1" "fn helper -> Int64\n  2\n\nfn foo -> Int64\n  1")
        call (editStep "lib.asl" "fn foo -> Int64\n  1" "fn foo -> Int64\n  (helper)")
        reply (str exportFirst "\n" definition "\n" call "\n(:done)")
        run (rk/runRecordedAgentLoopWithReplies! root "replyTxn" (list reply "(:done)") (list "lib.asl")
              "Add helper, call it from foo and export it." 3 8000)
        after (readLib root)
        cleaned (ok? (pathRemove root))]
    (do
      (assert ready "the fixture repo holds lib.asl with foo defined and exported")
      (assert (= run.exitCode 0) "the run closes")
      (assert (not (stringContains? run.journal "ERR_TXN_ABORTED")) "no edit of the reply is aborted alone")
      (assert (not (stringContains? run.journal "ERR_UNDEFINED_EXPORT")) "the export edit is not red for a name the same reply defines")
      (assert (not (stringContains? run.journal "ERR_NOT_EXPORTED")) "the call edit is not red against a name the same reply defines")
      (assert (stringContains? run.journal "(:op :turn 1 :name \"edit\" :file \"lib.asl\" :status ok") "the three edits land as one op row, not three")
      (assert (not (stringContains? run.journal ":name \"edit\" :status err")) "no edit of the reply is refused")
      (assert (stringContains? after "fn helper -> Int64\n  2") "the definition landed")
      (assert (stringContains? after "  (helper)") "the call landed")
      (assert (stringContains? after ":x [foo helper]") "the export landed")
      (assert cleaned "the fixture root is removed")
      true))
