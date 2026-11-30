(module asl-intel/tests/text1CoverTest
  :x [runTests]
  :i [(asl-intel/text :a tx)])

; (:m :ref COVRATCHET :do "text helpers: whitespace, utf8, word chars, padding, case, strip, split, repr, fixed formatting, pow10 and extension splitting")
fn mk4 a: Int64 b: Int64 c: Int64 d: Int64 -> Bytes
  (let [(x (bytesAlloc 4))]
    (do
      (bytesSet x 0 a)
      (bytesSet x 1 b)
      (bytesSet x 2 c)
      (bytesSet x 3 d)
      x))

fn testSpaceLen -> Bool
  (do
    (assert (= (tx/spaceLen (stringToBytes " x") 2 0) 1) "spaceLen: ascii space")
    (assert (= (tx/spaceLen (stringToBytes "x") 1 0) 0) "spaceLen: non-space")
    (assert (= (tx/spaceLen (stringToBytes "") 0 0) 0) "spaceLen: empty")
    (assert (= (tx/spaceLen (stringToBytes " ") 1 1) 0) "spaceLen: i at end")
    (assert (= (tx/spaceLen (stringToBytes " ") 1 -1) 0) "spaceLen: negative i")
    (assert (= (tx/spaceLen (mk4 9 0 0 0) 1 0) 1) "spaceLen: tab")
    (assert (= (tx/spaceLen (mk4 10 0 0 0) 1 0) 1) "spaceLen: newline")
    (assert (= (tx/spaceLen (mk4 11 0 0 0) 1 0) 1) "spaceLen: vertical tab")
    (assert (= (tx/spaceLen (mk4 12 0 0 0) 1 0) 1) "spaceLen: form feed")
    (assert (= (tx/spaceLen (mk4 13 0 0 0) 1 0) 1) "spaceLen: carriage return")
    (assert (= (tx/spaceLen (mk4 28 0 0 0) 1 0) 1) "spaceLen: file separator")
    (assert (= (tx/spaceLen (mk4 29 0 0 0) 1 0) 1) "spaceLen: group separator")
    (assert (= (tx/spaceLen (mk4 30 0 0 0) 1 0) 1) "spaceLen: record separator")
    (assert (= (tx/spaceLen (mk4 31 0 0 0) 1 0) 1) "spaceLen: unit separator")
    (assert (= (tx/spaceLen (mk4 194 133 0 0) 2 0) 2) "spaceLen: NEL")
    (assert (= (tx/spaceLen (mk4 194 160 0 0) 2 0) 2) "spaceLen: NBSP")
    (assert (= (tx/spaceLen (mk4 225 154 128 0) 3 0) 3) "spaceLen: ogham space")
    (assert (= (tx/spaceLen (mk4 226 128 128 0) 3 0) 3) "spaceLen: en quad")
    (assert (= (tx/spaceLen (mk4 226 128 138 0) 3 0) 3) "spaceLen: hair space")
    (assert (= (tx/spaceLen (mk4 226 128 168 0) 3 0) 3) "spaceLen: line separator")
    (assert (= (tx/spaceLen (mk4 226 128 169 0) 3 0) 3) "spaceLen: paragraph separator")
    (assert (= (tx/spaceLen (mk4 226 128 175 0) 3 0) 3) "spaceLen: narrow nbsp")
    (assert (= (tx/spaceLen (mk4 226 129 159 0) 3 0) 3) "spaceLen: medium math space")
    (assert (= (tx/spaceLen (mk4 227 128 128 0) 3 0) 3) "spaceLen: ideographic space")
    (assert (= (tx/spaceLen (mk4 226 128 139 0) 3 0) 0) "spaceLen: zero width space is not space")
    (assert (= (tx/spaceLen (mk4 194 132 0 0) 2 0) 0) "spaceLen: U+0084 is not space")
    true)

