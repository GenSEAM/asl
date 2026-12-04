(module asl-tools/coord/tests/staleRecreateVacuousTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref WT-DIRTY-RECREATE :do "a stale recreate in a worktree holding an untracked file the target commit tracks succeeds and reports the path; row two: a second vacuousGate verdict parks the unit, the first still retries")
fn n x: Int64 -> String
  (stringFromInt64 x)

fn ! sh! cmd: String -> (Pair Int64 String)
  (let [(d (fr/runOneLimited (fr/job (list "/bin/sh" "-c" cmd) "." (fr/childEnv (list))) (fr/limits 120 0)))]
    (pair d.exit d.out))

fn ! readOr p: String -> String
  (resultOr (fileReadString p) "")

fn ! testRecreate -> Bool
  (let [(root (pf/scratch "staleRecreate" "r"))
        (_ (pf/cleanup root))
        (_ (dirCreate root))
        (repo (str root "/repo"))
        (wt (str root "/wts/asex-R1"))
        (store (str root "/store"))
        (_ (dirCreate store))
        (setup (sh! (str "set -e; mkdir -p " root "/wts; git init -q -b main " repo "; cd " repo "; git config user.email t@e.invalid; git config user.name t; echo a > x.txt; git add x.txt; git commit -qm c0; git branch sh/R1; git worktree add -q " wt " sh/R1; cd " wt "; echo unit > x.txt; git commit -qam unit; cd " repo "; echo main > x.txt; echo tracked > new.txt; git add x.txt new.txt; git commit -qm main; cd " wt "; echo mine > new.txt; echo ok")))
        (rc (cd/realCfg (list "--repo" repo "--home" (str root "/home") "--worktrees" (str root "/wts")) store))
        (u (st/Task :id "R1" :owns (list "x.txt") :reads (list) :gate "" :channel "free" :model "" :base "main" :after (list) :st "queued" :epoch 0 :receipt ""))
        (res (cd/freshBase! rc u wt))
        (head (stringTrim (cd/gitOut wt (list "rev-parse" "HEAD")).out))
        (mainHead (stringTrim (cd/gitOut repo (list "rev-parse" "main")).out))
        (tracked (readOr (str wt "/new.txt")))
        (arch (pairSecond (sh! (str "cat " wt "/.git 2>/dev/null | head -1; ls $(git -C " wt " rev-parse --absolute-git-dir)/recreateArchive | wc -l"))))
        (journal (readOr (cd/journalPath store)))
        (_ (pf/cleanup root))]
    (do (assert (and (= (pairFirst setup) 0) (stringContains? (pairSecond setup) "ok")) (str "fixture: unit rebase conflicts and the worktree holds an untracked file main tracks: " (pairSecond setup)))
        (assert (ok? res) (str "recreate succeeds: " (match res ((ok p) p) ((err e) e))))
        (assert (= head mainHead) "the recreated branch is at the target commit")
        (assert (= (stringTrim tracked) "tracked") (str "the tracked content is checked out: " tracked))
        (assert (stringContains? journal (str "(:recreateCleaned :unit \"R1\" :paths 1)")) (str "the row reports 1 path: " journal))
        (assert (stringContains? arch "1") (str "the untracked file is archived, not deleted: " arch))
        true))

fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "staleRecreateVacuousTest" :ttlMs 600000 :maxWait 0 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn resOf sig: String -> cd/Res
  (cd/Res :tiers "" :ok 0 :wt "" :branch "" :model "" :tokens 0 :costMicro 0 :claimedGreen 0 :sig sig :ms 0 :exit 0 :asserts 0 :verdict "")

fn ! testVacuous -> Bool
  (let [(root (pf/scratch "vacuousTwice" "w"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (u (pf/unitIn "V1" "g"))
        (wt (pf/seedUnit! root u "writing" "impl.txt"))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (fileWrite (cd/worktreesPath store) (str root "/wts")))
        (ctx (ctxOf store))
        (sig "vacuousGate: g")
        (epoch (match (st/claim! store "V1" "staleRecreateVacuousTest" 600000) ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0)))
        (cw (with (pf/cuIn "V1" "writing" wt "sh/V1") :epoch epoch :launched 1))
        (_ (cd/writeCUnit! store cw))
        (_ (cd/finish! ctx u cw (resOf sig)))
        (st1 (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id "V1")) (cd/readCUnits! store)) cw))
        (j1 (readOr (cd/journalPath store)))
        (_ (cd/finish! ctx u (with cw :st "writing") (resOf sig)))
        (st2 (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id "V1")) (cd/readCUnits! store)) cw))
        (j2 (readOr (cd/journalPath store)))
        (cnt (cd/vacuousBump! ctx cw))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and (= st1.st "blocked") (stringStartsWith? st1.sig "vacuousGate")) (str "one vacuous verdict stays a blocked retryable unit: " st1.st " " st1.sig))
        (assert (not (stringContains? j1 ":specPark")) "no park row after the first verdict")
        (assert (and (= st2.st "needsPlan") (stringStartsWith? st2.sig "spec: vacuous twice: needs a structural gate")) (str "the second verdict parks the unit with a spec verdict: " st2.st " " st2.sig))
        (assert (stringContains? j2 "(:specPark :unit \"V1\" :why vacuousTwice)") (str "one specPark row: " j2))
        (assert (= st2.failedWrites st1.failedWrites) "the park is uncharged")
        (assert (= cnt 3) (str "verdicts are counted one per finish: " (n cnt)))
        (assert (and (cd/vacuousTwice? 2) (not (cd/vacuousTwice? 1))) "the decision: second, not first")
        (assert stubGone "stand-in host removed")
        true))

fn ! runTests -> Bool
  (let [(a (testRecreate))
        (b (testVacuous))]
    (and a b))
