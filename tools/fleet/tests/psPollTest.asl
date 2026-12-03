(module asl/tools/fleet/tests/psPollTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a fr)])

; (:m :ref MERGE-SPEED :do "a guarded child of about 3 s takes a handful of process snapshots, not one per 250 ms: a probe script runs fr/runOneLimited on sleep 3 with a ps shim first on PATH that counts its calls (dev took 14, node2 2026-12-03), so the descendant check costs no measurable share of the CPU quota")
fn ! scratch -> String
  (str (optionOr (envGet "TMPDIR") "/tmp") "/psPollTest-" (stringFromInt64 (procSelf)))

fn probeText -> String
  (stringJoin (list "(module psPollProbe"
                    "  :x [main]"
                    "  :i [(asl-tools/fleet/run :a fr)])"
                    ""
                    "fn ! main args: (List String) -> (Result Int64 String)"
                    "  (let [(d (fr/runOneLimited (fr/job (list \"sleep\" \"3\") \"/\" (fr/childEnv (list))) (fr/limits 30 64)))]"
                    "    (ok d.exit))"
                    "")
              "\n")

fn ! runTests -> Bool
  (let [(dir (scratch))
        (shim (str dir "/shim"))
        (count (str dir "/count"))
        (_ (fr/runShell! (str "/bin/rm -rf '" dir "'") "/" (fr/childEnv (list)) (fr/limits 30 8)))
        (_ (dirCreate dir))
        (_ (dirCreate shim))
        (_ (fileWrite (str shim "/ps") (str "#!/bin/sh\necho ps >> '" count "'\nexec /bin/ps \"$@\"\n")))
        (_ (fileChmod (str shim "/ps") 493))
        (_ (fileWrite count ""))
        (_ (fileWrite (str dir "/psPollProbe.asl") (probeText)))
        (path (str "PATH=" shim ":" (optionOr (envGet "PATH") "/usr/bin:/bin")))
        (d (fr/runOneLimited (fr/job (list "./bin/asl" "run" (str dir "/psPollProbe.asl")) "." (fr/childEnv (list path))) (fr/limits 600 64)))
        (n (listLength (filter (fn [(l String)] -> Bool (= (stringTrim l) "ps")) (stringLines (resultOr (fileReadString count) "")))))
        (_ (assert (= d.exit 0) (str "the probe's guarded sleep 3 ran to its end: " (stringTrim d.out))))
        (_ (assert (>= n 1) (str "the guarded run took its descendant snapshots through the ps on PATH (" (stringFromInt64 n) ")")))
        (_ (assert (<= n 5) (str "MERGE-SPEED: a 3 s guarded child takes at most 5 process snapshots, not one per 250 ms (" (stringFromInt64 n) ")")))
        (_ (fr/runShell! (str "/bin/rm -rf '" dir "'") "/" (fr/childEnv (list)) (fr/limits 30 8)))]
    true)