fn testIsSpaceByte -> Bool
  (do
    (assert (= (tx/isSpaceByte 9) true) "isSpaceByte: tab")
    (assert (= (tx/isSpaceByte 10) true) "isSpaceByte: newline")
    (assert (= (tx/isSpaceByte 11) true) "isSpaceByte: vertical tab")
    (assert (= (tx/isSpaceByte 12) true) "isSpaceByte: form feed")
    (assert (= (tx/isSpaceByte 13) true) "isSpaceByte: carriage return")
    (assert (= (tx/isSpaceByte 32) true) "isSpaceByte: space")
    (assert (= (tx/isSpaceByte 28) true) "isSpaceByte: file separator")
    (assert (= (tx/isSpaceByte 29) true) "isSpaceByte: group separator")
    (assert (= (tx/isSpaceByte 30) true) "isSpaceByte: record separator")
    (assert (= (tx/isSpaceByte 31) true) "isSpaceByte: unit separator")
    (assert (= (tx/isSpaceByte 0) false) "isSpaceByte: nul")
    (assert (= (tx/isSpaceByte 8) false) "isSpaceByte: backspace")
    (assert (= (tx/isSpaceByte 14) false) "isSpaceByte: shift out")
    (assert (= (tx/isSpaceByte 27) false) "isSpaceByte: escape")
    (assert (= (tx/isSpaceByte 33) false) "isSpaceByte: bang")
    (assert (= (tx/isSpaceByte 65) false) "isSpaceByte: A")
    true)

fn testUtf8Len -> Bool
  (do
    (assert (= (tx/utf8Len 0) 1) "utf8Len: nul")
    (assert (= (tx/utf8Len 127) 1) "utf8Len: ascii max")
    (assert (= (tx/utf8Len 191) 1) "utf8Len: continuation byte")
    (assert (= (tx/utf8Len 192) 2) "utf8Len: two byte min")
    (assert (= (tx/utf8Len 223) 2) "utf8Len: two byte max")
    (assert (= (tx/utf8Len 224) 3) "utf8Len: three byte min")
    (assert (= (tx/utf8Len 239) 3) "utf8Len: three byte max")
    (assert (= (tx/utf8Len 240) 4) "utf8Len: four byte min")
    (assert (= (tx/utf8Len 255) 4) "utf8Len: four byte max")
    true)

fn testCpAt -> Bool
  (do
    (assert (= (tx/cpAt (stringToBytes "A") 1 0) 65) "cpAt: ascii")
    (assert (= (tx/cpAt (mk4 195 169 0 0) 2 0) 233) "cpAt: two byte")
    (assert (= (tx/cpAt (mk4 228 184 173 0) 3 0) 20013) "cpAt: three byte")
    (assert (= (tx/cpAt (mk4 240 157 132 158) 4 0) 119070) "cpAt: four byte")
    (assert (= (tx/cpAt (mk4 195 65 0 0) 2 0) 195) "cpAt: bad continuation returns lead byte")
    (assert (= (tx/cpAt (mk4 228 184 65 0) 3 0) 228) "cpAt: bad third byte returns lead byte")
    (assert (= (tx/cpAt (mk4 169 0 0 0) 1 0) 169) "cpAt: lone continuation byte")
    (assert (= (tx/cpAt (stringToBytes "") 0 0) -1) "cpAt: empty")
    true)

fn testCpStartBefore -> Bool
  (let [(b (stringToBytes "aé"))]
    (do
      (assert (= (tx/cpStartBefore b 0) -1) "cpStartBefore: zero")
      (assert (= (tx/cpStartBefore b 1) 0) "cpStartBefore: after ascii")
      (assert (= (tx/cpStartBefore b 2) 1) "cpStartBefore: inside two byte")
      (assert (= (tx/cpStartBefore b 3) 1) "cpStartBefore: after two byte")
      (assert (= (tx/cpStartBefore (stringToBytes "abc") 2) 1) "cpStartBefore: ascii run")
      true))

fn testIsWordCp -> Bool
  (do
    (assert (= (tx/isWordCp 65) true) "isWordCp: A")
    (assert (= (tx/isWordCp 97) true) "isWordCp: a")
    (assert (= (tx/isWordCp 48) true) "isWordCp: digit")
    (assert (= (tx/isWordCp 95) true) "isWordCp: underscore")
    (assert (= (tx/isWordCp 32) false) "isWordCp: space")
    (assert (= (tx/isWordCp 45) false) "isWordCp: hyphen")
    (assert (= (tx/isWordCp 233) true) "isWordCp: e acute")
    (assert (= (tx/isWordCp 20013) true) "isWordCp: cjk")
    (assert (= (tx/isWordCp 160) false) "isWordCp: nbsp")
    (assert (= (tx/isWordCp 128512) false) "isWordCp: emoji code point")
    (assert (= (tx/isWordCp 0) false) "isWordCp: nul")
    true)

