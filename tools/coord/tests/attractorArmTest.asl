(module asl-tools/coord/tests/attractorArmTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-TRACK :do "gate: with no flag the write stage passes :attractor asn to Leon for every unit whose id char-code sum is not divisible by 5, the others run the off arm without it, each write's (:profile ...) row names its arm; --attractor-ab off names no arm and passes no attractor")
fn ! readOr p: String -> String
  (resultOr (fileReadString p) "")

fn ! cuNow root: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! (str root "/store"))) (pf/cuIn id "absent" "" ""))

fn ! write! root: String flags: (List String) u: st/Task -> cd/Res
  (let [(store (str root "/store"))
        (_ (pf/seedUnit! root u "writing" ""))
        (rc (cd/realCfg (listAppend (list "--repo" (str root "/repo") "--home" (str root "/home") "--worktrees" (str root "/wts")) flags) store))
        (run (fn [(rcx cd/RealCfg) (lane String) (id String) (prof String) (p String) (task String) (owns (List String)) (gates (List String)) (extra String)] -> fr/Done
               (let [(_ (fileWrite (str root "/extra-" u.id) extra))
                     (_ (fileWrite (str p "/impl.txt") "impl"))]
                 (fr/Done :idx 0 :exit 0 :out "" :ms 0 :verdict "exit"))))]
    (cd/writeResWith run rc store u (cuNow root u.id)))

fn ! profileRow root: String id: String -> String
  (stringJoin (filter (fn [(l String)] -> Bool (stringStartsWith? l (str "(:profile :unit " (st/q id) " "))) (stringLines (readOr (cd/journalPath (str root "/store"))))) " | ")

fn ! runTests -> Bool
  (let [(root (pf/scratch "attractorArm" "w"))
        (_ (pf/cleanup root))
        (repo (pf/repoIn root))
        (store (str root "/store"))
        (_ (fileWrite (cd/repoPath store) repo))
        (_ (fileWrite (cd/worktreesPath store) (str root "/wts")))
        (a (write! root (list) (pf/unitIn "AB" (pf/gate1))))
        (b (write! root (list) (pf/unitIn "AA" (pf/gate1))))
        (c (write! root (list "--attractor-ab" "off") (pf/unitIn "AC" (pf/gate1))))
        (ea (readOr (str root "/extra-AB")))
        (eb (readOr (str root "/extra-AA")))
        (ec (readOr (str root "/extra-AC")))
        (ra (profileRow root "AB"))
        (rb (profileRow root "AA"))
        (rc (profileRow root "AC"))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and (= a.ok 1) (and (= b.ok 1) (= c.ok 1))) (str "the three writes ran: " a.sig b.sig c.sig))
        (assert (and (= (cd/armOf "AB") "asn") (= (cd/armOf "AA") "off") (= (cd/armOf "AE") "asn") (= (cd/armOf "AF") "off")) "char-code sums 131 asn, 130 off, 134 asn, 135 off arm by mod 5")
        (assert (stringContains? ea ":attractor asn") (str "default: a unit outside the off arm runs with the attractor: " ea))
        (assert (not (stringContains? eb ":attractor")) (str "default: the unit in the off arm runs without it: " eb))
        (assert (and (stringContains? ra " :arm \"asn\"") (stringContains? rb " :arm \"off\"")) (str "each write journals its arm: " ra " | " rb))
        (assert (and (not (stringContains? ec ":attractor")) (not (stringContains? rc " :arm "))) (str "--attractor-ab off names no arm and passes no attractor: " ec " " rc))
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
