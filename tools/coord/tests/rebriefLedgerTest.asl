(module asl-tools/coord/tests/rebriefLedgerTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-REBRIEF :do "gate: a rebrief writes the new row into the ledger the unit was imported from, so two import cycles keep the rebrief task, owns and gate and journal no refresh; a ledger that cannot be written refuses the rebrief and changes nothing; an id in two ledgers is refused by the rebrief and by the import, which journals one ledgerDup row per set")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "rebriefLedgerTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! readOr path: String -> String
  (resultOr (fileReadString path) "")

fn oldRow -> String
  "(:u :id R1 :auto true :do \"old task of R1\" :owns (\"a.txt\") :gate \"./bin/asl test a.asl\")"

fn newRow -> String
  "(:u :id R1 :auto true :do \"new task of R1\" :owns (\"b.txt\") :gate \"./bin/asl test b.asl\")"

fn ! unitOf! dir: String id: String -> st/Task
  (optionOr (listFind (fn [(u st/Task)] -> Bool (= u.id id)) (resultOr (st/readUnits! dir) (list))) (pf/unitIn "missing" ""))

fn ! count dir: String prefix: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (stringStartsWith? l prefix)) (stringLines (readOr (str dir "/journal.asn")))))

; (:m :do "a store whose ledger.path names a ledger holding R1 and R2, imported once, with the new row of R1 in <root>/new.asn")
fn ! storeOf! root: String name: String -> String
  (let [(dir (str root "/" name))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (_ (fileWrite (str root "/" name "Ledger.asn") (str (oldRow) "\n(:u :id R2 :auto true :do \"task of R2\" :owns (\"c.txt\") :gate \"true\")\n")))
        (_ (fileWrite (str dir "/ledger.path") (str root "/" name "Ledger.asn\nmain\n")))
        (_ (fileWrite (str root "/new.asn") (str (newRow) "\n")))
        (_ (cd/importCycle! (ctxOf dir)))]
    dir)

fn ! testRebrief root: String -> Bool
  (let [(dir (storeOf! root "ok"))
        (ledger (str root "/okLedger.asn"))
        (u0 (unitOf! dir "R1"))
        (asked (cd/requestRebrief! dir (list "R1") (str root "/new.asn")))
        (done (cd/rebriefDrain! (ctxOf dir)))
        (refreshes0 (count dir "(:refresh "))
        (_ (cd/importCycle! (ctxOf dir)))
        (_ (cd/importCycle! (ctxOf dir)))
        (u1 (unitOf! dir "R1"))
        (text (readOr ledger))]
    (do (assert (= u0.gate "./bin/asl test a.asl") (str "the first import stored the old row: " u0.gate))
        (assert (and asked (= done 1)) (str "the rebrief is applied: " (stringFromInt64 done)))
        (assert (stringContains? text (newRow)) (str "the ledger row is the rebrief row: " text))
        (assert (not (stringContains? text "old task of R1")) "the old row is gone from the ledger")
        (assert (stringContains? text "task of R2") "the other row of the ledger stays")
        (assert (stringEndsWith? text "\n") "the ledger keeps its final newline")
        (assert (= (listLength (filter (fn [(l String)] -> Bool (stringContains? l ":id R2")) (stringLines text))) 1) (str "the other row is not duplicated: " text))
        (assert (= (listLength (filter (fn [(l String)] -> Bool (stringContains? l ":id R1")) (stringLines text))) 1) (str "the rebrief row is not duplicated: " text))
        (assert (= (readOr (str dir "/tasks/R1.txt")) "new task of R1") (str "two imports keep the rebrief task: " (readOr (str dir "/tasks/R1.txt"))))
        (assert (and (= u1.gate "./bin/asl test b.asl") (= u1.owns (list "b.txt"))) (str "and its gate and owns: " u1.gate))
        (assert (= (count dir "(:refresh ") refreshes0) "the imports journal no refresh after the rebrief")
        (assert (not (listEmpty? (resultOr (dirList (str dir "/rebrief")) (list)))) "the replaced ledger row and the old definition are kept in <store>/rebrief")
        true))

fn ! testUnwritable root: String -> Bool
  (let [(dir (storeOf! root "ro"))
        (_ (dirCreate (str root "/roLedger.asn.rebrief.tmp")))
        (asked (cd/requestRebrief! dir (list "R1") (str root "/new.asn")))
        (done (cd/rebriefDrain! (ctxOf dir)))
        (u (unitOf! dir "R1"))
        (j (readOr (str dir "/journal.asn")))]
    (do (assert (and asked (= done 0)) (str "a ledger that cannot be written refuses the rebrief: " (stringFromInt64 done)))
        (assert (stringContains? j "(:rebrief :unit \"R1\" :refused \"ledgerUnwritable ") (str "naming the cause: " j))
        (assert (and (= u.gate "./bin/asl test a.asl") (= (readOr (str dir "/tasks/R1.txt")) "old task of R1")) "and the unit keeps its old definition")
        true))

fn ! testTwoLedgers root: String -> Bool
  (let [(dir (storeOf! root "dup"))
        (_ (fileWrite (str root "/dupSide.asn") (str (oldRow) "\n")))
        (_ (fileWrite (str dir "/ladder.asn") (str "(:queue :path \"" root "/dupSide.asn\")\n")))
        (_ (cd/importCycle! (ctxOf dir)))
        (_ (cd/importCycle! (ctxOf dir)))
        (_ (cd/importCycle! (ctxOf dir)))
        (dups (cd/ledgerDups! dir))
        (asked (cd/requestRebrief! dir (list "R1") (str root "/new.asn")))
        (done (cd/rebriefDrain! (ctxOf dir)))
        (j (readOr (str dir "/journal.asn")))]
    (do (assert (= (listLength dups) 1) (str "R1 is in two ledgers: " (stringFromInt64 (listLength dups))))
        (assert (= (count dir "(:ledgerDup ") 1) (str "three cycles journal one ledgerDup row: " (stringFromInt64 (count dir "(:ledgerDup "))))
        (assert (and (stringContains? j "dupSide.asn") (stringContains? j "dupLedger.asn")) "naming both ledgers")
        (assert (and asked (= done 0)) "the rebrief of an id in two ledgers is refused")
        (assert (stringContains? j "(:rebrief :unit \"R1\" :refused \"ledgers ") (str "with the ledgers named: " j))
        (assert (stringContains? (readOr (str root "/dupLedger.asn")) "old task of R1") "and neither ledger changes")
        true))

fn ! runTests -> Bool
  (let [(root (pf/scratch "rebriefLedger" "t"))
        (_ (pf/cleanup root))
        (ok1 (testRebrief root))
        (ok2 (testUnwritable root))
        (ok3 (testTwoLedgers root))
        (_ (pf/cleanup root))]
    (and ok1 (and ok2 ok3)))
