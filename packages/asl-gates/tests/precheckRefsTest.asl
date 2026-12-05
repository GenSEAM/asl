(module asl-gates/tests/precheckRefsTest
  :x [runTests]
  :i [(asl-gates/metaAudit :a meta)])

; (:m :ref WRITER-REF-PRECHECK :do "the write-stage precheck reports a (:m :ref ID) that no ledger row defines when the worktree can reach a ledger store, its own or its repository's through the .git file, and stays silent without one")
fn ! scratch -> String
  (str "/tmp/precheckRefsTest-" (stringFromInt64 (procSelf)))

fn ! put path: String text: String -> Unit
  (let [(_ (fileWrite path text))] ())

fn ! mkdirs ps: (List String) -> Unit
  (let [(_ (map (fn [(d String)] -> (Result Unit String) (dirCreate d)) ps))] ())

fn ! kinds root: String -> (List String)
  (match (meta/precheck! root (list "asl/packages/x/src/a.asl"))
    ((ok vs) (map (fn [(v meta/Violation)] -> String v.kind) vs))
    ((err e) (list (str "ERR " e))))

fn ! fixture root: String -> Unit
  (let [(_ (mkdirs (list root (str root "/asl") (str root "/asl/grammar") (str root "/asl/packages") (str root "/asl/packages/x") (str root "/asl/packages/x/src"))))
        (_ (put (str root "/asl/grammar/meta.asn") (resultOr (fileReadString "asl/grammar/meta.asn") "")))
        (_ (put (str root "/asl/packages/x/src/a.asl") "; (:m :ref NOPE-REF-ID :do \"a ref no ledger row defines\")\nfn f x: Int64 -> Int64\n  x\n\n; (:m :ref KNOWN-ROW :do \"a ref the store defines\")\nfn g x: Int64 -> Int64\n  x\n"))]
    ())

fn ! testPrecheckRefs -> Bool
  (let [(base (scratch))
        (plain (str base "/plain"))
        (repo (str base "/repo"))
        (wt (str base "/wt"))
        (_ (mkdirs (list base)))
        (_ (fixture plain))
        (_ (fixture wt))
        (_ (mkdirs (list repo (str repo "/.asl") (str repo "/.asl/mem") (str repo "/.asl/mem/work") (str repo "/.git") (str repo "/.git/worktrees") (str repo "/.git/worktrees/wt"))))
        (_ (put (str repo "/.asl/mem/work/rows.asn") "(:u :id KNOWN-ROW :do \"x\")\n"))
        (_ (put (str wt "/.git") (str "gitdir: " repo "/.git/worktrees/wt\n")))
        (none (kinds plain))
        (viaGit (kinds wt))
        (_ (mkdirs (list (str plain "/.asl") (str plain "/.asl/mem") (str plain "/.asl/mem/work"))))
        (_ (put (str plain "/.asl/mem/work/rows.asn") "(:u :id KNOWN-ROW :do \"x\")\n"))
        (own (kinds plain))
        (_ (pathRemove base))]
    (do (assert (= (listLength none) 0) (str "no store: refUnresolved dropped as before: " (stringJoin none ",")))
        (assert (= viaGit (list "refUnresolved")) (str "worktree .git file reaches the repo store, only the unknown ref is reported: " (stringJoin viaGit ",")))
        (assert (= own (list "refUnresolved")) (str "own store: only the unknown ref is reported: " (stringJoin own ",")))
        true))

fn ! runTests -> Bool
  (do (assert (testPrecheckRefs) "precheck keeps refUnresolved when a ledger store is reachable")
      true)
