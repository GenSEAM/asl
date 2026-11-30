(module asl-target-sh/tests/guidesTest
  :x [runTests]
  :i [(asl-target-sh/guides :a gd)])

; (:m :ref PKG-USAGE-GUIDES :do "the guide renderer and its claim lint over fixture texts: a sound skill renders the same bytes twice with its sections, and each defect class is an error naming the claim: a ref to a missing symbol, a missing file, no ref, a cost that is neither unmeasured nor a dated number")
fn fixtureFile -> String
  "fn goodFn a: Int64 -> Int64\n  a\n\n(schema GoodRec (:f x Int64))\n"

fn lookupFixture p: String -> (Option String)
  (if (= p "src/x.asl") (some (fixtureFile)) (none))

fn skillText ref: String cost: String -> String
  (str "(:skill :name \"demo\" :desc \"Demo package. Second sentence.\" :guide \"SKILL.md\" "
       ":prefer [(:prefer :do \"Use a.\" :over \"b\" :why \"c\" :ref [\"" ref "\"])] "
       ":fast [(:fast :do \"Fast thing.\" :cost \"" cost "\" :ref [\"src/x.asl#goodFn\"])] "
       ":limit [(:limit :text \"Limit.\" :fails \"ERR_X\" :ref [\"src/x.asl#GoodRec\"])] "
       ":tools [(:tool :name \"t\" :command \"./bin/asl test src/x.asl\" :purpose \"p\")])")

fn problemsOf text: String -> (List String)
  (match (gd/guideOf text)
    ((err e) (list (str "parse: " e)))
    ((ok g) (gd/guideProblems lookupFixture g)))

fn renderOf text: String -> String
  (match (gd/guideOf text)
    ((err e) e)
    ((ok g) (gd/renderGuide g)))

fn anyContains? xs: (List String) needle: String -> Bool
  (listAny? (fn [(x String)] -> Bool (stringContains? x needle)) xs)

fn testSoundSkill -> Bool
  (let [(text (skillText "src/x.asl#goodFn" "41 ms per call, 2026-11-28"))
        (problems (problemsOf text))]
    (do (assert (listEmpty? problems) (str "a sound skill has no problem: " (stringJoin problems "; ")))
        true))

fn testMutants -> Bool
  (let [(missingSym (problemsOf (skillText "src/x.asl#missingFn" "41 ms per call, 2026-11-28")))
        (missingFile (problemsOf (skillText "src/none.asl#goodFn" "41 ms per call, 2026-11-28")))
        (noRef (problemsOf (str "(:skill :name \"d\" :desc \"D.\" :prefer [(:prefer :do \"a\" :over \"b\" :why \"c\")])")))
        (badCost (problemsOf (skillText "src/x.asl#goodFn" "fast")))
        (undated (problemsOf (skillText "src/x.asl#goodFn" "41 ms per call")))
        (unmeasured (problemsOf (skillText "src/x.asl#goodFn" "unmeasured")))]
    (do (assert (anyContains? missingSym "not defined in src/x.asl") (str "a ref to a missing symbol is an error: " (stringJoin missingSym "; ")))
        (assert (anyContains? missingFile "file that does not exist") "a ref to a missing file is an error")
        (assert (anyContains? noRef "no :ref") "a row without a ref is an error")
        (assert (anyContains? badCost "cost must be unmeasured") "a cost with no number and date is an error")
        (assert (anyContains? undated "cost must be unmeasured") "a number without a date is an error")
        (assert (listEmpty? unmeasured) "the word unmeasured is a sound cost")
        true))

fn testRenderStable -> Bool
  (let [(text (skillText "src/x.asl#goodFn" "41 ms per call, 2026-11-28"))
        (a (renderOf text))
        (b (renderOf text))]
    (do (assert (= a b) "the same skill renders the same bytes")
        (assert (stringStartsWith? a "---\nname: demo\ndescription: \"Demo package. Second sentence.\"\n---\n") "frontmatter first")
        (assert (stringContains? a "\n## Use\n") "Use section")
        (assert (stringContains? a "\n## Prefer\n\n- Use a. Instead of: b Why: c (`src/x.asl#goodFn`)\n") "Prefer section")
        (assert (stringContains? a "\n## Fast\n\n- Fast thing. Cost: 41 ms per call, 2026-11-28") "Fast section")
        (assert (stringContains? a "\n## Limits\n\n- Limit. Fails with: ERR_X") "Limits section")
        (assert (stringContains? a "\n## Tools\n\n- t: `./bin/asl test src/x.asl` - p") "Tools section")
        true))

