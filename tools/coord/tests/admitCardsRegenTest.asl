(module asl-tools/coord/tests/admitCardsRegenTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref ADMIT-CARDS-REGEN :do "stand-in host of the fixture: know gen appends a group row, coverageRatchet --register a baseline row, missing reports none")
fn stubText -> String
  (str "#!/bin/sh\n"
       "if [ \"$1\" = check ]; then shift; for f in \"$@\"; do echo \"ok $f: x\"; done; exit 0; fi\n"
       "echo \"$*\" >> \"$PWD/.git/stubArgv\"\n"
       "case \"$*\" in\n"
       "*asl-know/src/know.asl\\ gen*) mkdir -p asl/packages/asl-know; echo '(:group :id \"x\" :members \"pk\")' >> asl/packages/asl-know/groups.asn;;\n"
       "*coverageRatchet.asl*--register*) mkdir -p tools; echo '(:pkg pk :exports 1 :covered 0)' >> tools/coverageBaseline.asn;;\n"
       "*know.asl\\ missing*) echo '(:know :missing :new 0)';;\n"
       "esac\nexit 0\n")

; (:m :ref ADMIT-CARDS-REGEN :do "gate: admitRegen! on a unit whose branch adds a package with no groups row commits the group and baseline rows on the branch; a unit with no worktree is left alone; admitStage calls it before the fetch and the gates (source order), red when the call is removed")
fn ! runTests -> Bool
  (let [(root (pf/scratch "admitCardsRegen" "a"))
        (_ (pf/cleanup root))
        (p (str root "/repo"))
        (dir (str root "/store"))
        (_ (pf/sh (str "mkdir -p " p "/bin " dir)))
        (_ (fileWrite (str p "/bin/asl") (stubText)))
        (made (pf/sh (str "cd " p " && chmod +x bin/asl && git init -q -b main && git config user.email t@example.invalid && git config user.name t && mkdir -p asl/packages/pk/src && echo a > asl/packages/pk/src/a.asl && git add -A && git commit -qm c0 && git checkout -qb sh/W1 && echo i > impl.txt && git add -A && git commit -qm c1 && echo madeOk")))
        (u (with (pf/unitIn "W1" "true") :owns (list "asl/packages/pk/src/a.asl") :base "main"))
        (c (with (pf/cuIn "W1" "admitting" p "sh/W1") :wt p))
        (none (cd/admitRegen! dir p u (with c :wt "")))
        (before (stringTrim (cd/gitOut p (list "rev-parse" "HEAD")).out))
        (landed (cd/admitRegen! dir p u c))
        (after (stringTrim (cd/gitOut p (list "rev-parse" "HEAD")).out))
        (files (stringTrim (cd/gitOut p (list "show" "--name-only" "--format=" "HEAD")).out))
        (src (resultOr (fileReadString "asl/tools/coord/conductor.asl") ""))
        (adm (optionOr (listGet (stringSplit src "fn ! admitStage rc") 1) ""))
        (admBody (optionOr (listHead (stringSplit adm "\n\n")) ""))
        (_ (pf/cleanup root))]
    (do (assert (stringContains? made "madeOk") "fixture repo built")
        (assert (not none) "a unit with no worktree is left alone")
        (assert landed "the regeneration commit landed at admit")
        (assert (!= before after) "the branch head moved by the regeneration commit")
        (assert (stringContains? files "asl/packages/asl-know/groups.asn") (str "the group row is committed on the branch: " files))
        (assert (stringContains? files "tools/coverageBaseline.asn") (str "the baseline row is committed on the branch: " files))
        (assert (stringContains? (optionOr (listHead (stringSplit admBody "admitArgvFor!")) "") "(admitRegen! store rc.repo u c)") "admitStage runs admitRegen! before the admit gates")
        true))
