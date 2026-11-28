(module asl/tools/fleet/tests/spawnFastPathTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a fr)])

; (:m :ref SPAWN-FAST-PATH :do "a child with maxDesc 0 and no class takes the ps-backed lease reap at most once per reapEveryNs: the stamp beside the leases is left as it is under a fresh stamp and rewritten, with the stale lease of a vanished owner reaped, under an old one; other processes reap the shared lease dir too, so the stamp is the evidence and the sleeper is only cleanup")

fn ! startSleeper! -> Int64
  (match (fr/spawnSep (list "sleep" "60") "/" (fr/childEnv (list)))
    ((ok r) r.pid)
    ((err _) -1))

fn ! quick! lim: fr/Limits -> Int64
  (let [(d (fr/runOneLimited (fr/job (list "true") "/" (fr/childEnv (list))) lim))] d.exit)

fn ! stamp! ns: Int64 -> Bool
  (and (ok? (dirCreate (fr/leaseDir))) (ok? (fileWrite (fr/reapStamp) (stringFromInt64 ns))))

fn stampNs -> Int64
  (optionOr (stringToInt64 (stringTrim (resultOr (fileReadString (fr/reapStamp)) ""))) -1)

fn ! runTests -> Bool
  (let [(a (startSleeper!))
        (planted (fr/writeLeaseAt! a 2147483000 1 (+ (nowNs) 600000000000) 1 0 0))
        (fixed (nowNs))
        (fresh (stamp! fixed))
        (e1 (quick! (fr/limits 20 0)))
        (kept (stampNs))
        (old (stamp! 0))
        (e2 (quick! (fr/limits 20 0)))
        (rewritten (stampNs))
        (_ (sleepMs 1000))
        (leaseGone (not (fileExists? (fr/leasePath a))))
        (_ (procKill a "SIGKILL"))
        (_ (procWaitPid a false))
        (_ (pathRemove (fr/leasePath a)))]
    (do (assert (and (> a 1) planted fresh old) "fixture: a sleeper with the lease of a vanished owner and the reap stamp")
        (assert (and (= e1 0) (= e2 0)) "the quick children ran")
        (assert (= kept fixed) (str "a maxDesc 0 start under a fresh reap stamp leaves the stamp alone: " (str kept) " vs " (str fixed)))
        (assert (> rewritten 0) (str "a maxDesc 0 start under an old stamp takes the reap and rewrites the stamp: " (str rewritten)))
        (assert leaseGone "the reap that start took removed the stale lease")
        true))
