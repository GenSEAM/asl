(module asl-gates/tests/suiteTimesTest
  :x [runTests]
  :i [(asl-gates/suiteRunner :a sr) (asl-gates/suiteTimes :a st)])

fn sh! command: String -> String
  (let [(res (processRun command))]
    (do
      (assert (= res.exitCode 0) (str "fixture command exits 0: " command " -> " res.stderr))
      (stringTrim res.stdout)))

fn readText! path: String -> String
  (match (fileReadString path) ((ok text) text) ((err e) (str "unreadable: " e)))

fn errText r: (Result (Map String Int64) String) -> String
  (match r ((ok _) "") ((err e) e))

fn msOf r: (Result (Map String Int64) String) suite: String -> Int64
  (match r ((ok m) (optionOr (mapGet m suite) -1)) ((err _) -1))

fn ! testLedgerRoundTrip! dir: String -> Bool
  (let [(path (str dir "/nested/run/gateTimes.asn"))
        (weird "tests/we\"ird\\Test.sh")
        (first (st/writeTimes! path (list (st/SuiteTime :suite "tests/aTest.asl" :ms 1200) (st/SuiteTime :suite weird :ms 5))))
        (firstRead (st/readTimes! path))
        (second (st/writeTimes! path (list (st/SuiteTime :suite "tests/aTest.asl" :ms 900) (st/SuiteTime :suite "tests/bTest.asl" :ms 7))))
        (secondRead (st/readTimes! path))
        (text (readText! path))
        (absent (st/readTimes! (str dir "/absent/gateTimes.asn")))]
    (do
      (assert (ok? first) (str "first ledger write succeeds, creating the parent directories: " (match first ((ok _) "") ((err e) e))))
      (assert (= (msOf firstRead "tests/aTest.asl") 1200) "written row reads back")
      (assert (= (msOf firstRead weird) 5) "a suite with a quote and a backslash round-trips")
      (assert (ok? second) "second ledger write succeeds")
      (assert (= (msOf secondRead "tests/aTest.asl") 900) "the newest run wins for a suite")
      (assert (= (msOf secondRead "tests/bTest.asl") 7) "a new suite is added")
      (assert (= (msOf secondRead weird) 5) "a suite absent from the newer run keeps its row")
      (assert (= text (str "(:suiteTime :suite \"tests/aTest.asl\" :ms 900 :samples (1200 900))\n"
                           "(:suiteTime :suite \"tests/bTest.asl\" :ms 7 :samples (7))\n"
                           "(:suiteTime :suite \"tests/we\\\"ird\\\\Test.sh\" :ms 5 :samples (5))\n"))
              (str "ledger text is one row per suite sorted by suite: " text))
      (assert (not (fileExists? (str path ".tmp." (stringFromInt64 (procSelf))))) "no temporary ledger is left behind")
      (assert (and (ok? absent) (= (msOf absent "tests/aTest.asl") -1)) "a missing ledger reads as empty")
      true))

; (:m :ref GATETIMES-MEDIAN :do "samples: an old row reads as one sample, merging keeps the last 5 newest last, :ms is the lower median, and a rendered row reads back")
fn ! testSamples! dir: String -> Bool
  (let [(path (str dir "/samples.asn"))
        (old (fileWrite path "(:suiteTime :suite \"a\" :ms 100)\n"))
        (oldRead (st/readTimes! path))
        (w1 (st/writeTimes! path (list (st/SuiteTime :suite "a" :ms 300))))
        (evenText (readText! path))
        (w2 (st/writeTimes! path (list (st/SuiteTime :suite "a" :ms 200))))
        (threeText (readText! path))
        (threeRead (st/readTimes! path))
        (capPath (str dir "/cap.asn"))
        (writes (map (fn [(ms Int64)] -> Bool (ok? (st/writeTimes! capPath (list (st/SuiteTime :suite "b" :ms ms))))) (list 10 50 20 40 30 60 5)))
        (capText (readText! capPath))
        (capRead (st/readTimes! capPath))]
    (do
      (assert (and (ok? old) (= (msOf oldRead "a") 100)) "an old row without :samples reads as ms 100")
      (assert (= evenText "(:suiteTime :suite \"a\" :ms 100 :samples (100 300))\n") (str "merging 300 into the old row keeps both samples and the lower median of an even count: " evenText))
      (assert (= threeText "(:suiteTime :suite \"a\" :ms 200 :samples (100 300 200))\n") (str "a third sample is appended newest last and :ms is the median: " threeText))
      (assert (= (msOf threeRead "a") 200) "a row with :samples reads back by :ms")
      (assert (listAll? (fn [(b Bool)] -> Bool b) writes) "seven writes succeed")
      (assert (= capText "(:suiteTime :suite \"b\" :ms 30 :samples (20 40 30 60 5))\n") (str "seven samples keep the last five in order with their median: " capText))
      (assert (= (msOf capRead "b") 30) "the capped row reads back by :ms")
      true))

