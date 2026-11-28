(module asl-tools/fleet/tests/poolSnapTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a fr) (asl-tools/fleet/jobserver :a js)])

; (:m :ref POOL-JOB-OVERHEAD :do "the pool path of a jobserver class takes no ps per job: a snapshot handed in is the one every want and token start time comes from. The fixture snapshot names this process with a start time no real ps prints, so any token carrying another start time proves a ps was spawned on the want path; the count of such spawns is asserted to stay zero for 12 wants and for a 7-job pool, not a timing")

fn sentinel -> String
  "SENTINEL-NOT-A-PS-START"

fn ! fixtureSnap -> (List js/Row)
  (list (js/Row :pid (procSelf) :ppid 1 :start (sentinel)))

fn ! scratch name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/poolSnapTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! rmDir dir: String -> Bool
  (let [(d (fr/runOneLimited (fr/job (list "rm" "-rf" dir) "." (fr/childEnv (list))) (fr/limits 60 0)))] (= d.exit 0))

fn ! freshDir name: String tokens: Int64 -> String
  (let [(dir (scratch name))
        (_ (rmDir dir))
        (_ (dirCreate dir))
        (_ (fileWrite (str dir "/config.asn") (str "(:jobserver :tokens " tokens ")\n")))]
    dir)

fn ! tokenTexts dir: String -> (List String)
  (map (fn [(f String)] -> String (resultOr (fileReadString (str dir "/tokens/" f)) ""))
       (filter (fn [(f String)] -> Bool (stringStartsWith? f "tok")) (resultOr (dirList (str dir "/tokens")) (list))))

fn ! foreignStarts texts: (List String) -> Int64
  (listLength (filter (fn [(t String)] -> Bool (not (stringContains? t (str "\"" (sentinel) "\"")))) texts))

fn ! testWantCached -> Bool
  (let [(dir (freshDir "want" 2))
        (snap (fixtureSnap))
        (rows (map (fn [(i Int64)] -> (Pair Int64 Int64)
                     (let [(g (js/wantCached snap dir "audit" (stringFromInt64 i) 60000))
                           (_ (js/bind dir g.idxs 99999 "audit" g.startNs))
                           (seen (tokenTexts dir))
                           (_ (js/releaseIdxs dir g.idxs))]
                       (pair (if (= g.state "ready") 1 0) (foreignStarts seen))))
                   (range 0 12)))
        (ready (fold (fn [(n Int64) (p (Pair Int64 Int64))] -> Int64 (+ n (pairFirst p))) 0 rows))
        (foreign (fold (fn [(n Int64) (p (Pair Int64 Int64))] -> Int64 (+ n (pairSecond p))) 0 rows))
        (_ (rmDir dir))]
    (do (assert (= ready 12) (str "every cached want got a token: " ready))
        (assert (= foreign 0) (str "no cached want spawned ps: tokens with a foreign start " foreign))
        true))

fn ! testPool -> Bool
  (let [(dir (freshDir "pool" 3))
        (lim (fr/heavy (fr/limits 60 16) "audit" dir))
        (jobs (cons (fr/job (list "sleep" "1") "." (fr/childEnv (list)))
                    (map (fn [(i Int64)] -> fr/Job (fr/job (list "true") "." (fr/childEnv (list)))) (range 0 6))))
        (probe (fn [(acc (Pair Int64 Int64)) (d fr/Done)] -> (Pair Int64 Int64)
                 (let [(t (tokenTexts dir))]
                   (pair (+ (pairFirst acc) (listLength t)) (+ (pairSecond acc) (foreignStarts t))))))
        (r (fr/runPoolEachSnap jobs 3 lim (fixtureSnap) (fn [(i Int64)] -> Bool true) probe (pair 0 0)))
        (seen (pairFirst (pairSecond r)))
        (foreign (pairSecond (pairSecond r)))
        (_ (rmDir dir))]
    (do (assert (= (listLength (pairFirst r)) 7) "all 7 jobs finished")
        (assert (> seen 0) (str "tokens were observed held during the run: " seen))
        (assert (= foreign 0) (str "the pool spawned no ps for tokens: foreign starts " foreign))
        true))

; (:m :ref POOL-JOB-OVERHEAD :do "the cached-snapshot pool still enforces spawnSafety: a class pool kills a job past its descendant limit (runaway) and past its timeout, whole tree, nothing left running")
fn ! survivors marker: String -> Int64
  (let [(d (fr/runOneLimited (fr/job (list "pgrep" "-f" marker) "." (fr/childEnv (list))) (fr/limits 20 0)))]
    (if (= d.exit 0) (listLength (stringLines (stringTrim d.out))) 0))

fn ! guarded name: String secs: Int64 maxDesc: Int64 script: String -> fr/Done
  (let [(dir (freshDir name 2))
        (lim (fr/heavy (fr/limits secs maxDesc) "audit" dir))
        (r (fr/runPoolEachSnap (list (fr/job (list "sh" "-c" script) "." (fr/childEnv (list)))) 1 lim (fixtureSnap) (fn [(i Int64)] -> Bool true) (fn [(n Int64) (d fr/Done)] -> Int64 (+ n 1)) 0))
        (_ (rmDir dir))]
    (optionOr (listHead (pairFirst r)) (fr/Done :idx 0 :exit 127 :out "no result" :ms 0 :verdict "none")))

fn ! testRunaway -> Bool
  (let [(d (guarded "runaway" 30 2 "sleep 4137 & sleep 4137 & sleep 4137 & sleep 4137 & wait"))
        (_ (sleepMs 500))
        (left (survivors "sleep 4137"))]
    (do (assert (= d.verdict "runaway") (str "descendants past the limit end the job as runaway: " d.verdict))
        (assert (= left 0) (str "the whole tree is killed on the runaway verdict: survivors " left))
        true))

fn ! testTimeout -> Bool
  (let [(d (guarded "timeout" 2 16 "sleep 4138 & sleep 4138 & wait"))
        (_ (sleepMs 500))
        (left (survivors "sleep 4138"))]
    (do (assert (= d.verdict "timeout") (str "a job past its timeout ends as timeout: " d.verdict))
        (assert (< d.ms 20000) (str "it ended near its bound: " d.ms))
        (assert (= left 0) (str "the whole tree is killed on the timeout verdict: survivors " left))
        true))

fn ! runTests -> Bool
  (do (assert (testRunaway) "descendant limit fires in the cached-snapshot pool")
      (assert (testTimeout) "timeout fires in the cached-snapshot pool")
      (assert (testWantCached) "wantCached takes its start times from the handed snapshot")
      (assert (testPool) "a pool of a class takes no ps per job")
      true)
