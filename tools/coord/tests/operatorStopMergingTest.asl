(module asl-tools/coord/tests/operatorStopMergingTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr)])


fn ! scratch name: String -> String
  (str (scratchRoot) "/" name)


fn ! scratchRoot -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/conductorTest-" (stringFromInt64 (procSelf)))


fn ! cleanup dir: String -> Unit
  (let [(_ (fr/runOneLimited (fr/job (list "rm" "-rf" dir) "." (fr/childEnv (list))) (fr/limits 60 0)))] ())

fn ! fixtureBinary! -> String
  (let [(d (fr/runOneLimited (fr/job (list (fr/nativeCli!) "run" "asl/tools/nativeTest.asl" "prepare" "asl/tools/coord/tests/conductorStage.asl") "." (fr/childEnv (list)))
                             (fr/limits 600 64)))
        (lines (filter (fn [(l String)] -> Bool (stringStartsWith? l "/")) (map stringTrim (stringLines d.out))))]
    (if (= d.exit 0) (optionOr (listGet lines (- (listLength lines) 1)) "") ""))

fn greenGate -> String
  (str (fr/stubHostPath) " test green3.asl")

fn task id: String owns: (List String) after: (List String) gate: String lane: String -> st/Task
  (st/Task :id id :owns owns :reads (list) :gate gate :channel lane :model "fake" :base "main" :after after :st "queued" :epoch 0 :receipt "")

fn ! ctxWith dir: String bin: String extra: (fn [String String] -> (List String)) tokens: Int64 perLane: Int64 maxWait: Int64 stageSec: Int64 -> cd/Ctx
  (cd/Ctx :dir dir :holder "conductorTest" :ttlMs 600000 :maxWait maxWait :maxSame 3 :stageSec stageSec :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (listAppend (list bin "stage" stage u.id "--store" dir) (extra stage u.id)))
          :pace (cd/fixedPace tokens perLane))

fn ! stOf dir: String id: String -> String
  (match (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) ((some c) c.st) ((none) "absent"))

fn ! cuOf dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) (cd/CUnit :id "" :st "absent" :lane "" :fails -1 :sig "" :waited 0 :parked 0 :epoch 0 :branch "" :wt "" :model "" :tokens 0 :costMicro 0 :esc 0 :launched 0 :await ""))

fn ! putAll! dir: String units: (List st/Task) -> Bool
  (listAll? (fn [(u st/Task)] -> Bool (ok? (st/put! dir u))) units)

fn ! readOr dir: String name: String -> String
  (resultOr (fileReadString (str dir "/" name)) "")

fn ! pidOf dir: String id: String stage: String -> Int64
  (match (cd/runRow dir id stage) ((some r) (pairFirst r)) ((none) -1))

fn ! up? pid: Int64 -> Bool
  (and (> pid 0) (resultOr (procAlive? pid) false))

fn ! journalLines dir: String -> (List String)
  (match (fileReadString (cd/journalPath dir)) ((ok t) (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines t))) ((err _) (list)))

fn ! mergingUp! ctx: cd/Ctx dir: String id: String left: Int64 -> Bool
  (let [(c (cuOf dir id))]
    (cond
      ((and (= c.st "merging") (up? (pidOf dir id "merge"))) true)
      ((<= left 0) false)
      (else (let [(_ (cd/tick! ctx)) (_ (sleepMs 50))] (mergingUp! ctx dir id (- left 1))))))

fn ! ticks! ctx: cd/Ctx n: Int64 -> Unit
  (if (<= n 0) ()
    (let [(_ (cd/tick! ctx)) (_ (sleepMs 50))] (ticks! ctx (- n 1))))

fn ! starts dir: String id: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (= l (str id " merge"))) (stringLines (readOr dir "starts.log"))))

fn ! oneCase bin: String verb: String -> String
  (let [(dir (scratch (str "stop-" verb)))
        (_ (cleanup dir))
        (put (putAll! dir (list (task "S1" (list "p/s1") (list) (greenGate) "leon"))))
        (_ (fileWrite (str dir "/hold") "1"))
        (ctx (ctxWith dir bin (fn [(stage String) (id String)] -> (List String) (if (= stage "merge") (list "--holdwhile" (str dir "/hold")) (list))) 4 4 400 300))
        (up (mergingUp! ctx dir "S1" 600))
        (pid (pidOf dir "S1" "merge"))
        (_ (if (= verb "hold") (cd/requestHold! dir (list "S1") "operator stop") (cd/requestClose! dir (list "S1"))))
        (_ (cd/tick! ctx))
        (after (cuOf dir "S1"))
        (_ (sleepMs 300))
        (alive (up? pid))
        (_ (ticks! ctx 6))
        (fin (cuOf dir "S1"))
        (n (starts dir "S1"))
        (j (stringJoin (journalLines dir) "\n"))
        (_ (pathRemove (str dir "/hold")))
        (_ (cd/stopAll! ctx))
        (_ (cleanup dir))]
    (str (if (and put up) "ok" "setup") "/" (if (= verb "hold") (if (cd/held? after) "parked" after.st) after.st) "/" (if alive "alive" "dead") "/" fin.st "/" (stringFromInt64 n) "/" (if (stringContains? j "stage died without a result") "relaunch" "clean")))

; (:m :ref COND-TRACK :do "gate OPERATOR-STOP-MERGING: a hold or a close on a unit whose merge stage child is running kills that child and parks the unit held (or merged by close) at once, the dead stage is no 'retry: stage died without a result' and the merge starts exactly once")
fn ! runTests -> Bool
  (let [(swept (stringLength ""))
        (bin (fixtureBinary!))
        (stub (fr/stubHost!))
        (h (oneCase bin "hold"))
        (c (oneCase bin "close"))]
    (do (assert (not (stringEmpty? bin)) "the fixture stage binary is prepared")
        (assert (= h "ok/parked/dead/blocked/1/clean") (str "a hold on a merging unit kills the merge child and parks it, no relaunch: " h))
        (assert (= c "ok/closedUnmerged/dead/closedUnmerged/1/clean") (str "a close on a merging unit kills the merge child and closes it, no relaunch: " c))
        true))
