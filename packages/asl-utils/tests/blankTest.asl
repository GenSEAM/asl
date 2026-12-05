(module asl-utils/tests/blankTest
  :x [runTests]
  :i [(asl-utils/blank :a blank)])

fn testBlank -> Bool
  (do (assert (blank/blank? "") "empty is blank")
      (assert (blank/blank? "   ") "spaces are blank")
      (assert (blank/blank? "\t\n") "tab+newline is blank")
      true)

fn testNotBlank -> Bool
  (do (assert (blank/notBlank? "a") "a is not blank")
      (assert (blank/notBlank? " a ") " a  is not blank")
      true)

fn testNegation -> Bool
  (do (assert (not (blank/notBlank? "")) "notBlank? false on empty")
      (assert (not (blank/notBlank? "   ")) "notBlank? false on spaces")
      (assert (not (blank/notBlank? "\t\n")) "notBlank? false on tab+newline")
      (assert (blank/notBlank? "a") "notBlank? true on a")
      (assert (blank/notBlank? " a ") "notBlank? true on  a ")
      true)

fn runTests -> Bool
  (and (testBlank) (testNotBlank) (testNegation))
