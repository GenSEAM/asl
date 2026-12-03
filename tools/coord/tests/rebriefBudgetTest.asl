(module asl-tools/coord/tests/rebriefBudgetTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref REBRIEF-TICK-BUDGET :do "gate: one drain applies at most four queued rebriefs, the rest stay in the request file in order and are applied by the next drains, so a tick is never spent on an operator batch")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "rebriefBudgetTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! readOr path: String -> String
  (resultOr (fileReadString path) "")

fn ! seed! dir: String id: String -> Bool
  (let [(_ (st/put! dir (pf/unitIn id "true")))
        (_ (dirCreate (str dir "/tasks")))
        (_ (fileWrite (str dir "/tasks/" id ".txt") (str "old task of " id)))]
    (ok? (cd/writeCUnit! dir (with (pf/cuIn id "blocked" "" "") :sig "x"))))

fn ! queuedCount dir: String ids: (List String) -> Int64
  (listLength (filter (fn [(id String)] -> Bool (match (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) ((some c) (= c.st "queued")) ((none) false))) ids))

fn ! runTests -> Bool
  (let [(root (pf/scratch "rebriefBudget" "b"))
        (_ (pf/cleanup root))
        (dir (str root "/rb"))
        (_ (dirCreate dir))
        (ids (list "B1" "B2" "B3" "B4" "B5" "B6" "B7" "B8" "B9" "B10"))
        (rows (str root "/new.asn"))
        (_ (fileWrite rows (stringJoin (map (fn [(id String)] -> String (str "(:u :id " id " :auto true :do \"new task\" :owns (\"" id ".txt\") :gate \"true\")")) ids) "\n")))
        (seeded (listAll? (fn [(id String)] -> Bool (seed! dir id)) ids))
        (asked (cd/requestRebrief! dir ids rows))
        (ctx (ctxOf dir))
        (d1 (cd/rebriefDrain! ctx))
        (q1 (queuedCount dir ids))
        (left1 (stringLines (readOr (cd/rebriefPath dir))))
        (d2 (cd/rebriefDrain! ctx))
        (d3 (cd/rebriefDrain! ctx))
        (q3 (queuedCount dir ids))
        (_ (pf/cleanup root))]
    (do (assert (and seeded asked) "fixture: ten blocked units and one request")
        (assert (and (<= d1 4) (= q1 d1)) (str "the first drain applies at most four: " (stringFromInt64 d1) " applied, " (stringFromInt64 q1) " queued"))
        (assert (stringContains? (stringJoin left1 " ") "\"B10\"") (str "the rest stay in the request file: " (stringJoin left1 " ")))
        (assert (and (= (+ (+ d1 d2) d3) 10) (= q3 10)) (str "three drains apply all ten: " (stringFromInt64 d1) " " (stringFromInt64 d2) " " (stringFromInt64 d3)))
        true))
