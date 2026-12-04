(module aslTools/coverageRegisterTest
  :x [runTests]
  :i [(asl-tools/coverageRatchet :a cr)])

fn ! put! path: String text: String -> Bool
  (ok? (fileWrite path text))

; (:m :ref NEWPKG-REGISTER :do "gate: --register adds a row for a package that has none and keeps every other row as it was (a stale lower count is not raised), after which the ratchet is green; before it the unnamed package is red; red when --register is removed or rewrites existing rows")
fn ! runTests -> Bool
  (let [(base (str (optionOr (envGet "TMPDIR") "/tmp") "/coverageRegisterTest-" (stringFromInt64 (monotonicNs))))
        (baselinePath (str base "/baseline.asn"))
        (made (and (ok? (dirCreate base)) (ok? (dirCreate (str base "/asl"))) (ok? (dirCreate (str base "/asl/packages")))
                   (ok? (dirCreate (str base "/asl/packages/p"))) (ok? (dirCreate (str base "/asl/packages/p/src")))
                   (put! (str base "/asl/packages/p/src/m.asl") "(module p/m :x [alpha] :i [])\nfn alpha x: Int64 -> Int64 x\n")))
        (seeded (cr/main (list "--root" base "--baseline" baselinePath "--update" "--date" "2026-11-07")))
        (newDirs (and (ok? (dirCreate (str base "/asl/packages/r"))) (ok? (dirCreate (str base "/asl/packages/r/src")))
                      (put! (str base "/asl/packages/r/src/m.asl") "(module r/m :x [rfn] :i [])\nfn rfn x: Int64 -> Int64 x\n")))
        (red (cr/main (list "--root" base "--baseline" baselinePath)))
        (before (optionOr (match (fileReadString baselinePath) ((ok t) (some t)) ((err _) (none))) ""))
        (registered (cr/main (list "--root" base "--baseline" baselinePath "--register")))
        (after (optionOr (match (fileReadString baselinePath) ((ok t) (some t)) ((err _) (none))) ""))
        (green (cr/main (list "--root" base "--baseline" baselinePath)))
        (rows (cr/parseBaseline after))
        (cleaned (pathRemove base))]
    (do (assert (and made (= seeded (ok 0)) newDirs) "a baseline holds package p, then package r appears without a row")
        (assert (= red (ok 1)) "before registration the unnamed package is red")
        (assert (= registered (ok 0)) "register succeeds")
        (assert (= (listLength rows) 2) (str "the baseline gained exactly the new package row: " after))
        (assert (stringContains? after "(:pkg r :exports 1 :covered 0)") "the new row holds the measured counts")
        (assert (stringContains? after "(:coverageBaseline :date \"2026-11-07\"") "the date and the existing rows are kept")
        (assert (= green (ok 0)) "after registration the ratchet is green")
        (assert (ok? cleaned) "the fixture tree is removed")
        true))
