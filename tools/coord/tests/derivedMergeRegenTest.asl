(module asl-tools/coord/tests/derivedMergeRegenTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/fleet/run :a fr)])

fn ! sh dir: String argv: (List String) -> fr/Done
  (fr/runOneLimited (fr/job argv dir (fr/childEnv (list))) (fr/limits 60 16))

fn ! git dir: String args: (List String) -> fr/Done
  (sh dir (listAppend (list "git" "-c" "user.name=t" "-c" "user.email=t@example.invalid" "-c" "commit.gpgsign=false" "-c" "core.hooksPath=/dev/null") args))

fn ! put path: String text: String -> Bool
  (match (fileWrite path text) ((ok _) true) ((err _) false))

fn card -> String
  "asl/packages/asl-know/cards/pkg.asn"

fn ! commitAll! dir: String msg: String -> Bool
  (and (= (git dir (list "add" "-A")).exit 0) (= (git dir (list "commit" "-q" "-m" msg)).exit 0))

; (:m :do "a repo whose base holds the card and src.txt; main changes the card to M (and src.txt to MAIN when srcClash); branch u changes the card to U and src.txt to UNIT; returns the repo with u checked out and the rebase onto main attempted, which conflicts")
fn ! conflicted! base: String name: String srcClash: Bool -> String
  (let [(dir (str base "/" name))
        (_ (sh "." (list "mkdir" "-p" (str dir "/asl/packages/asl-know/cards"))))
        (_ (git dir (list "init" "-q" "-b" "main")))
        (_ (put (str dir "/" (card)) "base\n"))
        (_ (put (str dir "/src.txt") "base\n"))
        (_ (commitAll! dir "base"))
        (_ (git dir (list "checkout" "-q" "-b" "u")))
        (_ (put (str dir "/" (card)) "U\n"))
        (_ (put (str dir "/src.txt") "UNIT\n"))
        (_ (commitAll! dir "unit"))
        (_ (git dir (list "checkout" "-q" "main")))
        (_ (put (str dir "/" (card)) "M\n"))
        (_ (if srcClash (put (str dir "/src.txt") "MAIN\n") true))
        (_ (commitAll! dir "main"))
        (_ (git dir (list "checkout" "-q" "u")))
        (_ (git dir (list "rebase" "main")))]
    dir)

fn read p: String -> String
  (resultOr (fileReadString p) "?")

; (:m :ref COND-TRACK :do "gate: both sides changed a derived card: the rebase finishes with the base side's card and the unit's own src change, no rebase left in progress; a conflict in src.txt as well stays a conflict (false, src.txt still unmerged); derivedPath? holds for a card and missing.asn only")
fn ! runTests -> Bool
  (let [(base (str (optionOr (envGet "TMPDIR") "/tmp") "/derivedMergeRegenTest-" (stringFromInt64 (procSelf))))
        (_ (sh "." (list "rm" "-rf" base)))
        (_ (sh "." (list "mkdir" "-p" base)))
        (a (conflicted! base "cards" false))
        (okA (cd/rebaseDerived! a))
        (cardA (read (str a "/" (card))))
        (srcA (read (str a "/src.txt")))
        (stateA (stringTrim (git a (list "status" "--porcelain=v1" "-b")).out))
        (inProgA (fileExists? (str a "/.git/rebase-merge")))
        (b (conflicted! base "both" true))
        (okB (cd/rebaseDerived! b))
        (unmergedB (stringTrim (git b (list "diff" "--name-only" "--diff-filter=U")).out))
        (_ (sh "." (list "rm" "-rf" base)))]
    (do (assert okA "a derived-only conflict resolves")
        (assert (= cardA "M\n") (str "the card takes the base side: " cardA))
        (assert (= srcA "UNIT\n") (str "the unit's own change survives: " srcA))
        (assert (not inProgA) (str "no rebase left in progress: " stateA))
        (assert (not okB) "a conflict outside derived paths stays a conflict")
        (assert (stringContains? unmergedB "src.txt") (str "src.txt is still unmerged, nothing was resolved behind it: " unmergedB))
        (assert (and (cd/derivedPath? "asl/packages/asl-know/cards/x.asn") (and (cd/derivedPath? "asl/packages/asl-know/missing.asn") (not (cd/derivedPath? "asl/packages/asl-know/src/know.asl")))) "derived paths")
        true))
