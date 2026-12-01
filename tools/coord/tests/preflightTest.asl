(module asl-tools/coord/tests/preflightTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-TRACK :do "gate: the write stage refuses with a named preflight signature and no model call when the conductor checkout's native CLI is stale or the unit gate test exists neither in the tree nor in :owns; an owned or existing gate test and a fresh native CLI let the writer run; finish! parks the refusal blocked without a fail count, a ladder hop or a vacuous mark")
fn n x: Int64 -> String
  (stringFromInt64 x)

fn ! readOr p: String -> String
  (resultOr (fileReadString p) "")

fn ! cuNow root: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! (str root "/store"))) (pf/cuIn id "absent" "" ""))

fn ! calls root: String id: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines (readOr (str root "/calls-" id)))))

fn ! write! root: String u: st/Task -> cd/Res
  (let [(store (str root "/store"))
        (_ (pf/seedUnit! root u "writing" ""))
        (rc (cd/realCfg (list "--repo" (str root "/repo") "--home" (str root "/home") "--worktrees" (str root "/wts")) store))
        (run (fn [(rcx cd/RealCfg) (lane String) (id String) (prof String) (p String) (task String) (owns (List String)) (gates (List String)) (extra String)] -> fr/Done
               (let [(_ (fileAppend (str root "/calls-" id) "call\n"))
                     (_ (fileWrite (str p "/impl.txt") "impl"))]
                 (fr/Done :idx 0 :exit 0 :out "" :ms 0 :verdict "exit"))))]
    (cd/writeResWith run rc store u (cuNow root u.id)))

fn ! runTests -> Bool
  (let [(root (pf/scratch "preflight" "w"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (fileWrite (cd/worktreesPath store) (str root "/wts")))
        (gm (str (fr/stubHostPath) " test asl/pre/missingTest.asl"))
        (uMiss (with (pf/unitIn "P1" gm) :owns (list "impl.txt")))
        (rMiss (write! root uMiss))
        (cMiss (calls root "P1"))
        (jMiss (readOr (cd/journalPath store)))
        (uOwn (with (pf/unitIn "P2" gm) :owns (list "impl.txt" "asl/pre/missingTest.asl")))
        (rOwn (write! root uOwn))
        (cOwn (calls root "P2"))
        (uOk (pf/unitIn "P3" (pf/gate1)))
        (_ (dirCreate (str repo "/bin")))
        (_ (dirCreate (str repo "/asl/tools/coord")))
        (_ (fileWrite (str repo "/asl/tools/coord/store.asl") "x\n"))
        (_ (fileWrite (str repo "/bin/asl") "#!/bin/sh\necho '(:err :code ERR_NATIVE_STALE :message \"native build older than sources\")'\nexit 1\n"))
        (_ (pf/sh (str "chmod +x " repo "/bin/asl")))
        (rStale (write! root uOk))
        (cStale (calls root "P3"))
        (uOk2 (pf/unitIn "P4" (pf/gate1)))
        (_ (fileWrite (str repo "/bin/asl") "#!/bin/sh\necho 'ok'\nexit 0\n"))
        (rFresh (write! root uOk2))
        (cFresh (calls root "P4"))
        (ctx (cd/Ctx :dir store :holder "preflightTest" :ttlMs 3600000 :maxWait 5 :maxSame 3 :stageSec 600 :maxDesc 50
                     :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 4 4)))
        (_ (cd/writeCUnit! store (with (cuNow root "P3") :st "writing")))
        (_ (cd/finish! ctx uOk (cuNow root "P3") rStale))
        (p3 (cuNow root "P3"))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and (= cMiss 0) (and (= rMiss.ok 0) (= rMiss.sig "preflight: gateMissing asl/pre/missingTest.asl"))) (str "a gate test in neither tree nor owns is refused before the writer: calls " (n cMiss) " sig " rMiss.sig))
        (assert (stringContains? jMiss "(:preflight :unit \"P1\" :refused \"gateMissing asl/pre/missingTest.asl\"") "the refusal is a journal row")
        (assert (and (= cOwn 1) (not (cd/preflightSig? rOwn.sig))) (str "an owned gate test lets the writer run: calls " (n cOwn) " sig " rOwn.sig))
        (assert (and (= cStale 0) (and (= rStale.ok 0) (stringStartsWith? rStale.sig "preflight: nativeStale "))) (str "a stale native CLI is refused before the writer: calls " (n cStale) " sig " rStale.sig))
        (assert (and (= cFresh 1) (and (= rFresh.ok 1) (not (cd/preflightSig? rFresh.sig)))) (str "a fresh native CLI lets the writer run: calls " (n cFresh) " sig " rFresh.sig))
        (assert (and (= p3.st "blocked") (and (= p3.fails 0) (stringStartsWith? p3.sig "preflight: nativeStale"))) (str "finish! parks the refusal blocked with no fail count: " p3.st " " (n p3.fails) " " p3.sig))
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
