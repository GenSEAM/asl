(module asl-cli/tests/formsDupOpTest
  :x [runTests]
  :i [(asl/packages/asl-cli/src/nativeCli :a nc)])

; (:m :ref FORMS-PINNED-CLI :do "asserts formsOnly? refuses a keyword glued to a closing quote, a :gates list glued to its keyword or to a closing quote, keywords after [ and {, and a duplicate :op; the suite is new so the gate is red on the merge-base where it does not exist")
fn ! runTests -> Bool
  (do (assert (not (nc/formsOnly? (list "(:read :file \"a\":cmd \"x\")"))) "a keyword glued to a closing quote is refused")
      (assert (not (nc/formsOnly? (list "(:flush :file \"x\":gates (\"./bin/asl test x\"))"))) "a :gates list glued to a closing quote is refused")
      (assert (not (nc/formsOnly? (list "(:flush :file \"x\" :gates(\"./bin/asl test x\"))"))) "a :gates list glued to its keyword is refused")
      (assert (not (nc/formsOnly? (list "(:flush :file \"x\" [:gates (\"t\")])"))) "a keyword after [ is refused")
      (assert (not (nc/formsOnly? (list "(:flush {:gates 1})"))) "a keyword after { is refused")
      (assert (not (nc/formsOnly? (list "(:intel :op outline :op trace)"))) "a duplicate :op is refused")
      (assert (nc/formsOnly? (list "(:intel :op outline :file \"x.asl\")")) "a single :op is still forms-only")
      true)
