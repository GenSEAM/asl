(module asl-tools/coord/tests/autoWakeTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-AUTOWAKE :do "blocked units wake without an operator through retryBlocked!: a mergeHold unit stays blocked while its mergeCheckHold cause row stands and goes back to merging once the row clears (a unit whose own row still stands stays blocked), a trainTimeout unit goes back to merging once the effective limit is above the limit its block recorded and stays blocked otherwise; each wake journals exactly one row and a second pass adds none")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "autoWakeTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 7200 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! readOr path: String -> String
  (resultOr (fileReadString path) "")

fn ! cuOf! dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) (pf/cuIn id "missing" "" ""))

fn ! seed! dir: String u: st/Task c: cd/CUnit -> Bool
  (let [(_ (st/put! dir u))] (ok? (cd/writeCUnit! dir c)))

fn parentOf p: String -> String
  (let [(parts (stringSplit p "/"))] (stringJoin (listTake parts (max 0 (- (listLength parts) 1))) "/"))

fn wakeRows dir: String verdict: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (stringContains? l (str ":verdict \"" verdict "\""))) (stringLines (readOr (cd/journalPath dir)))))

fn holdRow id: String -> String
  (str "(:event :at 1 :src \"conductor\" :sev \"warn\" :kind \"mergeCheckHold\" :key \"" id "\" :unit \"" id "\" :why \"gates:deadline\")\n")

; (:m :ref COND-AUTOWAKE :do "the mergeHold wake: while the cause row stands the unit stays blocked (the mutant without the wake behaves the same), once the row clears the unit goes back to merging with one journal row; a second unit whose own row stands stays blocked")
fn ! testMergeHoldWake root: String -> Bool
  (let [(dir (str root "/mh/store"))
        (lead (str root "/mh/lead/stream.asn"))
        (_ (dirCreate (str root "/mh")))
        (_ (dirCreate dir))
        (_ (dirCreate (str root "/mh/lead")))
        (ctx (ctxOf dir))
        (sig "mergeCheck unverified exit 3: gates:deadline")
        (_ (seed! dir (pf/unitIn "MH" "true") (with (pf/cuIn "MH" "blocked" "" "") :sig sig :await "mergeHold" :waited 31)))
        (_ (seed! dir (pf/unitIn "MH2" "true") (with (pf/cuIn "MH2" "blocked" "" "") :sig sig :await "mergeHold" :waited 31)))
        (_ (fileWrite lead (str (holdRow "MH") (holdRow "MH2"))))
        (units (resultOr (st/readUnits! dir) (list)))
        (held (cd/retryBlocked! ctx units))
        (mh1 (cuOf! dir "MH"))
        (n0 (wakeRows dir "mergeHoldWake cause cleared"))
        (_ (fileWrite lead (holdRow "MH2")))
        (woke (cd/retryBlocked! ctx units))
        (mh2 (cuOf! dir "MH"))
        (mh2b (cuOf! dir "MH2"))
        (again (cd/retryBlocked! ctx units))
        (n1 (wakeRows dir "mergeHoldWake cause cleared"))]
    (do (assert (and (= held 0) (= mh1.st "blocked") (= mh1.await "mergeHold") (= n0 0)) (str "while the cause row stands the unit stays blocked with no wake row: " mh1.st " " mh1.await))
        (assert (= woke 1) (str "once the cause row clears exactly the one unit wakes: " (stringFromInt64 woke)))
        (assert (and (= mh2.st "merging") (stringEmpty? mh2.await)) (str "the cleared unit goes back to merging: " mh2.st " " mh2.await))
        (assert (and (= mh2b.st "blocked") (= mh2b.await "mergeHold")) (str "a unit whose own cause row still stands stays blocked: " mh2b.st " " mh2b.await))
        (assert (and (= again 0) (= n1 1)) (str "one journal row per wake, a second pass adds none: " (stringFromInt64 n1)))
        true))

; (:m :ref COND-AUTOWAKE :do "the trainTimeout wake fires on a raised limit: the block recorded limitS 60 and the effective limit is 3600, so the unit goes back to merging with one journal row; a unit whose recorded limit is not below the effective one stays blocked")
fn ! testTrainTimeoutWake root: String -> Bool
  (let [(dir (str root "/tt/store"))
        (_ (dirCreate (str root "/tt")))
        (_ (dirCreate dir))
        (ctx (ctxOf dir))
        (_ (seed! dir (pf/unitIn "TT" "true") (with (pf/cuIn "TT" "blocked" "" "") :sig "trainTimeout: killed by its limit" :await "trainTimeout" :waited 31)))
        (_ (seed! dir (pf/unitIn "TL" "true") (with (pf/cuIn "TL" "blocked" "" "") :sig "trainTimeout: killed by its limit" :await "trainTimeout" :waited 31)))
        (_ (dirCreate (parentOf (cd/trainTimeoutPath dir "TT"))))
        (_ (fileWrite (cd/trainTimeoutPath dir "TT") "(:trainTimeout :unit \"TT\" :limitS 60 :sig \"trainTimeout\")\n"))
        (_ (fileWrite (cd/trainTimeoutPath dir "TL") "(:trainTimeout :unit \"TL\" :limitS 3600 :sig \"trainTimeout\")\n"))
        (units (resultOr (st/readUnits! dir) (list)))
        (woke (cd/retryBlocked! ctx units))
        (tt2 (cuOf! dir "TT"))
        (tl2 (cuOf! dir "TL"))
        (again (cd/retryBlocked! ctx units))
        (n1 (wakeRows dir "trainTimeoutWake limit 60->3600"))]
    (do (assert (= woke 1) (str "only the unit whose recorded limit is below the effective one wakes: " (stringFromInt64 woke)))
        (assert (and (= tt2.st "merging") (stringEmpty? tt2.await)) (str "the raised-limit unit goes back to merging: " tt2.st " " tt2.await))
        (assert (and (= tl2.st "blocked") (= tl2.await "trainTimeout")) (str "a limit not raised keeps the unit blocked: " tl2.st " " tl2.await))
        (assert (and (= again 0) (= n1 1)) (str "one journal row per wake, a second pass adds none: " (stringFromInt64 n1)))
        true))

fn ! runTests -> Bool
  (let [(root (pf/scratch "autoWake" "t"))
        (_ (pf/cleanup root))
        (_ (dirCreate root))
        (r0 (testMergeHoldWake root))
        (r1 (testTrainTimeoutWake root))
        (_ (pf/cleanup root))]
    (and r0 r1))
