(module asl-tools/coord/tests/rebriefBranchTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref REBRIEF-KEEPS-BRANCH-READMITS :do "gate: a rebrief of a unit with a branch whose tasks/ID.txt, owns and gate already equal the row (the import refresh wrote them first) still archives the branch and clears it from the unit, so the next stage is a write, not the admit of the unchanged branch")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "rebriefBranchTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuOf! dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) (pf/cuIn id "missing" "" ""))

fn ! runTests -> Bool
  (let [(root (pf/scratch "rebriefBranch" "t"))
        (_ (pf/cleanup root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) (pf/repoIn root)))
        (_ (fileWrite (str store "/worktrees.path") (str root "/wts\n")))
        (u (with (pf/unitIn "B1" "true") :owns (list "b.txt")))
        (wt (pf/seedUnit! root u "blocked" "b.txt"))
        (_ (dirCreate (str store "/tasks")))
        (_ (fileWrite (str store "/tasks/B1.txt") "new task of B1"))
        (rows (str root "/new.asn"))
        (_ (fileWrite rows "(:u :id B1 :auto true :do \"new task of B1\" :owns (\"b.txt\") :gate \"true\")\n"))
        (before (cuOf! store "B1"))
        (_ (cd/requestRebrief! store (list "B1") rows))
        (done (cd/rebriefDrain! (ctxOf store)))
        (after (cuOf! store "B1"))
        (j (resultOr (fileReadString (str store "/journal.asn")) ""))
        (_ (pf/cleanup root))]
    (do (assert (not (stringEmpty? wt)) "fixture: a unit branch with a commit")
        (assert (= before.branch "sh/B1") (str "fixture: the unit carries its branch: " before.branch))
        (assert (= done 1) "the rebrief applies")
        (assert (stringEmpty? after.branch) (str "branch: " after.branch " st " after.st " j " j))
        (assert (stringContains? j ":branch archived") (str "the old branch is archived: " j))
        (assert (= after.st "queued") (str "the unit is briefed again: " after.st))
        true))
