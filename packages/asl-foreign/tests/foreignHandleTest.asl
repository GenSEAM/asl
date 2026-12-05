(module asl-foreign/tests/foreignHandleTest
  :x [runTests]
  :i [(block :a f)])

fn copyCheck -> Bool
  (do
    (assert (= (f/js "ab") "ab") "js preserves body")
    (assert (= (f/py "x") "x") "py preserves body")
    (assert (= (f/sh "x") "x") "sh preserves body")
    (assert (= (f/sql "x") "x") "sql preserves body")
    (assert (= (f/html "x") "x") "html preserves body")
    (assert (= (f/css "x") "x") "css preserves body")
    (assert (= (f/llvm "x") "x") "llvm preserves body")
    (assert (= (f/c "x") "x") "c preserves body")
    (assert (= (f/jsNum 100) "100") "jsNum renders numeric context")
    (assert (= (f/sqlStr "a'b") "a''b") "sqlStr doubles single quote")
    (assert (= (f/htmlText "a<b&c") "a&lt;b&amp;c") "htmlText escapes markup")
    (assert (= (f/htmlAttr "a>b") "a&gt;b") "htmlAttr escapes greater-than")
    true)

fn runTests -> Bool
  (do
    (assert (copyCheck) "copy 1 green")
    (assert (copyCheck) "copy 2 green")
    (assert (copyCheck) "copy 3 green")
    (assert (copyCheck) "copy 4 green")
    true)
