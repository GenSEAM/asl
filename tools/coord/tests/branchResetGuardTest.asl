; (:m :ref BRANCH-RESET-GUARD :do "gate for the lost-work class: a sh/ branch ahead of dev and main that a tool moves (freePool slot checkout -B) or that is gone when the claim runs (addWt!) keeps its old head under refs/lost/UNIT/<stamp> with one branchSaved row, and the claim re-attaches the newest saved head while it is still ahead; fixture repos live in a temp dir, every git call is bounded by the fleet run limits, nothing prints the environment")
(module asl/tools/coord/tests/branchResetGuardTest
  :x [runTests]
  :i [(asl-tools/coord/worktree :a w) (tools/fleet/freePool :a fp) (asl-tools/fleet/run :a fr)])

fn ! scratch -> String
  (str (optionOr (envGet "TMPDIR") "/tmp") "/branchResetGuardTest-" (stringFromInt64 (procSelf)))

fn ! sh dir: String argv: (List String) -> fr/Done
  (fr/runOneLimited (fr/job argv dir (fr/childEnv (list))) (fr/limits 120 16))

fn ! git dir: String args: (List String) -> Bool
  (= (sh dir (listAppend (list "git" "-c" "user.name=t" "-c" "user.email=t@example.invalid" "-c" "commit.gpgsign=false") args)).exit 0)

fn ! gitOut dir: String args: (List String) -> String
  (stringTrim (sh dir (cons "git" args)).out)

fn ! put path: String text: String -> Bool
  (match (fileWrite path text) ((ok _) true) ((err _) false))

fn ! fixture root: String -> Bool
  (let [(repo (str root "/repo"))]
    (and (= (sh "." (list "mkdir" "-p" repo)).exit 0)
      (and (git repo (list "init" "-q" "-b" "main"))
        (and (put (str repo "/data.txt") "1\n")
          (and (git repo (list "add" "-A"))
            (and (git repo (list "commit" "-q" "-m" "base"))
              (git repo (list "branch" "dev"))))))))

fn ! commitIn dir: String name: String -> Bool
  (and (put (str dir "/" name) "x\n")
    (and (git dir (list "add" "-A"))
      (git dir (list "commit" "-q" "-m" name))))

fn ! lostRefs repo: String unit: String -> String
  (gitOut repo (list "for-each-ref" "--format=%(objectname)" (str "refs/lost/" unit "/")))

fn ! journalHas repo: String needle: String -> Bool
  (match (fileReadString (str repo "/.git/branchSaved.asn")) ((ok t) (stringContains? t needle)) ((err _) false))

fn ! testSlot root: String -> Bool
  (let [(repo (str root "/repo"))
        (slot (str root "/slot"))
        (first (fp/ensureSlotWorktree! repo slot "sh/FP-A" "main"))
        (_ (commitIn slot "work.txt"))
        (old (gitOut slot (list "rev-parse" "HEAD")))
        (again (fp/ensureSlotWorktree! repo slot "sh/FP-A" "main"))
        (base (gitOut repo (list "rev-parse" "main")))]
    (do (assert (match first ((ok _) true) ((err _) false)) "slot worktree created")
        (assert (match again ((ok _) true) ((err _) false)) "slot reused for the next row")
        (assert (= (gitOut repo (list "rev-parse" "refs/heads/sh/FP-A")) base) "the slot branch moved to base")
        (assert (= (lostRefs repo "FP-A") old) "refs/lost/FP-A keeps the old ahead head")
        (assert (= (gitOut repo (list "cat-file" "-t" old)) "commit") "the old head object is intact")
        (assert (journalHas repo (str ":head \"" old "\"")) "one branchSaved row names the head")
        (assert (journalHas repo ":by \"freePool.ensureSlotWorktree\"") "the row names the tool")
        (let [(_ (fp/ensureSlotWorktree! repo slot "sh/FP-A" "main"))]
          (assert (= (lostRefs repo "FP-A") old) "a branch already at base saves nothing more"))
        true))

