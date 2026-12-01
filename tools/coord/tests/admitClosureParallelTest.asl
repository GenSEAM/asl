(module asl-tools/coord/tests/admitClosureParallelTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :do "a store whose jobserver has tokens tokens, held of them held by this live process, and the writers row naming it when named, plus the admission row with :jobs 2")
fn ! storeOf root: String name: String tokens: Int64 held: Int64 named: Bool -> String
  (let [(dir (str root "/" name))
        (js (str dir "/js"))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (_ (dirCreate (str dir "/tasks")))
        (_ (dirCreate (str js "/tokens")))
        (_ (fileWrite (str js "/config.asn") (str "(:cfg :tokens " (stringFromInt64 tokens) ")\n")))
        (_ (map (fn [(i Int64)] -> Bool (ok? (fileWrite (str js "/tokens/tok" (stringFromInt64 i)) (str "(:tok :ownerPid " (stringFromInt64 (procSelf)) " :cls train)\n")))) (range 0 held)))
        (_ (fileWrite (str dir "/ladder.asn") (str "(:admission :on true :jobs 2)\n" (if named (str "(:writers :minFreeMb 2000 :warmFirst false :jobserver \"" js "\" :meminfo \"" dir "/mi\")\n") ""))))
        (_ (st/put! dir (pf/unitIn "A1" "true")))
        (_ (cd/writeCUnit! dir (pf/cuIn "A1" "admitting" "" "sh/A1")))]
    dir)

; (:m :ref COND-TRACK :do "gate: an admission's -j is the free jobserver tokens (4 free: -j 4, 2 held of 6: -j 4, capped at 16), not the ladder's :jobs 2; no jobserver row or no free token keeps the ladder's value; the argv carries it")
fn ! runTests -> Bool
  (let [(root (pf/scratch "admitClosureParallel" "a"))
        (_ (pf/cleanup root))
        (four (cd/admitJobsNow! (storeOf root "four" 4 0 true) "A1" "(:admission :on true :jobs 2)"))
        (held (cd/admitJobsNow! (storeOf root "held" 6 2 true) "A1" "(:admission :on true :jobs 2)"))
        (none (cd/admitJobsNow! (storeOf root "none" 3 3 true) "A1" "(:admission :on true :jobs 2)"))
        (unnamed (cd/admitJobsNow! (storeOf root "unnamed" 8 0 false) "A1" "(:admission :on true :jobs 2)"))
        (_ (pf/cleanup root))]
    (do (assert (= four 4) (str "4 free tokens give -j 4: " (stringFromInt64 four)))
        (assert (= held 4) (str "6 tokens with 2 held give -j 4: " (stringFromInt64 held)))
        (assert (= none 2) (str "no free token keeps the ladder value: " (stringFromInt64 none)))
        (assert (= unnamed 2) (str "no jobserver row keeps the ladder value: " (stringFromInt64 unnamed)))
        (assert (= (cd/admitJobsFor 40 true 2) 16) "capped at 16")
        (assert (listContains? (cd/admitArgvJobs "/d" "sh/X" "/s" 4) "4") "the argv carries -j 4")
        true))
