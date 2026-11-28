(module asl-cli/tests/staleExeTest
  :x [runTests]
  :i [(asl/packages/asl-cli/src/build :a b) (asl-tools/fleet/run :a run)])

; (:m :ref STALE-EXE-SILENT :do "a build that fails leaves no previous exe or stamp at -o, a good build writes a stamp, and the stamp check names both digests when they differ")
fn ! runIn argv: (List String) cwd: String -> run/Done
  (run/runOneLimited (run/job argv cwd (run/childEnv (list))) (run/limits 900 24))

fn ! runTests -> Bool
  (let [(root (resultOr (realPath ".") "."))
        (work (str root "/.asl/cache/staleExeTest." (stringFromInt64 (procSelf))))
        (_ (dirCreate (str root "/.asl/cache")))
        (made (dirCreate work))
        (exe (str work "/fixture"))
        (bad (str work "/bad.asl"))
        (good (str work "/good.asl"))
        (_ (fileWrite bad "(module bad :x [main] :i [])\nfn ! main args: (List String) -> (Result Int64 String)\n  (ok (undefinedSymbolHere 1))\n"))
        (_ (fileWrite good "(module good :x [main] :i [])\nfn ! main args: (List String) -> (Result Int64 String)\n  (ok 0)\n"))
        (_ (fileWrite exe "old"))
        (_ (fileWrite (b/stampPath exe) "olddigest"))
        (failed (runIn (list (str root "/bin/asl") "build" bad "-o" exe) root))
        (staleGone (not (or (fileExists? exe) (fileExists? (b/stampPath exe)))))
        (built (runIn (list (str root "/bin/asl") "build" good "-o" exe) root))
        (stamp (resultOr (fileReadString (b/stampPath exe)) ""))
        (same (b/exeStampCheck exe stamp))
        (diff (b/exeStampCheck exe "other"))
        (_ (pathRemove (b/stampPath exe)))
        (nostamp (b/exeStampCheck exe stamp))
        (cleaned (pathRemove work))]
    (do (assert (ok? made) "work dir created")
        (assert (!= failed.exit 0) "the failing build exits non-zero")
        (assert staleGone "a failed build removed the previous exe and its stamp")
        (assert (= built.exit 0) (str "a good build succeeds: " built.out))
        (assert (not (stringEmpty? stamp)) "a good build wrote a stamp")
        (assert (ok? same) "the stamp check passes on the matching digest")
        (assert (match diff ((err e) (and (stringContains? e stamp) (stringContains? e "other"))) ((ok _) false)) "a differing digest fails naming both digests")
        (assert (err? nostamp) "an exe without a stamp fails")
        (assert (ok? cleaned) "work dir removed")
        true))
