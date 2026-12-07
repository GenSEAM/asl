(module asl-cli/tests/jobserverTimeoutTest
  :x [runTests]
  :i [(asl/packages/asl-cli/src/native :a nv) (asl/packages/asl-cli/src/system :a sys) (asl-tools/fleet/run :a fr) (asl-tools/fleet/jobserver :a js)])

fn ! scratch name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/jobserverTimeoutTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! rmDir dir: String -> Bool
  (let [(d (fr/runOneLimited (fr/job (list "rm" "-rf" dir) "." (fr/childEnv (list))) (fr/limits 60 4)))] (= d.exit 0))

; (:m :ref JOBSERVER-TIMEOUT :do "gate: a pool of 1 token held by a live owner and a 1 s wait: waitToken ends at the deadline with an ERR_JOBSERVER_TIMEOUT error naming the verb, the pool, tokens 1, held 1, the holder pid and grant expired, and the wait was the injected 1 s not the 1800 s default; with the token free the grant is ready; dispatch! turns the expired wait into exit 75 before any child runs")
fn ! runTests -> Bool
  (let [(dir (scratch "p"))
        (_ (rmDir dir))
        (_ (dirCreate dir))
        (_ (fileWrite (str dir "/config.asn") "(:jobserver :tokens 1)\n"))
        (holder (js/want dir "writer" "h" 20000))
        (t0 (monotonicNs))
        (res (js/waitToken "test" dir "writer" 1000))
        (ms (/ (- (monotonicNs) t0) 1000000))
        (root (resultOr (realPath ".") "."))
        (ctx (sys/Context :root root :scriptDir (str root "/bin") :argv0 (str root "/bin/asl") :hostBin ""))
        (warm (nv/jobserverGate! "test" dir 1000))
        (code (nv/dispatch! ctx "test" (list (str dir "/noSuchSuite.asl") "--jobserverDir" dir "--jobserverTimeoutMs" "1000")))
        (psText (resultOr (fr/shellOut "ps -A -o pid= -o ppid= -o args=" 10000) ""))
        (kids1 (filter (fn [(l String)] -> Bool
                 (let [(ws (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit (stringTrim l) " ")))]
                   (and (= (optionOr (listGet ws 1) "") (stringFromInt64 (procSelf)))
                        (not (stringContains? l "ps -A")))))
               (stringLines psText)))
        (_ (js/releaseIdxs dir holder.idxs))
        (free (js/waitToken "test" dir "writer" 1000))
        (_ (rmDir dir))
        (msg (match res ((err e) e) ((ok _) "")))]
    (do (assert (= holder.state "ready") (str "the fixture holds the one token: " holder.state))
        (assert (err? res) (str "the wait ends with an error: " msg))
        (assert (and (stringContains? msg "ERR_JOBSERVER_TIMEOUT") (and (stringContains? msg ":tokens 1 :held 1") (and (stringContains? msg (stringFromInt64 (procSelf))) (and (stringContains? msg ":verb test") (stringContains? msg ":grant expired"))))) (str "the error names the jobserver, the verb, the pool counts, the holder and the grant: " msg))
        (assert (and (stringContains? msg ":jobserver") (stringContains? msg (str ":pool " dir))) (str "the error names the pool: " msg))
        (assert (and (>= ms 900) (< ms 5000)) (str "the wait was the injected 1 s, not 1800 s: " (stringFromInt64 ms) " ms"))
        (assert (= code 75) (str "dispatch! exits 75 on the expired wait, before the suite path is read: " (stringFromInt64 code)))
        (assert (listEmpty? kids1) (str "the expired dispatch! started no child of this process beyond the jobserver ps probes: " (stringJoin kids1 " | ")))
        (assert (match free ((ok g) (= g "ready")) ((err _) false)) "with the token free the wait grants ready")
        true))
