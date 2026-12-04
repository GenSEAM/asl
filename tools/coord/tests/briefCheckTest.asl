(module asl-tools/coord/tests/briefCheckTest
  :x [runTests]
  :i [(asl-tools/coord/briefCheck :a bc) (asl-tools/coord/planImport :a pi) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr)])

; (:m :ref BRIEF-PREMISE-GATE :do "the real intake (planImport planIn!, the path every conductor cycle takes) on a fixture repo as the base: intake returns without running any gate (the gate counter file does not exist), a unit with an uncached gate parks as briefPending, the settle job runs each distinct gate once, and the next intake queues a unit whose gate is red on the base and parks a green one as needsPlan with a (:briefCheck) receipt; missing references park a unit at once, creations, owned and gate-named paths and package-relative paths do not; a pending unit proceeds unchecked after the cap")
fn ! scratch name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/briefCheckTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! sh cmd: String cwd: String -> Int64
  (let [(d (fr/runShell! cmd cwd (fr/childEnv (list)) (fr/limits 60 50)))] d.exit)

fn ! ids store: String -> (List String)
  (match (st/readUnits! store) ((ok us) (listSort (map (fn [(u st/Task)] -> String u.id) us))) ((err _) (list)))

fn redGate -> String
  "echo x >> ../counter; test -f lib/new.asl"

fn ledger -> String
  (str "(:u :id RED :auto true :do \"edit lib/a.asl#foo then add lib/new.asl\" :owns (\"lib/new.asl\") :gate \"" (redGate) "\")\n"
       "(:u :id GREEN :auto true :do \"edit lib/a.asl#foo\" :owns (\"lib/b.asl\") :gate \"true\")\n"
       "(:u :id NOFILE :auto true :do \"read lib/gone.asl:12 first\" :owns (\"lib/c.asl\") :gate \"test -f nothing\")\n"
       "(:u :id NOSYM :auto true :do \"edit lib/a.asl#missingSym\" :owns (\"lib/c.asl\") :gate \"test -f nothing\")\n"
       "(:u :id DEP :auto true :do \"after green\" :owns (\"lib/d.asl\") :gate \"test -f nothing\" :after (GREEN))\n"
       "(:u :id REL :auto true :do \"see src/none.asl and add lib/q.asl#bar\" :owns (\"lib/q.asl#bar\") :gate \"test -f nothing\")\n"
       "(:u :id PKG :auto true :do \"read tests/h.asl first\" :owns (\"lib/pk/src/y.asl\") :gate \"test -f nothing\")\n"
       "(:u :id CRE :auto true :do \"add lib/brandnew.asl with foo\" :owns (\"lib/o.asl\") :gate \"test -f nothing\")\n"
       "(:u :id GATEREF :auto true :do \"make lib/gateonly.asl pass\" :owns (\"lib/p.asl\") :gate \"test -f lib/gateonly.asl\")\n"
       "(:u :id GUARD :auto true :do \"a regression guard for lib/a.asl\" :owns (\"lib/e.asl\") :gate \"true\")\n")

fn ! fixture name: String -> String
  (let [(root (scratch name))
        (_ (pathRemove root))
        (wt (str root "/wt"))
        (_ (dirCreate root))
        (_ (dirCreate wt))
        (_ (dirCreate (str wt "/lib")))
        (_ (dirCreate (str wt "/lib/pk")))
        (_ (dirCreate (str wt "/lib/pk/tests")))
        (_ (fileWrite (str wt "/lib/pk/tests/h.asl") "fn h x: Int64 -> Int64\n  x\n"))
        (_ (fileWrite (str wt "/lib/a.asl") "fn foo x: Int64 -> Int64\n  x\n"))
        (_ (sh "git init -q && git add -A && git -c user.name=t -c user.email=t@t commit -q -m base" wt))
        (_ (dirCreate (str root "/store")))]
    root)

fn ! readOr p: String -> String
  (resultOr (fileReadString p) "")

fn ! lines p: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines (readOr p))))

