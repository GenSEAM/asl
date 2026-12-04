(module asl-cli/tests/capColdWiringTest
  :x [runTests]
  :i [(asl/packages/asl-cli/src/nativeBuild :a nb) (asl-tools/fleet/run :a fr) (asl-tools/fleet/buildCap :a bc)])

; (:m :ref CAPCOLD-AFTER-KEY :do "the build entry nativeBuild uses, not only buildCap: with the only cold slot held by a live pid, a content hit runs the build at once and a miss expires after the fixture wait of 1 s")
fn ! scratch name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/capColdWiringTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! rmDir dir: String -> Bool
  (let [(d (fr/runOneLimited (fr/job (list "rm" "-rf" dir) "." (fr/childEnv (list))) (fr/limits 60 0)))] (= d.exit 0))

fn ! heldPool name: String -> String
  (let [(dir (scratch name))
        (_ (rmDir dir))
        (_ (dirCreate dir))
        (_ (fileWrite (str dir "/buildCap.asn") "(:buildCap :cold 1 :obj 2 :waitS 1)\n"))
        (_ (bc/prepare! dir "cold"))
        (_ (dirCreate (str (bc/capPool dir "cold") "/tokens")))
        (_ (fileWrite (str (bc/capPool dir "cold") "/tokens/tok0") (str "(:tok :ownerPid 1 :ownerStart \"\" :childPid 0 :startNs " (monotonicNs) " :class \"writer\")\n")))]
    dir)

fn ! testWiring -> Bool
  (let [(a (heldPool "hit"))
        (hitCode (nb/underBuildCapIn! a "cold" "fixture" "writer" (fn [] -> Bool true) (fn [] -> Int64 7)))
        (stillHeld (stringContains? (resultOr (fileReadString (str (bc/capPool a "cold") "/tokens/tok0")) "") ":ownerPid 1 "))
        (_ (rmDir a))
        (b (heldPool "miss"))
        (missCode (nb/underBuildCapIn! b "cold" "fixture" "writer" (fn [] -> Bool false) (fn [] -> Int64 7)))
        (_ (rmDir b))]
    (do (assert (= hitCode 7) (str "a content hit runs the build while the only cold slot is held: " hitCode))
        (assert stillHeld "the hit leaves the held slot untouched")
        (assert (= missCode 1) (str "a miss waits for the held slot and fails after the wait: " missCode))
        true))

fn ! runTests -> Bool
  (testWiring)