fn testWordBefore -> Bool
  (let [(ab (stringToBytes "ab")) (aSp (stringToBytes "a ")) (ae (stringToBytes "aé"))]
    (do
      (assert (= (tx/wordBefore? ab 2 0) false) "wordBefore?: start")
      (assert (= (tx/wordBefore? ab 2 1) true) "wordBefore?: after a")
      (assert (= (tx/wordBefore? ab 2 2) true) "wordBefore?: after b")
      (assert (= (tx/wordBefore? aSp 2 2) false) "wordBefore?: after space")
      (assert (= (tx/wordBefore? ae 3 1) true) "wordBefore?: after ascii in mixed")
      (assert (= (tx/wordBefore? ae 3 3) true) "wordBefore?: after two byte")
      true))

fn testWordAt -> Bool
  (let [(ab (stringToBytes "ab")) (spA (stringToBytes " a")) (e (stringToBytes "é"))]
    (do
      (assert (= (tx/wordAt? ab 2 0) true) "wordAt?: a")
      (assert (= (tx/wordAt? ab 2 1) true) "wordAt?: b")
      (assert (= (tx/wordAt? ab 2 2) false) "wordAt?: end")
      (assert (= (tx/wordAt? spA 2 0) false) "wordAt?: space")
      (assert (= (tx/wordAt? e 2 0) true) "wordAt?: two byte")
      true))

fn testIsWordByteAscii -> Bool
  (do
    (assert (= (tx/isWordByteAscii 97) true) "isWordByteAscii: a")
    (assert (= (tx/isWordByteAscii 122) true) "isWordByteAscii: z")
    (assert (= (tx/isWordByteAscii 65) true) "isWordByteAscii: A")
    (assert (= (tx/isWordByteAscii 90) true) "isWordByteAscii: Z")
    (assert (= (tx/isWordByteAscii 48) true) "isWordByteAscii: 0")
    (assert (= (tx/isWordByteAscii 57) true) "isWordByteAscii: 9")
    (assert (= (tx/isWordByteAscii 95) true) "isWordByteAscii: underscore")
    (assert (= (tx/isWordByteAscii 96) false) "isWordByteAscii: backtick")
    (assert (= (tx/isWordByteAscii 123) false) "isWordByteAscii: brace")
    (assert (= (tx/isWordByteAscii 64) false) "isWordByteAscii: at")
    (assert (= (tx/isWordByteAscii 91) false) "isWordByteAscii: bracket")
    (assert (= (tx/isWordByteAscii 47) false) "isWordByteAscii: slash")
    (assert (= (tx/isWordByteAscii 58) false) "isWordByteAscii: colon")
    (assert (= (tx/isWordByteAscii 32) false) "isWordByteAscii: space")
    true)

fn testCpLength -> Bool
  (do
    (assert (= (tx/cpLength "") 0) "cpLength: empty")
    (assert (= (tx/cpLength "abc") 3) "cpLength: ascii")
    (assert (= (tx/cpLength "é") 1) "cpLength: two byte")
    (assert (= (tx/cpLength "中") 1) "cpLength: three byte")
    (assert (= (tx/cpLength "aé中") 3) "cpLength: mixed")
    (assert (= (tx/cpLength "𝄞") 1) "cpLength: four byte")
    true)

fn testCpPrefix -> Bool
  (do
    (assert (= (tx/cpPrefix "abc" 2) "ab") "cpPrefix: two")
    (assert (= (tx/cpPrefix "abc" 0) "") "cpPrefix: zero")
    (assert (= (tx/cpPrefix "abc" 5) "abc") "cpPrefix: past end")
    (assert (= (tx/cpPrefix "aé中" 2) "aé") "cpPrefix: mixed two")
    (assert (= (tx/cpPrefix "aé中" 3) "aé中") "cpPrefix: mixed all")
    (assert (= (tx/cpPrefix "" 2) "") "cpPrefix: empty")
    true)

fn testPadRight -> Bool
  (do
    (assert (= (tx/padRight "ab" 4) "ab  ") "padRight: pads")
    (assert (= (tx/padRight "abcd" 2) "abcd") "padRight: past width")
    (assert (= (tx/padRight "ab" 2) "ab") "padRight: at width")
    (assert (= (tx/padRight "" 3) "   ") "padRight: empty")
    (assert (= (tx/padRight "é" 3) "é  ") "padRight: two byte counts one")
    true)

fn testPadLeft -> Bool
  (do
    (assert (= (tx/padLeft "ab" 4) "  ab") "padLeft: pads")
    (assert (= (tx/padLeft "abcd" 2) "abcd") "padLeft: past width")
    (assert (= (tx/padLeft "ab" 2) "ab") "padLeft: at width")
    (assert (= (tx/padLeft "" 3) "   ") "padLeft: empty")
    (assert (= (tx/padLeft "é" 3) "  é") "padLeft: two byte counts one")
    true)

