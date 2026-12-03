(module asl-cli/nativeRefreshContentHitTest :x [runTests]
  :i [(asl-tools/fleet/run :a fr) (asl/packages/asl-cli/src/nativeCli :a nc) (asl/packages/asl-cli/src/nativeRefresh :a nr)])

; (:m :ref CLI-STALE-BY-CONTENT :do "a headless tree whose content matches a built cli-KEY entry adopts it with no build, a same-size but different-byte dep is not a hit, and an absent head (empty dir) is never pinned, so a read-only verb cannot be served by no CLI at all; the scratch cache holds only the fixture entries, so the scan is exact")
fn ! put! path: String text: String -> Bool
  (ok? (fileWrite path text))

fn ! exe! path: String text: String -> Bool
  (and (put! path text) (ok? (fileChmod path 493)))

fn ! mkdirs! dirs: (List String) -> Bool
  (listAll? (fn [(d String)] -> Bool (ok? (dirCreate d))) dirs)

fn ! slurp path: String -> String
  (resultOr (fileReadString path) "")

fn ! rootAt! r: String text: String -> Bool
  (and (mkdirs! (list (str r "/src"))) (put! (str r "/src/in.asl") text))

fn ! cliAt! dir: String text: String -> Bool
  (and (mkdirs! (list dir (str dir "/src/src")))
       (and (exe! (str dir "/bin") "#!/bin/sh\nexit 0\n")
            (and (put! (str dir "/deps") "src/in.asl\n") (put! (str dir "/src/src/in.asl") text))))

fn noBuild r: String c: String -> Int64
  99

fn ! hitCase base: String -> Bool
  (let [(cache (str base "/hitCache"))
        (r (str base "/hitRoot"))
        (cli (str cache "/cli-K"))
        (made (and (rootAt! r "aa\n") (cliAt! cli "aa\n")))
        (rc (nr/refreshBody! r cache (list "version") noBuild))
        (headNow (stringTrim (slurp (nc/headPath cache r))))]
    (do (assert made "the headless hit fixture was made")
        (assert (= rc 0) (str "a headless tree whose content matches a built CLI refreshes with exit 0: " (stringFromInt64 rc)))
        (assert (= headNow cli) (str "the head was adopted from the content match: " headNow))
        true))

fn ! staleCase base: String -> Bool
  (let [(cache (str base "/staleCache"))
        (r (str base "/staleRoot"))
        (old (str cache "/cli-OLD"))
        (log (str base "/stale.log"))
        (made (and (rootAt! r "bb\n") (cliAt! old "aa\n")))
        (build (fn [(root String) (c String)] -> Int64
                 (do (fileAppend log "build\n")
                     (if (and (cliAt! (str c "/cli-B") "bb\n") (put! (nc/headPath c root) (str c "/cli-B\n"))) 0 1))))
        (rc (nr/refreshBody! r cache (list "version") build))
        (headNow (stringTrim (slurp (nc/headPath cache r))))
        (events (slurp log))]
    (do (assert made "the same-size stale fixture was made")
        (assert (= rc 0) (str "a stale head still builds and refreshes with exit 0: " (stringFromInt64 rc)))
        (assert (= events "build\n") (str "a same-size dep whose bytes differ is not a content hit: " events))
        (assert (= headNow (str cache "/cli-B")) (str "the built entry was adopted: " headNow))
        true))

fn ! formsCase base: String -> Bool
  (let [(r (str base "/formsRoot"))
        (made (and (rootAt! r "aa\n") (put! (str r "/.asl.config.asn") "(:aslConfig (:nativeCli (:formsPin true)))\n")))]
    (do (assert made "the forms fixture was made")
        (assert (not (nc/formsPinned? r "" (list "version"))) "an absent head never counts as pinned for a read-only verb")
        (assert (not (nc/formsFallback? r "" (list "version"))) "an absent head never takes the forms fallback")
        true))

fn ! runTests -> Bool
  (let [(tmp (optionOr (envGet "TMPDIR") "/tmp"))
        (base (str tmp "/nativeRefreshContentHit_" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (monotonicNs))))
        (made (ok? (dirCreate base)))
        (a (hitCase base))
        (b (staleCase base))
        (c (formsCase base))
        (removed (fr/runOneLimited (fr/job (list "/bin/rm" "-rf" base) tmp (fr/childEnv (list))) (fr/limits 60 4)))]
    (do (assert (and made (= removed.exit 0)) "the scratch tree was made and removed")
        (assert a "a headless content hit adopts the warm CLI")
        (assert b "a byte-level stale dep still builds")
        (assert c "an absent head is never pinned")
        true))
