(module asl/tools/coord/tests/mergeCheckCliRootTest
  :x [runTests]
  :i [(asl-tools/coord/mergeCheck :a mc) (asl-tools/fleet/run :a fr)])

; (:m :ref MERGE-SPEED :do "a side checkout without asl/host/out is audited by the calling CLI: a fake side (root markers, an auditMain entry and a bin/asl that only leaves a mark) audited through the bare native binary of this run never runs the side's bin/asl, which on node2 started build.sh --cold per fresh mergeCheck side")
fn ! scratch -> String
  (str (optionOr (envGet "TMPDIR") "/tmp") "/mergeCheckCliRootTest-" (stringFromInt64 (procSelf)))

fn ! runTests -> Bool
  (let [(dir (scratch))
        (side (str dir "/side"))
        (mark (str dir "/sideBinRan"))
        (_ (fr/runShell! (str "/bin/rm -rf '" dir "'") "/" (fr/childEnv (list)) (fr/limits 30 8)))
        (_ (dirCreate dir))
        (_ (dirCreate side))
        (_ (dirCreate (str side "/bin")))
        (_ (dirCreate (str side "/asl")))
        (_ (dirCreate (str side "/asl/grammar")))
        (_ (fileWrite (str side "/.git") "gitdir: /nonexistent\n"))
        (_ (fileWrite (str side "/asl/grammar/rules.asn") "(:rules :v 1)\n"))
        (_ (fileWrite (str side "/bin/asl") (str "#!/bin/sh\necho ran > '" mark "'\nexit 1\n")))
        (_ (fileChmod (str side "/bin/asl") 493))
        (_ (dirCreate (str side "/asl/packages")))
        (_ (dirCreate (str side "/asl/packages/asl-gates")))
        (_ (dirCreate (str side "/asl/packages/asl-gates/src")))
        (_ (fileWrite (str side "/asl/packages/asl-gates/src/auditMain.asl") "(module asl-gates/auditMain)\n"))
        (native (optionOr (envGet "ASL_NATIVE_CLI_DIR") ""))
        (_ (assert (not (stringEmpty? native)) "the test runs on a native CLI whose dir the wrapper names"))
        (r (mc/checkSide! side (str native "/bin") "foreign" (+ (monotonicNs) 300000000000) 300 (mc/cleanEnvWith (list)) ""))
        (ran (fileExists? mark))
        (_ (assert (not ran) "MERGE-SPEED: auditing a fresh side through the bare native binary never runs the side's own bin/asl (no build.sh --cold in the side)"))
        (_ (assert (match r ((ok _) true) ((err e) (stringStartsWith? e "no receipt"))) "the audit child ran and ended (a receipt, or none from the fake tree), not a deadline"))
        (_ (fr/runShell! (str "/bin/rm -rf '" dir "'") "/" (fr/childEnv (list)) (fr/limits 30 8)))]
    true)