fn ! enable root: String -> Bool
  (let [(store (str root "/store"))
        (_ (fileWrite (str store "/briefcheck.path") (str root "/wt\n")))
        (_ (fileWrite (str store "/briefcheck.launch") ""))]
    true)

fn ! testRefs -> Bool
  (let [(refs (bc/refsOf "edit lib/a.asl#foo (and lib/b.asl:12, lib/new.asl). plain words /abs/x.asl ../up/x.asl a/*.asl" (list "lib/new.asl (new)" "lib/own.asl#sym")))
        (made (bc/createdRefs "add lib/x.asl and read lib/y.asl, then lib/z.asl (new), later lib/w.asl, tests (new obs/n.asl) and a new test obs/m.asl but see obs/k.asl"))]
    (do (assert (= refs (list "lib/a.asl#foo" "lib/b.asl")) (str "refs: " (stringJoin refs ",")))
        (assert (= made (list "lib/x.asl" "lib/z.asl" "obs/n.asl" "obs/m.asl")) (str "created: " (stringJoin made ",")))
        true))

fn ! testVerdict -> Bool
  (do (assert (= (pairFirst (bc/verdictOf "x" (list) 1)) "ok") "red gate and no missing: ok")
      (assert (= (pairSecond (bc/verdictOf "x" (list) 0)) "gateGreenOnBase") "green gate: needsPlan")
      (assert (= (pairFirst (bc/verdictOf "a Regression Guard" (list) 0)) "ok") "regression guard may be green")
      (assert (= (pairFirst (bc/verdictOf "x" (list "f") 1)) "needsPlan") "missing: needsPlan")
      (assert (= (pairFirst (bc/verdictOf "x" (list) 124)) "ok") "a timeout is not green")
      true)

fn ! testIntake -> Bool
  (let [(root (fixture "intake"))
        (store (str root "/store"))
        (_ (enable root))
        (first (pi/plan! (ledger) store "main" false))
        (queued1 (ids store))
        (counter1 (fileExists? (str root "/store/briefcheck/counter")))
        (parked1 (readOr (str store "/parked.asn")))
        (ran (bc/settle! store))
        (counter2 (lines (str root "/store/briefcheck/counter")))
        (second (pi/plan! (ledger) store "main" false))
        (queued2 (ids store))
        (parked2 (readOr (str store "/parked.asn")))
        (rec (readOr (str store "/briefChecks.asn")))
        (_ (pi/plan! (ledger) store "main" false))
        (counter3 (lines (str root "/store/briefcheck/counter")))
        (rec2 (readOr (str store "/briefChecks.asn")))
        (_ (pathRemove root))]
    (do (assert (ok? first) (str "import: " first))
        (assert (and (listEmpty? queued1) (not counter1)) (str "intake ran no gate and queued nothing while pending: " (stringJoin queued1 ",")))
        (assert (stringContains? parked1 ":id \"RED\" :need briefPending") (str "pending: " parked1))
        (assert (stringContains? parked1 ":id \"NOFILE\" :need needsPlan :why \"missing: lib/gone.asl\"") (str "missing file at once: " parked1))
        (assert (stringContains? parked1 "missing: lib/a.asl#missingSym") (str "missing symbol at once: " parked1))
        (assert (= ran 4) (str "settle ran each distinct gate once: " (stringFromInt64 ran)))
        (assert (= counter2 1) "the red gate ran in the settle job")
        (assert (ok? second) "second import")
        (assert (= queued2 (list "CRE" "GATEREF" "GUARD" "PKG" "RED" "REL")) (str "queued: " (stringJoin queued2 ",")))
        (assert (stringContains? parked2 ":id \"GREEN\" :need needsPlan :why \"gateGreenOnBase\"") (str "green gate parked: " parked2))
        (assert (stringContains? parked2 ":id \"DEP\" :need after") (str "dependant of a refused unit: " parked2))
        (assert (stringContains? rec "(:briefCheck :unit \"RED\" :resolved 1 :missing () :gateOnBase :exit 1 :verdict ok)") (str "receipt: " rec))
        (assert (stringContains? rec "(:briefCheck :unit \"GREEN\" :resolved 1 :missing () :gateOnBase :exit 0 :verdict needsPlan :why \"gateGreenOnBase\")") (str "green receipt: " rec))
        (assert (= counter3 1) "the gate ran once per (gate, sha)")
        (assert (= rec rec2) "an unchanged receipt is not appended again")
        true))

