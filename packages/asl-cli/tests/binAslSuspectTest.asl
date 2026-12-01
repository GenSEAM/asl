(module asl-cli/tests/binAslSuspectTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a run)])

fn ! sh! argv: (List String) -> run/Done
  (run/runOneLimited (run/job argv "." (run/childEnv (list))) (run/limits 30 4))

; (:m :ref BIN-ASL-FORKS :do "runs the suspect function of bin/asl itself, cut out of the shim by its first line, against a fixture tree: 1 means fresh, 0 means suspect; a dep not older than the stamp, a missing dep and an empty or absent deps file are suspect, and the nt mode flags a newer or missing dep")
fn ! rc root: String dir: String stamp: String mode: String -> Int64
  (let [(script (str root "/run.sh"))
        (wrote (fileWrite script (str "cd '" (resultOr (realPath ".") ".") "' && R='" root "' && eval \"$(sed -n '/^suspect()/p' bin/asl)\" && suspect '" dir "' '" stamp "' " mode "; echo $?\n")))
        (p (sh! (list "bash" script)))]
    (optionOr (stringToInt64 (stringTrim p.out)) -1))

fn ! runTests -> Bool
  (let [(root (str "/tmp/binAslSuspectTest_" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (monotonicNs))))
        (made (ok? (dirCreate (str root "/cli"))))
        (a (ok? (fileWrite (str root "/a.asl") "a\n")))
        (b (ok? (fileWrite (str root "/b.asl") "b\n")))
        (deps (ok? (fileWrite (str root "/cli/deps") "a.asl\nb.asl\n")))
        (stamp (str root "/head"))
        (stampWritten (ok? (fileWrite stamp "h\n")))
        (old (ok? (fileUtime (str root "/a.asl") (- (nowNs) 100000000000))))
        (old2 (ok? (fileUtime (str root "/b.asl") (- (nowNs) 100000000000))))
        (mid (ok? (fileUtime stamp (- (nowNs) 50000000000))))
        (fresh (rc root (str root "/cli") stamp ""))
        (freshNt (rc root (str root "/cli") stamp "nt"))
        (touched (ok? (fileUtime (str root "/a.asl") (nowNs))))
        (newer (rc root (str root "/cli") stamp ""))
        (newerNt (rc root (str root "/cli") stamp "nt"))
        (restored (ok? (fileUtime (str root "/a.asl") (- (nowNs) 100000000000))))
        (removed (ok? (pathRemove (str root "/b.asl"))))
        (missing (rc root (str root "/cli") stamp ""))
        (missingNt (rc root (str root "/cli") stamp "nt"))
        (emptied (ok? (fileWrite (str root "/cli/deps") "")))
        (empty (rc root (str root "/cli") stamp ""))
        (absent (rc root (str root "/nocli") stamp ""))
        (cleaned (sh! (list "rm" "-rf" root)))]
    (do
      (assert (and made (and a (and b (and deps (and stampWritten (and old (and old2 mid))))))) "fixture tree written with deps older than the stamp")
      (assert (= fresh 1) "every dep older than the stamp is fresh")
      (assert (= freshNt 1) "nt mode: no dep newer than the stamp is fresh")
      (assert (and touched (= newer 0)) "a dep newer than the stamp is suspect")
      (assert (= newerNt 0) "nt mode: a dep newer than the stamp is suspect")
      (assert (and restored removed (= missing 0)) "a missing dep is suspect")
      (assert (= missingNt 0) "nt mode: a missing dep is suspect")
      (assert (and emptied (= empty 0)) "an empty deps list is suspect")
      (assert (= absent 0) "an absent deps file is suspect")
      true))
