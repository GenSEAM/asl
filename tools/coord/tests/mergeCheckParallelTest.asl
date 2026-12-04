(module asl/tools/coord/tests/mergeCheckParallelTest :x [runTests] :i [(asl-tools/coord/mergeCheck :a mc) (asl-tools/fleet/run :a fr)])

; (:m :ref MERGECHECK-PARALLEL :do "mergeCheck starts its audit children together: two jobs that each need the other to have started finish only when the pool runs them at once, the pool results equal the serial ones, a sealed head receipt is a counted hit that starts no child, and no time left is a deadline result")
fn ! root -> String
  (resultOr (realPath ".") ".")

fn ! shJob script: String -> fr/Job
  (fr/job (list "sh" "-c" (str "PATH=/usr/bin:/bin; mkdir -p scratch; " script)) (root) (fr/childEnv (list)))

fn ! flagPath -> String
  (str (root) "/scratch/mcParallel-" (procSelf))

fn ! testOverlap -> Bool
  (let [(f (flagPath))
        (_ (fr/runOneLimited (fr/job (list "rm" "-f" f (str f ".b")) (root) (fr/childEnv (list))) (fr/limits 30 0)))
        (jobs (list (shJob (str "i=0; while [ ! -e " f ".b ]; do i=$((i+1)); [ $i -gt 100 ] && exit 9; sleep 0.1; done; touch " f "; exit 0"))
                    (shJob (str "touch " f ".b; i=0; while [ ! -e " f " ]; do i=$((i+1)); [ $i -gt 100 ] && exit 9; sleep 0.1; done; exit 0"))))
        (ds (mc/runAuditJobs! jobs 2 60 (+ (monotonicNs) 120000000000)))
        (_ (fr/runOneLimited (fr/job (list "rm" "-f" f (str f ".b")) (root) (fr/childEnv (list))) (fr/limits 30 0)))]
    (do (assert (= (listLength ds) 2) "one result per job")
        (assert (listAll? (fn [(d fr/Done)] -> Bool (= d.exit 0)) ds) "each job saw the other start: the pool ran them at once")
        true))

fn ! testSerialEqual -> Bool
  (let [(jobs (list (shJob "echo '(:audit :sub consistency :status :passed)'") (shJob "echo '(:audit :sub gates :status :failed)'; exit 1") (shJob "echo none; exit 3")))
        (d (+ (monotonicNs) 120000000000))
        (par (mc/runAuditJobs! jobs 3 60 d))
        (ser (mc/runAuditJobs! jobs 1 60 d))
        (view (fn [(x fr/Done)] -> String (str x.idx ":" x.exit ":" x.out)))]
    (do (assert (= (map view par) (map view ser)) "the parallel results equal the serial ones, in job order")
        (assert (= (map (fn [(x fr/Done)] -> Int64 x.exit) par) (list 0 1 3)) "each job keeps its own exit")
        (assert (stringContains? (optionOr (listHead (map (fn [(x fr/Done)] -> String x.out) par)) "") "(:audit ") "the first job's receipt is its own")
        true))

fn ! testDeadline -> Bool
  (let [(ds (mc/runAuditJobs! (list (shJob "exit 0")) 2 60 (- (monotonicNs) 1000000000)))
        (d (optionOr (listHead ds) (fr/Done :idx 0 :exit 0 :out "" :ms 0 :verdict "")))]
    (do (assert (= d.verdict "deadline") "no time left starts no child")
        (assert (match (mc/auditParse "gates" d) ((err e) (= e "deadline")) ((ok _) false)) "and parses as the deadline error")
        (assert (= d.exit -1) "with no made-up exit code")
        (assert (match (mc/auditParse "gates" (fr/Done :idx 0 :exit -1 :out "" :ms 0 :verdict "spawnFailed")) ((err e) (stringContains? e "spawn failed")) ((ok _) false)) "a spawn failure parses as its own error, apart from timeout")
        true))

fn ! testHit -> Bool
  (let [(o (mc/Opts :repo "." :base "b" :head "h"))
        (hit (some (pair (list (pair "id" "ev")) true)))
        (r (mc/headFinish! o "" "" "gates" hit (fr/Done :idx 0 :exit 127 :out "" :ms 0 :verdict "never")))
        (miss (mc/headFinish! o "" "" "gates" (none) (fr/Done :idx 0 :exit 0 :out "(:audit :sub gates :status :passed)" :ms 5 :verdict "ok")))]
    (do (assert (pairSecond r) "a sealed receipt is a counted hit")
        (assert (match (pairFirst r) ((ok rows) (= (listLength rows) 1)) ((err _) false)) "the hit carries the sealed rows, not the child result")
        (assert (not (pairSecond miss)) "no receipt runs: not a hit")
        (assert (match (pairFirst miss) ((ok rows) (listEmpty? rows)) ((err _) false)) "the child's own green rows")
        (assert (= (mc/stepMs (list "hc" "hg") (list (fr/Done :idx 0 :exit 0 :out "" :ms 11 :verdict "ok") (fr/Done :idx 1 :exit 0 :out "" :ms 22 :verdict "ok")) "hg") 22) "a step's ms is its own job's")
        (assert (= (mc/stepMs (list "hc") (list (fr/Done :idx 0 :exit 0 :out "" :ms 11 :verdict "ok")) "bg") 0) "a step that did not run is 0")
        true))

fn ! runTests -> Bool
  (and (testOverlap) (and (testSerialEqual) (and (testDeadline) (testHit))))
