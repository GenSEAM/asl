(module asl-tools/coord/tests/admitByTokensTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-ADMIT-TOKENS :do "gate: with a jobserver of 6 tokens named by the (:writers :jobserver) row, 8 admitting units launch 6 and 2 stay unlaunched; tokens held by another process count against the pool; without the row nothing changes; the pure free count is the pool minus the larger of held tokens and started stages")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "admitByTokensTest" :ttlMs 600000 :maxWait 0 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! launchedOf dir: String id: String -> Int64
  (match (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) ((some c) c.launched) ((none) -1))

fn ids -> (List String)
  (list "A1" "A2" "A3" "A4" "A5" "A6" "A7" "A8")

; (:m :do "a store with a jobserver of tokens tokens, held of them held by this live process, the writers row naming it when named, :maxParallel 8 so the admission cap never decides, and 8 admitting units")
fn ! storeOf root: String name: String tokens: Int64 held: Int64 named: Bool -> String
  (let [(dir (str root "/" name))
        (js (str dir "/js"))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (_ (dirCreate (str dir "/tasks")))
        (_ (dirCreate (str js "/tokens")))
        (_ (fileWrite (str js "/config.asn") (str "(:cfg :tokens " (stringFromInt64 tokens) ")\n")))
        (_ (map (fn [(i Int64)] -> Bool (ok? (fileWrite (str js "/tokens/tok" (stringFromInt64 i)) (str "(:tok :ownerPid " (stringFromInt64 (procSelf)) " :cls train)\n")))) (range 0 held)))
        (_ (fileWrite (str dir "/mi") "MemTotal: 16000000 kB\nMemAvailable: 8000000 kB\n"))
        (_ (fileWrite (str dir "/ladder.asn") (str "(:admission :on true :maxParallel 8)\n" (if named (str "(:writers :minFreeMb 2000 :warmFirst false :jobserver \"" js "\" :meminfo \"" dir "/mi\")\n") ""))))
        (_ (map (fn [(id String)] -> Bool (and (ok? (st/put! dir (pf/unitIn id "true"))) (ok? (cd/writeCUnit! dir (pf/cuIn id "admitting" "" (str "sh/" id)))))) (ids)))]
    dir)

fn ! launchAll! dir: String -> Int64
  (let [(ctx (ctxOf dir))
        (_ (map (fn [(id String)] -> Bool (do (cd/launch! ctx (pf/unitIn id "true") (pf/cuIn id "admitting" "" (str "sh/" id))) true)) (ids)))]
    (listLength (filter (fn [(id String)] -> Bool (> (launchedOf dir id) 0)) (ids))))

; (:m :do "a store with a jobserver of tokens tokens, held of them held by this live process, the writers row naming it, :maxParallel 8 so the admission cap never decides, the 8 admitting units and one merging unit M1")
fn ! mergeStoreOf root: String name: String tokens: Int64 held: Int64 -> String
  (let [(dir (str root "/" name))
        (js (str dir "/js"))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (_ (dirCreate (str dir "/tasks")))
        (_ (dirCreate (str js "/tokens")))
        (_ (fileWrite (str js "/config.asn") (str "(:cfg :tokens " (stringFromInt64 tokens) ")\n")))
        (_ (map (fn [(i Int64)] -> Bool (ok? (fileWrite (str js "/tokens/tok" (stringFromInt64 i)) (str "(:tok :ownerPid " (stringFromInt64 (procSelf)) " :cls train)\n")))) (range 0 held)))
        (_ (fileWrite (str dir "/mi") "MemTotal: 16000000 kB\nMemAvailable: 8000000 kB\n"))
        (_ (fileWrite (str dir "/ladder.asn") (str "(:admission :on true :maxParallel 8)\n(:writers :minFreeMb 2000 :warmFirst false :jobserver \"" js "\" :meminfo \"" dir "/mi\")\n")))
        (_ (map (fn [(id String)] -> Bool (and (ok? (st/put! dir (pf/unitIn id "true"))) (ok? (cd/writeCUnit! dir (pf/cuIn id "admitting" "" (str "sh/" id)))))) (ids)))
        (_ (and (ok? (st/put! dir (pf/unitIn "M1" "true"))) (ok? (cd/writeCUnit! dir (pf/cuIn "M1" "merging" "" "sh/M1")))))]
    dir)

; (:m :ref MERGE-TOKEN-RESERVE :do "gate: six admitting units launch on a 6-token pool and a merging unit launches beside them, because its train takes tokens as class merge, a rank ahead of every admit, so a launched-but-waiting admit never counts against a merge launch; with every token held by another process the merge waits")
fn ! testMergeLaunch -> Bool
  (let [(root (pf/scratch "admitByTokens" "m"))
        (_ (pf/cleanup root))
        (dir (mergeStoreOf root "merge" 6 0))
        (ctx (ctxOf dir))
        (_ (map (fn [(id String)] -> Bool (do (cd/launch! ctx (pf/unitIn id "true") (pf/cuIn id "admitting" "" (str "sh/" id))) true)) (ids)))
        (_ (cd/launch! ctx (pf/unitIn "M1" "true") (pf/cuIn "M1" "merging" "" "sh/M1")))
        (heldDir (mergeStoreOf root "mergeHeld" 6 6))
        (_ (cd/launch! (ctxOf heldDir) (pf/unitIn "M1" "true") (pf/cuIn "M1" "merging" "" "sh/M1")))
        (launched (launchedOf dir "M1"))
        (heldLaunched (launchedOf heldDir "M1"))
        (_ (pf/cleanup root))]
    (do (assert (= launched 1) (str "a merging unit launches while launched admits wait: " (stringFromInt64 launched)))
        (assert (= heldLaunched 0) (str "a merging unit waits while another process holds every token: " (stringFromInt64 heldLaunched)))
        true))

fn ! runTests -> Bool
  (let [(root (pf/scratch "admitByTokens" "t"))
        (_ (pf/cleanup root))
        (six (launchAll! (storeOf root "six" 6 0 true)))
        (held (launchAll! (storeOf root "held" 6 6 true)))
        (plain (launchAll! (storeOf root "plain" 6 0 false)))
        (_ (pf/cleanup root))]
    (do (assert (= six 6) (str "6 tokens, 8 admitting units: 6 launch: " (stringFromInt64 six)))
        (assert (= held 0) (str "all 6 tokens held by another process: none launches: " (stringFromInt64 held)))
        (assert (= plain 8) (str "no :jobserver row: no token gate, all 8 launch as before: " (stringFromInt64 plain)))
        (assert (= (cd/stageTokensFree 6 0 0) 6) "free: an idle pool")
        (assert (= (cd/stageTokensFree 6 4 2) 2) "free: held tokens count when they exceed the started stages")
        (assert (= (cd/stageTokensFree 6 1 5) 1) "free: started stages count when they exceed the held tokens")
        (assert (testMergeLaunch) "MERGE-TOKEN-RESERVE: a merging unit launches beside waiting admits and waits when every token is held")
        true))
