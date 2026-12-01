(module asl-checker/resolveIndexCacheTest
  :x [runTests]
  :i [(asl-checker/resolve :a r) (asl-tools/fleet/run :a run)])

fn ! sh! argv: (List String) -> run/Done
  (run/runOneLimited (run/job argv "." (run/childEnv (list))) (run/limits 30 4))

fn namesOf ix: r/ModIndex -> (List String)
  (listSort (map (fn [(m r/IdxMod)] -> String m.name) ix.mods))

fn ! age! path: String -> Bool
  (ok? (fileUtime path (- (nowNs) 30000000000)))

; (:m :ref WARM-BUILD-OVERHEAD :do "the module index answers a file's header from the persisted per-root cache while its size and mtimeNs are unchanged (a doctored cache line proves it is served, not re-read), re-reads an edited file, and drops a deleted one from the cache file")
fn ! runTests -> Bool
  (let [(root (resultOr (realPath "/tmp") "/tmp"))
        (dir (str root "/resolveIndexCacheTest_" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (monotonicNs))))
        (made (ok? (dirCreate dir)))
        (a (str dir "/a.asl"))
        (b (str dir "/b.asl"))
        (wa (ok? (fileWrite a "(module idx/a :x [] :i [])\n")))
        (wb (ok? (fileWrite b "(module idx/b :x [] :i [])\n")))
        (aged (and (age! a) (age! b)))
        (cache (r/hdrFile! dir "k1"))
        (first (namesOf (r/ensureIndexKeyed! dir "k1" (r/emptyModIndex))))
        (cacheText (resultOr (fileReadString cache) ""))
        (statA (match (fileLstat a) ((ok st) (str (stringFromInt64 st.size) " " (stringFromInt64 st.mtimeNs)) ) ((err _) "")))
        (doctored (ok? (fileWrite cache (str a "\t" statA " idx/served\n" b "\t" "0 0 stale\n"))))
        (second (namesOf (r/ensureIndexKeyed! dir "k1" (r/emptyModIndex))))
        (rekeyed (namesOf (r/ensureIndexKeyed! dir "k2" (r/emptyModIndex))))
        (oldKeyGone (not (fileExists? cache)))
        (edited (ok? (fileWrite a "(module idx/aNew :x [] :i [])\n")))
        (agedA (age! a))
        (third (namesOf (r/ensureIndexKeyed! dir "k1" (r/emptyModIndex))))
        (removed (ok? (pathRemove b)))
        (fourth (namesOf (r/ensureIndexKeyed! dir "k1" (r/emptyModIndex))))
        (cacheAfter (resultOr (fileReadString cache) ""))
        (cleaned (sh! (list "rm" "-rf" dir cache (r/hdrFile! dir "k2"))))]
    (do
      (assert (and made (and wa (and wb aged))) "fixture workspace written and aged past the racy window")
      (assert (= first (list "idx/a" "idx/b")) "a first walk indexes both modules")
      (assert (and (stringContains? cacheText "idx/a") (stringContains? cacheText "idx/b")) "the first walk persists both headers")
      (assert (and doctored (= second (list "idx/b" "idx/served"))) "an unchanged file is answered from the cache, a line whose stamp no longer matches is re-read")
      (assert (= rekeyed (list "idx/a" "idx/b")) "a different reader key ignores the old cache and re-reads every header")
      (assert oldKeyGone "writing under a new reader key removes the old key's cache file")
      (assert (and edited agedA (= third (list "idx/aNew" "idx/b"))) "an edited file is re-read")
      (assert (and removed (= fourth (list "idx/aNew"))) "a deleted module is dropped from the index")
      (assert (not (stringContains? cacheAfter "idx/b")) "a deleted module is dropped from the cache file")
      true))
