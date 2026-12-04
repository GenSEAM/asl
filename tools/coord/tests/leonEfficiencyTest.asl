(module asl-tools/coord/tests/leonEfficiencyTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf) (asl-tools/coord/brief :a bf) (asl-tools/vcs/vcs :a vcs)])

; (:m :ref LEON-EFFICIENCY :do "conductor levers from the 2026-12-03 write-failure audit on node2, one case per lever; every store is a scratch dir under this worktree")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "leonEfficiencyTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

; (:m :ref MERGE-SPEED :do "h: an admission whose train tier limit (5400 s and up) exceeds the conductor kill limit of the ladder row (1800 s) is launched with --limit-s 1800")
fn ! testAdmitLimitFlag root: String -> Bool
  (let [(dir (str root "/h"))
        (_ (dirCreate dir))
        (row "(:admission :on true :jobs 4 :limitS 1800)")
        (_ (fileWrite (str dir "/ladder.asn") (str row "\n")))
        (argv (cd/admitArgvFor! dir "/dev" "sh/H" "/scratch" "H" row))
        (line (stringJoin argv " "))]
    (do (assert (= (cd/admitLimitFor! dir "H") 1800) (str "the conductor kill limit is the row limit: " (stringFromInt64 (cd/admitLimitFor! dir "H"))))
        (assert (stringEndsWith? line " --limit-s 1800") (str "the admission argv caps the train at the conductor limit: " line))
        (assert (stringStartsWith? line "/dev/bin/asl train sh/H --onto HEAD") (str "the argv keeps the train call: " line))
        true))

fn ! cuOf! dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) (pf/cuIn id "missing" "" ""))

fn ! storeWith! root: String name: String units: (List st/Task) cus: (List cd/CUnit) -> String
  (let [(dir (str root "/" name))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (_ (map (fn [(u st/Task)] -> Bool (ok? (st/put! dir u))) units))
        (_ (map (fn [(c cd/CUnit)] -> Bool (ok? (cd/writeCUnit! dir c))) cus))]
    dir)

fn blockedWriteRow id: String -> String
  (str "(:t :unit " (st/q id) " :from writing :to blocked :stage write :model \"m\" :tokens 0 :costUsd 0.000000 :verdict \"escalated\" :ms 0 :at 1)")

; (:m :ref LEON-EFFICIENCY :do "lever a: a unit the writer model escalated (cards-D-17: deps absent, 2 tier hops then 4 more writers) never hops a ladder rung; a plain writer failure on the same lane still hops")
fn ! hopAfter! root: String name: String sig: String -> String
  (let [(c (with (pf/cuIn "E1" "blocked" "" "") :esc 1 :sig sig))
        (dir (storeWith! root name (list (pf/unitIn "E1" "true")) (list c)))
        (_ (cd/ladderHop! (ctxOf dir) c (/ (nowNs) 1000000) (list (blockedWriteRow "E1"))))]
    (cuOf! dir "E1").st)

fn ! testModelEscalatedNoHop root: String -> Bool
  (let [(esc (hopAfter! root "escHop" "modelEscalated: D-17 cannot land: its dependencies are absent from this tree"))
        (plain (hopAfter! root "plainHop" "fail: writer stopped :stop readStreak :lastStep (:turn 12 :op read)"))]
    (do (assert (= esc "blocked") (str "a model escalation stays blocked, no tier hop: " esc))
        (assert (= plain "ready") (str "control: a plain writer failure hops to the next rung: " plain))
        true))

