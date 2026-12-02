(module asl-tools/coord/tests/trainRebaseHeadTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref TRAIN-REBASE-CURRENT-HEAD :do "a train red recorded on base B whose dev head has since moved to H is a stale-base red: finish! rebases the unit onto H and retries it (merging, launched) spending neither a failure count nor a mergeRed fix round, and the kept merge.base is rewritten to H; a baseRed result at a moved base is likewise retried instead of held on the new head. The base is a branch bx the test moves with git branch -f; redNoRetry and a mergeRed round are on so the old path would send the attributable red to the writer")
fn ctxFor root: String -> cd/Ctx
  (cd/Ctx :dir (str root "/store") :holder "trbTest" :ttlMs 3600000 :maxWait 5 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuNow root: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! (str root "/store"))) (pf/cuIn id "absent" "" ""))

fn resOf sig: String -> cd/Res
  (cd/Res :ok 0 :wt "" :branch "" :model "" :tokens 0 :costMicro 0 :claimedGreen 0 :sig sig :ms 0 :exit 1 :asserts 0 :verdict "fail" :tiers "")

fn ! rev root: String ref: String -> String
  (stringTrim (pf/sh (str "git -C " root "/repo rev-parse --short=9 " ref)))

fn red -> String
  "train red: asl/a/aTest.asl"

fn baseRedSig -> String
  "train baseRed: asl/b/bTest.asl"

fn redOut branch: String err: String -> String
  (str "(:redLive \"asl/a/aTest.asl\" 1 7 :kind suite :err (\"ERR_ASSERT: " err "\"))\n"
       "(:train :head \"abc\" :merged \"def\" :branches (\"sh/R1\") :changed 1 :selected 1 :cached 0 :ran 1 :green 0 :invariants 0 :red ((\"asl/a/aTest.asl\" \"" branch "\" 1 7 :kind suite :why only :err (\"ERR_ASSERT: " err "\"))) :preexisting () :assertLoss () :baseKnown 0 :knownRed () :blocked (:fresh 1 :preexisting 0) :seconds 9)\n")

fn ! attempt! root: String id: String sig: String out: String -> Bool
  (let [(store (str root "/store"))
        (tdir (cd/trainsDir store id))
        (_ (dirCreate (str store "/trains")))
        (_ (dirCreate tdir))]
    (ok? (fileWrite (str tdir "/000001.out")
                    (str "(:trainAttempt :unit " (st/q id) " :n 1 :branch " (st/q (str "sh/" id)) " :at 1 :exit 1 :ms 5 :verdict \"exit\" :sig " (st/q sig) ")\n" out))))

fn ! merging! root: String id: String sig: String -> cd/CUnit
  (let [(store (str root "/store"))
        (c0 (cuNow root id))
        (epoch (if (> c0.epoch 0) c0.epoch (match (st/claim! store id "trbTest" 3600000) ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0))))
        (c (with c0 :st "merging" :epoch epoch :launched 1 :sig sig))]
    (do (cd/writeCUnit! store c) c))

fn ! rows root: String head: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringStartsWith? l head)) (pf/journalLines (str root "/store")))

fn ! runTests -> Bool
  (let [(root (pf/scratch "trainRebaseHead" "w"))
        (_ (pf/cleanup root))
        (store (str root "/store"))
        (repo (pf/repoIn root))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (pf/sh (str "cd " repo " && git branch -f bx main && echo ok")))
        (_ (fileWrite (str store "/ladder.asn") "(:conductor :redNoRetry true)\n(:mergeRed :fixRounds 2)\n"))
        (ctx (ctxFor root))
        (baseB (rev root "bx"))
        (u1 (with (pf/unitIn "R1" "true") :base "bx"))
        (_ (pf/seedUnit! root (pf/unitIn "R1" "true") "merging" "R1.txt"))
        (_ (st/put! store u1))
        (_ (attempt! root "R1" (red) (redOut "sh/R1" "expected (1) got (2)")))
        (c1 (merging! root "R1" (red)))
        (_ (dirCreate (cd/runsDir store)))
        (_ (fileWrite (cd/mergeBasePath store "R1") (str baseB "\n")))
        (_ (cd/redTrainRow! ctx u1 c1 (red)))
        (_ (pf/sh (str "cd " repo " && git branch -f bx sh/R1 && echo ok")))
        (baseH (rev root "bx"))
        (_ (cd/finish! ctx u1 c1 (resOf (red))))
        (a1 (cuNow root "R1"))
        (baseAfter (stringTrim (resultOr (fileReadString (cd/mergeBasePath store "R1")) "")))
        (fixRows (rows root "(:mergeRed :unit \"R1\" :action fixRound"))
        (t1 (optionOr (listLast (rows root "(:t :unit \"R1\" ")) ""))
        (_ (cd/writeCUnit! store (with a1 :st "merged" :launched 0 :epoch 0)))
        (u2 (with (pf/unitIn "R2" "true") :base "bx"))
        (_ (pf/seedUnit! root (pf/unitIn "R2" "true") "merging" "R2.txt"))
        (_ (st/put! store u2))
        (c2 (merging! root "R2" (baseRedSig)))
        (_ (fileWrite (cd/mergeBasePath store "R2") (str baseB "\n")))
        (_ (cd/finish! ctx u2 c2 (resOf (baseRedSig))))
        (a2 (cuNow root "R2"))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and (not (stringEmpty? repo)) (not (stringEmpty? baseB)) (!= baseB baseH)) (str "fixture: a repo and a base that moved: " baseB " -> " baseH))
        (assert (and stubGone (listEmpty? (fr/stubDirsOwnedBy (procSelf)))) "the stand-in host dir of this run is removed")
        (assert (and (= a1.st "merging") (= a1.launched 1)) (str "a stale-base train red rebases onto the current head and retries: " a1.st " " (stringFromInt64 a1.launched)))
        (assert (= a1.fixes 0) (str "the stale-base red spends no fix round: fixes " (stringFromInt64 a1.fixes)))
        (assert (= a1.fails 0) (str "the stale-base red spends no failure count: fails " (stringFromInt64 a1.fails)))
        (assert (listEmpty? fixRows) (str "no mergeRed fixRound row is written: " (stringJoin fixRows "; ")))
        (assert (= baseAfter baseH) (str "the retry records the current head as its base: " baseAfter " want " baseH))
        (assert (stringContains? t1 "staleBase") (str "the transition names the stale-base rebase: " t1))
        (assert (and (= a2.st "merging") (= a2.launched 1) (stringEmpty? a2.await)) (str "a baseRed at a moved base is retried, not held on the new head: " a2.st " " (stringFromInt64 a2.launched) " " a2.await))
        true))