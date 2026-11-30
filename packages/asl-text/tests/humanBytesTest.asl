(module asl-text/tests/humanBytesTest
  :x [runTests]
  :i [(asl-text/humanBytes :a hb)])

fn testFormat -> Bool
  (do
    (assert (= (hb/formatBytes 1536 1 true) "1.5 KiB") "1536 binary 1 is 1.5 KiB")
    (assert (= (hb/formatBytes 1500 1 false) "1.5 kB") "1500 decimal 1 is 1.5 kB")
    (assert (= (hb/formatBytes 1024 1 true) "1.0 KiB") "1024 boundary")
    (assert (= (hb/formatBytes 1048576 1 true) "1.0 MiB") "MiB boundary")
    (assert (= (hb/formatBytes 1023 1 true) "1023 B") "below 1024 is bytes")
    (assert (= (hb/formatBytes 0 1 true) "0 B") "zero")
    (assert (= (hb/formatBytes -1 2 true) "0 B") "negative never overflows")
    (assert (= (hb/formatBytes (- (- 0 9223372036854775807) 1) 2 true) "0 B") "min Int64 no overflow")
    (assert (= (hb/formatBytes 1125899906842624 6 true) "1.000000 PiB") "1 PiB exact at precision 6 no overflow")
    (assert (= (hb/formatBytes 9223372036854775807 6 true) "8191.999999 PiB") "max Int64 no overflow")
    true)

fn testParse -> Bool
  (do
    (assert (= (hb/parseBytes "1.5 KiB") (ok 1536)) "parse 1.5 KiB")
    (assert (= (hb/parseBytes "1.5 kB") (ok 1500)) "parse 1.5 kB")
    (assert (= (hb/parseBytes "1.005 kB") (ok 1005)) "parse 1.005 kB exact")
    (assert (= (hb/parseBytes "9007199254740993 B") (ok 9007199254740993)) "large B no float loss")
    (assert (= (hb/parseBytes "0.9999 PiB") (ok 1125787316851939)) "0.9999 PiB exact no overflow")
    (assert (= (hb/parseBytes "0.5 PiB") (ok 562949953421312)) "0.5 PiB exact")
    (assert (= (hb/parseBytes (hb/formatBytes 1125899906842624 0 true)) (ok 1125899906842624)) "round-trip exact boundary")
    (assert (= (hb/parseBytes (hb/formatBytes 1536 1 true)) (ok 1536)) "round-trip 1536")
    (assert (err? (hb/parseBytes "1.x KiB")) "bad fraction digit is err")
    (assert (err? (hb/parseBytes "1.2.3 KiB")) "two dots is err")
    (assert (err? (hb/parseBytes "x.5 KiB")) "bad integer digit is err")
    true)

fn runTests -> Bool
  (and (testFormat) (testParse))
