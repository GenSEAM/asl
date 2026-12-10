(module asl-utils/tests/wordsTest
  :x [runTests]
  :i [(asl-utils/words :a w)])

fn testBasic -> Bool
  (do (assert (= (w/stringWords "a b") (list "a" "b")) "two words")
      (assert (= (w/stringWords "") (list)) "empty string gives empty list")
      (assert (= (w/stringWords "   ") (list)) "only spaces gives empty list")
      true)

fn testWhitespace -> Bool
  (do (assert (= (w/stringWords "  a \t b\n\nc ") (list "a" "b" "c")) "leading, trailing, tabs, newlines")
      (assert (= (w/stringWords "a\tb\nc\rd") (list "a" "b" "c" "d")) "tabs, newlines, carriage returns split")
      true)

fn testWords -> Bool
  (do (assert (= (w/words "hello world") (list "hello" "world")) "words two words")
      (assert (= (w/words "   ") (list)) "words only spaces gives empty list")
      true)

fn testUnwords -> Bool
  (do (assert (= (w/unwords (list "a" "b" "c")) "a b c") "join with single space")
      (assert (= (w/unwords (list)) "") "empty list gives empty string")
      true)

fn runTests -> Bool
  (and (testBasic) (testWhitespace) (testWords) (testUnwords))
