(module asl-tools/coord/tests/leaseFenceTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-LEASE-RESTART-FENCE :do "gate: a grant killed after its lease write leaves an orphan lease that the next tick removes and the unit is claimed in that tick; a lease whose boot pid is alive with another start time is reaped; a grant writes the lease with the granting process's boot id")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "leaseFenceTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuNow store: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! store)) (pf/cuIn id "absent" "" ""))

fn ! runTests -> Bool
  (let [(root (pf/scratch "leaseFence" "f"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (dirCreate store))
        (_ (fileWrite (cd/repoPath store) repo))
        (granted (st/put! store (pf/unitIn "FG" "true")))
        (claimG (st/claim! store "FG" "someone" 600000))
        (leaseG (resultOr (fileReadString (st/leasePath store "FG")) ""))
        (_ (cd/writeCUnit! store (pf/cuIn "FA" "ready" "" "")))
        (_ (st/put! store (with (pf/unitIn "FA" "true") :owns (list "fa.txt"))))
        (_ (fileWrite (st/leasePath store "FA") (st/renderLease (st/Lease :id "FA" :holder "conductor1" :epoch 1 :at 1 :beat (nowNs) :ttl 3600000 :owns (list "fa.txt") :reads (list)))))
        (_ (pf/sh (str "touch -d '10 minutes ago' " (st/leasePath store "FA"))))
        (_ (st/put! store (with (pf/unitIn "FB" "true") :owns (list "fb.txt"))))
        (claimB (st/claim! store "FB" "conductor1" 3600000))
        (_ (fileWrite (st/leasePath store "FB") (st/renderLease (st/Lease :id "FB" :holder "conductor1" :epoch 1 :at 1 :beat (nowNs) :ttl 3600000 :owns (list "fb.txt") :reads (list) :boot "1:0"))))
        (_ (cd/writeCUnit! store (pf/cuIn "FB" "ready" "" "")))
        (r (cd/tick! (ctxOf store)))
        (fa (cuNow store "FA"))
        (jr (resultOr (fileReadString (cd/journalPath store)) ""))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and (ok? claimG) (ok? r) (ok? claimB)) "fixture: grants and a tick that runs")
        (assert (stringContains? leaseG ":boot \"") (str "a grant writes the boot id of the granting process: " leaseG))
        (assert (stringContains? jr "(:leaseTorn :unit \"FA\" :why \"orphan\"") (str "an orphan lease of a killed grant is reclaimed with a journal row: " jr))
        (assert (= fa.st "writing") (str "the unit is claimed in the same tick: " fa.st))
        (assert (stringContains? jr "(:leaseReaped :unit \"FB\"") (str "a lease of a reused pid (same pid, other start time) is reaped: " jr))
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
