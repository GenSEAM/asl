(module asl-tools/tests/testVerdictReuseTest
  :x [runTests]
  :i [(asl-tools/nativeTest :a nt) (asl-tools/fleet/verdict :a vd) (asl-tools/fleet/run :a fr) (asl-tools/fleet/graph :a gr)])

; (:m :ref VERDICT-ONE-MODEL :do "asl test records a run under the one verdict key and serves it back: a recorded pass prints the pass line with (cached) and a (:verdict :src reused) row and exits 0, a recorded red exits 1 the same way, an infra or unrecorded key runs, a flaky key runs, and a dirty tree has no key")
fn ! scratch tag: String -> String
  (str (optionOr (envGet "TMPDIR") "/tmp") "/testVerdictReuseTest-" (stringFromInt64 (procSelf)) "-" tag)

fn ! sh cmd: String -> Bool
  (ok? (fr/shellOut cmd 20000))

fn ! gitRepo root: String -> Bool
  (and (sh (str "/bin/rm -rf " root " && mkdir -p " root "/t"))
       (and (ok? (fileWrite (str root "/t/aTest.asl") "fn x -> Int64 1\n"))
            (and (ok? (fileWrite (str root ".stream") (stringJoin (list "commit refs/heads/main\ncommitter t <t@t> 0 +0000\ndata 1\nx\nM 100644 inline t/aTest.asl\ndata 16\nfn x -> Int64 1\n\ndone\n") "")))
                 (sh (str "cd " root " && git init -q -b main && git fast-import --quiet --done < " root ".stream && git read-tree HEAD")))))

fn text r: (Option (Pair Int64 String)) -> String
  (match r ((some p) (str (stringFromInt64 (pairFirst p)) "|" (pairSecond p))) ((none) "none"))

fn ! facts exit: Int64 executed: Int64 limited: Bool -> vd/Outcome
  (nt/recordRunIn! (scratch "store") "k1" "t/aTest.asl" exit executed (if (= exit 0) (list) (list "ERR_ASSERT x")) limited)

fn ! roundTrip -> Bool
  (let [(base (scratch "store"))
        (_ (sh (str "/bin/rm -rf " base)))
        (none0 (nt/reusedIn! base "k1" "t/aTest.asl"))
        (pass (facts 0 7 false))
        (hit (nt/reusedIn! base "k1" "t/aTest.asl"))
        (_ (assert (= pass.kind "pass") "an exit 0 run with asserts is a pass"))
        (_ (assert (= (text none0) "none") "an unrecorded key runs"))
        (_ (assert (stringStartsWith? (text hit) "0|t/aTest.asl: 7 assertion(s) executed (7 passed) (cached)") (str "a recorded pass is served as its pass line: " (text hit))))
        (_ (assert (stringContains? (text hit) "(:verdict :src reused :key k1 :outcome pass") "the served pass carries the :src reused row"))
        (base2 (scratch "store2"))
        (_ (sh (str "/bin/rm -rf " base2)))
        (red (nt/recordRunIn! base2 "k2" "t/aTest.asl" 1 3 (list "ERR_ASSERT x") false))
        (rhit (nt/reusedIn! base2 "k2" "t/aTest.asl"))
        (_ (assert (= red.kind "red") "a failed run is a red"))
        (_ (assert (and (stringStartsWith? (text rhit) "1|FAIL t/aTest.asl: reused red verdict (failed)") (stringContains? (text rhit) ":src reused")) (str "a recorded red is served as a failure: " (text rhit))))
        (base3 (scratch "store3"))
        (_ (sh (str "/bin/rm -rf " base3)))
        (lim (nt/recordRunIn! base3 "k3" "t/aTest.asl" 1 0 (list) true))
        (_ (assert (and (= lim.kind "infra") (= (text (nt/reusedIn! base3 "k3" "t/aTest.asl")) "none")) "a suite-limit kill is infra and is never served"))
        (vac (nt/recordRunIn! base3 "k4" "t/aTest.asl" 0 0 (list) false))
        (_ (assert (and (= vac.kind "red") (= vac.why "vacuous")) "exit 0 with no asserts is a vacuous red, never a pass"))
        (_ (nt/recordRunIn! base "k1" "t/aTest.asl" 1 7 (list "ERR_ASSERT x") false))
        (_ (assert (= (text (nt/reusedIn! base "k1" "t/aTest.asl")) "none") "pass and red under one key make it flaky: it runs and never vouches"))
        (_ (sh (str "/bin/rm -rf " base " " base2 " " base3)))]
    true)

