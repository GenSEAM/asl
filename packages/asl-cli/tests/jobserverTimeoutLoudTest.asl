(module asl-cli/tests/jobserverTimeoutLoudTest
  :x [runTests]
  :i [(asl/packages/asl-cli/src/native :a nv) (asl-tools/fleet/run :a fr) (asl-tools/fleet/jobserver :a js)])

fn ! scratch name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/jobserverTimeoutLoudTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! rmDir dir: String -> Bool
  (let [(d (fr/runOneLimited (fr/job (list "rm" "-rf" dir) "." (fr/childEnv (list))) (fr/limits 60 4)))] (= d.exit 0))

; (:m :ref JOBSERVER-TIMEOUT-LOUD :do "gate: a pool of 1 token held by a live owner and a 1 s wait: asl test and asl build get an ERR_JOBSERVER_TIMEOUT error naming the pool, tokens 1, held 1 and the holder pid (dispatch! turns it into exit 75 before any child or command runs), other verbs and the none pool wait for nothing; with the token free the same call is ok; --jobserverTimeoutMs sets the bound and a bad value keeps the default")
fn ! runTests -> Bool
  (let [(dir (scratch "p"))
        (_ (rmDir dir))
        (_ (dirCreate dir))
        (_ (fileWrite (str dir "/config.asn") "(:jobserver :tokens 1)\n"))
        (holder (js/want dir "writer" "h" 20000))
        (t0 (monotonicNs))
        (test (nv/jobserverGate! "test" dir 1000))
        (ms (/ (- (monotonicNs) t0) 1000000))
        (build (nv/jobserverGate! "build" dir 1000))
        (other (nv/jobserverGate! "check" dir 1000))
        (nonePool (nv/jobserverGate! "test" "none" 1000))
        (_ (js/releaseIdxs dir holder.idxs))
        (free (nv/jobserverGate! "test" dir 1000))
        (_ (rmDir dir))
        (msg (match test ((err e) e) ((ok _) "")))]
    (do (assert (= holder.state "ready") (str "the fixture holds the one token: " holder.state))
        (assert (and (stringContains? msg "ERR_JOBSERVER_TIMEOUT") (and (stringContains? msg ":tokens 1 :held 1") (and (stringContains? msg (stringFromInt64 (procSelf))) (stringContains? msg ":grant expired")))) (str "test names the error, the pool counts, the holder and the grant state: " msg))
        (assert (and (>= ms 900) (< ms 5000)) (str "the wait was the injected 1 s, not 1800 s: " (stringFromInt64 ms) " ms"))
        (assert (err? build) "build fails loud too")
        (assert (and (ok? other) (ok? nonePool)) "a verb without a token and the none pool wait for nothing")
        (assert (ok? free) "with the token free the gate passes")
        (assert (= (nv/jobserverTimeoutOf (list "test" "--jobserverTimeoutMs" "1500")) 1500) "the bound is an argument")
        (assert (and (= (nv/jobserverTimeoutOf (list "test")) 1800000) (= (nv/jobserverTimeoutOf (list "test" "--jobserverTimeoutMs" "x")) 1800000)) "absent or bad keeps the default")
        true))