fn ! corruptCase! dir: String name: String text: String want: String -> Bool
  (let [(path (str dir "/" name ".asn"))
        (seeded (fileWrite path text))
        (read (st/readTimes! path))
        (write (st/writeTimes! path (list (st/SuiteTime :suite "tests/aTest.asl" :ms 1))))
        (after (readText! path))]
    (do
      (assert (ok? seeded) (str name ": corrupt ledger seeded"))
      (assert (stringContains? (errText read) want) (str name ": read reports " want ", got: " (errText read)))
      (assert (err? write) (str name ": a write over a corrupt ledger is an error"))
      (assert (= after text) (str name ": the corrupt ledger is left as found"))
      true))

fn ! testCorruptLedger! dir: String -> Bool
  (do
    (assert (corruptCase! dir "badMs" "(:suiteTime :suite \"tests/aTest.asl\" :ms 3)\n(:suiteTime :suite \"tests/bTest.asl\" :ms 4x)\n" "line 2: expected :ms") "non-digit :ms")
    (assert (corruptCase! dir "truncated" "(:suiteTime :suite \"tests/aTest.asl\" :ms 3)\n(:suiteTime :suite \"tests/b\n" "line 2: unterminated") "truncated row")
    (assert (corruptCase! dir "foreign" "(:other :x 1)\n" "line 1: not a (:suiteTime") "foreign row")
    (assert (corruptCase! dir "duplicate" "(:suiteTime :suite \"tests/aTest.asl\" :ms 3)\n(:suiteTime :suite \"tests/aTest.asl\" :ms 4)\n" "line 2: duplicate :suite") "duplicate suite")
    true)

fn testStartOrder -> Bool
  (let [(known (mapFromPairs (list (pair "c" 10) (pair "d" 500) (pair "e" 500))))]
    (do
      (assert (= (st/startOrder (list "e" "b" "a" "c" "d") known) (list 2 1 4 0 3)) "unknown suites first by name, then known by descending ms, ties by name")
      (assert (= (st/startOrder (list "x" "y") (mapEmpty)) (list 0 1)) "with no ledger the order is by name")
      true))

fn sleepJob name: String seconds: Int64 -> sr/Job
  (sr/Job :input "" :argv (list "/bin/sh" "-c" (str "sleep " (stringFromInt64 seconds) "; echo " name)) :cwd (none) :env (none) :timeoutMs 30000)

fn names -> (List String)
  (list "s1" "s2" "s3" "s4" "long")

fn seconds -> (List Int64)
  (list 1 1 1 1 4)

fn jobs -> (List sr/Job)
  (map (fn [(p (Pair String Int64))] -> sr/Job (sleepJob (pairFirst p) (pairSecond p))) (zip (names) (seconds)))

fn ! timedRun! order: (List Int64) -> (Pair Int64 (List sr/Done))
  (let [(t0 (monotonicNs))
        (res (sr/runJobsBy! (jobs) order 2 (none) (none)))
        (wall (/ (- (monotonicNs) t0) 1000000))]
    (pair wall (match res ((ok ds) ds) ((err e) (list)))))

fn withinHalfSecond d: sr/Done s: Int64 -> Bool
  (let [(ms (sr/doneMs d))]
    (and (>= ms (- (* s 1000) 500)) (<= ms (+ (* s 1000) 500))))

