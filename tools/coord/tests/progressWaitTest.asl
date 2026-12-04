(module asl-tools/coord/tests/progressWaitTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref ADMIT-WAIT-ROW :do "gate: a stage whose progress file holds only idle jobserver waits (beat rows with :busy 0) is not alive after (:conductor :waitMin) minutes and journals one (:wait :on jobserver :since) row per episode; beats with running children and recent done rows count as liveness")
fn nowS -> Int64
  (/ (nowNs) 1000000000)

fn idleBeat agoS: Int64 -> String
  (str "(:p :at " (* 1000 (- (nowS) agoS)) " :beat :state tokenWait :running () :busy 0 :limit 2 :next 1 :total 2 :class \"audit\")\n")

fn busyBeat agoS: Int64 -> String
  (str "(:p :at " (* 1000 (- (nowS) agoS)) " :beat :state running :running ((a.asl 5)) :busy 1 :limit 2 :next 1 :total 2 :class \"audit\")\n")

fn doneRow agoS: Int64 -> String
  (str "(:p :at " (* 1000 (- (nowS) agoS)) " :suiteDone :suite \"a.asl\" :exit 0 :ms 5)\n")

fn ! fresh? root: String id: String text: String -> Bool
  (let [(c (pf/cuIn id "admitting" root (str "sh/" id)))
        (path (cd/progressPathOf (str root "/store") id "admit"))
        (_ (fileWrite path text))]
    (cd/progressFresh? (str root "/store") c 1800))

fn ! waitRows root: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:wait ")) (stringLines (resultOr (fileReadString (cd/journalPath (str root "/store"))) ""))))

fn ! runTests -> Bool
  (let [(root (str (optionOr (envGet "TMPDIR") "/tmp") "/progressWaitTest-" (stringFromInt64 (procSelf))))
        (_ (dirCreate root))
        (_ (dirCreate (str root "/store")))
        (_ (dirCreate (cd/runsDir (str root "/store"))))
        (store (str root "/store"))
        (vOnly (cd/progressVerdict (str (idleBeat 900) (idleBeat 840)) (nowS) 1800 600))
        (vYoung (cd/progressVerdict (idleBeat 180) (nowS) 1800 600))
        (vBusy (cd/progressVerdict (str (doneRow 1500) (busyBeat 30)) (nowS) 1800 600))
        (vDoneRecent (cd/progressVerdict (str (doneRow 120) (idleBeat 60)) (nowS) 1800 600))
        (vDoneOld (cd/progressVerdict (str (doneRow 900) (idleBeat 60)) (nowS) 1800 600))
        (vStale (cd/progressVerdict (doneRow 2400) (nowS) 1800 600))
        (vLegacy (cd/progressVerdict (doneRow 30) (nowS) 1800 600))
        (vStaleBeats (cd/progressVerdict (str (idleBeat 3000) (idleBeat 2400)) (nowS) 1800 600))
        (vNone (cd/progressVerdict "" (nowS) 1800 600))
        (fOnly (fresh? root "U1" (str (idleBeat 900) (idleBeat 840))))
        (fYoung (fresh? root "U2" (idleBeat 180)))
        (fStaleBeats (fresh? root "U5" (str (idleBeat 3000) (idleBeat 2400))))
        (fBusy (fresh? root "U3" (str (doneRow 1500) (busyBeat 30))))
        (fLegacy (fresh? root "U4" (doneRow 30)))
        (c1 (pf/cuIn "U1" "admitting" root "sh/U1"))
        (c2 (pf/cuIn "U2" "admitting" root "sh/U2"))
        (_ (cd/waitNote! store c1))
        (_ (cd/waitNote! store c1))
        (_ (cd/waitNote! store c2))
        (rowsAfter (waitRows root))
        (row (optionOr (listHead (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:wait ")) (stringLines (resultOr (fileReadString (cd/journalPath store)) "")))) ""))
        (marker (str (cd/progressPathOf store "U1" "admit") ".waitnote"))
        (hadMarker (fileExists? marker))
        (_ (fileAppend (cd/progressPathOf store "U1" "admit") (doneRow 1)))
        (_ (cd/waitNote! store c1))
        (markerGone (not (fileExists? marker)))
        (_ (fr/runOneLimited (fr/job (list "rm" "-rf" root) "." (fr/childEnv (list))) (fr/limits 30 4)))]
    (do (assert (= vOnly "starved") (str "only idle beats for 15 min is starved: " vOnly))
        (assert (= vYoung "fresh") (str "an idle wait under waitMin is still fresh: " vYoung))
        (assert (= vBusy "fresh") (str "a beat with a running child counts as liveness: " vBusy))
        (assert (= vDoneRecent "fresh") (str "a recent done row plus a young idle beat is fresh: " vDoneRecent))
        (assert (= vDoneOld "starved") (str "idle beats after a done row 15 min old is starved: " vDoneOld))
        (assert (= vStale "legacy") (str "a file with no beat rows is legacy, the mtime rules: " vStale))
        (assert (= vLegacy "legacy") "a done-only file is legacy")
        (assert (= vNone "none") "an empty file says none")
        (assert fOnly "a stage in a 15 min idle wait is alive but blocked: spared, never moved")
        (assert (= vStaleBeats "stale") (str "idle beats that stopped 40 min ago are stale: " vStaleBeats))
        (assert (not fStaleBeats) "a stage whose last beat is 40 min old is not spared")
        (assert fYoung "a 3 min idle wait is fresh")
        (assert fBusy "running beats keep the stage fresh")
        (assert fLegacy "a legacy progress file written just now is fresh by mtime")
        (assert (= rowsAfter 1) (str "two sweeps over the starved unit and one over the young one write one wait row: " (stringFromInt64 rowsAfter)))
        (assert (stringContains? row ":unit \"U1\" :stage \"admit\" :on jobserver :since ") "the wait row names unit, stage, jobserver and since")
        (assert hadMarker "the episode marker exists while starved")
        (assert markerGone "a counting row ends the episode and removes the marker")
        true))
