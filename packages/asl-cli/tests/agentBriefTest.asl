(module asl-cli/tests/agentBriefTest :x [runTests] :i [(asl-tools/fleet/run :a run) (asl-gates/dyck :a dyck) (asl-cli/agentHelp :a ah)])

; (:m :do "the intent-to-form card is under 800 bytes, every op and every keyword in its rows is in tools.asn, and (:tools :brief true) answers with the same rows; on the old brief no row of this card exists")
fn ! cli args: (List String) -> run/Done
  (run/runOneLimited (run/job (cons "bin/asl" args) "." (run/childEnv (list))) (run/limits 180 8))

fn opBlock raw: String name: String -> String
  (optionOr (listFind (fn [(p String)] -> Bool (= (optionOr (listHead (stringSplit (optionOr (listHead (stringSplit p "\n")) "") " ")) "") name))
                      (optionOr (listTail (stringSplit raw "\n    (:op :")) (list))) "")

fn keysOf form: String -> (List String)
  (filter (fn [(t String)] -> Bool (stringStartsWith? t ":")) (stringSplit form " "))

fn acceptsOf block: String -> String
  (match (stringIndexOf block ":accepts (")
    ((none) "")
    ((some i) (let [(rest (optionOr (stringSlice block (+ i 10) (stringLength block)) ""))] (optionOr (listHead (stringSplit rest ")")) ""))))

fn keyDeclared? block: String k: String -> Bool
  (or (stringContains? block (str "(" k " :type"))
      (listAny? (fn [(w String)] -> Bool (= (str ":" w) k)) (stringSplit (acceptsOf block) " ")))

fn rowOk? raw: String r: (Pair String String) -> Bool
  (let [(form (pairSecond r))
        (block (opBlock raw (ah/briefOp form)))]
    (and (not (stringEmpty? block))
         (listAll? (fn [(k String)] -> Bool (keyDeclared? block k)) (keysOf form))))

fn ! runTests -> Bool
  (let [        (raw (match (fileReadString "asl/grammar/tools.asn") ((ok t) t) ((err _) "")))
        (bare (cli (list)))
        (viaForm (cli (list "(:tools :brief true)")))
        (rows (ah/briefRows))]
    (do
      (assert (not (stringEmpty? raw)) "the registry file is readable")
      (assert (and (= bare.exit 0) (stringStartsWith? bare.stdout "(:asl :brief 2")) "bare asl prints the card")
      (assert (<= (stringLength bare.stdout) 800) "the card is at most 800 bytes")
      (assert (none? (dyck/checkString bare.stdout false)) "the card has balanced delimiters")
      (assert (not (stringContains? bare.stdout ":err")) "no row names an op the registry lacks")
      (assert (>= (listLength rows) 10) "the card covers symbol, slice, outline, defs, callers, text, files, ledger, edit and claim")
      (assert (listAll? (fn [(r (Pair String String))] -> Bool (rowOk? raw r)) rows) "every row names an op and keywords that tools.asn declares")
      (assert (listAll? (fn [(r (Pair String String))] -> Bool (none? (dyck/checkString (pairSecond r) false))) rows) "every example form is balanced")
      (assert (listAll? (fn [(r (Pair String String))] -> Bool (stringContains? bare.stdout (str "(" (pairFirst r) " " (pairSecond r) ")"))) rows) "the card prints every row")
      (assert (and (stringContains? bare.stdout "(claim (:claim :unit") (stringContains? viaForm.stdout "(claim (:claim :unit")) "claim is in the bare card and in the (:tools :brief true) receipt")
      (assert (stringContains? bare.stdout "(:flush)") "the card says how an edit lands")
      (assert (and (= viaForm.exit 0) (stringContains? viaForm.stdout ":brief 2")) "(:tools :brief true) answers with the card")
      (assert (<= (stringLength viaForm.stdout) 1000) "the form receipt stays small")
      (assert (listAll? (fn [(r (Pair String String))] -> Bool (stringContains? viaForm.stdout (str "(" (pairFirst r) " " (pairSecond r) ")"))) rows) "the form receipt carries the same rows as the bare card")
      true))
