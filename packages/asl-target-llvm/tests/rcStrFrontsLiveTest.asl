(module asl-target-llvm/tests/rcStrFrontsLiveTest
  :x [runTests]
  :i [(asl-target-llvm/tests/rcTest :a rc)])

; (:m :ref RC-STRFRONTS-LIVE :do "rcStrFronts leaves 37 cells live at exit under the untraced build, 24 above the globals floor (RC-GLOBALS-AT-EXIT): known red, kept apart so the leak does not hide the other rcTest asserts")
fn ! liveAt libs: rc/Libs dir: String mode: String -> Bool
  (match (rc/buildRun libs dir "rcStrFronts" mode)
    ((err e) (do (assert false (str "rcStrFronts " mode " build: " e)) false))
    ((ok b) (do (assert (<= (rc/liveOf b.run.stderr) (rc/globalsFloor)) (str "RC-STRFRONTS-LIVE rcStrFronts " mode " leaves only the globals floor live at exit, the rest is 0: " b.run.stderr))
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