fn ! dirty -> Bool
  (let [(root (scratch "repo"))
        (_ (assert (gitRepo root) "the fixture repo is committed"))
        (_ (assert (not (nt/treeDirty? root)) "a committed tree is clean"))
        (_ (assert (ok? (fileWrite (str root "/t/aTest.asl") "fn x -> Int64 2\n")) "the suite is edited"))
        (_ (assert (nt/treeDirty? root) "an edited tree is dirty"))
        (_ (assert (= (match (nt/testKeyIn! root "t/aTest.asl") ((err e) e) ((ok k) k)) "dirtyTree") "a dirty tree has no key: the run neither records nor serves"))
        (_ (sh (str "/bin/rm -rf " root)))]
    true)

; (:m :ref VERDICT-ONE-MODEL :do "a change of the runner digest R (asl-host, libaslrt, the test-verb reach) moves the key asl test computes, so a stored pass of the old runtime is not served after it; one KeyCtx serves every suite of a run")
fn ! hostChange -> Bool
  (let [(root (scratch "host"))
        (_ (assert (gitRepo root) "the fixture repo is committed"))
        (e (gr/Entry :path "t/aTest.asl" :blob "b1" :module "t/aTest" :imports (list) :literals (list) :suite false))
        (g (gr/graphOf "tree1" (mapSet (mapEmpty) e.path e) 0 0))
        (before (nt/keyWith! root (nt/KeyCtx :runner "R1" :cli "c" :graph g) "t/aTest.asl"))
        (after (nt/keyWith! root (nt/KeyCtx :runner "R2" :cli "c" :graph g) "t/aTest.asl"))
        (again (nt/keyWith! root (nt/KeyCtx :runner "R1" :cli "c" :graph g) "t/aTest.asl"))
        (base (scratch "hostStore"))
        (_ (sh (str "/bin/rm -rf " base)))
        (_ (nt/recordRunIn! base before "t/aTest.asl" 0 4 (list) false))
        (_ (assert (= before again) "one runner digest gives one key"))
        (_ (assert (!= before after) "an asl-host or libaslrt change (another runner digest) gives another key"))
        (_ (assert (stringStartsWith? (text (nt/reusedIn! base before "t/aTest.asl")) "0|") "the pass is served under the old runner"))
        (_ (assert (= (text (nt/reusedIn! base after "t/aTest.asl")) "none") "the pass is not served under the changed runner"))
        (_ (sh (str "/bin/rm -rf " base " " root)))]
    true)

fn ! sameKeyAsCompare -> Bool
  (let [(root (resultOr (realPath ".") "."))
        (suite "tools/fleet/tests/verdictModelTest.asl")]
    (if (nt/treeDirty? root)
      (do (assert (= (match (nt/testKeyIn! root suite) ((ok k) k) ((err e) e)) "dirtyTree") "on a dirty tree the key is withheld, so this branch still executes one assert")
          true)
      (let [(mine (match (nt/testKeyIn! root suite) ((ok k) k) ((err e) e)))
            (keyed (fn [(cls String)] -> String (match (vd/keyOf! root suite cls) ((ok k) k) ((err e) e))))]
        (do (assert (listContains? (list (keyed "pure") (keyed "spawn") (keyed "tree")) mine) (str "on a clean tree the key asl test computes is the one the other runners compute for the suite's class: " mine))
            true))))

fn ! runTests -> Bool
  (and (roundTrip) (and (dirty) (and (hostChange) (sameKeyAsCompare))))