; (:m :ref LEON-EFFICIENCY :do "lever b: D17 owns a path in asl/packages/newPkg, whose manifest.asn the repo tree lacks and M1 owns; D17 has no :after, yet it waits for M1 as cards-D-17 should have waited for cards-D-01")
fn ! depCase! root: String name: String stateD: String stateM: String manifest: Bool -> String
  (let [(repo (str root "/" name "-repo"))
        (_ (dirCreate root))
        (_ (map (fn [(d String)] -> Bool (ok? (dirCreate d))) (list repo (str repo "/asl") (str repo "/asl/packages") (str repo "/asl/packages/newPkg"))))
        (_ (if manifest (ok? (fileWrite (str repo "/asl/packages/newPkg/manifest.asn") "(:package newPkg)\n")) false))
        (maker (with (pf/unitIn "M1" "true") :owns (list "asl/packages/newPkg/manifest.asn" "asl/packages/newPkg/src/core.asl")))
        (user (with (pf/unitIn "D17" "true") :owns (list "asl/packages/newPkg/src/cli.asl")))
        (dir (storeWith! root name (list maker user) (list (pf/cuIn "M1" stateM "" "sh/M1") (pf/cuIn "D17" stateD "" ""))))
        (_ (fileWrite (str dir "/repo.path") repo))
        (_ (cd/step! (ctxOf dir) user 8))]
    (cuOf! dir "D17").st)

fn ! testImplicitPackageDeps root: String -> Bool
  (let [(queuedNoPkg (depCase! root "q0" "queued" "awaitReview" false))
        (readyNoPkg (depCase! root "r0" "ready" "awaitReview" false))
        (queuedPkg (depCase! root "q1" "queued" "awaitReview" true))
        (queuedMerged (depCase! root "q2" "queued" "merged" false))]
    (do (assert (= queuedNoPkg "queued") (str "a unit in a package nobody merged yet waits for the unit owning its manifest: " queuedNoPkg))
        (assert (= readyNoPkg "queued") (str "a ready unit goes back to the dependency wait: " readyNoPkg))
        (assert (= queuedPkg "ready") (str "control: with the manifest on the repo tree it is released: " queuedPkg))
        (assert (= queuedMerged "ready") (str "control: once the maker merged it is released: " queuedMerged))
        true))

; (:m :ref LEON-EFFICIENCY :do "lever c: one admit and one failed write of W1, the writer stopping on readStreak; returns state and failed-write count afterwards")
fn ! failCycle! dir: String -> String
  (let [(ctx (ctxOf dir))
        (u (optionOr (listFind (fn [(x st/Task)] -> Bool (= x.id "W1")) (resultOr (st/readUnits! dir) (list))) (pf/unitIn "missing" "")))
        (_ (cd/step! ctx u 8))
        (c (cuOf! dir "W1"))
        (_ (if (> c.epoch 0) (st/release! dir "W1" c.epoch) (ok "")))
        (_ (if (!= c.st "writing") () (let [(_ (cd/fail! ctx (with c :lane "free") "write" "m" "writer stopped :stop readStreak :lastStep (:turn 12 :op read)" 1))] ())))
        (a (cuOf! dir "W1"))
        (_ (if (= a.st "ready") (ok? (cd/writeCUnit! dir (with a :lane "free" :fails 0))) false))]
    (str a.st " " (stringFromInt64 a.failedWrites)))

fn ! capRun! root: String name: String ladder: String -> (List String)
  (let [(dir (storeWith! root name (list (pf/unitIn "W1" "true")) (list (pf/cuIn "W1" "ready" "" ""))))
        (_ (fileWrite (str dir "/ladder.asn") (str ladder "\n")))]
    (map (fn [(k Int64)] -> String (failCycle! dir)) (list 1 2 3 4)))

