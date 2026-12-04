(module asl-tools/coord/tests/admitSweepOwnerTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref ADMIT-SWEEP-KILLS :do "gate: admitSweep removes admit scratch dirs of units that left admitting, ready and writing, and never the ID-base-train sibling of a unit that is still admitting; the dir of a gone unit goes together with its base-train")
fn ! seedAdmit! root: String id: String stateName: String -> Bool
  (let [(u (with (pf/unitIn id (pf/gate1)) :owns (list (str id ".txt"))))
        (wt (pf/seedUnit! root u stateName "impl.txt"))
        (_ (cd/writeCUnit! (str root "/store") (with (pf/cuIn id stateName wt (str "sh/" id)) :launched 0)))
        (_ (dirCreate (str root "/store/admit/" id)))
        (_ (dirCreate (str root "/store/admit/" id "-base-train")))]
    true)

fn ! runTests -> Bool
  (let [(root (pf/scratch "admitSweepOwner" "s"))
        (_ (pf/cleanup root))
        (store (str root "/store"))
        (_ (dirCreate (str store "/admit")))
        (_ (seedAdmit! root "LIVE" "admitting"))
        (_ (seedAdmit! root "DONE" "merging"))
        (n (cd/admitSweep! store))
        (liveOwn (fileExists? (str store "/admit/LIVE")))
        (liveBase (fileExists? (str store "/admit/LIVE-base-train")))
        (doneOwn (fileExists? (str store "/admit/DONE")))
        (doneBase (fileExists? (str store "/admit/DONE-base-train")))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (and liveOwn (not doneOwn)) (str "the scratch of a unit still admitting stays, a merging unit's goes: " liveOwn " " doneOwn))
        (assert liveBase "the base-train scratch of a unit still admitting is not swept while its admit runs")
        (assert (not doneBase) "the base-train scratch of a unit that left admitting is swept with its own")
        (assert (= n 2) (str "two directories swept: " (stringFromInt64 n)))
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
