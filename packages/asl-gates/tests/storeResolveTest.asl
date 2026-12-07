(module asl-gates/tests/storeResolveTest
  :x [runTests]
  :i [(asl-gates/auditGates :a ag) (asl-tools/fleet/run :a fr)])

; (:m :ref STORE-OWN-BEFORE-SHARED :do "gate: a store directory whose .asn files are ALL git-tracked is still the store; the pre-fix resolver demanded an untracked store file, so in a linked worktree it skipped the tree's own store, read the dev checkout instead, and audit meta reported passed with n 0")
; (:m :ref STORE-OWN-BEFORE-SHARED :do "mutant: restore the tracked-ness veto (require an untracked store file) and this suite fails, because every file in the seeded store is committed")
fn ! runTests -> Bool
  (let [(root (str (resultOr (realPath ".") ".") "/scratch/storeResolveTest-" (procSelf)))
        (tree (str root "/tree"))
        (own (str tree "/.asl/mem/work"))
        (_ (dirCreate (str own "/SH")))
        (_ (fileWrite (str own "/SH/backlog-20261113.asn") "(:u :id TRACKED-ONE :p p2 :state landed)\n"))
        (_ (fileWrite (str tree "/a.txt") "a\n"))
        (init (fr/runOneLimited (fr/job (list "git" "init" "-q" "-b" "main") tree (fr/childEnv (list))) (fr/limits 60 0)))
        (add (fr/runOneLimited (fr/job (list "git" "-c" "user.name=t" "-c" "user.email=t@example.invalid" "add" "-A" ".") tree (fr/childEnv (list))) (fr/limits 60 0)))
        (com (fr/runOneLimited (fr/job (list "git" "-c" "user.name=t" "-c" "user.email=t@example.invalid" "commit" "-q" "-m" "seed") tree (fr/childEnv (list))) (fr/limits 60 0)))
        (held (ag/holdsLedger! own))
        (_ (pathRemove root))]
    (do
      (assert (= init.exit 0) "the fixture repo is created")
      (assert (= add.exit 0) "the seeded store files are staged")
      (assert (= com.exit 0) "the seeded store files are committed, so NONE of them is untracked - exactly the linked-worktree case")
      (assert held "a store holding only tracked .asn files is still a store")
      true))
