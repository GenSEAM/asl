(module asl-text/tests/humanBytesTest
  :x [runTests]
  :i [(asl-text/humanBytes :a hb)])

fn runTests -> Bool
  (do
    (assert (= (hb/humanBytes 1536) "1.5 KiB") "1536 is 1.5 KiB")
    (assert (= (hb/humanBytes 1048576) "1.0 MiB") "1048576 is 1.0 MiB")
    (assert (= (hb/humanBytes 1023) "1023 B") "1023 is 1023 B")
    (assert (= (hb/humanBytes -1) "0 B") "negative is 0 B")
    (assert (= (hb/humanBytes 0) "0 B") "zero is 0 B")
    (assert (= (hb/humanBytes 1024) "1.0 KiB") "1024 is 1.0 KiB")
    (assert (= (hb/humanBytes 1535) "1.4 KiB") "1535 truncates to 1.4 KiB")
    (assert (= (hb/humanBytes 1073741824) "1.0 GiB") "GiB unit")
    (assert (= (hb/humanBytes 1099511627776) "1.0 TiB") "TiB unit")
    (assert (= (hb/humanBytes 5497558138880) "5.0 TiB") "5 TiB")
    (assert (= (hb/humanBytes 9223372036854775807) "8388607.9 TiB") "max Int64 does not overflow")
    true)
