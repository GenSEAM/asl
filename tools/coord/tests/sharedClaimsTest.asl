(module asl-tools/coord/tests/sharedClaimsTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr) (asl-tools/coord/tests/fixtures/pipeFix :a pf)
      (asl-coord/claims :a cl) (asl-coord/locate :a loc) (asl-coord/core :a co) (asl-coord/lease :a ls)])

; (:m :ref FLEET-SHARED-CLAIMS :do "the conductor does not admit or launch a ready unit whose :owns overlap a live claim of the shared vault (another agent's, found by path against path#symbol), journals one claimHeld row naming the holder, and frees the unit when the claim is gone; a claim on another symbol of the same file does not hold it")
fn ctxFor dir: String ws: String home: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "sharedClaimsTest" :ttlMs 3600000 :maxWait 5 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8)
          :workspace ws :claimHome home)

fn ! cuNow dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(x cd/CUnit)] -> Bool (= x.id id)) (cd/readCUnits! dir)) (pf/cuIn id "absent" "" ""))

fn ! unit! dir: String id: String owns: String -> st/Task
  (let [(u (with (pf/unitIn id "true") :owns (list owns)))
        (_ (st/put! dir u))
        (_ (cd/writeCUnit! dir (pf/cuIn id "ready" "" "")))]
    u)

fn ! rowCount text: String needle: String -> Int64
  (- (listLength (stringSplit text needle)) 1)

fn ! runTests -> Bool
  (let [(root (pf/scratch "sharedClaims" "w"))
        (_ (pf/cleanup root))
        (dir (str root "/store"))
        (ws (str root "/ws"))
        (home (str root "/home"))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (_ (dirCreate (str dir "/tasks")))
        (_ (dirCreate ws))
        (_ (dirCreate home))
        (_ (pf/sh (str "cd " ws " && git init -q -b main && git config user.email t@example.invalid && git config user.name t")))
        (ctx (ctxFor dir ws home))
        (x1 (cl/claimAt! ws home "X1" (list "shared/a.asl#fnB")))
        (r1 (unit! dir "R1" "shared/a.asl"))
        (r2 (unit! dir "R2" "free.txt"))
        (r3 (unit! dir "R3" "shared/a.asl#fnA"))
        (_ (cd/stepAll! ctx (cd/ownsFreeFirst! ctx (list r1 r2 r3)) 8))
        (afterR1 (cuNow dir "R1"))
        (afterR2 (cuNow dir "R2"))
        (afterR3 (cuNow dir "R3"))
        (_ (cd/stepAll! ctx (cd/ownsFreeFirst! ctx (list r1)) 8))
        (journal (resultOr (fileReadString (str dir "/journal.asn")) ""))
        (r6 (unit! dir "R6" "shared/a.asl#fnB"))
        (order (map (fn [(u st/Task)] -> String u.id) (cd/ownsFreeFirst! ctx (list r6 r2))))
        (held (cd/sharedHeld! ctx r1))
        (heldFree (cd/sharedHeld! ctx r2))
        (loose (cd/sharedHeld! (with ctx :workspace "") r1))
        (vault (loc/contextAt! ws home true))
        (ghost (ls/Lease :unit "X3" :owns (list "exp.txt") :branch "sh/X3" :worktree "/nonexistent/X3" :agent "ghostAgent" :host "ghost" :pid 0 :at (/ (nowNs) 1000000) :ttl 4))
        (x3 (match vault ((ok found) (match found ((some c) (co/claimLease c ghost)) ((none) (err "no vault")))) ((err e) (err e))))
        (r4 (unit! dir "R4" "exp.txt"))
        (_ (cd/stepAll! ctx (list r4) 8))
        (r4Held (cuNow dir "R4"))
        (_ (sleepMs 5000))
        (_ (cd/stepAll! ctx (list r4) 8))
        (r4Free (cuNow dir "R4"))
        (journal2 (resultOr (fileReadString (str dir "/journal.asn")) ""))
        (_ (pf/cleanup root))
        (stubGone (fr/stubRemove!))]
    (do (assert (ok? x1) (str "the shared claim X1 is taken: " x1))
        (assert (= afterR1.st "ready") (str "a whole-file :owns overlapping a live claim on path#symbol is not launched: " afterR1.st))
        (assert (and (= afterR2.st "writing") (= afterR3.st "writing")) (str "a free path and another symbol of the same file are launched: " afterR2.st " " afterR3.st))
        (assert (= (rowCount journal "(:claimHeld :unit \"R1\" :by \"X1\"") 1) (str "two ticks write one claimHeld row naming the holder: " journal))
        (assert (stringContains? journal ":path \"shared/a.asl\"") (str "the row names the unit path that clashes: " journal))
        (assert (= order (list "R2" "R6")) (str "ownsFreeFirst! puts the unit held only by a shared claim behind the free one: " (stringJoin order ",")))
        (assert (and (= held "X1") (stringEmpty? heldFree) (stringEmpty? loose)) (str "sharedHeld! answers the holder, empty for a free path and for no workspace: " held "|" heldFree "|" loose))
        (assert (ok? x3) (str "the short claim X3 is taken: " x3))
        (assert (= r4Held.st "ready") (str "a live short claim holds R4: " r4Held.st))
        (assert (= r4Free.st "writing") (str "the claim expired, the next tick launches R4: " r4Free.st))
        (assert (= (rowCount journal2 "(:claimHeld :unit \"R4\" :by \"X3\"") 1) (str "R4 has one claimHeld row naming X3: " journal2))
        (assert stubGone "the stand-in host dir of this run is removed")
        true))