fn ! testLongestFirst! dir: String -> Bool
  (let [(path (str dir "/pool/gateTimes.asn"))
        (seeded (st/writeTimes! path (list (st/SuiteTime :suite "long" :ms 4000) (st/SuiteTime :suite "s1" :ms 1000) (st/SuiteTime :suite "s2" :ms 1000)
                                           (st/SuiteTime :suite "s3" :ms 1000) (st/SuiteTime :suite "s4" :ms 1000))))
        (known (match (st/readTimes! path) ((ok m) m) ((err _) (mapEmpty))))
        (order (st/startOrder (names) known))
        (ordered (timedRun! order))
        (dones (pairSecond ordered))
        (fifo (timedRun! (list 0 1 2 3 4)))]
    (do
      (assert (ok? seeded) "times ledger seeded")
      (assert (= order (list 4 0 1 2 3)) "the ledger puts the 4 s job first")
      (assert (= (listLength dones) 5) "every job returns a Done")
      (assert (< (pairFirst ordered) 5500) (str "longest-first makespan under 5.5 s with k=2: " (stringFromInt64 (pairFirst ordered)) " ms"))
      (assert (>= (pairFirst fifo) 6000) (str "input-order start keeps the 6 s tail this unit removes: " (stringFromInt64 (pairFirst fifo)) " ms"))
      (assert (= (map (fn [(d sr/Done)] -> String (stringTrim d.out)) dones) (names)) "results come back in input order")
      (assert (listAll? (fn [(p (Pair sr/Done Int64))] -> Bool (withinHalfSecond (pairFirst p) (pairSecond p))) (zip dones (seconds)))
              (str "every Done carries its wall time within 0.5 s: " (stringJoin (map (fn [(d sr/Done)] -> String (stringFromInt64 (sr/doneMs d))) dones) " ")))
      (assert (err? (sr/runJobsBy! (jobs) (list 0 0 1 2 3) 2 (none) (none))) "a start order that is not a permutation is refused")
      true))

fn ! testRunnerRecords! dir: String -> Bool
  (let [(cwd (sh! "pwd -P"))
        (repo (str dir "/repo"))
        (ledger (str dir "/runner/gateTimes.asn"))
        (orderPath (str dir "/runner/startOrder.txt"))
        (envPath (str dir "/runner/suiteTimesEnv.txt"))
        (gate "echo '(:gate :name t :asserts 1 :failed 0)'\n")
        (made (dirCreate (str repo "/tests")))
        (fastWrote (fileWrite (str repo "/tests/fastTest.sh") (str "#!/bin/sh\nprintf 'fast\\n' >> " orderPath "\nprintf '%s\\n' \"$ASL_GATE_TIMES\" > " envPath "\n" gate)))
        (slowWrote (fileWrite (str repo "/tests/slowTest.sh") (str "#!/bin/sh\nprintf 'slow\\n' >> " orderPath "\nsleep 1\n" gate)))
        (seeded (st/writeTimes! ledger (list (st/SuiteTime :suite "tests/fastTest.sh" :ms 10) (st/SuiteTime :suite "tests/slowTest.sh" :ms 2000))))
        (setup (sh! (str "cd " repo " && git init -q && git config user.name fixture && git config user.email fixture@example.invalid"
                         " && chmod +x tests/*.sh && git add -A && git commit -q -m fixture")))
        (run (str "cd " repo " && ASL_JOBS=1 ASL_GATE_TIMES=" ledger " " cwd "/bin/asl run " cwd "/asl/packages/asl-gates/src/runnerMain.asl run --suite tests/fastTest.sh --suite tests/slowTest.sh"))
        (first (processRun run))
        (observedOrder (readText! orderPath))
        (suiteEnv (readText! envPath))
        (rows (st/readTimes! ledger))
        (slow (msOf rows "tests/slowTest.sh"))
        (fast (msOf rows "tests/fastTest.sh"))
        (corrupted (fileWrite ledger "(:suiteTime :suite \"tests/slowTest.sh\" :ms slow)\n"))
        (second (processRun run))
        (orderAfterCorrupt (readText! orderPath))]
    (do
      (assert (and (ok? made) (ok? fastWrote) (ok? slowWrote)) "fixture suites written")
      (assert (ok? seeded) "known runtime ledger seeded before the runner starts")
      (assert (stringStartsWith? first.stdout "(:runner :status") (str "runner printed a receipt: " first.stdout first.stderr))
      (assert (= observedOrder "slow\nfast\n") (str "runner starts the ledger-longest suite before the input-first, name-first suite: " observedOrder))
      (assert (and (stringContains? suiteEnv "/aslRunnerSnap.") (stringEndsWith? suiteEnv "/.git/aslGateTimes.asn\n")) (str "a suite under the runner gets a snapshot-local ledger, not the runner's: " suiteEnv))
      (assert (and (>= slow 900) (< slow 3000)) (str "the runner recorded the 1 s suite: " (stringFromInt64 slow)))
      (assert (and (>= fast 0) (< fast slow)) (str "the runner recorded the fast suite below the slow one: " (stringFromInt64 fast)))
      (assert (ok? corrupted) "ledger corrupted")
      (assert (= second.exitCode 2) "a corrupt ledger fails the runner")
      (assert (stringContains? second.stdout "ERR_RUNNER :ev \"gateTimes ") (str "the runner names the corrupt ledger: " second.stdout))
      (assert (= orderAfterCorrupt observedOrder) (str "a corrupt ledger stops the runner before any suite starts: " orderAfterCorrupt))
      true))

