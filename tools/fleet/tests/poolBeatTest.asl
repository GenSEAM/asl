(module asl-tools/fleet/tests/poolBeatTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a fr) (asl-tools/fleet/jobserver :a js)])

; (:m :ref ADMIT-WAIT-ROW :do "gate: a pool with a beat file writes a (:p :beat) row naming its state, running suites with age, busy over limit slots and next over total; a jobserver wait with no child writes tokenWait and then ends loudly as the tokenWait verdict; rows are rate limited to one per beatEveryMs; a pool with no beat file writes nothing")
fn ! scratch name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/poolBeatTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! rmDir dir: String -> Bool
  (let [(d (fr/runOneLimited (fr/job (list "rm" "-rf" dir) "." (fr/childEnv (list))) (fr/limits 60 0)))] (= d.exit 0))

fn ! rows path: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringContains? l ":beat")) (stringLines (resultOr (fileReadString path) "")))

fn ! testRunning -> Bool
  (let [(dir (scratch "run"))
        (_ (rmDir dir))
        (_ (dirCreate dir))
        (beat (str dir "/progress.asn"))
        (lim (with (fr/limits 30 16) :beat beat))
        (jobs (map (fn [(i Int64)] -> fr/Job (fr/job (list "sleep" "2") "." (fr/childEnv (list)))) (range 0 3)))
        (r (fr/runPoolEach jobs 1 lim (fn [(i Int64)] -> Bool true) (fn [(n Int64) (d fr/Done)] -> Int64 (+ n 1)) 0))
        (rs (rows beat))
        (first (optionOr (listHead rs) ""))
        (quiet (fr/runPoolEach (list (fr/job (list "true") "." (fr/childEnv (list)))) 1 (fr/limits 30 16) (fn [(i Int64)] -> Bool true) (fn [(n Int64) (d fr/Done)] -> Int64 (+ n 1)) 0))
        (_ (rmDir dir))]
    (do (assert (= (pairSecond r) 3) "all three jobs finished")
        (assert (= (listLength rs) 1) (str "three 2 s jobs inside one beat interval write one row: " (stringFromInt64 (listLength rs))))
        (assert (stringContains? first ":state slotsFull") "every slot busy with jobs queued is slotsFull")
        (assert (stringContains? first ":busy 1 :limit 1 :next 1 :total 3 :done 0") "busy over limit, next over total and the finished count are in the row")
        (assert (stringContains? first ":running ((2 ") "the running suite is named by its last argv with its age")
        (assert (= (pairSecond quiet) 1) "a pool with no beat file still runs")
        true))

fn ! testTokenWait -> Bool
  (let [(dir (scratch "tok"))
        (_ (rmDir dir))
        (_ (dirCreate dir))
        (_ (fileWrite (str dir "/config.asn") "(:jobserver :tokens 1)\n"))
        (beat (str dir "/progress.asn"))
        (lim (with (fr/heavy (fr/limits 20 16) "audit" dir) :beat beat))
        (jobs (map (fn [(i Int64)] -> fr/Job (fr/job (list "sleep" "2") "." (fr/childEnv (list)))) (range 0 2)))
        (r (fr/runPoolEach jobs 2 lim (fn [(i Int64)] -> Bool true) (fn [(n Int64) (d fr/Done)] -> Int64 (+ n 1)) 0))
        (rs (rows beat))
        (first (optionOr (listHead rs) ""))
        (_ (rmDir dir))]
    (do (assert (= (pairSecond r) 2) "both jobs finished once the token came back")
        (assert (= (listLength rs) 1) (str "one tokenWait row inside the interval: " (stringFromInt64 (listLength rs))))
        (assert (stringContains? first ":state tokenWait") "a slot free in -j but denied by the jobserver is tokenWait")
        (assert (stringContains? first ":busy 1 :limit 2 :next 1 :total 2") "one running, two slots, the second job waiting")
        (assert (stringContains? first ":class \"audit\"") "the row names the jobserver class")
        true))

fn ! testTokenHeld -> Bool
  (let [(dir (scratch "held"))
        (_ (rmDir dir))
        (_ (dirCreate dir))
        (_ (fileWrite (str dir "/config.asn") "(:jobserver :tokens 1)\n"))
        (snap (js/snapshot))
        (held (js/wantCached snap dir "audit" "hold" 60000))
        (_ (js/bind dir held.idxs (procSelf) "audit" held.startNs))
        (beat (str dir "/progress.asn"))
        (lim (with (fr/heavy (fr/limits 2 0) "audit" dir) :beat beat))
        (r (fr/runPoolEach (list (fr/job (list "true") "." (fr/childEnv (list)))) 1 lim (fn [(i Int64)] -> Bool true) (fn [(n Int64) (d fr/Done)] -> Int64 (+ n d.exit)) 0))
        (rs (rows beat))
        (first (optionOr (listHead rs) ""))
        (_ (js/releaseIdxs dir held.idxs))
        (_ (rmDir dir))]
    (do (assert (= (stringContains? first ":state tokenWait") true) (str "a token held by a live process leaves the pool in tokenWait with nothing running: " first))
        (assert (stringContains? first ":busy 0 :limit 1 :next 0 :total 1") "nothing running, one job waiting")
        (assert (= (pairSecond r) 124) "the job that never got a token ends as exit 124, loudly")
        true))

fn ! runTests -> Bool
  (do (assert (testRunning) "running pool")
      (assert (testTokenWait) "token wait")
      (assert (testTokenHeld) "token held, nothing running")
      true)
