(module asl-tools/coord/tests/operatorFixTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/vcs/vcs :a vcs) (aslGateway/subPace :a sp) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

fn ! readOr p: String -> String
  (resultOr (fileReadString p) "")

fn ctxOf store: String -> cd/Ctx
  (cd/Ctx :dir store :holder "operatorFixTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuNow store: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! store)) (pf/cuIn id "absent" "" ""))

fn ! journalRows store: String head: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringStartsWith? l head)) (stringLines (readOr (cd/journalPath store))))

fn patchText newLine: String oldLine: String -> String
  (str "diff --git a/notes.txt b/notes.txt\n--- a/notes.txt\n+++ b/notes.txt\n@@ -1,2 +1,2 @@\n-" oldLine "\n+" newLine "\n second line\n")

; (:m :ref COND-TRACK :do "gate: operatorFix on a unit blocked after a review finding applies an annotation-only patch as one commit on the unit branch, clears the finding (signature, owed fix round, fail count, prior notes), journals kind annotation with the sha and the finding, and moves the unit to admitting; a patch with a code hunk is refused with a journal row and changes nothing")
fn ! runTests -> Bool
  (let [(root (pf/scratch "operatorFix" "o"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (u (pf/unitIn "OF" (pf/gate1)))
        (wt (pf/seedUnit! root u "blocked" "impl.txt"))
        (_ (fileWrite (str wt "/notes.txt") "; old note\nsecond line\n"))
        (seeded (vcs/commitWith! wt wt repo (list "notes.txt") "(:c :a t :do notes :g none :ev (OF))" "commit"))
        (_ (cd/writeCUnit! store (with (cuNow store "OF") :sig "review: stale note above admitReuse" :fails 2 :owed 1 :esc 1)))
        (_ (dirCreate (cd/runsDir store)))
        (_ (fileWrite (cd/runPath store "OF" "prior" "txt") "free\treview: stale note above admitReuse\n"))
        (okPatch (str root "/ok.patch"))
        (codePatch (str root "/code.patch"))
        (_ (fileWrite okPatch (patchText "; new note" "; old note")))
        (_ (fileWrite codePatch (patchText "code changed" "; old note")))
        (headBefore (vcs/head! wt))
        (asked1 (cd/requestOperatorFix! store (list "OF") codePatch "x"))
        (n1 (cd/operatorFixDrain! (ctxOf store)))
        (afterCode (cuNow store "OF"))
        (headCode (vcs/head! wt))
        (refused (journalRows store "(:operatorFix :unit \"OF\" :refused \"codeHunk\""))
        (asked2 (cd/requestOperatorFix! store (list "OF") okPatch "stale note above admitReuse"))
        (n2 (cd/operatorFixDrain! (ctxOf store)))
        (after (cuNow store "OF"))
        (headAfter (vcs/head! wt))
        (applied (journalRows store "(:operatorFix :by operator :kind annotation :unit \"OF\" "))
        (appliedRow (optionOr (listHead applied) ""))
        (sha (stringReplace (sp/tokAfter appliedRow ":sha") "\"" ""))
        (toWriting (journalRows store "(:t :unit \"OF\" :from blocked :to writing "))
        (notes (readOr (str wt "/notes.txt")))
        (prior (readOr (cd/runPath store "OF" "prior" "txt")))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (= seeded.code 0) (str "the fixture commit landed: " seeded.text))
        (assert (and asked1 (= n1 0) (= afterCode.st "blocked") (= headCode.text headBefore.text)) (str "a patch with a code hunk is refused and changes nothing: " (stringFromInt64 n1) " " afterCode.st))
        (assert (= (listLength refused) 1) "one refused row names codeHunk")
        (assert (and asked2 (= n2 1) (= after.st "admitting")) (str "the annotation patch moves the unit to admitting: " (stringFromInt64 n2) " " after.st))
        (assert (and (!= headAfter.text headBefore.text) (not (stringEmpty? sha)) (stringContains? headAfter.text sha)) (str "one new commit on the unit branch, named by the row: " sha " " headAfter.text))
        (assert (stringContains? notes "; new note") (str "the annotation is in the worktree: " notes))
        (assert (and (stringEmpty? after.sig) (= after.owed 0) (= after.fails 0) (= after.esc 0) (stringEmpty? prior)) (str "the finding is resolved: sig " after.sig " owed " (stringFromInt64 after.owed) " fails " (stringFromInt64 after.fails)))
        (assert (and (= (listLength applied) 1) (stringContains? appliedRow ":finding \"stale note above admitReuse\"")) (str "one operatorFix row with the sha and the finding: " (stringJoin applied " | ")))
        (assert (listEmpty? toWriting) "no writer claim")
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
