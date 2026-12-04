(module asl-cli/tests/failMemoRaceTest
  :x [runTests]
  :i [(asl-tools/nativeTest :a nt) (asl-tools/fleet/run :a fr) (asl-ir/link :a lk)])

fn textA -> String
  "(module fmr/lib\n  :x [alpha])\n\nfn alpha x: Int64 -> Int64\n  (+ x 1)\n"

fn textB -> String
  "(module fmr/lib\n  :x [alpha impossibleAct])\n\nfn alpha x: Int64 -> Int64\n  (+ x 1)\n\nfn impossibleAct x: Int64 -> Int64\n  (* x 3)\n"

fn ! loaded! path: String -> (List lk/LinkUnit)
  (resultOr (lk/loadClosure! path) (list))

fn onlyFixture deps: (List String) -> (List String)
  (filter (fn [(d String)] -> Bool (stringStartsWith? d "/")) deps)

; (:m :ref LINK-FAIL-MEMO-RACE :do "a failure built from the text parsed before an edit landed mid-build must not hold against the edited file: the manifest stamps the digest the build read, not the file as it is after the build")
fn ! testEditMidBuildMemo work: String -> Bool
  (let [(path (str work "/lib.asl"))
        (_ (fileWrite path (textA)))
        (unitsA (loaded! path))
        (_ (fileWrite path (textB)))
        (manifestPath (str work "/manifest"))
        (pinned (nt/manifestTextWith (mapEmpty) "fallback" (onlyFixture (nt/closureDepsPinned unitsA "none"))))
        (_ (fileWrite manifestPath pinned))
        (holdsEdited (nt/manifestFileHolds? work manifestPath pinned))
        (_ (fileWrite path (textA)))
        (unitsA2 (loaded! path))
        (okText (nt/manifestTextWith (mapEmpty) "fallback" (onlyFixture (nt/closureDepsPinned unitsA2 "none"))))
        (_ (fileWrite manifestPath okText))
        (holdsSame (nt/manifestFileHolds? work manifestPath okText))
        (_ (fileWrite path (textB)))
        (plain (nt/manifestTextWith (mapEmpty) "fallback" (onlyFixture (nt/closureDeps unitsA "none"))))
        (_ (fileWrite manifestPath plain))
        (holdsUnpinned (nt/manifestFileHolds? work manifestPath plain))]
    (do (assert (= (listLength unitsA) 1) "the fixture loads as one unit")
        (assert (not holdsEdited) "a manifest of a build parsed before the edit does not hold against the edited file")
        (assert holdsSame "a manifest of an unedited build still holds")
        (assert holdsUnpinned "control: stamping the file as read after the build is the race (holds against the edit)")
        true))

fn ! runTests -> Bool
  (let [(made (fr/shellOut "d=$(mktemp -d) && cd \"$d\" && pwd -P" 10000))
        (work (stringTrim (resultOr made "")))]
    (do (assert (and (ok? made) (not (stringEmpty? work))) "mktemp -d makes a work directory")
        (assert (testEditMidBuildMemo work) "testEditMidBuildMemo")
        (fr/shellOut (str "rm -rf \"" work "\"") 10000)
        true))