fn ! testFailedWritesCap root: String -> Bool
  (let [(capped (capRun! root "failCap" "(:attempts :maxWrites 8 :maxFailedWrites 3)"))
        (open (capRun! root "failOpen" "(:attempts :maxWrites 8)"))
        (dir (str root "/failCap"))
        (c (cuOf! dir "W1"))
        (esc (resultOr (fileReadString (cd/escalationsPath dir)) ""))]
    (do (assert (= (listTake capped 3) (list "ready 1" "ready 2" "ready 3")) (str "each failed write counts, the per-rung reset to fails 0 does not clear it: " (stringJoin capped "|")))
        (assert (and (= (optionOr (listGet capped 3) "") "blocked 3") (= c.sig "failCap: 3 failed writes, last stop readStreak")) (str "the 4th claim is a park naming the failed writes: " (stringJoin capped "|") " " c.sig))
        (assert (stringContains? esc "failCap: 3 failed writes") (str "one escalation asks for a re-plan: " esc))
        (assert (= (optionOr (listGet open 3) "") "ready 4") (str "control: without :maxFailedWrites the 4th write is admitted: " (stringJoin open "|")))
        (assert (not (listEmpty? (cd/attemptsErrors "(:attempts :maxWrites 8 :maxFailedWrites 0)"))) "a failed-write bound below 1 is rejected")
        (assert (listEmpty? (cd/attemptsErrors "(:attempts :maxWrites 8 :maxFailedWrites 3)")) "the key is accepted")
        true))

; (:m :ref LEON-EFFICIENCY :do "lever d: the brief of a unit whose task names one name the tree holds (presentName), one a rebase lost (ghostRefusal?) and one to add (familyOf!) lists the last two as absent and not the first")
fn ! testAbsentNames root: String -> Bool
  (let [(base (str root "/absent"))
        (repo (pf/repoIn base))
        (_ (fileWrite (str repo "/present.asl") "fn presentName -> Bool\n  true\n"))
        (made (let [(r (vcs/stage! repo (list "present.asl")))] (if (= r.code 0) "madeOk" r.text)))
        (store (str base "/store"))
        (u (with (pf/unitIn "AB1" "true") :owns (list "present.asl")))
        (_ (fileWrite (str store "/tasks/AB1.txt") "RETRY: presentName calls ghostRefusal? which is exported; add familyOf! beside it."))
        (brief (cd/briefTask! repo store u ""))
        (note (optionOr (stringSlice brief (optionOr (stringIndexOf brief "(:absentNames") (stringLength brief)) (stringLength brief)) ""))]
    (do (assert (stringContains? made "madeOk") (str "fixture file staged, so git grep sees it: " made))
        (assert (stringContains? note "(:absentNames :names (\"ghostRefusal?\" \"familyOf!\")") (str "the brief names the two names the tree lacks: " note))
        (assert (not (stringContains? note "presentName")) (str "control: a name the tree holds is not listed: " note))
        (assert (= (bf/taskNames "fc/keyIn reads mapAgyModelAndEffort, not README or plain words") (list "keyIn" "mapAgyModelAndEffort")) "qualified names split at /, prose words and capitalised words are no code names")
        true))

; (:m :ref DEPLOY-DRAIN-CLAIMS :do "lever f: while a deploy drains the store (restart file, 1200 s grace) a ready unit is claimed and its write launched, and the drain waits for a running merge but not for a running write")
fn ! testDrainClaims root: String -> Bool
  (let [(dir (storeWith! root "drain" (list (pf/unitIn "R1" "true")) (list (pf/cuIn "R1" "ready" "" ""))))
        (_ (cd/requestRestart! dir 1200))
        (_ (cd/step! (ctxOf dir) (pf/unitIn "R1" "true") 8))
        (r (cuOf! dir "R1"))
        (merging (with (pf/cuIn "M1" "merging" "" "sh/M1") :launched 1))
        (writing (with (pf/cuIn "W1" "writing" "" "sh/W1") :launched 1))]
    (do (assert (cd/draining? dir) "fixture: the store is draining")
        (assert (and (= r.st "writing") (!= r.launched 0)) (str "a draining store still claims a writer and launches its write: " r.st " launched " (stringFromInt64 r.launched)))
        (assert (not (cd/drainWait? merging)) "the restart does not wait for a running merge, the restarted loop polls it from its run row")
        (assert (not (cd/drainWait? writing)) "the restart does not wait for a running write, the restarted loop resumes it")
        (assert (not (cd/drainWait? (with merging :st "admitting"))) "nor for a running admission")
        true))

