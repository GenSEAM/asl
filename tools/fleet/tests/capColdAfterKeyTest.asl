(module asl-tools/fleet/tests/capColdAfterKeyTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a fr) (asl-tools/fleet/jobserver :a js) (asl-tools/fleet/buildCap :a bc)])

; (:m :ref CAPCOLD-AFTER-KEY :do "the cold pool has its only token held by a live holder (pid 1, never an ancestor): a build whose content key is a hit takes the adopt path at once, with no token and no holder file; a miss still waits for the slot and expires; a miss with a free token claims it. Files live in a scratch dir, never the machine jobserver")
fn ! scratch name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/capColdAfterKeyTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! rmDir dir: String -> Bool
  (let [(d (fr/runOneLimited (fr/job (list "rm" "-rf" dir) "." (fr/childEnv (list))) (fr/limits 60 0)))] (= d.exit 0))

fn ! seedHeld dir: String -> Bool
  (ok? (fileWrite (str (bc/capPool dir "cold") "/tokens/tok0") (str "(:tok :ownerPid 1 :ownerStart \"\" :childPid 0 :startNs " (monotonicNs) " :class \"writer\")\n")))

fn ! testHit -> Bool
  (let [(dir (scratch "a"))
        (_ (rmDir dir))
        (_ (dirCreate dir))
        (_ (fileWrite (str dir "/buildCap.asn") "(:buildCap :cold 1 :obj 2)\n"))
        (_ (bc/prepare! dir "cold"))
        (_ (dirCreate (str (bc/capPool dir "cold") "/tokens")))
        (seeded (seedHeld dir))
        (hit (bc/takeBuildUnlessHit! dir "cold" "k" "writer" 300 (fn [] -> Bool true)))
        (holdersAfterHit (resultOr (dirList (str (bc/capPool dir "cold") "/holders")) (list "x")))
        (_ (bc/releaseBuild! dir "cold" hit))
        (stillHeld (stringContains? (resultOr (fileReadString (str (bc/capPool dir "cold") "/tokens/tok0")) "") ":ownerPid 1 "))
        (miss (bc/takeBuildUnlessHit! dir "cold" "k" "writer" 300 (fn [] -> Bool false)))
        (_ (pathRemove (str (bc/capPool dir "cold") "/tokens/tok0")))
        (free (bc/takeBuildUnlessHit! dir "cold" "k" "writer" 3000 (fn [] -> Bool false)))
        (_ (bc/releaseBuild! dir "cold" free))
        (_ (rmDir dir))]
    (do (assert seeded "the only cold token is seeded as held")
        (assert (and hit.ok (= hit.state "adopt")) (str "a content hit adopts without waiting for the held token: " hit.state))
        (assert (listEmpty? holdersAfterHit) "a hit leaves no holder file")
        (assert stillHeld "a hit does not touch the held token")
        (assert (and (not miss.ok) (= miss.state "expired")) (str "a miss waits for the held token and expires: " miss.state))
        (assert (and free.ok (= free.state "ready")) (str "a miss with a free token claims it: " free.state))
        true))

fn ! runTests -> Bool
  (do (assert (testHit) "a build whose content key is stored does not wait for a cold token")
      true)
