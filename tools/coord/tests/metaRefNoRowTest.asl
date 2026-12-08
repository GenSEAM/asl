(module asl-tools/coord/tests/metaRefNoRowTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref META-REF-NO-ID-ROW :do "gate: the write precheck refuses a unit whose added (:m :ref ID) has no row anywhere with ERR_META_REF_NO_ROW ID, and accepts the same write when the row is in a tracked ledger; red when the precheck call is removed")
fn n x: Int64 -> String
  (stringFromInt64 x)

fn ! readOr p: String -> String
  (resultOr (fileReadString p) "")

fn gateOf root: String -> String
  (str (fr/stubHostPath) " test " root "/gcheck.asl")

fn ! rootFor name: String -> String
  (let [(root (pf/scratch "metaRefNoRow" name))
        (_ (pf/cleanup root))
        (_ (dirCreate root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (str root "/gcheck.asl") "echo \"assert 1\"\n"))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (fileWrite (cd/worktreesPath store) (str root "/wts")))
        (_ (pf/sh (str "mkdir -p " repo "/.asl/mem/work/SH && printf '%s\\n' '(:u :id KNOWN-ROW :p p2 :state landed)' > " repo "/.asl/mem/work/SH/backlog.asn && cd " repo " && git add -A && git -c user.email=t@example.invalid -c user.name=t commit -qm ledger && echo ledgerOk")))]
    root)

fn ! cuNow root: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! (str root "/store"))) (pf/cuIn id "absent" "" ""))

fn ! write! root: String u: st/Task src: String -> cd/Res
  (let [(store (str root "/store"))
        (spec (readOr (str (pf/here) "/asl/grammar/meta.asn")))
        (rc (cd/realCfg (list "--repo" (str root "/repo") "--home" (str root "/home") "--worktrees" (str root "/wts")) store))
        (run (fn [(rcx cd/RealCfg) (lane String) (id String) (prof String) (p String) (task String) (owns (List String)) (gates (List String)) (extra String)] -> fr/Done
               (let [(_ (fileWrite (str root "/task-" id) task))
                     (_ (dirCreate (str p "/asl/grammar")))
                     (_ (fileWrite (str p "/asl/grammar/meta.asn") spec))
                     (_ (fileWrite (str p "/asl/x.asl") src))
                     (_ (pf/sh (str "cd " p " && git add -A && git -c user.email=t@example.invalid -c user.name=t commit -qm '(:c :a t :do writer :g none :ev (T))'")))]
                 (fr/Done :idx 0 :exit 0 :out "" :ms 0 :verdict "exit"))))]
    (cd/writeResWith run rc store u (cuNow root u.id)))

fn ! unitOf root: String id: String -> st/Task
  (with (pf/unitIn id (gateOf root)) :owns (list "asl/x.asl" "asl/grammar/meta.asn"))

fn ! runTests -> Bool
  (let [(root (rootFor "a"))
        (store (str root "/store"))
        (u (unitOf root "M1"))
        (_ (pf/seedUnit! root u "writing" ""))
        (bad (write! root u "; (:m :ref SOMEID :do \"x\")\nfn f -> Int64\n  1\n"))
        (good (unitOf root "M2"))
        (_ (pf/seedUnit! root good "writing" ""))
        (ok (write! root good "; (:m :ref KNOWN-ROW :do \"x\")\nfn f -> Int64\n  1\n"))
        (_ (pf/cleanup root))]
    (do (assert (and (= bad.ok 0) (stringContains? bad.sig "ERR_META_REF_NO_ROW SOMEID")) (str "a ref with no row anywhere is refused naming it: ok " (n bad.ok) " " bad.sig))
        (assert (and (= ok.ok 1) (stringEmpty? ok.sig)) (str "the same write with the row in a tracked ledger is accepted: ok " (n ok.ok) " " ok.sig))
        true))