; (:m :ref LEON-EFFICIENCY :do "lever g: a stale-base train red (TRAIN-REBASE-CURRENT-HEAD) retries while the unit has had fewer than 3 stale rebases and counts each; at 3 the same red is judged on the current head, no fourth staleBase retry")
fn resOfSig sig: String -> cd/Res
  (cd/Res :ok 0 :wt "" :branch "" :model "" :tokens 0 :costMicro 0 :claimedGreen 0 :sig sig :ms 0 :exit 1 :asserts 0 :verdict "fail" :tiers "")

fn ! staleCase! root: String id: String done: Int64 -> cd/CUnit
  (let [(store (str root "/store"))
        (repo (str root "/repo"))
        (ctx (cd/Ctx :dir store :holder "leonEfficiencyTest" :ttlMs 3600000 :maxWait 5 :maxSame 3 :stageSec 60 :maxDesc 50
                     :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8)))
        (_ (pf/sh (str "cd " repo " && git branch -f bx main && echo ok")))
        (baseB (stringTrim (pf/sh (str "git -C " repo " rev-parse --short=9 bx"))))
        (u (with (pf/unitIn id "true") :base "bx"))
        (_ (pf/seedUnit! root (pf/unitIn id "true") "merging" (str id ".txt")))
        (_ (st/put! store u))
        (epoch (match (st/claim! store id "leonEfficiencyTest" 3600000) ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0)))
        (c0 (cuOf! store id))
        (c (with c0 :st "merging" :epoch epoch :launched 1 :sig "train baseRed: asl/b/bTest.asl" :staleRebases done))
        (_ (cd/writeCUnit! store c))
        (_ (dirCreate (cd/runsDir store)))
        (_ (fileWrite (cd/mergeBasePath store id) (str baseB "\n")))
        (_ (pf/sh (str "cd " repo " && git branch -f bx sh/" id " && echo ok")))
        (_ (cd/finish! ctx u c (resOfSig "train baseRed: asl/b/bTest.asl")))]
    (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! store)) (pf/cuIn id "absent" "" "")))

fn ! testStaleRebaseCap root0: String -> Bool
  (let [(root (str root0 "/stale"))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (fileWrite (str store "/ladder.asn") "(:conductor :redNoRetry true)\n(:mergeRed :fixRounds 2)\n"))
        (fresh (staleCase! root "S1" 0))
        (capped (staleCase! root "S2" 3))
        (t2 (optionOr (listLast (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:t :unit \"S2\" ")) (pf/journalLines store))) ""))]
    (do (assert (not (stringEmpty? repo)) "fixture repo")
        (assert (and (= fresh.st "merging") (and (= fresh.launched 1) (= fresh.staleRebases 1))) (str "a first stale-base red retries and is counted: " fresh.st " " (stringFromInt64 fresh.staleRebases)))
        (assert (not (stringContains? t2 "staleBase")) (str "after 3 stale rebases no fourth staleBase retry: " t2))
        true))

fn ! runTests -> Bool
  (let [(root (pf/scratch "leonEfficiency" "e"))
        (_ (pf/cleanup root))
        (a (testModelEscalatedNoHop root))
        (b (testImplicitPackageDeps root))
        (c (testFailedWritesCap root))
        (d (testAbsentNames root))
        (f (testDrainClaims root))
        (g (testStaleRebaseCap root))
        (h (testAdmitLimitFlag root))
        (_ (pf/cleanup root))]
    (do (assert a "lever a")
        (assert b "lever b")
        (assert c "lever c")
        (assert d "lever d")
        (assert f "DEPLOY-DRAIN-CLAIMS")
        (assert g "lever g")
        (assert h "lever h")
        true))
