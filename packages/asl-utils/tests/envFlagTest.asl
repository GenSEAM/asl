(module asl-utils/tests/envFlagTest
  :x [runTests]
  :i [(asl-utils/envFlag :a ef)])

fn hasSub s: String sub: String -> Bool
  (> (length (stringSplit s sub)) 1)

fn testBoolParse -> Bool
  (do (assert (= (ef/envBoolParse "X" (some "true") false) (ok true)) "true")
      (assert (= (ef/envBoolParse "X" (some " TRUE ") false) (ok true)) "TRUE trimmed")
      (assert (= (ef/envBoolParse "X" (some "1") false) (ok true)) "1")
      (assert (= (ef/envBoolParse "X" (some "yes") false) (ok true)) "yes")
      (assert (= (ef/envBoolParse "X" (some "on") false) (ok true)) "on")
      (assert (= (ef/envBoolParse "X" (some "false") true) (ok false)) "false")
      (assert (= (ef/envBoolParse "X" (some "0") true) (ok false)) "0")
      (assert (= (ef/envBoolParse "X" (some "no") true) (ok false)) "no")
      (assert (= (ef/envBoolParse "X" (some "off") true) (ok false)) "off")
      (assert (= (ef/envBoolParse "X" (none) true) (ok true)) "none fallback true")
      (assert (= (ef/envBoolParse "X" (none) false) (ok false)) "none fallback false")
      (match (ef/envBoolParse "ASL_MAYBE_VAR" (some "maybe") true)
        ((err m) (assert (hasSub m "ASL_MAYBE_VAR") "err names var"))
        ((ok _) (assert false "maybe must err")))
      true)

fn testChoice -> Bool
  (do (assert (= (ef/envChoiceParse "X" (some "json") (list "json" "text") "text") (ok "json")) "json hit")
      (assert (= (ef/envChoiceParse "X" (some " JSON ") (list "json" "text") "text") (ok "json")) "JSON hit")
      (assert (= (ef/envChoiceParse "X" (some "text") (list "json" "text") "json") (ok "text")) "text hit")
      (assert (= (ef/envChoiceParse "X" (none) (list "json" "text") "text") (ok "text")) "none fallback")
      (match (ef/envChoiceParse "ASL_CHOICE_VAR" (some "xml") (list "a" "b") "a")
        ((err m) (do (assert (hasSub m "ASL_CHOICE_VAR") "err names var")
                     (assert (hasSub m "a|b") "err lists allowed")))
        ((ok _) (assert false "xml must err")))
      true)

fn testEnvBool -> Bool
  (do (assert (= (ef/envBool! "ASL_UTILS_ENVFLAG_TEST_UNSET" true) (ok true)) "unset true")
      (assert (= (ef/envBool! "ASL_UTILS_ENVFLAG_TEST_UNSET" false) (ok false)) "unset false")
      true)

fn runTests -> Bool
  (and (testBoolParse) (testChoice) (testEnvBool))
