(module asl-cli/tests/nativeCliVerifiedTest
  :x [runTests]
  :i [(asl-cli/nativeCli :a nc) (asl-tools/fleet/run :a run)])

; (:m :ref BIN-ASL-FORKS :do "a root file whose content differs from the CLI's copy is never answered from the manifest: the first call byte-compares and records, a size or mtime change forces the compare again, and a differing file yields false")
fn ! runTests -> Bool
  (let [(root (str "/tmp/nativeCliVerifiedTest_" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (monotonicNs))))
        (dir (str root "/cli"))
        (made (ok? (dirCreate (str dir "/src"))))
        (a (ok? (fileWrite (str root "/a.asl") "alpha\n")))
        (aCopy (ok? (fileWrite (str dir "/src/a.asl") "alpha\n")))
        (aged (ok? (fileUtime (str root "/a.asl") (- (nowNs) 60000000000))))
        (paths (list "a.asl"))
        (first (nc/sameOrVerified? root dir paths))
        (recorded (fileExists? (nc/verifiedFile dir root)))
        (second (nc/sameOrVerified? root dir paths))
        (copyEdited (ok? (fileWrite (str dir "/src/a.asl") "beta\n")))
        (viaCopy (nc/sameOrVerified? root dir paths))
        (copyRestored (ok? (fileWrite (str dir "/src/a.asl") "alpha\n")))
        (edited (ok? (fileWrite (str root "/a.asl") "alpha-longer\n")))
        (agedAgain (ok? (fileUtime (str root "/a.asl") (- (nowNs) 50000000000))))
        (third (nc/sameOrVerified? root dir paths))
        (cleaned (run/runOneLimited (run/job (list "rm" "-rf" root) "." (run/childEnv (list))) (run/limits 30 4)))]
    (do
      (assert (and made (and a (and aCopy aged))) "fixture written")
      (assert first "an unchanged dep matches its copy")
      (assert recorded "a match older than the racy window is recorded")
      (assert second "the second call is answered and still true")
      (assert (and copyEdited copyRestored) "the CLI copy edited and restored")
      (assert (not viaCopy) "an edited CLI copy is not answered from the manifest")
      (assert (and edited agedAgain) "dep edited")
      (assert (not third) "an edited dep is not answered from the manifest")
      true))
