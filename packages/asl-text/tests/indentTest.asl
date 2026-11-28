(module asl-text/tests/indentTest
  :x [runTests]
  :i [(asl-text/indent :a i)])

fn runTests -> Bool
  (do
    (assert (= (i/indent "a\n\nb" 2) "  a\n\n  b") "indent basic")
    (assert (= (i/indent "a\n" 2) "  a\n") "final newline kept")
    (assert (= (i/indent "a" 0) "a") "n below 1 returns s")
    (assert (= (i/indent "" 2) "") "empty string")
    true)
