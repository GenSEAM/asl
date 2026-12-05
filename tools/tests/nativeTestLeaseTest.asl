(module asl-tools/tests/nativeTestLeaseTest
  :x [runTests]
  :i [(asl-tools/nativeTest :a nt) (asl-tools/fleet/run :a fr) (asl-tools/fleet/diskGc :a gc)])

; (:m :ref PROC-REAPER-ALL :do "the source lives in the test's scratch directory, so this test owns every file it creates; the native fixture checks its own group's lease while its runTests body executes")
; (:m :ref MAIN-RED-SWEEP :do "the runner writes the lease after the spawn returns and after a process snapshot of its own (fr/writeLease! runs ps), so the fixture, which also runs ps before it looks, could look first; it polls for the lease, at most 200 times 50 ms, as the suiteWall fixture does, and still passes only if the lease is there while it runs")
fn fixtureSource -> String
  (stringJoin
    (list "(module aslTools/fixtures/nativeTestLease"
          "  :x [runTests]"
          "  :i [(asl-tools/fleet/run :a fr)])"
          ""
          "fn ownPgid -> Int64"
          "  (fold (fn [(found Int64) (p fr/Proc)] -> Int64"
          "          (if (= p.pid (procSelf)) p.pgid found))"
          "        0 (fr/procSnapshot))"
          ""
          "fn ! leaseSeen! pgid: Int64 tries: Int64 -> Bool"
          "  (if (or (fileExists? (fr/leasePath pgid)) (<= tries 0)) (fileExists? (fr/leasePath pgid)) (do (sleepMs 50) (leaseSeen! pgid (- tries 1))))"
          ""
          "fn ! runTests -> Bool"
          "  (let [(pgid (ownPgid))"
          "        (probe (optionOr (envGet \"ASL_NATIVE_LEASE_PROBE\") \"\"))"
          "        (during (leaseSeen! pgid 200))"
          "        (written (fileWrite probe (stringFromInt64 pgid)))]"
          "    (do (assert (> pgid 0) \"the fixture finds its own process group\")"
          "        (assert during \"the nativeTest runner writes the fixture pgid lease while the fixture runs\")"
          "        (assert (ok? written) \"the fixture records its pgid for the parent test\")"
          "        true))")
    "\n")

; (:m :ref NATIVETEST-CACHE-GC-NODE2 :do "a cache hit stamps the binary, its variant dir and the key dir above it with now before anything execs it: aged to two hours, a second prepareIn is a hit, the stamps are fresh, a gc with budget 0 and a 60 minute pin window keeps the entry, and the binary still runs; without the stamp the gc evicted a binary between its hit and its exec (noSelfHostTest exit 127)")
fn ! ageTree! path: String at: Int64 -> Bool
  (do (fold (fn [(acc Bool) (n String)] -> Bool (ageTree! (str path "/" n) at)) true (resultOr (dirList path) (list)))
      (ok? (fileUtime path at)))

fn ! parentOf path: String -> String
  (let [(parts (stringSplit path "/"))] (stringJoin (listTake parts (- (listLength parts) 1)) "/"))

fn ! mtimeOf path: String -> Int64
  (match (fileStat path) ((ok st) st.mtimeNs) ((err _) 0))

fn ! hitLease! cache: String bin: String fixture: String -> String
  (let [(variant (parentOf bin))
        (keyDir (parentOf variant))
        (old (- (nowNs) 7200000000000))
        (_ (ageTree! keyDir old))
        (again (nt/prepareIn cache fixture (nt/fingerprint) "test"))
        (cutoff (- (nowNs) 600000000000))
        (receipt (match (gc/gcStore! cache "hex64" 2 0 3600000000000 false) ((ok r) r) ((err e) (gc/GcReceipt :store e :budgetBytes 0 :usedBytes 0 :freedBytes 0 :evicted -1 :kept -1 :failed 0 :dryRun false))))]
    (cond
      ((!= again.cache "hit") (str "second prepareIn was " again.cache))
      ((< (mtimeOf bin) cutoff) "the hit left the binary stamp old")
      ((< (mtimeOf variant) cutoff) "the hit left the variant dir stamp old")
      ((< (mtimeOf keyDir) cutoff) "the hit left the key dir stamp old")
      ((!= receipt.evicted 0) (str "the gc evicted a leased entry: " (gc/gcReceiptLine receipt)))
      ((not (fileExists? bin)) "the binary is gone after the gc")
      (else "")))

; (:m :ref NATIVETEST-CACHE-GC-NODE2 :do "a binary removed after the lookup found it makes the lease fail, so the caller rebuilds instead of exec of a missing path")
fn ! missingBin! bin: String -> String
  (let [(variant (parentOf bin))
        (before (nt/leaseHit! variant "test"))
        (_ (pathRemove bin))
        (after (nt/leaseHit! variant "test"))]
    (cond
      ((not before) "the lease failed on a present binary")
      (after "the lease held on a missing binary")
      (else "")))

fn ! runTests -> Bool
  (let [(cache (str ".asl/cache/nativeTestLeaseTest-" (monotonicNs)))
        (fixture (str cache "/leaseSuite.asl"))
        (probe (str cache "/pgid"))
        (made (dirCreate cache))
        (sourceWritten (fileWrite fixture (fixtureSource)))
        (built (nt/prepareIn cache fixture (nt/fingerprint) "test"))
        (bin (optionOr built.binary ""))
        (out (if (stringEmpty? bin)
               (nt/ProcOut :exitCode 1 :stdout "" :stderr built.reason)
               (nt/runProc (list bin)
                 (some (nt/withEnvOverrides!
                         (list "ASL_ASSERT_REPORT=1"
                               "ASL_PRELUDE=asl/host/out/prelude.asl"
                               (str "ASL_NATIVE_LEASE_PROBE=" probe)))))))
        (pgid (optionOr (stringToInt64 (stringTrim (resultOr (fileReadString probe) ""))) 0))
        (_ (pathRemove probe))
        (leased (if (stringEmpty? bin) "no binary" (hitLease! cache bin fixture)))
        (missed (if (stringEmpty? bin) "no binary" (missingBin! bin)))
        (_ (pathRemove cache))]
    (do (assert (ok? made) "the scratch directory is created")
        (assert (ok? sourceWritten) "the tiny native fixture is written")
        (assert (some? built.binary) (str "native compilation of leaseSuite succeeds: " built.reason))
        (assert (= out.exitCode 0) "the native fixture observes its pgid lease while it runs")
        (assert (> pgid 0) "the native fixture records a valid pgid")
        (refute (fileExists? (fr/leasePath pgid)) "the nativeTest runner removes the lease after reaping the fixture")
        (assert (stringEmpty? leased) (str "a cache hit leases its entry against the gc: " leased))
        (assert (stringEmpty? missed) (str "a missing binary after the hit is a miss: " missed))
        true))