fn ! testCap -> Bool
  (let [(root (fixture "cap"))
        (store (str root "/store"))
        (_ (enable root))
        (_ (fileWrite (str store "/briefPending.asn") (str "(:pending :unit \"RED\" :gate \"" (redGate) "\" :at 1)\n")))
        (_ (pi/plan! (ledger) store "main" false))
        (queued (ids store))
        (counter (fileExists? (str root "/store/briefcheck/counter")))
        (_ (pathRemove root))]
    (do (assert (listContains? queued "RED") (str "a unit pending past the cap proceeds unchecked: " (stringJoin queued ",")))
        (assert (not counter) "and no gate ran in intake")
        true))

fn ! testLock -> Bool
  (let [(root (fixture "lock"))
        (store (str root "/store"))
        (_ (enable root))
        (_ (pi/plan! (ledger) store "main" false))
        (_ (fileWrite (str store "/briefcheck.lock") (str "0 " (stringFromInt64 (/ (nowNs) 1000000)))))
        (held (bc/settle! store))
        (_ (fileWrite (str store "/briefcheck.lock") (str "999999 " (stringFromInt64 (/ (nowNs) 1000000)))))
        (taken (bc/settle! store))
        (tree (str store "/briefcheck/tree"))
        (head (bc/shaOf! tree))
        (devHead (bc/shaOf! (str root "/wt")))
        (devClean (sh "test -z \"$(git status --porcelain)\"" (str root "/wt")))
        (gone (not (fileExists? (str store "/briefcheck.lock"))))
        (_ (pathRemove root))]
    (do (assert (= held 0) "a launcher lock (pid 0, fresh) holds the job off")
        (assert (> taken 0) "a lock of a dead pid is taken over")
        (assert (= head devHead) "the gates ran in the dedicated tree at the dev head")
        (assert (= devClean 0) "the dev checkout was not touched")
        (assert gone "the lock is released at the end")
        true))

fn ! testOptIn -> Bool
  (let [(root (fixture "optin"))
        (store (str root "/store"))
        (_ (pi/plan! (ledger) store "main" false))
        (queued (ids store))
        (_ (pathRemove root))]
    (do (assert (listContains? queued "GREEN") (str "without briefcheck.path the intake is unchanged: " (stringJoin queued ",")))
        true))

fn ! testScan -> Bool
  (let [(root (fixture "scan"))
        (store (str root "/store"))
        (_ (pi/plan! (ledger) store "main" false))
        (wt (str root "/wt"))
        (sha (bc/shaOf! wt))
        (cs (bc/scanChecks! store wt sha (str root "/cache") true))
        (bad (listSort (map (fn [(c bc/Check)] -> String c.unit) (filter (fn [(c bc/Check)] -> Bool (= c.verdict "needsPlan")) cs))))
        (stored (readOr (str store "/briefChecks.asn")))
        (_ (pathRemove root))]
    (do (assert (= bad (list "GREEN" "NOFILE" "NOSYM")) (str "scan: " (stringJoin bad ",")))
        (assert (stringEmpty? stored) "the scan writes no receipt into the store")
        true))

fn ! runTests -> Bool
  (do (assert (testRefs) "references of a brief")
      (assert (testVerdict) "verdicts")
      (assert (testIntake) "the real intake parks pending, settles, then refuses a premise-false unit")
      (assert (testCap) "pending cap")
      (assert (testLock) "settle lock and dedicated tree")
      (assert (testOptIn) "no setting, no check")
      (assert (testScan) "read-only census of a store")
      true)
