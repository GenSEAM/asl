(module asl-tools/fleet/tests/admitBuildPriorityTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a fr) (asl-tools/fleet/jobserver :a js) (asl-tools/fleet/buildCap :a bc)])

; (:m :ref ADMIT-BUILD-PRIORITY :do "class derivation from the build root (deploy, merge, admit, else writer), the ticket order of a cap pool by class rank (a writer that waited first still yields the one free token to an admit that came later) and the pruning of dead pids from the holders dir. Files live in a scratch dir, never the machine jobserver")
fn ! scratch name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/admitBuildPriorityTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! rmDir dir: String -> Bool
  (let [(d (fr/runOneLimited (fr/job (list "rm" "-rf" dir) "." (fr/childEnv (list))) (fr/limits 60 0)))] (= d.exit 0))

fn ! testClass -> Bool
  (do (assert (= (bc/classOfRoot "" "/home/pi/.asl/run/conductor/admit/FABLE-CORE-07") "admit") "an admission scratch tree is class admit")
      (assert (= (bc/classOfRoot "" "/home/pi/worktrees/asex-dev-train") "merge") "the merge train worktree is class merge")
      (assert (= (bc/classOfRoot "" "/home/pi/wt/deploypre") "deploy") "the deploy prebuild tree is class deploy")
      (assert (= (bc/classOfRoot "" "/home/pi/worktrees/n2doc-b4cap") "writer") "a writer worktree is class writer")
      (assert (= (bc/classOfRoot "" "/home/pi/.asl/run/conductor/admitted/x") "writer") "a segment match is whole: admitted is no admit")
      (assert (= (bc/classOfRoot "(:buildCap :trainRoots (\"/p/dev\"))" "/p/dev/x") "train") "a configured train root still wins for a plain tree")
      (assert (and (< (js/classRank "deploy") (js/classRank "merge")) (and (< (js/classRank "merge") (js/classRank "admit")) (< (js/classRank "admit") (js/classRank "writer")))) "rank order is deploy, merge, admit, writer")
      true)

fn ! seedHeld pool: String -> Bool
  (ok? (fileWrite (str pool "/tokens/tok0") (str "(:tok :ownerPid 1 :ownerStart \"\" :childPid 0 :startNs " (monotonicNs) " :class \"writer\")\n")))

fn ! testQueue -> Bool
  (let [(dir (scratch "q"))
        (_ (rmDir dir))
        (_ (dirCreate dir))
        (_ (fileWrite (str dir "/buildCap.asn") "(:buildCap :cold 1 :obj 2)\n"))
        (_ (bc/prepare! dir "cold"))
        (pool (bc/capPool dir "cold"))
        (_ (dirCreate (str pool "/tokens")))
        (seeded (seedHeld pool))
        (w0 (js/want pool "writer" "w" 20000))
        (a0 (js/want pool "admit" "a" 20000))
        (_ (pathRemove (str pool "/tokens/tok0")))
        (w1 (js/want pool "writer" "w" 20000))
        (a1 (js/want pool "admit" "a" 20000))
        (_ (js/releaseIdxs pool a1.idxs))
        (_ (js/dropTicket pool "writer" "w"))
        (_ (rmDir dir))]
    (do (assert seeded "the one cold token is seeded as held")
        (assert (and (= w0.state "wait") (= a0.state "wait")) "both wait while the token is held")
        (assert (= w1.state "wait") (str "the writer that waited first does not take the free token while an admit waits: " w1.state))
        (assert (= a1.state "ready") (str "the admit takes the free token: " a1.state))
        true))

fn ! testPrune -> Bool
  (let [(dir (scratch "p"))
        (_ (rmDir dir))
        (_ (dirCreate dir))
        (_ (bc/prepare! dir "cold"))
        (holders (str (bc/capPool dir "cold") "/holders"))
        (_ (fileWrite (str holders "/2147483000") "(:holder :pid 2147483000)\n"))
        (_ (fileWrite (str holders "/" (stringFromInt64 (procSelf))) "(:holder :pid self)\n"))
        (n (bc/pruneHolders! dir "cold"))
        (left (resultOr (dirList holders) (list)))
        (_ (rmDir dir))]
    (do (assert (= n 1) (str "one dead holder pruned: " n))
        (assert (= (listLength left) 1) "the live holder file stays")
        (assert (not (listContains? left "2147483000")) "the dead holder file is gone")
        true))

fn ! runTests -> Bool
  (do (assert (testQueue) "an admit outranks a writer for the last cold token")
      (assert (testPrune) "dead holders are pruned from the cap pool")
      (assert (testClass) "the build class derives from the root")
      true)
