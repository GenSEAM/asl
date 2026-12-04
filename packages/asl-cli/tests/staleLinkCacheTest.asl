(module asl-cli/tests/staleLinkCacheTest
  :x [runTests]
  :i [(asl-tools/nativeTest :a nt) (asl-tools/fleet/run :a fr) (asl-ir/link :a lk)])

fn textA -> String
  "(module slc/lib\n  :x [alpha])\n\nfn alpha x: Int64 -> Int64\n  (+ x 1)\n"

fn textB -> String
  "(module slc/lib\n  :x [alpha impossibleAct])\n\nfn alpha x: Int64 -> Int64\n  (+ x 1)\n\nfn impossibleAct x: Int64 -> Int64\n  (* x 3)\n"

fn ! loaded! path: String -> (List lk/LinkUnit)
  (resultOr (lk/loadClosure! path) (list))

fn keyOf root: String units: (List lk/LinkUnit) u: lk/LinkUnit -> String
  (nt/unitKeyIn root "fp" "-O1" u (nt/ifaceMapOf units) false (list))

; (:m :ref STALE-LINK-CACHE :do "an edit landing between the closure load and the object key (a writer adding impossibleAct mid-build) must not file the object lowered from the old text under the key of the new text, where every later build linked it and failed")
fn ! testEditMidBuild work: String -> Bool
  (let [(path (str work "/lib.asl"))
        (_ (fileWrite path (textA)))
        (unitsA (loaded! path))
        (uA (optionOr (listHead unitsA) (lk/emptyUnit "")))
        (kA (keyOf work unitsA uA))
        (_ (fileWrite path (textB)))
        (kMid (keyOf work unitsA uA))
        (unitsB (loaded! path))
        (uB (optionOr (listHead unitsB) (lk/emptyUnit "")))
        (kB (keyOf work unitsB uB))]
    (do (assert (= (listLength unitsA) 1) "the fixture loads as one unit")
        (assert (= (listLength uB.forms) 3) "the edited fixture parses with the new fn")
        (assert (= (mapGet uA.positions "@sha256") (some (bytesSha256 (stringToBytes (textA))))) "a loaded unit carries the digest of the text it was parsed from")
        (assert (= kMid kA) "a unit parsed before the edit keeps the key of its own text")
        (assert (!= kMid kB) "the object lowered from the old text never lands under the key of the new text")
        (assert (!= kA kB) "the edited text gets another key, so its object is compiled anew")
        true))

fn ! runTests -> Bool
  (let [(made (fr/shellOut "d=$(mktemp -d) && cd \"$d\" && pwd -P" 10000))
        (work (stringTrim (resultOr made "")))]
    (do (assert (and (ok? made) (not (stringEmpty? work))) "mktemp -d makes a work directory")
        (assert (testEditMidBuild work) "testEditMidBuild")
        (fr/shellOut (str "rm -rf \"" work "\"") 10000)
        true))
