(module asl-tools/coord/tests/ledgerOffBaseTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/fleet/run :a fr)])

; (:m :ref LEDGER-OFF-BASE :do "a dev commit touching only .asl/mem, doc.asn or cards is no base movement; a code commit is")
fn ! sh dir: String argv: (List String) -> fr/Done
  (fr/runOneLimited (fr/job argv dir (fr/childEnv (list))) (fr/limits 60 16))

fn ! git dir: String args: (List String) -> fr/Done
  (sh dir (listAppend (list "git" "-c" "user.name=t" "-c" "user.email=t@example.invalid" "-c" "commit.gpgsign=false") args))

fn ! commit! dir: String path: String -> String
  (let [(_ (sh dir (list "sh" "-c" (str "mkdir -p $(dirname " path ") && date +%N >> " path))))
        (_ (git dir (list "add" "-A")))
        (_ (git dir (list "commit" "-qm" path)))]
    (stringTrim (git dir (list "rev-parse" "HEAD")).out))

fn ! runTests -> Bool
  (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/ledgerOffBaseTest-" (stringFromInt64 (procSelf))))
        (_ (sh "/" (list "rm" "-rf" dir)))
        (_ (dirCreate dir))
        (_ (git dir (list "init" "-q" "-b" "main")))
        (a (commit! dir "code.txt"))
        (b (commit! dir ".asl/mem/ledger.asn"))
        (c (commit! dir "pkg/doc.asn"))
        (d (commit! dir "cards/x.md"))
        (e (commit! dir "code.txt"))
        (offOnly (cd/offBaseOnly? dir a d))
        (codeMoves (cd/offBaseOnly? dir a e))
        (_ (sh "/" (list "rm" "-rf" dir)))]
    (do (assert (cd/offBasePath? ".asl/mem/work/x.asn") "mem path is off base")
        (assert (not (cd/offBasePath? "asl/tools/coord/conductor.asl")) "code path is on base")
        (assert offOnly "a range of mem, doc.asn and cards commits is no base movement")
        (assert (not codeMoves) "a range holding a code commit is base movement")
        (assert (not (cd/offBaseOnly? "/nonexistent-dir-x" a e)) "an unreadable diff is base movement, never off base")
        true))