; (:m :ref GATETIMES-STALE-ROWS-20261022 :do "writeTimesIn! over a fixture tree: the row of a deleted suite is dropped, the row of a live suite this run did not report is kept, a reported row gets its new sample appended, and writeTimes! still keeps every row")
fn ! testPruneStaleRows! dir: String -> Bool
  (let [(tree (str dir "/tree"))
        (made (dirCreate tree))
        (live (fileWrite (str tree "/liveTest.asl") "x"))
        (other (fileWrite (str tree "/otherTest.asl") "x"))
        (path (str dir "/pruned/gateTimes.asn"))
        (seeded (st/writeTimes! path (list (st/SuiteTime :suite "liveTest.asl" :ms 10) (st/SuiteTime :suite "otherTest.asl" :ms 20) (st/SuiteTime :suite "deletedTest.asl" :ms 30))))
        (plain (st/readTimes! path))
        (pruned (st/writeTimesIn! path (list (st/SuiteTime :suite "liveTest.asl" :ms 11)) tree))
        (after (st/readTimes! path))]
    (do
      (assert (and (ok? made) (and (ok? live) (and (ok? other) (ok? seeded)))) "fixture tree and ledger seeded")
      (assert (= (msOf plain "deletedTest.asl") 30) "writeTimes! keeps the row of a suite whose file is absent")
      (assert (ok? pruned) "pruning write succeeds")
      (assert (= (msOf after "deletedTest.asl") -1) "the row of a deleted suite is dropped")
      (assert (= (msOf after "otherTest.asl") 20) "the row of a live suite this run did not report is kept")
      (assert (= (msOf after "liveTest.asl") 10) "a reported live suite gets the new sample appended, so :ms is the lower median of 10 and 11")
      true))

; (:m :ref GATE-POOL-ANYWAIT :do "k=2 over a long job A then short B and C, each logging start and end to one file: the pool reuses the slot B frees while A still runs, so C starts and ends before A ends; waiting on the oldest child alone would start C only after A ended. The evidence is the log order, not wall time")
fn ! testAnyFinishOrder! dir: String -> Bool
  (let [(log (str dir "/anyFinish.log"))
        (job (fn [(name String) (secs Int64)] -> sr/Job
               (sr/Job :input "" :argv (list "/bin/sh" "-c" (str "echo " name "-start >> " log "; sleep " (stringFromInt64 secs) "; echo " name "-end >> " log)) :cwd (none) :env (none) :timeoutMs 30000)))
        (res (sr/runJobsBy! (list (job "A" 3) (job "B" 0) (job "C" 0)) (list 0 1 2) 2 (none) (none)))
        (lines (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines (readText! log))))
        (at (fn [(tag String)] -> Int64 (optionOr (listIndexOf lines tag) -1)))]
    (do
      (assert (ok? res) "the pool ran all three jobs")
      (assert (= (listLength lines) 6) (str "each job logged start and end: " (stringJoin lines " ")))
      (assert (< (at "B-end") (at "A-end")) "B, started after A, ended before A")
      (assert (< (at "C-start") (at "A-end")) "C started while A still ran: the slot B freed was reused at once")
      (assert (< (at "C-end") (at "A-end")) "C, started after A, finished before A: completion order is not start order")
      true))

fn seedSuite -> String
  "tests/conformance/bootstrap/seedFixpointTest.asl"

