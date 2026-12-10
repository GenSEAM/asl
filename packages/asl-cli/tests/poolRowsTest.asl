(module asl-cli/tests/poolRowsTest
  :x [runTests]
  :i [(asl/packages/asl-cli/tests/poolRows :a pr)])

; (:m :do "the pool-row predicate is the parity tests' one whitelist: it names exactly the three rows the job pool writes to a waiting run's stderr, and it leaves every row the CLI itself prints under test (a test receipt, a FAIL line, an argv echo) in place, so the comparison still catches a genuinely divergent line")
fn runTests -> Bool
  (do
    (assert (pr/poolRow? "(:reclaim :pool \"/tmp/js\" :pid 7)") "a token reclaim row is pool telemetry")
    (assert (pr/poolRow? "(:jobWait :pos 1 :holders ((:pid 7 :cls 4 :n 1)))") "a holder wait row is pool telemetry")
    (assert (pr/poolRow? "(:buildCap :wait :kind \"obj\" :label \"x\" :holders () :limit 2)") "a build cap wait row is pool telemetry")
    (refute (pr/poolRow? "(:test :frozen 0)") "the frozen receipt is CLI output and is never dropped")
    (refute (pr/poolRow? "FAIL aTest.asl: ERR_TEST_FAILED: zero assertions executed (after 0 asserts)") "a FAIL line is CLI output and is never dropped")
    (refute (pr/poolRow? "(:reclaim :path \"/t/x\" :bytes 7 :why w :class a)") "a janitor reclaim of a path is another tool's row, not the job pool's")
    (assert (= (pr/withoutPoolRows "(:reclaim :pool \"/tmp/js\" :pid 7)\nok a.asl\n")
               "ok a.asl\n")
            "only the pool row is removed from a capture")
    true)