fn testEmptySectionsOmitted -> Bool
  (let [(out (renderOf "(:skill :name \"d\" :desc \"D.\")"))]
    (do (assert (stringContains? out "## Use") "Use is always present")
        (assert (not (stringContains? out "## Prefer")) "no Prefer without rows")
        (assert (not (stringContains? out "## Fast")) "no Fast without rows")
        (assert (not (stringContains? out "## Limits")) "no Limits without rows")
        (assert (not (stringContains? out "## Tools")) "no Tools without rows")
        true))

fn testSymbolDefined -> Bool
  (do (assert (gd/symbolDefined? "a.asl" (fixtureFile) "goodFn") "fn is defined")
      (assert (gd/symbolDefined? "a.asl" (fixtureFile) "GoodRec") "schema is defined")
      (assert (not (gd/symbolDefined? "a.asl" (fixtureFile) "good")) "a prefix of a name is not the name")
      (assert (not (gd/symbolDefined? "a.asl" "; fn goodFn in a comment\n" "goodFn")) "a comment is not a definition")
      (assert (gd/symbolDefined? "a.asl" "fn ! bang! x: Int64 -> Int64\n  x\n" "bang!") "an effect fn is defined")
      (assert (gd/symbolDefined? "b.asn" "(:u :id ROW-1 :do \"x\")" "ROW-1") "a data file holds the name as text")
      true)

fn testMeasuredCost -> Bool
  (do (assert (gd/measuredCost? "unmeasured") "unmeasured")
      (assert (gd/measuredCost? "123 s to 9.9 s, 2026-11-28") "number and date")
      (assert (not (gd/measuredCost? "9.9 s")) "number without date")
      (assert (not (gd/measuredCost? "quick, 2026-11-28")) "date without number")
      (assert (gd/hasIsoDate? "on 2026-11-28 here") "a date inside text")
      (assert (not (gd/hasIsoDate? "2026-1-28")) "a short month is no date")
      true)

fn testIndex -> Bool
  (match (gd/guideOf (skillText "src/x.asl#goodFn" "unmeasured"))
    ((err e) (do (assert false e) false))
    ((ok g)
      (let [(idx (gd/renderGuideIndex (list (pair "asl/packages/p/skills/demo" g))))]
        (do (assert (stringContains? idx "- [demo](../packages/p/skills/demo/SKILL.md) - Demo package.\n") (str "one line per guide with a relative link and the first sentence: " idx))
            (assert (= (gd/indexLink "asl/tools/fleet/skills/fleet" "SKILL.md") "../tools/fleet/skills/fleet/SKILL.md") "link of a tool skill")
            true))))

fn testUseRows -> Bool
  (let [(text "(:skill :name \"d\" :desc \"D.\" :use [(:use :text \"Every module is pure and opens no socket.\" :ref [\"src/x.asl#goodFn\"]) (:use :text \"No ref here.\")])")
        (problems (problemsOf text))
        (out (renderOf text))]
    (do (assert (anyContains? problems "use No ref here.: no :ref") "a use row without a ref is an error")
        (assert (stringContains? out "\n- Every module is pure and opens no socket. (`src/x.asl#goodFn`)\n") "a use row renders as a bullet with its ref")
        true))

fn testCardRestates -> Bool
  (let [(names (list "makeBlockContext" "transitionRevert" "BlockContext"))
        (sigs (list "makeBlockContext sender: Str value: I64 -> BlockContext"))]
    (do (assert (gd/cardRestates? "makeBlockContext, transitionRevert and BlockContext." names sigs) "a name list restates the card")
        (assert (gd/cardRestates? "call makeBlockContext sender: Str value: I64 -> BlockContext now please do it" names sigs) "a whole signature restates the card")
        (assert (not (gd/cardRestates? "Build the context with makeBlockContext before any transition runs." names sigs)) "a sentence about use does not")
        true))

fn testNoFleetSkill -> Bool
  (do (assert (not (fileExists? ".agents/skills/asex-fleet")) "no asex-fleet skill dir exists after --render-rules")
      (assert (not (listAny? (fn [(d String)] -> Bool (stringContains? d "fleet")) (gd/skillDirs! "."))) "no fleet skill dir is rendered")
      true)

fn runTests -> Bool
  (do (assert (testSoundSkill) "testSoundSkill")
      (assert (testMutants) "testMutants")
      (assert (testRenderStable) "testRenderStable")
      (assert (testEmptySectionsOmitted) "testEmptySectionsOmitted")
      (assert (testSymbolDefined) "testSymbolDefined")
      (assert (testMeasuredCost) "testMeasuredCost")
      (assert (testIndex) "testIndex")
      (assert (testNoFleetSkill) "testNoFleetSkill")
      (assert (testUseRows) "testUseRows")
      (assert (testCardRestates) "testCardRestates")
      true)
