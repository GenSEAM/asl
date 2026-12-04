(module asl-tools/coord/tests/metaPrecheckWriteTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref META-PRECHECK-WRITE :do "the write stage runs the meta audit on the files the branch changed: a (:m) form followed by a blank line does not leave writing and the next writer turn is told file:line, a clean file leaves it, a worktree without a meta spec checks nothing")
fn n x: Int64 -> String
  (stringFromInt64 x)

fn ! readOr p: String -> String
  (resultOr (fileReadString p) "")

fn ! linesOf path: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines (readOr path))))

fn gateOf root: String -> String
  (str (fr/stubHostPath) " test " root "/gcheck.asl")

fn ! rootFor name: String -> String
  (let [(root (pf/scratch "metaPre" name))
        (_ (pf/cleanup root))
        (_ (dirCreate root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (str root "/gcheck.asl") "echo \"assert 1\"\n"))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (fileWrite (cd/worktreesPath store) (str root "/wts")))]
    root)

fn ! cuNow root: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! (str root "/store"))) (pf/cuIn id "absent" "" ""))

fn badSrc -> String
  "fn a -> Int64\n  1\n; (:m :do \"x\")\n"

; (:m :ref META-BLANK-AFTER-M :do "the mechanical defect: a blank line between the (:m) comment and its definition")
fn blankSrc -> String
  "; (:m :do \"x\")\n\nfn a -> Int64\n  1\n"

fn goodSrc -> String
  "; (:m :do \"x\")\nfn a -> Int64\n  1\n"

; (:m :do "one write stage with a stand-in writer that writes meta.asn from the real tree and asl/x.asl with src")
fn ! write! root: String u: st/Task src: String withSpec: Bool -> cd/Res
  (let [(store (str root "/store"))
        (spec (readOr (str (pf/here) "/asl/grammar/meta.asn")))
        (rc (cd/realCfg (list "--repo" (str root "/repo") "--home" (str root "/home") "--worktrees" (str root "/wts")) store))
        (run (fn [(rcx cd/RealCfg) (lane String) (id String) (prof String) (p String) (task String) (owns (List String)) (gates (List String)) (extra String)] -> fr/Done
               (let [(_ (fileAppend (str root "/calls-" id) "call\n"))
                     (_ (fileWrite (str root "/task-" id) task))
                     (_ (dirCreate (str p "/asl/grammar")))
                     (_ (if withSpec (fileWrite (str p "/asl/grammar/meta.asn") spec) (ok ())))
                     (_ (fileWrite (str p "/asl/x.asl") src))
                     (_ (pf/sh (str "cd " p " && git add -A && git -c user.email=t@example.invalid -c user.name=t commit -qm '(:c :a t :do writer :g none :ev (T))'")))]
                 (fr/Done :idx 0 :exit 0 :out "" :ms 0 :verdict "exit"))))]
    (cd/writeResWith run rc store u (cuNow root u.id)))

fn ! unitOf root: String id: String -> st/Task
  (with (pf/unitIn id (gateOf root)) :owns (list "asl/x.asl" "asl/grammar/meta.asn"))

fn ! runTests -> Bool
  (let [(root (rootFor "a"))
        (store (str root "/store"))
        (u (unitOf root "M1"))
        (_ (pf/seedUnit! root u "writing" ""))
        (bad (write! root u (badSrc) true))
        (debt (cd/gatesFailureAt! store "M1" (str root "/wts/asex-M1")))
        (calls1 (linesOf (str root "/calls-M1")))
        (good (write! root u (goodSrc) true))
        (task2 (readOr (str root "/task-M1")))
        (ns (unitOf root "M2"))
        (_ (pf/seedUnit! root ns "writing" ""))
        (nospec (write! root ns (badSrc) false))
        (bu (unitOf root "M3"))
        (_ (pf/seedUnit! root bu "writing" ""))
        (blank (write! root bu (blankSrc) true))
        (journal (readOr (cd/journalPath store)))
        (fixed (readOr (str root "/wts/asex-M3/asl/x.asl")))
        (_ (pf/cleanup root))]
    (do (assert (and (= bad.ok 0) (stringStartsWith? bad.sig "metaPrecheck: ")) (str "a (:m) form followed by a blank line does not leave writing: ok " (n bad.ok) " " bad.sig))
        (assert (stringContains? bad.sig "asl/x.asl:3 definitionMissing") (str "the finding names file:line and kind: " bad.sig))
        (assert (not (cd/ladderHopSig? bad.sig)) "the meta finding is the writer's own fix turn, no ladder hop")
        (assert (stringContains? debt "metaPrecheck: ") (str "the finding is the gates debt at the branch head, so the next turn is a fix round: " debt))
        (assert (and (= calls1 1) (= good.ok 1)) (str "the fix turn runs the writer and a clean file leaves writing: calls " (n calls1) " ok " (n good.ok) " " good.sig))
        (assert (stringContains? task2 "(:fixRound :gatesFailed \"metaPrecheck: ") (str "the fix turn's task carries the finding: " task2))
        (assert (and (= blank.ok 1) (= blank.sig "")) (str "a blank line after a (:m) comment is repaired, not a fix turn: ok " (n blank.ok) " " blank.sig " journal " journal))
        (assert (not (stringContains? fixed "\n\n")) (str "the worktree file holds the repaired text: " fixed))
        (assert (stringContains? journal "(:repaired :meta 1 :unit \"M3\"") (str "the repair is journaled: " journal))
        (assert (= nospec.ok 1) (str "a worktree with no meta spec checks nothing: " nospec.sig))
        true))
