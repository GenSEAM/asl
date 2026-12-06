(module asl-target-llvm/tests/rcStrFrontsLiveTest
  :x [runTests]
  :i [(asl-target-llvm/tests/rcTest :a rc)])

; (:m :ref RC-STRFRONTS-LIVE :do "the 33 cells still live are also held by the reference bodies, so they are fixture globals (RC-GLOBALS-AT-EXIT), not front leaks: each untraced front run must hold exactly the cells of the same build with join and split calls routed to their $ref bodies")
fn referenceFronts code: String -> String
  (stringReplace (stringReplace code "call tailcc %Val @prelude$2EpreludeJoinAll(" "call tailcc %Val @prelude$2EpreludeJoinAll$ref(") "call tailcc %Val @prelude$2EpreludeSplit(" "call tailcc %Val @prelude$2EpreludeSplit$ref(")

fn ! liveAt libs: rc/Libs dir: String mode: String -> Bool
  (match (pair (rc/buildRun libs dir "rcStrFronts" mode) (rc/buildRunPatched libs dir "rcStrFronts" mode referenceFronts))
    ((pair (err e) _) (do (assert false (str "rcStrFronts " mode " front build: " e)) false))
    ((pair _ (err e)) (do (assert false (str "rcStrFronts " mode " reference build: " e)) false))
    ((pair (ok b) (ok r))
      (do (assert (= b.run.exitCode 0) (str "rcStrFronts " mode " front exits 0: " b.run.stderr))
          (assert (= r.run.exitCode 0) (str "rcStrFronts " mode " reference exits 0: " r.run.stderr))
          (assert (= b.run.stdout r.run.stdout) (str "rcStrFronts " mode " front and reference agree"))
          (assert (= (rc/liveOf b.run.stderr) (rc/liveOf r.run.stderr)) (str "RC-STRFRONTS-LIVE rcStrFronts " mode " front leaves no cells beyond its reference: front " b.run.stderr " reference " r.run.stderr))
          true)))

fn ! runTests -> Bool
  (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/rcStrFrontsLiveTest." (procSelf) "." (monotonicNs)))
        (made (dirCreate dir))]
    (do (assert (ok? made) "work directory created")
        (match (rc/runtimes!)
          ((err e) (assert false (str "runtimes: " e)))
          ((ok libs) (do (assert (liveAt libs dir "notraceStats") "untraced RC live at exit")
                         (assert (liveAt libs dir "asanNotrace") "untraced RC ASan live at exit"))))
        (pathRemove dir)
        true))
