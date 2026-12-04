(module asl-tools/fleet/tests/jobserverFairTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a fr) (asl-tools/fleet/jobserver :a js)])

; (:m :ref JOBSERVER-FAIR :do "holder A (pid 1, never an ancestor) holds all 5 tokens and has 20 older queued tickets; this process is client B with nothing held: after one token frees B is granted at once, the 20 older tickets of A do not outrank it; the wait row names the holders. Files live in a scratch dir, never the machine jobserver; the only child is the rm -rf that removes it")
fn ! scratch name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/jobserverFairTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! seedToken dir: String i: Int64 -> Bool
  (ok? (fileWrite (str dir "/tokens/tok" i) (str "(:tok :ownerPid 1 :ownerStart \"\" :childPid 0 :startNs " (monotonicNs) " :class \"writer\")\n")))

fn ! seedTicket dir: String j: Int64 -> Bool
  (ok? (fileWrite (str dir "/wait/4-1-job" j) (str "(:tk :rank 4 :ownerPid 1 :startNs " (+ j 1) " :deadlineNs 0 :beatNs 9000000000000000000)\n")))

fn ! seq i: Int64 n: Int64 f: (Fn (Int64) -> Bool) -> Int64
  (if (>= i n) 0 (+ (if (f i) 1 0) (seq (+ i 1) n f)))

fn ! testFair -> Bool
  (let [(dir (scratch "a"))
        (_ (rmDir dir))
        (_ (dirCreate dir))
        (_ (dirCreate (str dir "/tokens")))
        (_ (dirCreate (str dir "/wait")))
        (_ (fileWrite (str dir "/config.asn") "(:jobserver :tokens 5)\n"))
        (nTok (seq 0 5 (fn [(i Int64)] -> Bool (seedToken dir i))))
        (nTk (seq 0 20 (fn [(j Int64)] -> Bool (seedTicket dir j))))
        (blocked (js/want dir "writer" "b" 20000))
        (row (js/waitRow (js/rootDir dir) (js/snapshot) (str "4-" (procSelf) "-b") blocked.startNs 4))
        (_ (rmDir1 dir 0))
        (b (js/want dir "writer" "b" 20000))
        (_ (js/releaseIdxs dir b.idxs))
        (_ (rmDir dir))]
    (do (assert (= nTok 5) "five tokens seeded")
        (assert (= nTk 20) "twenty tickets seeded")
        (assert (= blocked.state "wait") (str "no token free: B waits, " blocked.state))
        (assert (stringContains? row ":pos 1") (str "B is first by max-min: " row))
        (assert (stringContains? row "(:pid 1 :cls 4 :n 5)") (str "holders row names A with 5 tokens: " row))
        (assert (= b.state "ready") (str "one token freed: B (holds 0) beats A's 20 older tickets: " b.state))
        true))

; (:m :ref JOBSERVER-FAIR :do "tree-root merge on a fabricated process table: P holds one token and its two children C1 and C2 one each, so the holders row names P once with 3 tokens and no row for C1 or C2; owners are fabricated pids, nothing is spawned")
fn ! seedTokenOf dir: String i: Int64 owner: Int64 -> Bool
  (ok? (fileWrite (str dir "/tokens/tok" i) (str "(:tok :ownerPid " owner " :ownerStart \"\" :childPid 0 :startNs " (monotonicNs) " :class \"writer\")\n")))

fn ! testTree -> Bool
  (let [(dir (scratch "t"))
        (_ (rmDir dir))
        (_ (dirCreate dir))
        (_ (dirCreate (str dir "/tokens")))
        (_ (dirCreate (str dir "/wait")))
        (_ (seedTokenOf dir 0 900001))
        (_ (seedTokenOf dir 1 900002))
        (_ (seedTokenOf dir 2 900003))
        (snap (listAppend (js/snapshot) (list (js/Row :pid 900001 :ppid 1 :start "x") (js/Row :pid 900002 :ppid 900001 :start "x") (js/Row :pid 900003 :ppid 900001 :start "x"))))
        (row (js/waitRow (js/rootDir dir) snap (str "4-" (procSelf) "-b") 1 4))
        (_ (rmDir dir))]
    (do (assert (stringContains? row "(:pid 900001 :cls 4 :n 3)") (str "parent counts its children as one holder: " row))
        (assert (not (stringContains? row "(:pid 900002")) (str "a child is no holder of its own: " row))
        true))

fn ! rmDir1 dir: String i: Int64 -> Bool
  (ok? (pathRemove (str dir "/tokens/tok" i)))

fn ! runTests -> Bool
  (do (assert (testFair) "a client holding nothing is granted before a holder with 20 queued jobs")
      (assert (testTree) "a parent and its children are one holder")
      true)

fn ! rmDir dir: String -> Bool
  (let [(d (fr/runOneLimited (fr/job (list "rm" "-rf" dir) "." (fr/childEnv (list))) (fr/limits 60 0)))] (= d.exit 0))
