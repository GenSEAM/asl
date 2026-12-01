(module asl-cli/tests/nativeBuildShaOfTest
  :x [runTests]
  :i [(asl-cli/nativeBuild :a nb)])

fn body byte: String -> String
  (str byte (stringRepeat "a" 200000))

fn shaOfBody byte: String -> String
  (bytesSha256 (stringToBytes (body byte)))

fn digestOr r: (Result String String) -> String
  (match r ((ok d) d) ((err e) (str "ERR " e)))

fn ! runTests -> Bool
  (let [(file (str "/tmp/nativeBuildShaOfTest_" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (monotonicNs)) ".asl"))
        (w1 (ok? (fileWrite file (body "x"))))
        (a1 (ok? (fileUtime file (- (nowNs) 20000000000))))
        (waited (do (sleepMs 2100) true))
        (d1 (digestOr (nb/shaOf file)))
        (d2 (digestOr (nb/shaOf file)))
        (w2 (ok? (fileWrite file (body "y"))))
        (a2 (ok? (fileUtime file (- (nowNs) 20000000000))))
        (stamped (fileExists? (nb/stampFile (nb/asl1StampDir!) file)))
        (d3 (digestOr (nb/shaOf file)))
        (missing (nb/shaOf (str file ".absent")))
        (gone (ok? (pathRemove file)))]
    (do
      (assert (and waited (and w1 (and a1 (and w2 a2)))) "fixture written and aged past the racy window")
      (assert (= d1 (shaOfBody "x")) "shaOf of a file equals the sha256 of its content")
      (assert (= d2 d1) "a second shaOf of the unchanged file agrees")
      (assert stamped "shaOf of a large aged file leaves a stamp, so a rerun is answered without re-hashing")
      (assert (= d3 (shaOfBody "y")) "same size and an equally old mtime but new content yields the new digest, never the stamped one")
      (assert (err? missing) "an absent file is an error")
      (assert gone "fixture removed")
      true))
