(module aslAgent/tests/writeKindOpsTest
  :x [runTests]
  :i [(aslAgent/journal :a jr)])

fn ! prompt! root: String owns: (List String) -> String
  (match (jr/buildSystemPromptFor root "Fix x" owns "." "" (list "./bin/asl test x.asl") (some 100000) false (list))
    ((ok p) p)
    ((err e) (str "ERR " e)))

fn hasSection secs: (List (Pair String Int64)) id: String -> Bool
  (listAny? (fn [p] (= (pairFirst p) id)) secs)

fn ! runTests -> Bool
  (let [root (resultOr (realPath ".") ".")
        w (prompt! root (list "asl/packages/asl-agent/src/reply.asl"))
        r (prompt! root (list))
        ws (jr/promptSections w)]
    (do
      (assert (not (stringStartsWith? w "ERR ")) "the write prompt builds")
      (assert (stringContains? w "gitStatus") "a write unit is offered gitStatus")
      (assert (stringContains? w "gitDiff") "a write unit is offered gitDiff")
      (assert (stringContains? w "op \\\"tree\\\"") "a write unit is offered tree")
      (assert (not (stringContains? w ":beforeEdit")) "no beforeEdit text naming ops the write unit lacks")
      (assert (not (hasSection ws "pool")) "no pool row for a write unit")
      (assert (not (hasSection ws "needsConfirm")) "no needsConfirm row for a write unit")
      (assert (stringContains? r ":beforeEdit") "a read unit keeps beforeEdit")
      (assert (stringContains? r "gitStatus") "a read unit is offered gitStatus")
      true))
