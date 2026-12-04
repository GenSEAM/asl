(module aslAgent/tests/gateFirstErrorReceiptTest
  :x [runTests]
  :i [(aslAgent/exec :a x)])

fn mkRec out: String -> (List (Pair String x/Val))
  (list (pair "cmd" (x/vStr "t")) (pair "exit" (x/vInt 1)) (pair "stdout" (x/vStr out)) (pair "stderr" (x/vStr "")))

fn rows n: Int64 acc: (List String) -> (List String)
  (if (<= n 0) acc (rows (- n 1) (cons "(:bench :n 1 :ms 3)" acc)))

fn ! runTests -> Bool
  (let [body (stringJoin (cons "ERR_ASSERT a/b.asl:7:3 boom" (cons "ok line" (rows 25 (list "(:jobserver :slots 4)" "(:know :gen 2)")))) "\n")
        r (x/formatGateRun (mkRec body))
        green (x/formatGateRun (list (pair "cmd" (x/vStr "t")) (pair "exit" (x/vInt 0)) (pair "stdout" (x/vStr "(:bench :n 1)\nall ok"))))]
    (do
      (assert (stringContains? r ":firstError \"ERR_ASSERT a/b.asl:7:3 boom\"") "failed receipt carries the first error line")
      (assert (not (stringContains? r "(:bench")) "stats rows dropped from the tail")
      (assert (not (stringContains? green ":firstError")) "green receipt has no :firstError")
      (assert (stringContains? green "all ok") "green tail keeps ordinary lines")
      true))
