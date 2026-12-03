(module aslAgent/tests/cardBudgetTest
  :x [runTests]
  :i [(aslAgent/journal :a jr) (aslAgent/main :a m)])

; (:m :ref LEON-INTEL-CARD-BUDGET :do "a write unit's cached prefix carries the compact aslCard row at or under 2500 bytes, never the 4715-byte full card; the full card rides the tail of the turn after an ERR_UNBALANCED refusal and no other; a mutant that puts the full card back in the prefix fails the byte cap")
fn ! prompt! root: String task: String owns: (List String) -> String
  (match (jr/buildSystemPromptFor root task owns "." "" (list "./bin/asl test x.asl") (some 100000) false (list))
    ((ok p) p)
    ((err e) (str "ERR " e)))

fn sectionBytes sections: (List (Pair String Int64)) id: String -> Int64
  (optionOr (optionMap pairSecond (listFind (fn [p] (= (pairFirst p) id)) sections)) -1)

fn journalBytes row: String id: String -> Int64
  (let [marker (str "(:section :id \"" id "\" :bytes ")
        hit (stringIndexOf row marker)]
    (match hit
      ((none) -1)
      ((some i)
        (let [rest (optionOr (stringSlice row (+ i (stringLength marker)) (stringLength row)) "")]
          (optionOr (stringToInt64 (optionOr (listHead (stringSplit rest ")")) "")) -1)))))

fn ! runTests -> Bool
  (let [root (resultOr (realPath ".") ".")
        code (prompt! root "Fix reply parsing in asl/packages/asl-agent/src/reply.asl" (list "asl/packages/asl-agent/src/reply.asl"))
        cardBytes (sectionBytes (jr/promptSections code) "aslCard")
        repaired (m/repairCardTail! root "(:receipt :op \"edit\" :status :rejected :error \"ERR_UNBALANCED\")" false (list "asl/packages/asl-agent/src/reply.asl"))
        clean (m/repairCardTail! root "" false (list "asl/packages/asl-agent/src/reply.asl"))
        noOwns (m/repairCardTail! root "ERR_UNBALANCED" false (list "docs/x.md"))]
    (do
      (assert (not (stringStartsWith? code "ERR ")) "the write prompt builds")
      (assert (stringContains? code "(:aslCard :compact true") "the system prompt carries the compact card")
      (assert (not (stringContains? code "(:aslCard :types")) "the full card is not in the cached prefix")
      (assert (and (>= cardBytes 0) (<= cardBytes 2500)) (str "the aslCard section is at or under 2500 bytes, got " (stringFromInt64 cardBytes)))
      (assert (= (journalBytes (jr/promptRow code) "aslCard") cardBytes) "the (:prompt) journal row carries the same aslCard byte count")
      (assert (stringContains? repaired "(:aslCard :types") "the turn after ERR_UNBALANCED carries the full card")
      (assert (> (stringLength repaired) 2500) "the repair card carries the rules and the example")
      (assert (= clean "") "a clean turn carries no repair card")
      (assert (= noOwns "") "a run that owns no .asl file gets no repair card")
      true))
