(module asl-cli/agentHelp
  :x [agentBrief! coreOps briefRows briefOp])

; (:m :ref MAIN-AUDITDEPS-RED :do "core reads the tools registry file as data, with no import of the asl-forms tool package: an op block starts at a line indented four spaces with (:op :NAME and the example is the first string after :examples (, else the string after :form")
fn opName piece: String -> String
  (optionOr (listHead (stringSplit (optionOr (listHead (stringSplit piece "\n")) "") " ")) "")

fn toolsRaw! root: String -> String
  (let [(paths (list (str root "/asl/grammar/tools.asn") (str root "/grammar/tools.asn") (str root "/share/asl/tools.asn")))]
    (firstRead! paths))

fn firstRead! paths: (List String) -> String
  (match (listHead paths)
    ((none) "")
    ((some p) (match (if (fileExists? p) (fileReadString p) (err "absent")) ((ok t) t) ((err _) (firstRead! (optionOr (listTail paths) (list)))))))


; (:m :ref CLI-AGENT-HELP :do "the card answers what an agent asks first, intent to form, in under 800 bytes where the full catalogue costs 5.4 KB; each row is kept only while its op is in the registry and a missing op is named in :err; (:tools :brief true) in asl-forms/tools renders the same rows and a parity test holds the two tables equal")
fn briefRows -> (List (Pair String String))
  (list (pair "symbol" "(:read :file \"F\" :symbol \"S\")")
        (pair "slice" "(:read :file \"F\" :start 10 :end 40)")
        (pair "outline" "(:intel :op outline :file \"F\")")
        (pair "defs" "(:query :text \"S\" :limit 5)")
        (pair "callers" "(:observe :dim callers :symbol \"S\")")
        (pair "text" "(:query :text \"lit\" :in text)")
        (pair "files" "(:tree :path \"d\" :depth 2)")
        (pair "ledger" "(:mem :op get :file \"f.asn\" :id \"ID\")")
        (pair "edit" "(:edit :file \"F\" :oldFile \"O\" :newFile \"N\")")
        (pair "claim" "(:claim :unit \"U\" :owns (\"F\"))"))

fn briefOp form: String -> String
  (optionOr (listHead (stringSplit (optionOr (listHead (stringSplit (optionOr (stringSlice form 2 (stringLength form)) "") " ")) "") ")")) "")

fn coreOps -> (List String)
  (map (fn [(r (Pair String String))] -> String (briefOp (pairSecond r))) (briefRows))

fn registryOps raw: String -> (List String)
  (map opName (optionOr (listTail (stringSplit raw "\n    (:op :")) (list)))

fn inRegistry? present: (List String) r: (Pair String String) -> Bool
  (listAny? (fn [(o String)] -> Bool (= o (briefOp (pairSecond r)))) present)

fn ! agentBrief! root: String -> String
  (let [(raw (toolsRaw! root))
        (present (registryOps raw))
        (rows (briefRows))
        (missing (filter (fn [(r (Pair String String))] -> Bool (not (inRegistry? present r))) rows))
        (kept (filter (fn [(r (Pair String String))] -> Bool (inRegistry? present r)) rows))
        (head (str "(:asl :brief 2\n :call \"asl '(:op ...) (:op ...)' or asl - <<'EOF' forms EOF (quoted heredoc, no escaping); one batch, receipts in order\"\n :do (\n"))
        (body (stringJoin (map (fn [(r (Pair String String))] -> String (str "  (" (pairFirst r) " " (pairSecond r) ")\n")) kept) ""))
        (err (cond
               ((stringEmpty? raw) " :err \"tools.asn missing\"\n")
               ((listEmpty? missing) "")
               (else (str " :err \"not in registry: " (stringJoin (map (fn [(r (Pair String String))] -> String (pairFirst r)) missing) " ") "\"\n"))))]
    (str head body " )\n :edit \"stage with :edit, then (:flush); (:discard) drops; O and N are raw text files\"\n" err " :more \"(:tools) (:help :op NAME)\" :human \"asl human help\")"))
