(module asl-cli/tests/writeFromFileTest
  :x [runTests]
  :i [(asl-cli/batch :a b)])

fn scratchDir -> String
  "tmp_write_from_file_test"

fn q s: String -> String
  (str "\"" s "\"")

fn repeatFn n: Int64 -> String
  (if (> n 0)
    (str "fn f" (stringFromInt64 n) " -> Int64\n  " (stringFromInt64 n) "\n\n" (repeatFn (- n 1)))
    "")

fn bigModule -> String
  (str "(module writeFromFileFixture/big\n  :x []\n  :i [])\n\n" (repeatFn 220))

fn testWriteFromFileByteExact! -> Bool
  (let [(dir (scratchDir))
        (src (str dir "/bigSrc.asl"))
        (dst (str dir "/bigDst.asl"))
        (content (bigModule))
        (made (dirCreate dir))
        (wrote (ok? (fileWrite src content)))]
    (do
      (assert wrote "source file written")
      (assert (>= (stringLength content) 5000) "fixture is at least 5 KB")
      (let [(res (b/evalBatch! (str "(:batch (:write :file " (q dst) " :from " (q src) "))")))]
        (assert (ok? res) "write from file batch ok")
        (let [(out (resultOr res ""))]
          (assert (stringContains? out ":status \"completed\"") "write completed")
          (assert (stringContains? out ":bytes ") "bytes reported")
          (refute (stringContains? out ":ERR_") "no error in write from file")))
      (let [(back (resultOr (fileReadString dst) ""))]
        (assert (= back content) "destination is byte-exact"))
      true))

fn testRepairReceipt! -> Bool
  (let [(dir (scratchDir))
        (src (str dir "/repairSrc.asl"))
        (dst (str dir "/repairDst.asl"))
        (broken "(module writeFromFileFixture/broken\n  :x []\n  :i []")
        (made (dirCreate dir))
        (wrote (ok? (fileWrite src broken)))]
    (do
      (assert wrote "broken source written")
      (let [(res (b/evalBatch! (str "(:batch (:write :file " (q dst) " :from " (q src) "))")))]
        (assert (ok? res) "repair write batch ok")
        (let [(out (resultOr res ""))]
          (assert (stringContains? out ":repaired") "repaired form present")
          (assert (stringContains? out ":line ") "line number present")
          (assert (stringContains? out ":before ") "before present")
          (assert (stringContains? out ":after ") "after present")))
      (let [(back (resultOr (fileReadString dst) ""))]
        (assert (stringContains? back "  :i [])") "missing closer appended"))
      true))

fn runTests -> Bool
  (do
    (assert (testWriteFromFileByteExact!) "write from file lands byte-exact")
    (assert (testRepairReceipt!) "repair receipt shows line and before/after")
    true)
