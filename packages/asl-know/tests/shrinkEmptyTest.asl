(module asl-know/tests/shrinkEmptyTest
  :x [runTests]
  :i [(asl-know/know :a kn)])

fn ! runTests -> Bool
  (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/knowShrinkEmpty-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (monotonicNs))))
        (know (str dir "/asl/packages/asl-know"))
        (missing (str know "/missing.asn"))
        (rows (str "(:knowMissing :rule \"x\")\n" "\"a#b/c nodecl\"\n"))]
    (do
      (assert (ok? (dirCreate dir)) "scratch dir made")
      (assert (ok? (dirCreate (str dir "/asl"))) "asl dir made")
      (assert (ok? (dirCreate (str dir "/asl/packages"))) "packages dir made")
      (assert (ok? (dirCreate know)) "know dir made")
      (assert (= (kn/shrinkRatchet! dir) (ok 0)) "shrink with no listed rows and no computed rows is a no-op")
      (assert (ok? (fileWrite missing rows)) "a listed row is written")
      (assert (match (kn/shrinkRatchet! dir) ((err _) true) ((ok _) false)) "shrink refuses when the cards compute no missing rows while missing.asn lists rows")
      (assert (= (resultOr (fileReadString missing) "") rows) "the refused shrink leaves missing.asn untouched")
      (assert (ok? (pathRemove missing)) "scratch missing.asn removed")
      (assert (ok? (pathRemove know)) "scratch know dir removed")
      (assert (ok? (pathRemove (str dir "/asl/packages"))) "scratch packages dir removed")
      (assert (ok? (pathRemove (str dir "/asl"))) "scratch asl dir removed")
      (assert (ok? (pathRemove dir)) "scratch dir removed")
      true))
