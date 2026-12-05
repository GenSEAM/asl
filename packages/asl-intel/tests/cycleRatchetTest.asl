(module asl-intel/tests/cycleRatchetTest
  :x [runTests]
  :i [(asl-intel :a intel)
      (asl-intel/coupling :a c)
      (asl-intel/host :a h)
      (asl-intel/fixture :a fx)])

fn ! fixtureDir! -> String
  (let [(base (optionOr (envGet "TMPDIR") "/tmp"))
        (dir (str base "/asl-intel-cycle-ratchet-" (stringFromInt64 (monotonicNs))))
        (made (dirCreate dir))]
    (do (assert (ok? made) (str "dirCreate failed for fixture " dir))
        dir))

fn ! writeIn! dir: String rel: String text: String -> Bool
  (let [(path (str dir "/" rel))
        (parts (stringSplit rel "/"))
        (sub (stringJoin (listTake parts (- (listLength parts) 1)) "/"))
        (made (dirCreate (str dir "/" sub)))
        (written (fileWrite path text))]
    (do (assert (ok? made) (str "mkdir " sub))
        (assert (ok? written) (str "write " rel))
        true))

fn manifest name: String entry: String -> String
  (str "(:package " name "\n :version \"0.1.0\"\n :entry \"" entry "\"\n :modules [\"" name "/" entry "\"]\n :dependencies [])\n")

fn modSrc id: String imports: String -> String
  (str "(module " id "\n  :x [f]\n  :i [" imports "])\n\nfn f -> Int64\n  1\n")

fn baseline! -> (Result Int64 String)
  (match (fileReadString "asl/packages/asl-intel/tests/fixtures/cycleRatchet.asn")
    ((err e) (err (str "cannot read fixture: " e)))
    ((ok text)
      (match (fx/readAsn text)
        ((err e) (err (str "fixture parse: " e)))
        ((ok forms)
          (match (listHead (filter (fn [(a fx/Asn)] -> Bool (= (fx/headKw a) "cycleRatchet")) forms))
            ((none) (err "fixture has no (:cycleRatchet ...) header"))
            ((some hd) (fx/kwInt hd "baselineCycles")))))))

fn countOf ctx: h/Ctx -> (Result Int64 String)
  (match (c/scanCodebase! ctx)
    ((err e) (err e))
    ((ok om)
      (match om
        ((none) (err "no asl/packages tree under the fixture home"))
        ((some s) (ok (c/cycleCount (c/analyzeCoupling s)))))))

fn ! runTests -> Bool
  (match (baseline!)
    ((err e) (do (eprintln e) (assert (stringEmpty? e) "fixture loads") false))
    ((ok want)
      (let [(dir (fixtureDir!))
            (w1 (writeIn! dir "asl/packages/pkgA/manifest.asn" (manifest "pkgA" "src/a.asl")))
            (w2 (writeIn! dir "asl/packages/pkgA/src/a.asl" (modSrc "pkgA/a" "(pkgB/src/b :a b)")))
            (w3 (writeIn! dir "asl/packages/pkgB/manifest.asn" (manifest "pkgB" "src/b.asl")))
            (w4 (writeIn! dir "asl/packages/pkgB/src/b.asl" (modSrc "pkgB/b" "(pkgA/src/a :a a)")))
            (ctx (h/Ctx :home dir :cwd dir :aslRoot "" :env (none)))
            (base (countOf ctx))
            (baseCount (match base ((ok n) n) ((err _) -1)))
            (w5 (writeIn! dir "asl/packages/pkgC/manifest.asn" (manifest "pkgC" "src/c.asl")))
            (w6 (writeIn! dir "asl/packages/pkgC/src/c.asl" (modSrc "pkgC/c" "(pkgA/src/a :a a)")))
            (w7 (writeIn! dir "asl/packages/pkgA/src/a.asl" (modSrc "pkgA/a" "(pkgB/src/b :a b) (pkgC/src/c :a c)")))
            (mut (countOf ctx))
            (mutCount (match mut ((ok n) n) ((err _) -1)))
            (cleaned (pathRemove dir))]
        (do
          (assert (ok? base) (match base ((err e) e) ((ok _) "")))
          (assert (= baseCount want) (str "baseline cycle count " (stringFromInt64 baseCount) " equals fixture " (stringFromInt64 want)))
          (assert (ok? mut) (match mut ((err e) e) ((ok _) "")))
          (assert (> mutCount baseCount) (str "mutant cycle count " (stringFromInt64 mutCount) " rises above baseline " (stringFromInt64 baseCount)))
          (assert (ok? cleaned) "fixture removed")
          true))))
