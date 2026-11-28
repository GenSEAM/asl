(module asl-gates/tests/auditMetaTreeTest
  :x [runTests]
  :i [(asl-gates/auditGates :a ag) (asl-gates/metaAudit :a ma) (asl-tools/vcs/git :a gb) (asl-tools/fleet/run :a fr)])

fn sh! cmd: String -> fr/Done
  (fr/runShell! cmd "." (fr/childEnv (list)) (fr/defaultLimits))

fn nOf c: ag/Check -> Int64
  (match c.n ((some n) n) ((none) -1))

fn viol file: String kind: String -> ma/Violation
  (ma/Violation :file file :line 1 :kind kind :ev "x")

fn audit vs: (List ma/Violation) -> ma/Audit
  (ma/Audit :files (list) :violations vs :plain 0 :baselinePlain 0 :lowerable 0)

fn ! testBaselinePure -> Bool
  (let [(vs (list (viol "a.asl" "definitionMissing") (viol "a.asl" "definitionMissing") (viol "b.asl" "keyUnknown")))
        (rows (resultOr (ma/parseViolationBaseline "(:metaViolationBaseline (:v :path \"a.asl\" :kind definitionMissing :n 2) (:v :path \"b.asl\" :kind keyUnknown :n 1))") (mapEmpty)))
        (tight (ma/applyViolationBaseline (audit vs) rows))
        (below (ma/applyViolationBaseline (audit vs) (mapFromPairs (list (pair "a.asl|definitionMissing" 1) (pair "b.asl|keyUnknown" 1)))))
        (none (ma/applyViolationBaseline (audit vs) (mapEmpty)))
        (synced (ma/syncViolationBaseline (audit (list (viol "a.asl" "definitionMissing"))) rows))]
    (do (assert (= (mapSize rows) 2) "the baseline rows read")
        (assert (listEmpty? tight.violations) "counts at the baseline are clean")
        (assert (= (listLength below.violations) 2) "a group above its count is red")
        (assert (= (listLength none.violations) 3) "a group without a row is red")
        (assert (stringContains? synced ":path \"a.asl\" :kind definitionMissing :n 1") "sync lowers a count")
        (assert (not (stringContains? synced "b.asl")) "sync drops a cleared group")
        true))

fn ! gitFailureIsLoud -> Bool
  (let [(made (sh! "mktemp -d"))
        (dir (stringTrim (optionOr (listHead (stringLines (stringTrim made.out))) "")))
        (setup (sh! (str "mkdir -p '" dir "/asl/grammar' '" dir "/scripts/audit'")))]
    (do (assert (= setup.exit 0) "the non-git fixture is made")
        (assert (ok? (fileWrite (str dir "/asl/grammar/meta.asn") (resultOr (fileReadString "asl/grammar/meta.asn") ""))) "meta.asn copied")
        (let [(c (ag/coreCheck! dir "core" (list "audit" "meta")))]
          (do (assert (= c.err "ERR_META_GIT") (str "ls-files failure is an error, not an empty scan: " c.err))
              (assert (ok? (fileWrite (str dir "/scripts/audit/metaBaseline.asn") "(((")) "corrupt baseline written")
              (let [(b (ag/coreCheck! dir "core" (list "audit" "meta")))]
                (do (assert (= b.err "ERR_META_BASELINE") (str "a corrupt baseline fails: " b.err))
                    (assert (= (sh! (str "rm -rf '" dir "'")).exit 0) "removed")
                    true))))))

