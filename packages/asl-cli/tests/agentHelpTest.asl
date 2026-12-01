(module asl-cli/tests/agentHelpTest :x [runTests] :i [(asl-tools/fleet/run :a run) (asl-gates/dyck :a dyck)])

; (:m :ref CLI-AGENT-HELP :do "bare asl, -h, --help and help print the agent brief (ASN, small, derived from the tools registry), asl human help prints the human usage, and check and test argv handling is unchanged")
fn ! cli args: (List String) -> run/Done
  (run/runOneLimited (run/job (cons "bin/asl" args) "." (run/childEnv (list))) (run/limits 180 8))

fn ! briefOk? args: (List String) -> Bool
  (let [(r (cli args))]
    (and (= r.exit 0)
      (and (stringStartsWith? r.stdout "(:asl :brief")
        (and (stringContains? r.stdout "(:tools)")
          (and (stringContains? r.stdout "(:help :op NAME)")
            (and (stringContains? r.stdout "asl - <<'EOF'")
              (and (stringContains? r.stdout "(:flush)")
                (and (stringContains? r.stdout "(:intel :op outline")
                  (and (stringContains? r.stdout ":human \"asl human help\"")
                    (and (not (stringContains? r.stdout "Human CLI Usage"))
                      (and (not (stringContains? r.stdout "asl check"))
                        (and (< (stringLength r.stdout) 1536)
                          (none? (dyck/checkString r.stdout false))))))))))))))

fn defsOf text: String -> Int64
  (match (stringIndexOf text ":defs ")
    ((none) -1)
    ((some i) (let [(tail (optionOr (stringSlice text (+ i 6) (stringLength text)) ""))
                    (digits (optionOr (stringSlice tail 0 (optionOr (stringIndexOf tail " ") 0)) ""))]
                (optionOr (stringToInt64 digits) -1))))

fn ! same? args: (List String) -> Bool
  (let [(a (cli args)) (b (cli (cons "human" args)))]
    (and (= a.exit b.exit) (and (= a.stdout b.stdout) (not (stringContains? b.stdout "ERR_UNKNOWN_COMMAND")))))

fn ! readOnlyBrief? -> Bool
  (let [(r (cli (list)))
        (ops (optionOr (listHead (stringSplit r.stdout " :edit \"")) ""))]
    (and (stringContains? ops "(:observe") (and (not (stringContains? r.stdout "(:agent")) (stringContains? r.stdout "(:flush)"))))

fn ! runTests -> Bool
  (do
    (assert (readOnlyBrief?) "the card names observe and the flush that lands an edit, and no agent hand-off")
    (let [(o (cli (list "(:observe :dim callers :symbol \"helpText\")")))]
      (assert (and (not (stringContains? o.stdout ":status :rejected")) (>= (defsOf o.stdout) 1)) (str "observe: exit=" (stringFromInt64 o.exit) " defs=" (stringFromInt64 (defsOf o.stdout)) " out=" (optionOr (stringSlice o.stdout 0 300) ""))))
    (assert (same? (list "asl/packages/asl-cli/tests/argParsersTest.asl")) "asl human PATH.asl is asl PATH.asl")
    (assert (same? (list "-e" "(+ 21 21)")) "asl human -e is asl -e")
    (let [(hc (cli (list "human" "check" "asl/packages/asl-cli/src/agentHelp.asl")))]
      (assert (and (= hc.exit 0) (and (stringContains? hc.stdout ":checked ") (not (stringContains? hc.stdout "ERR_UNKNOWN_COMMAND")))) "asl human check is asl check"))
    (let [(n (cli (list "human" "human" "eval" "(+ 21 21)")))]
      (assert (and (= n.exit 0) (stringContains? n.stdout "42")) "asl human human X is asl X"))
    (assert (same? (list "test")) "asl human test is asl test")
    (assert (briefOk? (list)) "bare asl prints the agent brief")
    (assert (briefOk? (list "-h")) "asl -h prints the agent brief")
    (assert (briefOk? (list "--help")) "asl --help prints the agent brief")
    (assert (briefOk? (list "help")) "asl help prints the agent brief")
    (let [(h (cli (list "human" "help")))]
      (do (assert (= h.exit 0) "asl human help exits 0")
          (assert (stringContains? h.stdout "Human CLI Usage:") "asl human help prints the human usage")
          (assert (stringContains? h.stdout "  check <file|--all>") "asl human help lists check")))
    (let [(c (cli (list "human" "help" "build")))]
      (assert (stringContains? c.stdout "usage: asl build") "asl human help build prints the build usage"))
    (let [(k (cli (list "check" "asl/packages/asl-cli/src/agentHelp.asl")))]
      (do (assert (= k.exit 0) "asl check still exits 0") (assert (stringContains? k.stdout ":checked ") "asl check still reports :checked")))
    (let [(t (cli (list "human" "check" "asl/packages/asl-cli/src/agentHelp.asl")))]
      (assert (stringContains? t.stdout ":checked ") "asl human check runs check"))
    (let [(e (cli (list "test")))]
      (assert (!= e.exit 0) "asl test with no argument is still refused"))
    true)
