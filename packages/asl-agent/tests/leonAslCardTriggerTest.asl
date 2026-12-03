(module aslAgent/tests/leonAslCardTriggerTest
  :x [runTests]
  :i [(aslAgent/grounding :a gr) (aslAgent/journal :a jr)])

; (:m :ref ASLCARD-TRIGGER :do "the full aslCard loads for a run that owns .asl code, or names an .asl path with an authoring verb when it owns nothing; a doc task whose gate only runs an .asl test gets the compact card; a task that does not mention .asl gets none")
fn ! promptFor! task: String owns: (List String) gates: (List String) -> String
  (match (jr/buildSystemPromptFor (resultOr (realPath ".") ".") task owns "." "" gates (some 100000) false (list))
    ((ok t) t)
    ((err e) (str "ERR " e)))

fn ! runTests -> Bool
  (let [doc (promptFor! "Fix the typo in docs/guide.md" (list "docs/guide.md") (list "./bin/asl test asl/packages/asl-agent/tests/cardTest.asl"))
        code (promptFor! "Fix compactionCut in asl/packages/asl-agent/src/context.asl" (list "asl/packages/asl-agent/src/context.asl") (list "./bin/asl test x.asl"))
        create (promptFor! "Create scratch/x.asl with fn double" (list) (list "./bin/asl test scratch/xTest.asl"))
        none (promptFor! "Rewrite the intro of docs/guide.md" (list "docs/guide.md") (list "./bin/asl audit consistency"))]
    (do
      (assert (not (stringStartsWith? doc "ERR ")) "the prompts build")
      (assert (and (stringContains? doc "(:aslCard :compact true") (not (stringContains? doc "(:aslCard :types"))) "a doc task whose gate runs an .asl test gets the compact card only")
      (assert (and (stringContains? code "(:aslCard :compact true") (not (stringContains? code "(:aslCard :types"))) "a run owning an .asl file gets the compact card in the prefix; the full card is the repair tail's")
      (assert (and (stringContains? create "(:aslCard :compact true") (not (stringContains? create "(:aslCard :types"))) "an unowned task that creates an .asl file gets the compact card in the prefix")
      (assert (not (stringContains? none "(:aslCard")) "a task and gates that do not mention .asl get no card")
      (assert (< (stringLength code) 12000) "the write prompt with the compact card stays under the 12906-byte mean that carried the full card")
      (assert (not (gr/wantsAslCard "Read asl/foo.asl and summarize it" (list))) "a read-only mention with no authoring verb does not ask for the full card")
      (assert (not (gr/wantsAslCard "Fix docs" (list "docs/a.md"))) "owned markdown does not ask for the card")
      true))
