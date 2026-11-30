(module asl-tools/coord/tests/sharedPathDotdotTest
  :x [runTests]
  :i [(asl-tools/coord/store :a st)])

; (:m :ref COND-DOC-CLAIM-SHARED :do "a .. segment that climbs out of the cards dir is not shared: cards/../x.asn is exclusive, cards/a.asn stays shared")
fn testPredicate -> Bool
  (do (assert (not (st/sharedPath? "asl/packages/asl-know/cards/../x.asn")) "a card path climbing out with .. is exclusive")
      (assert (st/sharedPath? "asl/packages/asl-know/cards/a.asn") "a plain card path stays shared")
      (assert (not (st/sharedPath? "./asl/packages/asl-know/cards/../x.asn")) "a ./-prefixed card path climbing out with .. is exclusive")
      (assert (st/sharedPath? "./asl/packages/asl-know/cards/a.asn") "a ./-prefixed plain card path stays shared")
      (assert (not (st/sharedPath? "asl/packages/asl-know/cards/..")) "the cards dir parent is exclusive")
      true)

fn ! runTests -> Bool
  (let [(pred (testPredicate))]
    (do (assert pred "a .. segment climbing out of the cards dir is not shared")
        true))