; (:m :ref TRAIN-HEAVY-SUITE-LIMIT :do "the limit of a slow suite from its ledger samples: p90, the 2.5 factor, the static floor, the 3 x cap, and the suites that keep a static limit")
fn testHeavyLimit -> Bool
  (let [(rows (mapFromPairs (list (pair (seedSuite) (st/SuiteTime :suite (seedSuite) :ms 1450000 :samples (list 1400000 1507000 1450000)))
                                  (pair "asl/packages/asl-checker/tests/importSweepTest.asl" (st/SuiteTime :suite "asl/packages/asl-checker/tests/importSweepTest.asl" :ms 5000 :samples (list 5000))))))]
    (do
      (assert (= (st/p90Ms (list 5 1 9 3 7)) 9) "p90 of five samples is the largest")
      (assert (= (st/p90Ms (list)) 0) "no samples, no p90")
      (assert (= (st/scaledLimitS 1800 3 (list 1400000 1507000 1450000)) 3768) "1507 s measured: 2.5 x p90 rounded up, above the 1800 s static")
      (assert (= (st/scaledLimitS 1800 3 (list 100000)) 1800) "a fast ledger keeps the static floor")
      (assert (= (st/scaledLimitS 1800 3 (list 9000000)) 5400) "a hung run recorded at its own limit cannot raise the limit past 3 x static")
      (assert (= (sr/suiteLimitS (seedSuite) 300 rows) 3768) "the seed fixpoint limit scales from its ledger row")
      (assert (= (sr/suiteLimitS (seedSuite) 300 (mapEmpty)) 1800) "without a ledger row the static limit stands")
      (assert (= (sr/suiteLimitS "asl/packages/asl-checker/tests/importSweepTest.asl" 300 rows) 600) "a slow suite measured at 5 s keeps its static 600 s")
      (assert (= (sr/suiteLimitS "tests/plainTest.asl" 300 rows) 300) "a suite that is not slow keeps the base limit")
      (assert (= (sr/suiteLimitS "asl/packages/asl-target-llvm/tests/rcSelfCompileTest.asl" 300 (mapEmpty)) 1800) "a heavy suite outside the slow table gets the 1800 s self-compile limit")
      (assert (and (sr/heavySuite? (seedSuite)) (and (sr/heavySuite? "tests/conformance/bootstrap/hostCorpusSnapshotTest.asl") (and (sr/heavySuite? "asl/packages/asl-target-llvm/tests/rcSelfCompileTest.asl") (not (sr/heavySuite? "asl/packages/asl-checker/tests/importSweepTest.asl"))))) "the self-compile suites are the heavy class")
      true))

fn overlap? a: sr/Done b: sr/Done -> Bool
  (and (< a.startNs b.endNs) (< b.startNs a.endNs))

; (:m :ref TRAIN-HEAVY-SUITE-LIMIT :do "three 2 s jobs on 3 slots: unflagged they all overlap; with two flagged heavy those two never overlap (the run order and the intervals prove it) while the light one runs beside the first heavy one")
fn ! testHeavyExclusive -> Bool
  (let [(js (list (sleepJob "h1" 2) (sleepJob "h2" 2) (sleepJob "l1" 2)))
        (free (match (sr/runJobsBy! js (list 0 1 2) 3 (none) (none)) ((ok ds) ds) ((err _) (list))))
        (held (match (sr/runJobsHeavy! js (list 0 1 2) 3 (none) (none) (list 0 1)) ((ok ds) ds) ((err _) (list))))
        (d (fn [(xs (List sr/Done)) (i Int64)] -> sr/Done (optionOr (listGet xs i) (sr/Done :code -1 :out "" :errText "" :merged "" :startNs 0 :endNs 0))))]
    (do
      (assert (and (= (listLength free) 3) (= (listLength held) 3)) "both runs return three results")
      (assert (listAll? (fn [(x sr/Done)] -> Bool (= x.code 0)) held) "every held job exits 0")
      (assert (overlap? (d free 0) (d free 1)) "unflagged, the two jobs run side by side")
      (assert (not (overlap? (d held 0) (d held 1))) "flagged heavy, the two jobs never overlap")
      (assert (overlap? (d held 0) (d held 2)) "the light job runs beside the first heavy one")
      (assert (= (map (fn [(x sr/Done)] -> String (stringTrim x.out)) held) (list "h1" "h2" "l1")) "results come back in input order")
      true))

fn ! runTests -> Bool
  (let [(dir (optionOr (match (sr/makeTempDir! "aslSuiteTimesTest") ((ok d) (some d)) ((err _) (none))) ""))]
    (do
      (assert (not (stringEmpty? dir)) "scratch directory created")
      (assert (testHeavyLimit) "slow suite limits scale from the ledger p90")
      (assert (testHeavyExclusive) "the self-compile class runs one at a time")
      (assert (testLedgerRoundTrip! dir) "ledger write and read round-trip")
      (assert (testSamples! dir) "sample cap, median and old-row read")
      (assert (testCorruptLedger! dir) "a corrupt ledger row is an error")
      (assert (testStartOrder) "start order from the ledger")
      (assert (testLongestFirst! dir) "longest known job starts first")
      (assert (testRunnerRecords! dir) "runner records per-suite times")
      (assert (testPruneStaleRows! dir) "train's write drops rows of deleted suites and keeps unselected live ones")
      (assert (testAnyFinishOrder! dir) "a short job started after a long one finishes first and its slot is reused")
      (assert (ok? (pathRemove dir)) "scratch directory removed")
      true))
