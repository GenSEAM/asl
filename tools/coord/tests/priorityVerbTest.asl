(module asl-tools/coord/tests/priorityVerbTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-PRIORITY :do "gate: the priority request sets the unit's p at the next drain and journals the old and new value, an unknown unit is refused with a journal row and nothing else changes")
fn ctxIn dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "priorityVerbTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "none"))
          :pace (cd/fixedPace 0 0))

fn ! readOr p: String -> String
  (resultOr (fileReadString p) "")

fn ! pOf dir: String id: String -> Int64
  (match (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) ((some c) c.p) ((none) -1))

fn ! runTests -> Bool
  (let [(root (pf/scratch "priorityVerb" "v"))
        (_ (pf/cleanup root))
        (dir (str root "/store"))
        (_ (dirCreate dir))
        (ctx (ctxIn dir))
        (_ (cd/writeCUnit! dir (pf/cuIn "P1" "ready" "" "")))
        (asked (and (cd/requestPriority! dir "P1" 7) (cd/requestPriority! dir "NOPE" 3)))
        (n1 (cd/priorityDrain! ctx))
        (p1 (pOf dir "P1"))
        (jr (readOr (cd/journalPath dir)))
        (n2 (cd/priorityDrain! ctx))
        (_ (pf/cleanup root))]
    (do (assert (and asked (= n1 1) (= p1 7)) (str "the request sets p at the drain: " (stringFromInt64 n1) " " (stringFromInt64 p1)))
        (assert (stringContains? jr "(:priority :unit \"P1\" :old 0 :p 7") (str "old and new are journalled: " jr))
        (assert (stringContains? jr "(:priorityRefused :unit \"NOPE\"") (str "an unknown unit is refused with a row: " jr))
        (assert (= n2 0) "a drained request is not applied twice")
        true))
