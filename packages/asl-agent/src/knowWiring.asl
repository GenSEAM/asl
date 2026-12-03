(module aslAgent/knowWiring
  :x [Packs cardsDir knowText! cardsSegment quoteIds cardIds packsFor! packsRow packsTail]
  :i [(asl-know/query :a kq)])

; (:m :ref LEON-INTEL-KNOW-OP :do "the cards the run asks for at turn 1: the words of the task and the path parts of every owned file, answered by asl-know/query from the written L0/L1 cards within 1500 tokens (bytes/3.6); the answer is injected in the turn tail, never in the system prompt, so the cached prefix stays byte-identical")
(schema Packs
  (:f text String)
  (:f ids (List String))
  (:f bytes Int64)
  (:f dropped (List String)))

fn cardsDir root: String -> String
  (str root "/asl/packages/asl-know/cards")

; (:m :ref LEON-INTEL-KNOW-OP :do "an in-process answer, no child process: the same loadEntries! and answer as asl know q, so a live turn and a CLI call rank identically")
fn ! knowText! root: String q: String budget: Int64 -> String
  (kq/answer (kq/loadEntries! (cardsDir root)) q budget)

fn wordsOf s: String -> (List String)
  (filter (fn [w] (and (> (stringLength w) 1) (not (stringEmpty? (stringTrim w)))))
    (map stringTrim (stringSplit (stringReplace (stringReplace (stringReplace (stringReplace (stringReplace (stringReplace (stringReplace (stringReplace s "/" " ") "-" " ") "." " ") "," " ") ";" " ") ":" " ") "(" " ") ")" " ") " ")))

fn dedupe xs: (List String) acc: (List String) -> (List String)
  (match (listHead xs)
    ((none) (listReverse acc))
    ((some x) (dedupe (optionOr (listTail xs) (list)) (if (listContains? acc x) acc (cons x acc)))))

; (:m :ref LEON-INTEL-KNOW-OP :do "authoring verbs and articles carry no card signal: dropping them keeps a task phrase on the names the cards use, so build an http server asks for http server")
fn taskNoise -> (List String)
  (list "fix" "build" "create" "add" "write" "implement" "change" "update" "refactor" "port" "make" "remove" "delete" "edit" "move" "rename" "replace" "extend" "introduce" "convert" "rewrite" "split" "merge" "the" "an" "and" "in" "of" "to" "for" "with" "on")

; (:m :ref LEON-INTEL-KNOW-OP :do "task words then owned path parts, at most 16 terms, authoring verbs dropped: a wide task phrase is cut so the intent weights stay on the names the cards use")
fn packsQuery task: String owns: (List String) -> String
  (let [tw (wordsOf (stringLower task))
        ow (listFlatMap (fn [o] (wordsOf (stringLower o))) owns)
        signal (filter (fn [w] (not (listContains? (taskNoise) w))) (listAppend tw ow))]
    (stringJoin (listTake (dedupe signal (list)) 16) " "))

fn cardsSegment text: String -> String
  (match (stringIndexOf text ":cards (")
    ((none) "")
    ((some at)
      (let [rest (optionOr (stringSlice text (+ at 8) (stringLength text)) "")]
        (optionOr (stringSlice rest 0 (optionOr (stringIndexOf rest ")") (stringLength rest))) ""))))

fn quoteIds s: String -> (List String)
  (filter (fn [x] (not (stringEmpty? x))) (map stringTrim (stringSplit s "\"")))

fn cardIds text: String -> (List String)
  (quoteIds (cardsSegment text))

; (:m :ref LEON-INTEL-KNOW-OP :do "the package an owned path names, so a write unit asks for its own package card: asl/packages/asl-agent/src/reply.asl gives asl-agent; empty when no owned path names a package")
fn ownedPackage owns: (List String) -> String
  (match (listHead (filter (fn [o] (stringStartsWith? o "asl/packages/")) owns))
    ((none) "")
    ((some o)
      (let [rest (optionOr (stringSlice o 13 (stringLength o)) "")]
        (optionOr (listHead (stringSplit rest "/")) rest))))

; (:m :ref LEON-INTEL-KNOW-OP :do "no terms or no card matches the run keeps an empty packs row (:ids () :bytes 0); a match keeps the rendered answer, its card ids and its bytes; a unit that owns a package asks for that exact card first")
fn ! packsFor! root: String task: String owns: (List String) -> Packs
  (let [pkg (ownedPackage owns)
        q (if (stringEmpty? pkg) (packsQuery task owns) pkg)]
    (if (stringEmpty? q)
      (Packs :text "" :ids (list) :bytes 0 :dropped (list))
      (let [text (knowText! root q 1500)]
        (if (stringContains? text ":match none")
          (Packs :text "" :ids (list) :bytes 0 :dropped (list))
          (Packs :text text :ids (cardIds text) :bytes (stringLength text) :dropped (list))))))

fn asnQuoted xs: (List String) -> String
  (stringJoin (map (fn [x] (str "\"" (stringReplace x "\"" "\\\"") "\"")) xs) " ")

; (:m :ref LEON-INTEL-KNOW-OP :do "one journal row per run: the picked card ids, the answer's bytes and the cards the budget dropped; an empty pick is an empty row, never a missing one")
fn packsRow p: Packs -> String
  (str "(:packs :ids (" (asnQuoted p.ids) ") :bytes " (stringFromInt64 p.bytes) " :dropped (" (asnQuoted p.dropped) "))\n")

fn packsTail p: Packs -> String
  (if (stringEmpty? p.text) "" (str "\n\n" p.text))
