(module asl-tools/coord/tests/jobserverTokensByJTest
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

; (:m :ref JOBSERVER-TOKENS-BY-J :do "gate: a 5-token pool with 4 held and one admit stage already started leaves 1 free token, yet a second admit gets -j 2 (the pool over the two stages), not the snapshot -j 1; with no other stage started the free tokens decide as before; admitJobsShare is 0 with no other stage")
fn ! runTests -> Bool
  (let [(root (pf/scratch "jobserverTokensByJ" "a"))
        (_ (pf/cleanup root))
        (alone (cd/admitJobsNow! (storeOf root "alone" 5 4 true) "A1" "(:admission :on true :jobs 2)"))
        (busy (storeOf root "busy" 5 4 true))
        (_ (st/put! busy (pf/unitIn "M1" "true")))
        (_ (cd/writeCUnit! busy (with (pf/cuIn "M1" "merging" "" "sh/M1") :launched 1)))
        (shared (cd/admitJobsNow! busy "A1" "(:admission :on true :jobs 2)"))
        (_ (pf/cleanup root))]
    (do (assert (= alone 1) (str "no other stage started: the free token decides: " (stringFromInt64 alone)))
        (assert (= shared 2) (str "one other stage started: the pool share lifts -j 1 to 2: " (stringFromInt64 shared)))
        (assert (= (cd/admitJobsShare 5 0) 0) "no other stage: no share")
        (assert (= (cd/admitJobsShare 5 1) 2) "5 tokens over 2 stages")
        (assert (= (cd/admitJobsShare 40 1) 16) "capped at 16")
        true))
