(module asl-tools/coord/tests/trainTimeoutColdWaveTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/deployWindow :a dw) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref DEPLOY-PREWARM :do "gate: a merge train killed by its limit with nothing finished normally parks the unit blocked await trainTimeout; when it ran inside the cold build wave a deploy left (deployCold.asn mark, window deployColdMin) the unit stays merging with its fail count and gets one infra journal row, while an old mark or none parks it as before")
fn ctxFor root: String -> cd/Ctx
  (cd/Ctx :dir (str root "/store") :holder "ttpTest" :ttlMs 3600000 :maxWait 5 :maxSame 3 :stageSec 100000 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn n i: Int64 -> String
  (stringFromInt64 i)

fn ! cuNow root: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! (str root "/store"))) (pf/cuIn id "absent" "" ""))

fn resOf sig: String -> cd/Res
  (cd/Res :ok 0 :wt "" :branch "" :model "" :tokens 0 :costMicro 0 :claimedGreen 0 :sig sig :ms 0 :exit 1 :asserts 0 :verdict "fail" :tiers "")

fn ! waiting! root: String id: String -> cd/CUnit
  (let [(store (str root "/store"))
        (c0 (cuNow root id))
        (epoch (if (> c0.epoch 0) c0.epoch (match (st/claim! store id "ttpTest" 3600000) ((ok t) (match (st/parseLease t) ((ok l) l.epoch) ((err _) 0))) ((err _) 0))))
        (c (with c0 :st "merging" :epoch epoch :launched 0))
        (_ (cd/writeCUnit! store c))]
    c)

fn ! seeded! root: String id: String -> st/Task
  (let [(u (with (pf/unitIn id "true") :base "main" :owns (list (str id ".txt"))))
        (_ (pf/seedUnit! root (pf/unitIn id "true") "merging" (str id ".txt")))
        (_ (st/put! (str root "/store") u))]
    u)

fn running items: (List String) -> String
  (str "(:trainRunning :items (" (stringJoin (map st/q items) " ") "))")

fn done p: String exit: Int64 -> String
  (str "(:itemDone " (st/q p) " " (n exit) ")")

fn killRow sec: Int64 -> String
  (str "(:fleetRun :verdict :timeout :pid 1 :desc 3 :timeoutMs " (n (* sec 1000)) " :maxDesc 200 :left 0)")

; (:m :do "one train of the unit ended by its limit: the attempt is kept as the merge stage keeps it, under the next number with the signature gateSig reads from the output, and the stage result is applied")
fn ! killed! root: String u: st/Task attempt: Int64 rows: (List String) sec: Int64 -> cd/CUnit
  (let [(store (str root "/store"))
        (out (str (stringJoin (listAppend rows (list (killRow sec))) "\n") "\n"))
        (sig (cd/gateSig out))
        (dir (cd/trainsDir store u.id))
        (_ (dirCreate (str store "/trains")))
        (_ (dirCreate dir))
        (_ (fileWrite (str dir "/00000" (n attempt) ".out") (str "(:trainAttempt :unit " (st/q u.id) " :n " (n attempt) " :branch \"sh/" u.id "\" :at 1 :exit 124 :ms 1 :verdict \"timeout\" :sig " (st/q sig) ")\n" out)))
        (c (with (waiting! root u.id) :launched 1))
        (_ (cd/writeCUnit! store c))
        (_ (cd/finish! (ctxFor root) u c (resOf sig)))]
    (cuNow root u.id))

fn ! tRows root: String id: String part: String -> (List String)
  (filter (fn [(l String)] -> Bool (and (stringStartsWith? l (str "(:t :unit " (st/q id) " ")) (stringContains? l part))) (pf/journalLines (str root "/store")))

fn ! ttRows root: String id: String part: String -> (List String)
  (filter (fn [(l String)] -> Bool (and (stringStartsWith? l (str "(:trainTimeout :action ")) (and (stringContains? l (str " :unit " (st/q id) " ")) (stringContains? l part)))) (pf/journalLines (str root "/store")))

fn ! runTests -> Bool
  (let [(root (pf/scratch "trainTimeoutCold" "c"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (fileWrite (str store "/ladder.asn") "(:conductor :redNoRetry true)\n(:train :limitS 600)\n"))
        (now (/ (nowNs) 1000000))
        (one (list (running (list "a/aTest.asl")) ))
        (ua (seeded! root "CA"))
        (_ (waiting! root "CA"))
        (_ (dw/coldMark! store (- now 60000)))
        (ca (killed! root ua 1 one 600))
        (rowsA (ttRows root "CA" ""))
        (ub (seeded! root "CB"))
        (_ (waiting! root "CB"))
        (_ (dw/coldMark! store (- now 36000000)))
        (cb (killed! root ub 1 one 600))
        (_ (pathRemove (dw/coldPath store)))
        (uc (seeded! root "CC"))
        (_ (waiting! root "CC"))
        (cc (killed! root uc 1 one 600))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and (= ca.st "merging") (stringEmpty? ca.await)) (str "a kill inside the cold wave keeps the unit merging: " ca.st " " ca.await))
        (assert (= ca.fails 0) (str "no fail is charged: " (n ca.fails)))
        (assert (and (= (listLength rowsA) 1) (stringContains? (optionOr (listHead rowsA) "") ":action infra :unit \"CA\" :why deployColdWave")) (str "one infra row names the cause: " (stringJoin rowsA "|")))
        (assert (and (= cb.st "blocked") (= cb.await "trainTimeout")) (str "a mark older than the window changes nothing: " cb.st " " cb.await))
        (assert (and (= cc.st "blocked") (= cc.await "trainTimeout")) (str "no mark changes nothing: " cc.st " " cc.await))
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
