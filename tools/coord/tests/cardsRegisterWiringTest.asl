(module asl-tools/coord/tests/cardsRegisterWiringTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref NEWPKG-REGISTER :do "stand-in host of the fixture: logs every argv to .git/stubArgv; know gen appends a group row, coverageRatchet --register appends a baseline row, missing reports none, check passes")
fn stubText -> String
  (str "#!/bin/sh\n"
       "if [ \"$1\" = check ]; then shift; for f in \"$@\"; do echo \"ok $f: x\"; done; exit 0; fi\n"
       "echo \"$*\" >> \"$PWD/.git/stubArgv\"\n"
       "case \"$*\" in\n"
       "*asl-know/src/know.asl\\ gen*) mkdir -p asl/packages/asl-know; echo '(:group :id \"x\" :members \"pk\")' >> asl/packages/asl-know/groups.asn;;\n"
       "*coverageRatchet.asl*--register*) mkdir -p tools; echo '(:pkg pk :exports 1 :covered 0)' >> tools/coverageBaseline.asn;;\n"
       "*know.asl\\ missing*) echo '(:know :missing :new 0)';;\n"
       "esac\nexit 0\n")

; (:m :ref NEWPKG-REGISTER :do "gate: cardsRegen! on a unit that owns a package runs know gen and then coverageRatchet --register in the worktree and commits asl/packages/asl-know/groups.asn and tools/coverageBaseline.asn; red when either call or the commit of either file is removed")
fn ! runTests -> Bool
  (let [(root (pf/scratch "cardsRegisterWiring" "a"))
        (_ (pf/cleanup root))
        (p (str root "/repo"))
        (dir (str root "/store"))
        (_ (pf/sh (str "mkdir -p " p "/bin " dir)))
        (_ (fileWrite (str p "/bin/asl") (stubText)))
        (made (pf/sh (str "cd " p " && chmod +x bin/asl && git init -q -b main && git config user.email t@example.invalid && git config user.name t && mkdir -p asl/packages/pk/src && echo a > asl/packages/pk/src/a.asl && git add -A && git commit -qm c0 && git checkout -qb sh/W1 && echo i > impl.txt && git add -A && git commit -qm c1 && echo madeOk")))
        (u (with (pf/unitIn "W1" "true") :owns (list "asl/packages/pk/src/a.asl") :base "main"))
        (landed (cd/cardsRegen! dir p u "m" p))
        (argv (resultOr (fileReadString (str p "/.git/stubArgv")) ""))
        (files (stringTrim (cd/gitOut p (list "show" "--name-only" "--format=" "HEAD")).out))
        (_ (pf/cleanup root))]
    (do (assert (stringContains? made "madeOk") "fixture repo built")
        (assert landed (str "the regeneration commit landed: " argv))
        (assert (stringContains? argv "asl-know/src/know.asl gen") (str "know gen ran: " argv))
        (assert (stringContains? argv (str "asl/tools/coverageRatchet.asl --root " p " --register")) (str "coverageRatchet --register ran on the worktree: " argv))
        (assert (stringContains? files "asl/packages/asl-know/groups.asn") (str "groups.asn is in the commit: " files))
        (assert (stringContains? files "tools/coverageBaseline.asn") (str "coverageBaseline.asn is in the commit: " files))
        true))