fn testLowerAscii -> Bool
  (do
    (assert (= (tx/lowerAscii "ABC") "abc") "lowerAscii: upper")
    (assert (= (tx/lowerAscii "aBc1") "abc1") "lowerAscii: mixed")
    (assert (= (tx/lowerAscii "") "") "lowerAscii: empty")
    (assert (= (tx/lowerAscii "é") "é") "lowerAscii: non ascii unchanged")
    (assert (= (tx/lowerAscii "Z") "z") "lowerAscii: single")
    true)

fn testUpperAscii -> Bool
  (do
    (assert (= (tx/upperAscii "abc") "ABC") "upperAscii: lower")
    (assert (= (tx/upperAscii "aBc1") "ABC1") "upperAscii: mixed")
    (assert (= (tx/upperAscii "") "") "upperAscii: empty")
    (assert (= (tx/upperAscii "é") "é") "upperAscii: non ascii unchanged")
    (assert (= (tx/upperAscii "z") "Z") "upperAscii: single")
    true)

fn testStripSet -> Bool
  (do
    (assert (= (tx/stripSet "xxhixx" "x") "hi") "stripSet: both ends")
    (assert (= (tx/stripSet "  hi  " " ") "hi") "stripSet: spaces")
    (assert (= (tx/stripSet "" "x") "") "stripSet: empty")
    (assert (= (tx/stripSet "xxx" "x") "") "stripSet: all stripped")
    (assert (= (tx/stripSet "hi" "x") "hi") "stripSet: nothing to strip")
    (assert (= (tx/stripSet "xyhixy" "xy") "hi") "stripSet: set of chars")
    (assert (= (tx/stripSet "hi" "") "hi") "stripSet: empty set")
    true)

fn testLstripSet -> Bool
  (do
    (assert (= (tx/lstripSet "xxhi" "x") "hi") "lstripSet: leading")
    (assert (= (tx/lstripSet "hi" "x") "hi") "lstripSet: nothing")
    (assert (= (tx/lstripSet "" "x") "") "lstripSet: empty")
    (assert (= (tx/lstripSet "xxx" "x") "") "lstripSet: all")
    (assert (= (tx/lstripSet "xyhixy" "xy") "hixy") "lstripSet: set")
    true)

fn testPySplit -> Bool
  (do
    (assert (= (tx/pySplit "a b c") (list "a" "b" "c")) "pySplit: three")
    (assert (= (tx/pySplit "") (list)) "pySplit: empty")
    (assert (= (tx/pySplit "   ") (list)) "pySplit: only spaces")
    (assert (= (tx/pySplit " a ") (list "a")) "pySplit: padded")
    (assert (= (tx/pySplit "a  b") (list "a" "b")) "pySplit: double space")
    (assert (= (tx/pySplit "a b ") (list "a" "b")) "pySplit: trailing space")
    true)

fn testSplitLinesPy -> Bool
  (do
    (assert (= (tx/splitLinesPy (stringToBytes "") 0) (list)) "splitLinesPy: empty")
    (assert (= (tx/splitLinesPy (stringToBytes "a") 1) (list (pair 0 1))) "splitLinesPy: no break")
    (assert (= (tx/splitLinesPy (mk4 97 10 98 0) 3) (list (pair 0 1) (pair 2 3))) "splitLinesPy: lf")
    (assert (= (tx/splitLinesPy (mk4 97 10 0 0) 2) (list (pair 0 1))) "splitLinesPy: trailing lf")
    (assert (= (tx/splitLinesPy (mk4 97 13 10 98) 4) (list (pair 0 1) (pair 3 4))) "splitLinesPy: crlf")
    (assert (= (tx/splitLinesPy (mk4 10 0 0 0) 1) (list (pair 0 0))) "splitLinesPy: lone lf")
    (assert (= (tx/splitLinesPy (mk4 97 10 10 98) 4) (list (pair 0 1) (pair 2 2) (pair 3 4))) "splitLinesPy: blank line")
    true)

