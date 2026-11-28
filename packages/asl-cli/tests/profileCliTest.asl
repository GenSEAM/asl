(module asl-cli/tests/profileCliTest
  :x [runTests]
  :i [(asl/packages/asl-cli/src/command :a cmd)])

; (:m :ref PROF-FIX :do "--profile-out F as the last token used to leave F alone in the view parser, so the view flags before it fell back to the defaults; the CLI path is driven from the argv a user types, without spawning anything")
fn ! viewLine tokens: (List String) -> String
  (stringJoin (resultOr (cmd/profileEnv! tokens) (list "ERR")) " ")

fn ! runTests -> Bool
  (let [(last (viewLine (list "--profile" "cpu" "--top" "5" "--profile-out" "/tmp/pfx.asn")))
        (lead (viewLine (list "--profile-out" "/tmp/pfx.asn" "--profile" "cpu" "--top" "5")))
        (argv (list "hotCold.asl" "--profile" "cpu" "--top" "5" "--page" "2" "--profile-out" "/tmp/pfx.asn"))
        (cli (viewLine (cmd/runProfileTokens argv)))]
    (do (assert (stringContains? last "ASL_CPU_PROFILE_VIEW=5 1 ") (str "top 5 survives a trailing --profile-out F: " last))
        (assert (stringContains? last "ASL_CPU_PROFILE_OUT=/tmp/pfx.asn") (str "the out path is kept: " last))
        (assert (stringContains? lead "ASL_CPU_PROFILE_VIEW=5 1 ") (str "top 5 survives a leading --profile-out F: " lead))
        (assert (stringContains? cli "ASL_CPU_PROFILE_VIEW=5 2 ") (str "the run path keeps --top 5 --page 2 with --profile-out last: " cli))
        (assert (err? (cmd/profileEnv! (list "--profile" "cpu" "--top" "x"))) "an invalid view flag is an error, never the default page")
        (assert (= (cmd/unprofiled (list "hotCold.asl" "--top"))(list "hotCold.asl" "--top")) "an argv without a profile flag is untouched")
        true))
