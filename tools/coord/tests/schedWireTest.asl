(module asl-tools/coord/tests/schedWireTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/sched :a sc) (asl-tools/fleet/run :a fr)])

; (:m :ref SCHED-MINMAX-LOUD-WIRE :do "the conductor's light pool reads sched.asn through cfgEffective!: after a valid row set the slots, a refused min 6 max 4 row keeps them and is journalled once; the store is a scratch dir under this worktree's .asl/cache")
fn ! cleanup dir: String -> Unit
  (let [(_ (fr/runOneLimited (fr/job (list "rm" "-rf" dir) "." (fr/childEnv (list))) (fr/limits 60 0)))] ())

fn ! runTests -> Bool
  (let [(home (str (resultOr (realPath ".") ".") "/.asl/cache/schedWireTest-" (stringFromInt64 (procSelf))))
        (_ (cleanup home))
        (dir (str home "/store"))
        (_ (dirCreate home))
        (_ (dirCreate dir))
        (_ (dirCreate (str home "/.asl")))
        (_ (dirCreate (str home "/.asl/conductor")))
        (disk (sc/Disk :usedPct 50 :freeMb 90000))
        (_ (fileWrite (str home "/.asl/conductor/sched.asn") "(:sched :min 2 :max 9 :step 1 :start 7)\n"))
        (s1 (cd/lightSlotsAt! dir home 8000 0.5 8 disk))
        (_ (fileWrite (str home "/.asl/conductor/sched.asn") "(:sched :min 6 :max 4)\n"))
        (_ (pathRemove (str dir "/slots.asn")))
        (s2 (cd/lightSlotsAt! dir home 8000 0.5 8 disk))
        (_ (pathRemove (str dir "/slots.asn")))
        (s3 (cd/lightSlotsAt! dir home 8000 0.5 8 disk))
        (j (resultOr (fileReadString (str dir "/journal.asn")) ""))
        (refused (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:schedRefused ")) (stringLines j)))
        (_ (cleanup home))]
    (do (assert (= s1 7) (str "a valid sched.asn starts at :start: " (stringFromInt64 s1)))
        (assert (and (= s2 7) (= s3 7)) (str "a min 6 max 4 sched.asn keeps the last valid slots: " (stringFromInt64 s2) " " (stringFromInt64 s3)))
        (assert (= (listLength refused) 1) (str "one schedRefused row for the repeated refusal: " j))
        (assert (stringContains? (optionOr (listHead refused) "") ":keeping lastValid") "the row says the last valid config is kept")
        true))
