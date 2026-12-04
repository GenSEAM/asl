(module asl-tools/fleet/tests/jobserverDeadHolderTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a fr) (asl-tools/fleet/jobserver :a js)])

; (:m :ref JOBSERVER-DEAD-HOLDER :do "a token whose holder pid is dead is reclaimed by the first want and reported as (:reclaim :pool P :pid N); a live holder (pid 1) keeps its token; a zombie state letter counts as dead, which kill 0 alone misses. Files live in a scratch dir, never the machine jobserver")
fn ! scratch name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/jobserverDeadHolderTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! rmDir dir: String -> Bool
  (let [(d (fr/runOneLimited (fr/job (list "rm" "-rf" dir) "." (fr/childEnv (list))) (fr/limits 60 0)))] (= d.exit 0))

fn ! seedOwner dir: String owner: Int64 -> Bool
  (ok? (fileWrite (str dir "/tokens/tok0") (str "(:tok :ownerPid " owner " :ownerStart \"\" :childPid 0 :startNs " (monotonicNs) " :class \"writer\")\n")))

fn ! fixture name: String owner: Int64 -> String
  (let [(dir (scratch name))
        (_ (rmDir dir))
        (_ (dirCreate dir))
        (_ (dirCreate (str dir "/tokens")))
        (_ (dirCreate (str dir "/wait")))
        (_ (fileWrite (str dir "/config.asn") "(:jobserver :tokens 1)\n"))
        (_ (seedOwner dir owner))]
    dir)

fn ! testDead -> Bool
  (let [(dir (fixture "d" 2147483000))
        (g (js/want dir "writer" "k" 20000))
        (log (resultOr (fileReadString (str dir "/reclaim.log")) ""))
        (_ (js/releaseIdxs dir g.idxs))
        (_ (rmDir dir))]
    (do (assert (= g.state "ready") (str "the dead holder's token is reclaimed by the first want: " g.state))
        (assert (stringContains? log "(:reclaim :pool ") (str "the reclaim is reported: " log))
        (assert (stringContains? log ":pid 2147483000)") (str "the report names the dead pid: " log))
        true))

fn ! testLive -> Bool
  (let [(dir (fixture "l" 1))
        (g (js/want dir "writer" "k" 20000))
        (tok (resultOr (fileReadString (str dir "/tokens/tok0")) ""))
        (log (resultOr (fileReadString (str dir "/reclaim.log")) ""))
        (_ (js/dropTicket dir "writer" "k"))
        (_ (rmDir dir))]
    (do (assert (= g.state "wait") (str "a live holder keeps its token: " g.state))
        (assert (stringContains? tok ":ownerPid 1 ") "the token still names the live holder")
        (assert (stringEmpty? log) (str "nothing is reported for a live holder: " log))
        true))

fn ! testZombie -> Bool
  (do (assert (js/zombieStat? "123 (bash) Z 1 123 123 0") "state Z is a zombie")
      (assert (js/zombieStat? "123 (a) b) Z 1 2") "a command name with a parenthesis does not hide the state")
      (assert (js/zombieStat? "9 (x) X 1 2") "state X is dead")
      (assert (not (js/zombieStat? "123 (bash) S 1 123 123 0")) "a sleeping process is not a zombie")
      (assert (not (js/zombieStat? "")) "no stat text is not a zombie")
      true)

fn ! runTests -> Bool
  (do (assert (testDead) "a dead holder's token is reclaimed and reported")
      (assert (testLive) "a live holder's token is kept")
      (assert (testZombie) "a zombie holder counts as dead")
      true)
