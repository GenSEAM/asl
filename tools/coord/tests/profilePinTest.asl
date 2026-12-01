(module asl-tools/coord/tests/profilePinTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

fn ! readOr p: String -> String
  (resultOr (fileReadString p) "")

fn gwText -> String
  (str "(:gateway :v 2 :models ((:model :id flashLow :provider agy :name \"g\")) :profiles ("
       "(:profile :id opusPlan :routes ((:intent plan :chain (flashLow)))) (:profile :id strong :routes ((:intent any :chain (flashLow))))))")

fn ctxOf store: String -> cd/Ctx
  (cd/Ctx :dir store :holder "profilePinTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn ! cuNow root: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! (str root "/store"))) (pf/cuIn id "absent" "" ""))

; (:m :do "one write of u through writeResWith with a stand-in Leon run that records the gateway profile it was handed in prof-ID")
fn ! write! root: String u: st/Task -> cd/Res
  (let [(store (str root "/store"))
        (_ (pf/seedUnit! root u "writing" ""))
        (rc (cd/realCfg (list "--repo" (str root "/repo") "--home" (str root "/home") "--worktrees" (str root "/wts")) store))
        (run (fn [(rcx cd/RealCfg) (lane String) (id String) (prof String) (p String) (task String) (owns (List String)) (gates (List String)) (extra String)] -> fr/Done
               (let [(_ (fileWrite (str root "/prof-" u.id) prof))
                     (_ (fileWrite (str p "/impl.txt") "impl"))]
                 (fr/Done :idx 0 :exit 0 :out "" :ms 0 :verdict "exit"))))]
    (cd/writeResWith run rc store u (cuNow root u.id)))

; (:m :ref COND-TRACK :do "gate: remodel --profile opusPlan on a ready unit makes its next write run with profile opusPlan; a unit without the pin runs its lane profile; an unknown profile is refused with a journal row and no pin; --clear drops the pin")
fn ! runTests -> Bool
  (let [(root (pf/scratch "profilePin" "w"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (fileWrite (cd/worktreesPath store) (str root "/wts")))
        (pinned (pf/unitIn "PA" (pf/gate1)))
        (plain (pf/unitIn "PB" (pf/gate1)))
        (_ (pf/seedUnit! root pinned "ready" ""))
        (asked (cd/requestRemodelP! store (list "PA") "" "" "opusPlan" false (gwText) (pf/lanesText)))
        (bad (cd/requestRemodelP! store (list "PA") "" "" "opusPlam" false (gwText) (pf/lanesText)))
        (drained (cd/remodelDrain! (ctxOf store)))
        (pin (cd/remodelProfileOf store "PA"))
        (a (write! root pinned))
        (b (write! root plain))
        (profA (readOr (str root "/prof-PA")))
        (profB (readOr (str root "/prof-PB")))
        (journal (readOr (cd/journalPath store)))
        (_ (pf/seedUnit! root pinned "ready" ""))
        (_ (cd/requestRemodelP! store (list "PA") "" "" "" true (gwText) (pf/lanesText)))
        (_ (cd/remodelDrain! (ctxOf store)))
        (cleared (cd/remodelProfileOf store "PA"))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and asked (not bad) (= drained 1)) (str "the known profile is accepted and drained, the typo refused: " (stringFromInt64 drained)))
        (assert (= pin "opusPlan") (str "the pin is stored: " pin))
        (assert (and (= a.ok 1) (= b.ok 1)) (str "both writes ran: " a.sig b.sig))
        (assert (= profA "opusPlan") (str "the pinned unit's write stage passes profile opusPlan: " profA))
        (assert (and (!= profB "opusPlan") (!= profB "")) (str "an unpinned unit runs its lane profile: " profB))
        (assert (stringContains? journal "(:remodel :unit \"PA\" :refused \"profile opusPlam is not a gateway profile id\"") (str "the refusal is journalled: " journal))
        (assert (stringEmpty? cleared) (str "--clear drops the pin: " cleared))
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
