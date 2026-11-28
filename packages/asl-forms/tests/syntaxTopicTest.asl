(module asl-forms/tests/syntaxTopicTest :x [runTests] :i [(asl-forms/kernel :a k) (asl-forms/search :a s) (asl-forms/tools :a t) (asl/grammar/examples/syntax :a ex)])

; (:m :ref HELP-SYNTAX-TOPIC :do "(:help :topic syntax) carries the canonical example file verbatim and that file is imported here, so its checker pass and its own asserts run in this suite; (:help :builtin \"\") is the grouped name list")
fn ctx root: String -> s/KnowCtx
  (s/KnowCtx :ws root :toolRoot root :binDir "" :vfsDir "" :toolsFile (k/joinPath root "asl/grammar/tools.asn") :home "")

fn ! helpLine! root: String kw: (Map String String) -> String
  (optionOr (listHead (t/helpStep! (ctx root) 1 kw (list)).lines) "")

fn ! runTests -> Bool
  (let [(root (resultOr (realPath ".") "."))
        (example (resultOr (fileReadString "asl/grammar/examples/syntax.asl") ""))
        (topic (helpLine! root (mapSet (mapEmpty) "topic" "syntax")))
        (builtins (helpLine! root (mapSet (mapEmpty) "builtin" "")))
        (unknown (helpLine! root (mapSet (mapEmpty) "topic" "zzNoSuchTopic")))]
    (do (assert (ex/runTests) "the example file passes its own asserts and refutes")
        (assert (stringContains? topic " :status \"ok\" :topic (:topic :name :syntax") "the syntax topic exists")
        (assert (stringContains? topic (str " :example " (s/quoted example))) "the card ends with the example file verbatim, so it cannot drift")
        (assert (stringContains? topic "assert and refute") "the card names the test shape")
        (assert (stringContains? topic "(with p :x 1)") "the card names the record copy")
        (assert (stringContains? topic "optionOr and resultOr") "the card names the unwrap helpers")
        (assert (stringContains? topic "(:m :ref ID") "the card names the comment key form")
        (assert (stringContains? unknown "ERR_UNKNOWN_TOPIC") "an unknown topic is still rejected")
        (assert (stringContains? unknown "syntax") "the unknown-topic hint lists syntax among the nearest topics")
        (assert (stringContains? builtins " :builtin \"\" :count ") "the empty builtin needle lists the grouped names")
        (assert (stringContains? builtins "(:group \"string\" :count ") "string builtins form one group")
        (assert (stringContains? builtins "(:group \"list\" :count ") "list builtins form one group")
        (assert (stringContains? builtins "stringChars") "a name appears in its group")
        (refute (stringContains? builtins " :type ") "the grouped list carries names only, no type rows")
        true))
