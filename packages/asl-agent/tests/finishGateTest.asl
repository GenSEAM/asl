(module aslAgent/tests/finishGateTest
  :x [runTests]
  :i [(aslAgent/finishGate :a fg)])

; (:m :ref LEON-FINISH-GATE :do "one fixture per defect kind, each built from a real :miss example of leonLoss-20261126.asn; each yields exactly its kind, the (clean) session yields none")
fn kindOf row: String -> String
  (let [at (optionOr (stringIndexOf row ":kind ") 0)
        rest (optionOr (stringSlice row (+ at 6) (stringLength row)) "")]
    (optionOr (listHead (stringSplit rest " ")) ""))

fn kinds rows: (List String) -> String
  (stringJoin (map kindOf rows) ",")

fn edit seq: Int64 path: String -> fg/LogEntry
  (fg/logOf seq "edit" path)

fn gate seq: Int64 cmd: String exit: Int64 asserts: Int64 reverted: Bool -> fg/GateRun
  (fg/gateRunOf seq cmd exit asserts reverted)

fn goodGates -> (List fg/GateRun)
  (list (gate 3 "./bin/asl test asl/packages/asl-gateway/tests/configTest.asl" 0 12 false)
    (gate 4 "./bin/asl test asl/packages/asl-gateway/tests/configTest.asl" 1 12 true))

fn gateCmd -> String
  "./bin/asl test asl/packages/asl-gateway/tests/configTest.asl"

fn ownsGw -> (List String)
  (list "asl/packages/asl-gateway/src/config.asl" "asl/packages/asl-gateway/tests/configTest.asl")

fn gwDiff -> (List fg/Hunk)
  (list (fg/hunkOf "asl/packages/asl-gateway/src/config.asl" "fn providerEndpoint name: String -> String" "")
    (fg/hunkOf "asl/packages/asl-gateway/tests/configTest.asl" "assert providerEndpoint" ""))

fn gwBrief -> String
  "- add providerEndpoint to config.asl\n- prove it in configTest.asl\n"

fn gwLog -> (List fg/LogEntry)
  (list (edit 1 "asl/packages/asl-gateway/src/config.asl") (edit 2 "asl/packages/asl-gateway/tests/configTest.asl"))

fn gwFacts brief: String owns: (List String) diff: (List fg/Hunk) log: (List fg/LogEntry) gates: (List fg/GateRun) fns: (List fg/FnUse) checkExit: Int64 checkOut: String -> fg/Facts
  (fg/factsOf brief owns diff log gates (list (gateCmd)) fns checkExit checkOut)

fn calledFn -> (List fg/FnUse)
  (list (fg/fnUseOf "providerEndpoint" "asl/packages/asl-gateway/src/config.asl" true 2))

fn clean -> fg/Facts
  (gwFacts (gwBrief) (ownsGw) (gwDiff) (gwLog) (goodGates) (calledFn) 0 "")

; (:m :do "DOCS-SMALL-PKGS: the brief asks for (:doc ...) rows, the diff adds none")
fn docsSmallPkgs -> fg/Facts
  (gwFacts (str (gwBrief) "- add (:doc :symbol ... :text ...) rows for the 31 undocumented exported functions\n")
    (ownsGw) (gwDiff) (gwLog) (goodGates) (calledFn) 0 "")

; (:m :do "synDs41Flash (noChange): gate run, no diff")
fn noChange -> fg/Facts
  (gwFacts (gwBrief) (ownsGw) (list) (list (fg/logOf 1 "read" "asl/packages/asl-gateway/src/config.asl")) (list (gate 2 (gateCmd) 0 12 false)) (list) 0 "")

; (:m :do "the edit came after the only gate run")
fn editAfterGate -> fg/Facts
  (gwFacts (gwBrief) (ownsGw) (gwDiff) (list (edit 1 "asl/packages/asl-gateway/src/config.asl") (edit 5 "asl/packages/asl-gateway/tests/configTest.asl"))
    (list (gate 3 (gateCmd) 0 12 false) (gate 4 (gateCmd) 1 12 true)) (calledFn) 0 "")

; (:m :do "CLIREBUILD-SIGTYPE-GATE: exits 0 on the merge-base with 43 executed asserts")
fn cliRebuildGreenOnBase -> fg/Facts
  (gwFacts (gwBrief) (ownsGw) (gwDiff) (gwLog) (list (gate 3 (gateCmd) 0 43 false) (gate 4 (gateCmd) 0 43 true)) (calledFn) 0 "")