fn ! runTests -> Bool
  (let [(made (sh! "mktemp -d"))
        (dir (stringTrim made.out))
        (vpath (str dir "/scripts/audit/metaViolationBaseline.asn"))
        (bad (str "; (:m :owner x)\nfn f -> Int64\n  1\n\n; (:m :ref ROW-X :do \"ok\")\nfn g -> Int64\n  1\n\n; (:m :ref ROW-Y :do \"no row\")\nfn h -> Int64\n  1\n"))
        (setup (sh! (str "mkdir -p '" dir "/asl/grammar' '" dir "/scripts/audit' '" dir "/tools' '" dir "/.asl/mem/decisions' && cd '" dir "' && git init -q")))]
    (do
      (assert (testBaselinePure) "pure baseline helpers")
      (assert (= setup.exit 0) "the fixture repository is made")
      (assert (ok? (fileWrite (str dir "/asl/grammar/meta.asn") (resultOr (fileReadString "asl/grammar/meta.asn") ""))) "meta.asn copied")
      (assert (ok? (fileWrite (str dir "/.asl/mem/rows.asn") "(:rows (:u :id ROW-X :t \"x\"))\n")) "a ledger row written")
      (assert (ok? (fileWrite (str dir "/tools/bad.asl") bad)) "fixture written")
      (assert (ok? (fileWrite (str dir "/scripts/audit/metaBaseline.asn") "(:metaBaseline)\n")) "plain baseline written")
      (assert (= (gb/stageNamed! dir (list "tools/bad.asl")).exit 0) "fixture tracked through the vcs layer")
      (let [(c0 (ag/coreCheck! dir "core" (list "audit" "meta")))
            (seedRefused (ag/coreCheck! dir "core" (list "audit" "meta" "--seed")))
            (storeMade (sh! (str "mkdir -p '" dir "/.asl/mem/work/SH' && mv '" dir "/.asl/mem/rows.asn' '" dir "/.asl/mem/work/SH/rows.asn'")))
            (c1 (ag/coreCheck! dir "core" (list "audit" "meta")))]
        (do (assert (= (nOf c0) 1) (str "store absent: refs skipped, only the bad key remains: " (stringFromInt64 (nOf c0))))
            (assert (stringContains? c0.ev ":refs :skipped :reason") "the skip is stated loudly")
            (assert (= storeMade.exit 0) "the ignored ledger store is made")
            (assert (= seedRefused.err "ERR_META_SYNC") "seed with the store absent is refused")
            (assert (= (nOf c1) 2) (str "the tree scope flags a bad comment and an unknown row id, a known row id is clean: " (stringFromInt64 (nOf c1))))
            (assert (ok? (fileWrite vpath "(:metaViolationBaseline (:v :path \"tools/bad.asl\" :kind keyUnknown :n 1) (:v :path \"tools/bad.asl\" :kind refUnresolved :n 1))\n")) "baseline written")
            (let [(c2 (ag/coreCheck! dir "core" (list "audit" "meta")))]
              (do (assert (= (nOf c2) 0) "counts at the baseline are green")
                  (assert (ok? (fileWrite (str dir "/tools/worse.asl") "; (:m :owner y)\nfn w -> Int64\n  1\n")) "a new file written")
                  (assert (= (gb/stageNamed! dir (list "tools/worse.asl")).exit 0) "new file tracked through the vcs layer")
                  (let [(c3 (ag/coreCheck! dir "core" (list "audit" "meta")))]
                    (do (assert (= (nOf c3) 1) "a new file with a bad comment is red")
                        (assert (ok? (fileWrite (str dir "/tools/bad.asl") "fn f -> Int64\n  1\n")) "the bad comments are fixed")
                        (let [(c4 (ag/coreCheck! dir "core" (list "audit" "meta" "--sync")))]
                          (do (assert (not (stringContains? (resultOr (fileReadString vpath) "") "bad.asl")) "sync drops the fixed file's rows")
                              (assert (= (nOf (ag/coreCheck! dir "core" (list "audit" "meta" "--seed"))) 1) "seeding reports the violations it records")
                              (assert (stringContains? (resultOr (fileReadString vpath) "") "tools/worse.asl") "the seed records the new file")
                              (assert (= (nOf (ag/coreCheck! dir "core" (list "audit" "meta"))) 0) "after the seed the tree is green")
                              (assert (= (sh! (str "rm -rf '" dir "'")).exit 0) "the fixture directory is removed")
                              (assert (gitFailureIsLoud) "a git ls-files failure and a corrupt baseline fail the audit")
                              true))))))))))
