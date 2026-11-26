(module asl-cli/agentHelp
  :x [agentBrief! coreOps])

; (:m :ref CLI-AGENT-HELP :do "the bare asl, -h, --help and help answer an agent: the calling convention in a few lines, then one example form per core op read from the (:tools) registry file, so the brief follows the catalogue; the human usage text lives under asl human help")
fn coreOps -> (List String)
  (list "read" "query" "observe" "intel" "check" "test")

fn writeOps -> (List String)
  (list "edit" "flush" "agent")

; (:m :ref MAIN-AUDITDEPS-RED :do "core reads the tools registry file as data, with no import of the asl-forms tool package: an op block starts at a line indented four spaces with (:op :NAME and the example is the first string after :examples (, else the string after :form")
fn litEnd b: Bytes n: Int64 j: Int64 -> Int64
  (cond
    ((>= j n) -1)
    ((= (bytesGet b j) 34) j)
    ((= (bytesGet b j) 92) (litEnd b n (+ j 2)))
    (else (litEnd b n (+ j 1))))

fn quotedAfter piece: String anchor: String -> (Option String)
  (match (stringIndexOf piece anchor)
    ((none) (none))
    ((some i)
      (let [(rest (optionOr (stringSlice piece (+ i (stringLength anchor)) (stringLength piece)) ""))]
        (match (stringIndexOf rest "\"")
          ((none) (none))
          ((some q)
            (let [(b (stringToBytes rest)) (e (litEnd b (stringLength rest) (+ q 1)))]
              (if (< e 0) (none) (some (stringReplace (stringReplace (optionOr (stringSlice rest (+ q 1) e) "") "\\\\" "\\") "\\\"" "\"")))))))))

fn opName piece: String -> String
  (optionOr (listHead (stringSplit (optionOr (listHead (stringSplit piece "\n")) "") " ")) "")

fn pieceExample piece: String -> String
  (match (quotedAfter piece ":examples (")
    ((some e) e)
    ((none) (optionOr (quotedAfter piece ":form ") "")))

fn toolsRaw! root: String -> String
  (let [(paths (list (str root "/asl/grammar/tools.asn") (str root "/grammar/tools.asn") (str root "/share/asl/tools.asn")))]
    (firstRead! paths))

fn firstRead! paths: (List String) -> String
  (match (listHead paths)
    ((none) "")
    ((some p) (match (if (fileExists? p) (fileReadString p) (err "absent")) ((ok t) t) ((err _) (firstRead! (optionOr (listTail paths) (list)))))))

fn rowsFor raw: String names: (List String) -> String
  (let [(pieces (optionOr (listTail (stringSplit raw "\n    (:op :")) (list)))
        (byName (fold (fn [(m (Map String String)) (pc String)] -> (Map String String) (mapSet m (opName pc) (pieceExample pc))) (mapEmpty) pieces))]
    (stringJoin (map (fn [(nm String)] -> String
                       (match (mapGet byName nm)
                         ((none) "")
                         ((some ex) (if (stringEmpty? ex) "" (str "  " ex "\n")))))
                     names) ""))

fn ! agentBrief! root: String -> String
  (let [(raw (toolsRaw! root))
        (head (str "(:asl :brief 1\n"
                   " :call \"asl '(:form ...) (:form ...)': forms in one call run as one batch, receipts in order\"\n"
                   " :stdin \"asl - <<'EOF' forms EOF: a quoted heredoc keeps single quotes; asl -f FILE\"\n"
                   " :any \"every capability is a form; call anything this way\"\n"
                   " :catalogue (\"(:tools)\" \"(:help :op NAME)\" \"(:help :builtin X)\")\n"))
        (tail " :human \"asl human help\")")]
    (if (stringEmpty? raw)
      (str head " :ops ()\n :err \"tools.asn missing\"\n" tail)
      (str head " :ops (\n" (rowsFor raw (coreOps)) " )\n :writes (\n" (rowsFor raw (writeOps)) " )\n :note \"edits stage in a buffer until (:flush); (:discard) drops them; :agent hands a task to Leon\"\n" tail)))
