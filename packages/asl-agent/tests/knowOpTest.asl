(module aslAgent/tests/knowOpTest
  :x [runTests]
  :i [(aslAgent/aslOps :a o) (aslAgent/core :a c) (aslAgent/txn :a t) (aslAgent/knowWiring :a kw)
      (aslHarness/tests/agentLoopRecorderKit :a rk)])

; (:m :ref LEON-INTEL-KNOW-OP :do "a live-session op: (:know :q http) answers from the written asl-know index, an exact id is an exact match, a term no card holds is an empty match, (:query :in know) routes to the same cards, and a termless call is a named rejection; a mutant whose knowText! never reads the index returns empty and the first assertion fails")
fn op kv: (List (Pair String String)) -> (List (Pair String c/KvVal))
  (map (fn [p] (pair (pairFirst p) (c/kvStr (pairSecond p)))) kv)

fn ! receipt! root: String kv: (List (Pair String String)) -> (List (Pair String o/RVal))
  (o/execAslOpMemo! (op kv) (list) root "s" (fn [] "rid") (fn [f] true) (fn [form r] (t/aslRun 0 "" "")) 8000 none)

fn fld rec: (List (Pair String o/RVal)) k: String -> String
  (match (listHead (filter (fn [p] (= (pairFirst p) k)) rec))
    ((some p) (match (pairSecond p) ((o/rStr s) s) (_ "")))
    ((none) ""))

; (:m :do "a live unit runs with its own :root (a worktree or state dir), while the L0 cards live under the repo root: turn 1 must still resolve the agent card from there, so a run whose rootDir is a bare temp dir journals a non-empty (:packs) row")
fn ! packsAtRunRoot -> Bool
  (let [runRoot (rk/freshRecorderRoot! "knowPacks")
        run (rk/runRecordedAgentLoopWithReplies! runRoot "knowPacks"
               (list "(:step :op \"read\" :file \"subject.txt\")" "(:done)")
               (list "asl/packages/asl-agent/src/reply.asl")
               "Fix reply parsing in asl/packages/asl-agent/src/reply.asl" 5 8000)
        packsLine (optionOr (listHead (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:packs ")) (stringLines run.journal))) "")
        cleaned (ok? (pathRemove runRoot))]
    (do
      (assert (stringContains? packsLine "\"asl-agent\"") (str "a unit root without the cards dir still resolves the card index from the repo root, journal: " packsLine))
      (assert cleaned "the recorder root is removed")
      true))

fn ! runTests -> Bool
  (let [root (resultOr (realPath ".") ".")
        http (receipt! root (list (pair "type" "step") (pair "op" "know") (pair "q" "http") (pair "budget" "700")))
        known (fld http "content")
        exact (fld (receipt! root (list (pair "type" "step") (pair "op" "know") (pair "q" "asl-http"))) "content")
        noneText (fld (receipt! root (list (pair "type" "step") (pair "op" "know") (pair "q" "qwzxvplk"))) "content")
        qin (fld (receipt! root (list (pair "type" "step") (pair "op" "query") (pair "query" "http") (pair "in" "know"))) "content")
        miss (receipt! root (list (pair "type" "step") (pair "op" "know")))
        sel (kw/packsFor! root "Fix reply parsing in asl/packages/asl-agent/src/reply.asl" (list "asl/packages/asl-agent/src/reply.asl"))
        httpSel (kw/packsFor! root "build an http server" (list))
        noneSel (kw/packsFor! root "qwzxvplk" (list))]
    (do
      (assert (not (stringEmpty? known)) "the know op answers from the real card index")
      (assert (stringContains? known ":cards (\"asl-http\")") "an http intent selects the asl-http card")
      (assert (stringContains? exact ":match exact") "an exact card id is an exact match")
      (assert (stringContains? noneText ":match none") "a term no card holds is an empty match, not a failure")
      (assert (stringContains? qin ":cards (\"asl-http\")") ":query :in know routes to the same cards")
      (assert (and (= (fld miss "status") "rejected") (= (fld miss "error") "ERR_MISSING_ARG")) "a know op with no terms is rejected with its code")
      (assert (and (stringContains? (kw/packsRow sel) "asl-agent") (<= sel.bytes 6000)) "a write unit owning reply.asl journals the agent card under 6000 bytes")
      (assert (stringContains? (kw/packsRow httpSel) "asl-http") "a task naming http journals the http card")
      (assert (= (kw/packsRow noneSel) "(:packs :ids () :bytes 0 :dropped ())\n") "a session with no match journals an empty packs row")
      (assert (packsAtRunRoot) "a unit whose rootDir is not the repo root still journals the cards on turn 1")
      true))
