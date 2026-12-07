(module asl-tools/coord/tests/trainYieldTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref MERGE-SPEED-COND :do "a tiered train's heavy phase counts for a kill's :running tail and progress, and a train ended by its phase deadline (:trainDeadline) charges no unit a fail: it retries while its unfinished suites fit the train limit and progress, else blocks await trainDeadline until the limit grows; solo and batch")
fn ctxFor root: String -> cd/Ctx
  (cd/Ctx :dir (str root "/store") :holder "deadlineTest" :ttlMs 3600000 :maxWait 5 :maxSame 3 :stageSec 5400 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuNow root: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! (str root "/store"))) (pf/cuIn id "absent" "" ""))

fn resOf sig: String verdict: String -> cd/Res
  (cd/Res :ok 0 :wt "" :branch "" :model "" :tokens 0 :costMicro 0 :claimedGreen 0 :sig sig :ms 0 :exit 1 :asserts 0 :verdict verdict :tiers "")

; (:m :do "the unit merging with a live lease, the fail count and signature of its last merge, then one merge result")
fn ! fin! root: String u: st/Task fails: Int64 prev: String res: cd/Res -> cd/CUnit
  (finCtx! root (ctxFor root) u fails prev res)

fn ! finCtx! root: String ctx: cd/Ctx u: st/Task fails: Int64 prev: String res: cd/Res -> cd/CUnit
  (let [(store (str root "/store"))
        (c0 (cuNow root u.id))
        (epoch (if (> c0.epoch 0) c0.epoch (match (st/claim! store u.id "deadlineTest" 3600000) ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0))))
        (c (with c0 :st "merging" :epoch epoch :launched 1 :fails fails :sig prev :await ""))
        (_ (cd/writeCUnit! store c))
        (_ (cd/finish! ctx u c res))]
    (cuNow root u.id))

fn ! seeded! root: String id: String -> st/Task
  (let [(u (pf/unitIn id "true"))
        (_ (pf/seedUnit! root u "merging" (str id ".txt")))]
    u)

fn ! attempt! root: String id: String sig: String out: String -> Bool
  (let [(store (str root "/store"))
        (tdir (cd/trainsDir store id))
        (_ (dirCreate (str store "/trains")))
        (_ (dirCreate tdir))]
    (ok? (fileWrite (str tdir "/000001.out")
                    (str "(:trainAttempt :unit " (st/q id) " :n 1 :branch " (st/q (str "sh/" id)) " :at 1 :exit 1 :ms 5 :verdict \"exit\" :sig " (st/q sig) ")\n" out))))

fn estimate estS: Int64 -> String
  (str "(:trainEstimate :tier (:estimateS " (n estS) " :heavyS 600 :deadlineFactorPct 150 :deadlineFloorS 300 :unknownS 60 :split true :light (:n 2 :estimateS 100 :deadlineS 300) :heavy (:n 2 :estimateS " (n (- estS 100)) " :deadlineS 900) :unrecorded 0))")

fn n i: Int64 -> String
  (stringFromInt64 i)

fn lightRows -> (List String)
  (list "(:trainRunning :items (\"a\" \"b\"))" "(:itemDone \"a\" 0)" "(:itemDone \"b\" 0)" "(:trainPhase :name \"light\" :ms 90000)")

; (:m :ref TRAIN-NOFIT-502 :do "the plan row every train prints since it narrows and shards; an attempt without it predates them")
fn planRow -> String
  "(:trainPlan :suites 4 :vouched 0 :shards 1 :unvouched 0 :planS 900 :deadlineS 1350 :budgetS 5000 :jobs 2)"

fn deadlineOut estS: Int64 left: (List String) -> String
  (stringJoin (listAppend (cons (planRow) (cons (estimate estS) (lightRows)))
                          (list "(:trainRunning :items (\"h1\" \"h2\"))" "(:itemDone \"h1\" 0)"
                                (str "(:trainDeadline :phase \"heavy\" :deadlineS 900 :elapsedS 950 :nextSuite \"h2\" :unstarted " (n (listLength left)) ")")
                                "(:trainPhase :name \"heavy\" :ms 950000)"
                                "(:train :head \"abc\" :merged \"def\" :branches (\"sh/D1\" \"sh/D2\") :changed 1 :selected 4 :cached 0 :ran 3 :green 3 :invariants 0 :red () :preexisting () :assertLoss () :baseKnown 0 :knownRed () :blocked (:fresh 0 :preexisting 0) :unrunN 1 :deadline (:unrun (\"h2\")) :seconds 990)"))
              "\n")


; (:m :ref TRAIN-YIELD-BETWEEN-ATTEMPTS :do "a unit whose train hit its deadline and retries is not relaunched in the same tick: it stays merging with launched 0 and the next merge turn goes to the other waiting unit first; the yield mark is cleared by a requeue")
fn ! waiting! root: String id: String -> cd/CUnit
  (let [(store (str root "/store"))
        (c0 (cuNow root id))
        (epoch (if (> c0.epoch 0) c0.epoch (match (st/claim! store id "deadlineTest" 3600000) ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0))))
        (c (with c0 :st "merging" :epoch epoch :launched 0))
        (_ (cd/writeCUnit! store c))]
    c)

fn ! runTests -> Bool
  (let [(root (pf/scratch "trainYield" "w"))
        (_ (pf/cleanup root))
        (store (str root "/store"))
        (repo (pf/repoIn root))
        (_ (fileWrite (cd/repoPath store) repo))
        (ctx (ctxFor root))
        (out (deadlineOut 1001 (list "h2")))
        (sig (cd/trainSig (stringLines out)))
        (uW (seeded! root "W"))
        (uP (seeded! root "P"))
        (_ (attempt! root "W" sig out))
        (_ (dirCreate (str store "/runs")))
        (_ (fileWrite (cd/admitLogPath store "P") (str "(:trainEstimate :tier (:estimateS 1001 :split false :light (:n 2 :estimateS 100 :deadlineS 300) :heavy (:n 2 :estimateS 901 :deadlineS 900)))\n")))
        (_ (waiting! root "P"))
        (before (stringJoin (map (fn [(u st/Task)] -> String u.id) (cd/mergeFair! ctx (list uW uP))) " "))
        (w1 (fin! root uW 0 "" (resOf sig "fail")))
        (after (stringJoin (map (fn [(u st/Task)] -> String u.id) (cd/mergeFair! ctx (list uW uP))) " "))
        (alone (stringJoin (map (fn [(u st/Task)] -> String u.id) (cd/mergeFair! ctx (list uW))) " "))
        (marked (fileExists? (cd/yieldPath store "W")))
        (_ (cd/deadlineForget! store "W"))
        (cleared (not (fileExists? (cd/yieldPath store "W"))))
        (_ (pf/cleanup root))]
    (do (assert (= w1.st "merging") (str "the retry stays merging: " w1.st))
        (assert (= w1.launched 0) (str "the retry is not relaunched in the same tick: " (stringFromInt64 w1.launched)))
        (assert marked "the retry leaves a yield mark")
        (assert (= before "W P") (str "fixture: equal 4-suite sizes tie on the key, store order holds: " before))
        (assert (= after "P W") (str "the other waiting unit takes the next turn: " after))
        (assert (= alone "W") (str "with no other waiter the retry is next: " alone))
        (assert cleared "a requeue or reload clears the yield mark")
        true))
