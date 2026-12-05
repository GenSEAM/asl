(module asl-tools/coord/tests/metaStoreAdmitTest
  :x [runTests]
  :i [(asl-gates/auditGates :a ag) (asl-tools/vcs/git :a gb) (asl-tools/fleet/run :a fr) (asl-tools/coord/mergeCheck :a mc) (asl-tools/coord/conductor :a cd)])

fn sh! cmd: String -> fr/Done
  (fr/runShell! cmd "." (fr/childEnv (list)) (fr/defaultLimits))

fn nOf c: ag/Check -> Int64
  (match c.n ((some n) n) ((none) -1))

; (:m :ref META-STORE-IN-ADMIT :do "gate: a stage-tree fixture whose git common dir has no ledger store resolves its meta refs through --store DIR (a missing ref is red, a present one clean), skips them without it, and fails loud on a store path that is absent; the merge-time audit argv and the admit argv carry the store, and the conductor names a missing store")
fn ! runTests -> Bool
  (let [(made (sh! "mktemp -d"))
        (dir (stringTrim made.out))
        (store (str dir "-store"))
        (src (str "; (:m :ref ROW-X :do \"ok\")\nfn g -> Int64\n  1\n\n; (:m :ref ROW-Y :do \"no row\")\nfn h -> Int64\n  1\n"))
        (setup (sh! (str "mkdir -p '" dir "/asl/grammar' '" dir "/scripts/audit' '" dir "/tools' '" dir "/.asl/mem/decisions' '" store "/SH' && cd '" dir "' && git init -q")))
        (adir (str dir "-adm"))
        (_ (sh! (str "mkdir -p '" adir "'")))
        (row "(:admission :on true :jobs 4 :limitS 1800)")
        (_ (fileWrite (str adir "/ladder.asn") (str row "\n")))
        (argv (stringJoin (cd/admitArgvFor! adir "/dev" "sh/H" "/scratch" "H" row) " "))]
    (do
      (assert (= setup.exit 0) "the fixture repository is made")
      (assert (ok? (fileWrite (str dir "/asl/grammar/meta.asn") (resultOr (fileReadString "asl/grammar/meta.asn") ""))) "meta.asn copied")
      (assert (ok? (fileWrite (str dir "/scripts/audit/metaBaseline.asn") "(:metaBaseline)\n")) "plain baseline written")
      (assert (ok? (fileWrite (str dir "/tools/refs.asl") src)) "fixture written")
      (assert (ok? (fileWrite (str store "/SH/rows.asn") "(:rows (:u :id ROW-X :t \"x\"))\n")) "the store holds ROW-X only")
      (assert (= (gb/stageNamed! dir (list "tools/refs.asl")).exit 0) "fixture tracked")
      (let [(c0 (ag/coreCheck! dir "core" (list "audit" "meta")))
            (c1 (ag/coreCheck! dir "core" (list "audit" "meta" "--store" store)))
            (_ (fileWrite (str store "/SH/rows2.asn") "(:rows (:u :id ROW-Y :t \"y\"))\n"))
            (c2 (ag/coreCheck! dir "core" (list "audit" "meta" "--store" store)))
            (c3 (ag/coreCheck! dir "core" (list "audit" "meta" "--store" (str dir "/nowhere"))))]
        (do (assert (stringContains? c0.ev ":refs :skipped") "no store anywhere and no flag: the refs are skipped, as before")
            (assert (not (stringContains? c1.ev ":refs :skipped")) (str "--store given: the refs are checked, not skipped: " c1.ev))
            (assert (= (nOf c1) 1) (str "--store given: the missing ref ROW-Y is red: " (stringFromInt64 (nOf c1))))
            (assert (= (nOf c2) 0) (str "--store holding both rows: green: " (stringFromInt64 (nOf c2))))
            (assert (= c3.err "ERR_META_STORE") (str "an absent --store is a loud error: " c3.err))
            (assert (stringContains? c3.ev "nowhere") "the error names the path")
            (assert (listContains? (mc/auditArgvStore "c" "consistency" "/t" "/v" "/s") "/s") "the merge-time consistency argv carries the store")
            (assert (= (mc/auditArgvStore "c" "consistency" "/t" "/v" "") (mc/auditArgvIn "c" "consistency" "/t" "/v")) "no store adds nothing")
            (assert (= (mc/auditArgvStore "c" "gates" "/t" "/v" "/s") (mc/auditArgv "c" "gates" "/t")) "gates take no store")
            (assert (= (cd/ledgerStoreOf "/dev") "/dev/.asl/mem/work") "the store is the dev clone's .asl/mem/work")
            (assert (stringContains? argv " --store /dev/.asl/mem/work ") (str "the admit argv passes the store: " argv))
            (assert (= (sh! (str "rm -rf '" dir "' '" store "' '" adir "'")).exit 0) "fixtures removed")
            true))))
