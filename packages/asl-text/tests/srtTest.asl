(module asl-text/tests/srtTest
  :x [runTests]
  :i [(asl-text/srt :a srt)])

fn runTests -> Bool
  (do
    (assert (= (srt/srtTime 3723004) "01:02:03,004") "srtTime 3723004")
    (assert (= (srt/srtTime 0) "00:00:00,000") "srtTime 0")
    (assert (= (srt/srtTime -5) "00:00:00,000") "srtTime negative")
    (assert (= (srt/srtTime 999) "00:00:00,999") "srtTime 999")
    (assert (= (srt/srtTime 1000) "00:00:01,000") "srtTime 1000")
    (assert (= (srt/srtTime 3600000) "01:00:00,000") "srtTime one hour")
    (assert (= (srt/srtTime 61001) "00:01:01,001") "srtTime 61001")
    (assert (= (srt/srtTime 36000000) "10:00:00,000") "srtTime ten hours")
    true)