fn neverReverted -> fg/Facts
  (gwFacts (gwBrief) (ownsGw) (gwDiff) (gwLog) (list (gate 3 (gateCmd) 0 43 false)) (calledFn) 0 "")

; (:m :do "AUD3-GW-ENDPOINTS-A: the asl-know card regenerated outside this unit's :owns")
fn aud3OutsideOwns -> fg/Facts
  (gwFacts (gwBrief) (ownsGw)
    (listAppend (gwDiff) (list (fg/hunkOf "asl/packages/asl-know/cards/asl-cli.asn" "(:card storeHardCapFor!)" "(:card storeHardCapFor)")))
    (gwLog) (goodGates) (calledFn) 0 "")

; (:m :do "LL-BUF-RT: a card inside :owns replaced instead of appended")
fn cardReplaced -> fg/Facts
  (gwFacts (gwBrief) (list "asl/packages/asl-gateway/" "asl/packages/asl-know/cards/")
    (listAppend (gwDiff) (list (fg/hunkOf "asl/packages/asl-know/cards/asl-core.asn" "(:card bufRt)" "(:card closureSpec)")))
    (gwLog) (goodGates) (calledFn) 0 "")

; (:m :do "AUD3-GW-ENDPOINTS-A: providerEndpoint does I/O but is declared fn, not fn !")
fn aud3FnNotBang -> fg/Facts
  (gwFacts (gwBrief) (ownsGw) (gwDiff) (gwLog) (goodGates) (calledFn) 1
    "config.asl:12 effect: providerEndpoint does envGet, fileReadString but is declared fn, not fn !\n")

; (:m :do "GWCG-SERVING: gatewayConfigReplace! has no caller outside tests")
fn gwcgUnwired -> fg/Facts
  (gwFacts (gwBrief) (ownsGw) (gwDiff) (gwLog) (goodGates)
    (list (fg/fnUseOf "gatewayConfigReplace!" "asl/packages/asl-gateway/src/config.asl" true 0)) 0 "")

fn only facts: fg/Facts kind: String -> Bool
  (= (kinds (fg/finishBlocks facts)) kind)

fn testAtoms -> Bool
  (let [atoms (fg/briefAtoms "intro\n- one thing\n2. two thing\n* three\n(:u :do (\"alpha x\" \"beta y\") :first \"zed\")")
        toks (fg/atomTokens "add (:doc :symbol ...) to foo.asl and fooBar! per DOCS-SMALL-PKGS in src/x")]
    (and (= (listLength atoms) 5)
      (and (listContains? atoms "alpha x")
        (and (listContains? toks ":doc") (and (listContains? toks "foo.asl") (and (listContains? toks "fooBar!") (listContains? toks "DOCS-SMALL-PKGS")))))))

fn testRowShape -> Bool
  (let [rows (fg/finishBlocks (aud3FnNotBang))
        row (optionOr (listHead rows) "")]
    (and (stringStartsWith? row "(:finishBlock :kind checkFails :why \"")
      (and (stringContains? row "\" :fix \"") (stringEndsWith? row "\")"))))

fn ! runTests -> Bool
  (do
    (assert (testAtoms) "brief atoms and cited tokens parse")
    (assert (listEmpty? (fg/finishBlocks (clean))) "a (clean) session yields no block")
    (assert (only (docsSmallPkgs) "atomsUndone") "DOCS-SMALL-PKGS: atom with no hunk and no gate is blocked")
    (assert (only (noChange) "noEditOrUnrun") "synDs41Flash (noChange): empty diff is blocked")
    (assert (only (editAfterGate) "noEditOrUnrun") "gate run before the last edit is blocked")
    (assert (only (cliRebuildGreenOnBase) "redBeforeMissing") "CLIREBUILD-SIGTYPE-GATE: gate green on base is blocked")
    (assert (only (neverReverted) "redBeforeMissing") "gate never run with the change reverted is blocked")
    (assert (only (aud3OutsideOwns) "outsideOwns") "AUD3-GW-ENDPOINTS-A: card outside :owns is blocked")
    (assert (only (cardReplaced) "outsideOwns") "card replaced instead of appended is blocked")
    (assert (only (aud3FnNotBang) "checkFails") "AUD3-GW-ENDPOINTS-A: fn vs fn ! check output is blocked")
    (assert (only (gwcgUnwired) "unwired") "GWCG-SERVING: new fn with no caller is blocked")
    (assert (testRowShape) "block row shape")
    true)