fn ! testClaim root: String -> Bool
  (let [(cfg (w/Cfg :repo (str root "/repo") :base (str root "/wts") :prefix "asex-" :archive (str root "/archive") :mainRef "main"))
        (repo (str root "/repo"))
        (a (w/addWt! cfg "U1" ""))
        (p (str root "/wts/asex-U1"))
        (_ (commitIn p "patch.txt"))
        (old (gitOut p (list "rev-parse" "HEAD")))
        (_ (git repo (list "update-ref" "refs/lost/U1/202612040825" old)))
        (_ (git repo (list "worktree" "remove" "--force" p)))
        (_ (git repo (list "branch" "-D" "sh/U1")))
        (again (w/addWt! cfg "U1" ""))]
    (do (assert (match a ((ok _) true) ((err _) false)) "unit worktree added")
        (assert (match again ((ok _) true) ((err _) false)) "claim recreated the missing branch")
        (assert (= (gitOut repo (list "rev-parse" "refs/heads/sh/U1")) old) "the claim re-attached the saved ahead head")
        (assert (fileExists? (str p "/patch.txt")) "the patch is back in the worktree")
        true))

fn ! testNoRestore root: String -> Bool
  (let [(cfg (w/Cfg :repo (str root "/repo") :base (str root "/wts") :prefix "asex-" :archive (str root "/archive") :mainRef "main"))
        (repo (str root "/repo"))
        (merged (gitOut repo (list "rev-parse" "main")))
        (_ (git repo (list "update-ref" "refs/lost/U2/202612040825" merged)))
        (r (w/addWt! cfg "U2" ""))]
    (do (assert (match r ((ok _) true) ((err _) false)) "claim without an ahead saved head")
        (assert (= (gitOut repo (list "rev-parse" "refs/heads/sh/U2")) merged) "a saved head dev already holds is not re-attached")
        (assert (match (w/saveAheadBranch! repo "sh/U2" "t") ((ok s) (stringEmpty? s)) ((err _) false)) "a branch at base is not saved")
        (assert (match (w/saveAheadBranch! repo "feature/x" "t") ((ok s) (stringEmpty? s)) ((err _) false)) "only sh/ branches are guarded")
        true))

fn ! testDiscard root: String -> Bool
  (let [(cfg (w/Cfg :repo (str root "/repo") :base (str root "/wts") :prefix "asex-" :archive (str root "/archive") :mainRef "main"))
        (repo (str root "/repo"))
        (a (w/addWt! cfg "D1" ""))
        (p (str root "/wts/asex-D1"))
        (_ (commitIn p "gone.txt"))
        (old (gitOut p (list "rev-parse" "HEAD")))
        (saved (w/saveDiscardedBranch! repo "sh/D1" "trialTest"))
        (_ (git repo (list "worktree" "remove" "--force" p)))
        (_ (git repo (list "branch" "-D" "sh/D1")))
        (again (w/addWt! cfg "D1" ""))]
    (do (assert (match a ((ok _) true) ((err _) false)) "discard unit added")
        (assert (match saved ((ok s) (stringContains? s "refs/lost/discarded/D1/")) ((err _) false)) "a deliberate discard pins under refs/lost/discarded")
        (assert (= (gitOut repo (list "for-each-ref" "--format=%(objectname)" "refs/lost/discarded/D1/")) old) "the discarded head is kept")
        (assert (stringEmpty? (lostRefs repo "D1")) "the claim restore namespace stays empty")
        (assert (match again ((ok _) true) ((err _) false)) "claim after a discard")
        (assert (= (gitOut repo (list "rev-parse" "refs/heads/sh/D1")) (gitOut repo (list "rev-parse" "main"))) "a discarded unit starts fresh from base")
        true))

fn ! runTests -> Bool
  (let [(root (scratch))]
    (do (assert (fixture root) "fixture repository built")
        (assert (testSlot root) "freePool slot checkout saves the ahead head")
        (assert (testClaim root) "claim restores from refs/lost")
        (assert (testNoRestore root) "no restore or save when nothing is ahead")
        (assert (testDiscard root) "deliberate discard is pinned apart from the restore namespace")
        (assert (= (sh "." (list "rm" "-rf" root)).exit 0) "fixture removed")
        true))