fn testSliceStr -> Bool
  (do
    (assert (= (tx/sliceStr "hello" 1 3) "el") "sliceStr: inner")
    (assert (= (tx/sliceStr "hello" -3 2) "he") "sliceStr: negative start clamps")
    (assert (= (tx/sliceStr "hello" 3 99) "lo") "sliceStr: end clamps")
    (assert (= (tx/sliceStr "hello" 4 2) "") "sliceStr: start after end")
    (assert (= (tx/sliceStr "hello" 2 2) "") "sliceStr: equal bounds")
    (assert (= (tx/sliceStr "" 0 3) "") "sliceStr: empty")
    true)

fn testCharStr -> Bool
  (do
    (assert (= (tx/charStr 65) "A") "charStr: A")
    (assert (= (tx/charStr 32) " ") "charStr: space")
    (assert (= (tx/charStr 126) "~") "charStr: tilde")
    (assert (= (tx/charStr 97) "a") "charStr: a")
    (assert (= (tx/charStr 31) "") "charStr: below range")
    (assert (= (tx/charStr 127) "") "charStr: above range")
    true)

fn testPyReprStr -> Bool
  (do
    (assert (= (tx/pyReprStr "abc") (str (tx/charStr 39) "abc" (tx/charStr 39))) "pyReprStr: plain")
    (assert (= (tx/pyReprStr "") (str (tx/charStr 39) (tx/charStr 39))) "pyReprStr: empty")
    (assert (= (tx/pyReprStr "a b") (str (tx/charStr 39) "a b" (tx/charStr 39))) "pyReprStr: space")
    (assert (= (tx/pyReprStr "a'b") (str (tx/charStr 34) "a'b" (tx/charStr 34))) "pyReprStr: single quote picks double")
    true)

fn testFmtFixed -> Bool
  (do
    (assert (= (tx/fmtFixed 1.5 0) "2") "fmtFixed: half even up")
    (assert (= (tx/fmtFixed 2.5 0) "2") "fmtFixed: half even down")
    (assert (= (tx/fmtFixed 3.5 0) "4") "fmtFixed: half even up odd")
    (assert (= (tx/fmtFixed 1.25 1) "1.2") "fmtFixed: one decimal")
    (assert (= (tx/fmtFixed 2.0 2) "2.00") "fmtFixed: trailing zeros")
    (assert (= (tx/fmtFixed 0.5 1) "0.5") "fmtFixed: leading zero")
    (assert (= (tx/fmtFixed -1.5 0) "-2") "fmtFixed: negative")
    (assert (= (tx/fmtFixed 1.0 0) "1") "fmtFixed: integer")
    (assert (= (tx/fmtFixed 0.0 2) "0.00") "fmtFixed: zero")
    true)

fn testPow10 -> Bool
  (do
    (assert (= (tx/pow10 0) 1) "pow10: zero")
    (assert (= (tx/pow10 1) 10) "pow10: one")
    (assert (= (tx/pow10 2) 100) "pow10: two")
    (assert (= (tx/pow10 3) 1000) "pow10: three")
    (assert (= (tx/pow10 -1) 1) "pow10: negative")
    (assert (= (tx/pow10 -5) 1) "pow10: far negative")
    true)

fn testSplitExtRoot -> Bool
  (do
    (assert (= (tx/splitExtRoot "a.txt") "a") "splitExtRoot: simple")
    (assert (= (tx/splitExtRoot "a") "a") "splitExtRoot: no ext")
    (assert (= (tx/splitExtRoot "dir/a.txt") "dir/a") "splitExtRoot: with dir")
    (assert (= (tx/splitExtRoot ".bashrc") ".bashrc") "splitExtRoot: dotfile")
    (assert (= (tx/splitExtRoot "a.tar.gz") "a.tar") "splitExtRoot: last dot")
    (assert (= (tx/splitExtRoot "dir/.hidden") "dir/.hidden") "splitExtRoot: hidden in dir")
    (assert (= (tx/splitExtRoot "") "") "splitExtRoot: empty")
    true)

fn runTests -> Bool
  (do
    (testSpaceLen)
    (testIsSpaceByte)
    (testUtf8Len)
    (testCpAt)
    (testCpStartBefore)
    (testIsWordCp)
    (testWordBefore)
    (testWordAt)
    (testIsWordByteAscii)
    (testCpLength)
    (testCpPrefix)
    (testPadRight)
    (testPadLeft)
    (testLowerAscii)
    (testUpperAscii)
    (testStripSet)
    (testLstripSet)
    (testPySplit)
    (testSplitLinesPy)
    (testSliceStr)
    (testCharStr)
    (testPyReprStr)
    (testFmtFixed)
    (testPow10)
    (testSplitExtRoot)
    true)
