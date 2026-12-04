(module asl-tools/coord/tests/admitBaseRedTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref ADMIT-BASERED-UNCHARGED :do "stand-in dev host: its test word is red (prints FAIL PATH, exit 1) unless .git/testGreen exists")
fn standIn -> String
  "#!/bin/sh\nD=$(cd \"$(dirname \"$0\")/..\" && pwd)\nif [ \"$1\" = test ]; then if [ -f \"$D/.git/testGreen\" ]; then echo \"(:gate)\"; echo \"1 assertion(s) executed (1 passed)\"; exit 0; fi; echo \"FAIL $2\"; exit 1; fi\nexit 0\n"

fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "admitBaseRedTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuOf! dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) (pf/cuIn id "missing" "" ""))

fn ! rowsOf dir: String head: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (stringStartsWith? l head)) (stringLines (resultOr (fileReadString (cd/journalPath dir)) ""))))

fn redSig key: String -> String
  (str "admitRed: (\"asl/p/tests/gTest.asl\" \"sh/A1\" 1 14 :kind suite :why only :err (\"asl/p/tests/gTest.asl:1:1: ERR_ASSERT: assertion failed: " key "\"))")

fn ! testRun root: String -> Bool
  (let [(repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (dev (pf/devCloneFor! root))
        (_ (fileWrite (cd/devRepoPath store) (str dev "\n")))
        (_ (fileWrite (str dev "/bin/asl") (standIn)))
        (rc (cd/realCfg (list "--repo" repo "--dev-repo" dev "--dev" "dev" "--worktrees" (str root "/wts") "--home" (str root "/home")) store))
        (u (pf/unitIn "A1" "true"))
        (_ (st/put! store u))
        (_ (cd/writeCUnit! store (with (pf/cuIn "A1" "admitting" "" "sh/A1") :launched 1)))
        (ctx (ctxOf store))
        (plain (redSig ""))
        (refused (with (cd/failRes "") :verdict "refused" :sig plain))
        (mixed (with (cd/failRes "") :verdict "refused" :sig (str plain " (\"mergeCheck abc\" \"sh/A1\" 1 0 :kind mergeCheck :why only)")))
        (keyed (with (cd/failRes "") :verdict "refused" :sig (redSig "dupkey")))
        (onBase (cd/admitBaseWait! rc refused))
        (keyedBase (cd/admitBaseWait! rc keyed))
        (mixedBase (cd/admitBaseWait! rc mixed))
        (_ (fileWrite (str dev "/.git/testGreen") "1"))
        (greenBase (cd/admitBaseWait! rc refused))
        (_ (cd/admitFinish! ctx u (cuOf! store "A1") onBase))
        (held (cuOf! store "A1"))
        (roundsHeld (cd/admitRounds! store "A1"))
        (waitRows (rowsOf store "(:baseWait :unit \"A1\" "))
        (_ (cd/tick! ctx))
        (sameHead (cuOf! store "A1"))
        (_ (pf/sh (str "cd " dev " && echo w >> wake.txt && git add -A && git -c user.email=t@example.invalid -c user.name=t commit -qm wake && echo wakeOk")))
        (_ (cd/tick! ctx))
        (woke (cuOf! store "A1"))
        (roundsWoke (cd/admitRounds! store "A1"))
        (staleRows (+ (rowsOf store "(:queueStale ") (+ (rowsOf store "(:stuck ") (rowsOf store "(:admission :unit \"A1\" :action fixRound"))))
        (_ (cd/writeCUnit! store (with (pf/cuIn "A1" "admitting" "" "sh/A1") :launched 1)))
        (_ (cd/admitFinish! ctx u (cuOf! store "A1") greenBase))
        (charged (cuOf! store "A1"))
        (roundsCharged (cd/admitRounds! store "A1"))]
    (do (assert (= (cd/admitRedPathsOf plain) (list "asl/p/tests/gTest.asl")) (str "suite rows give their paths: " (stringJoin (cd/admitRedPathsOf plain) ",")))
        (assert (listEmpty? (cd/admitRedPathsOf (str plain " (\"mergeCheck abc\" \"sh/A1\" 1 0 :kind mergeCheck :why only)"))) "a mergeCheck row among the reds gives no base-wait candidates")
        (assert (= (cd/admitRedKeyOf (redSig "dupkey") "asl/p/tests/gTest.asl") "dupkey") "the key is the first assertion text of the suite row")
        (assert (and (= onBase.verdict "baseWait") (stringStartsWith? onBase.sig "admit baseRed: ")) (str "a suite red on the dev head too is baseWait: " onBase.verdict " " onBase.sig))
        (assert (= keyedBase.verdict "refused") "red on the dev head at another signature stays refused")
        (assert (= mixedBase.verdict "refused") "a branch's own mergeCheck red stays refused")
        (assert (= greenBase.verdict "refused") "green on the dev head stays refused")
        (assert (and (= held.st "admitting") (and (= held.launched 0) (stringStartsWith? held.await "baseRed:"))) (str "baseWait holds the unit at admitting: " (cd/renderCUnit held)))
        (assert (and (= roundsHeld 0) (= waitRows 1)) (str "no fix round charged, one baseWait row naming it: " (stringFromInt64 roundsHeld) " " (stringFromInt64 waitRows)))
        (assert (and (= sameHead.st "admitting") (= sameHead.launched 0) (stringStartsWith? sameHead.await "baseRed:")) (str "a tick on an unchanged dev head leaves the hold: " (cd/renderCUnit sameHead)))
        (assert (and (= woke.st "admitting") (= woke.launched 1) (stringEmpty? woke.await)) (str "once the dev head moves a tick re-admits the unit: " (cd/renderCUnit woke)))
        (assert (and (= roundsWoke 0) (= staleRows 0)) (str "no round, queueStale or stuck row for the hold: " (stringFromInt64 roundsWoke) " " (stringFromInt64 staleRows)))
        (assert (and (= charged.st "ready") (= roundsCharged 1)) (str "a red only on the branch is charged a round as before: " charged.st " " (stringFromInt64 roundsCharged)))
        true))

fn ! runTests -> Bool
  (let [(root (pf/scratch "admitBaseRed" "a"))
        (_ (pf/cleanup root))
        (ok (testRun root))
        (_ (pf/cleanup root))]
    ok)
