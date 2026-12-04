(module aslGateway/tests/ledgerSkipTornTest
  :x [runTests]
  :i [(aslGateway/usageLedger :a ul)])

; (:m :ref LEON-ZONE-FIX :do "a torn row in a rotated generation is skipped and the good rows are read; the same torn row in the live file still fails the read")
fn goodLine at: Int64 -> String
  (str "(:call :at " (stringFromInt64 at) " :profile \"\" :intent \"\" :alias \"a\" :provider \"p\" :model \"m\" :in 1 :cached 0 :out 1 :reasoning 0 :ttftMs absent :ms absent :outcome \"ok\" :charge 0 :tag absent :temperature absent :topP absent :maxTokens absent :effort absent :api \"chat\" :stream false :toolCount 0 :promptBytes 0 :sysHash \"\")\n")

fn tornLine -> String
  "(:call :at 5 :profile \"\" :intent \"\" :alias \"a\" :provider \"p\" :model \"m\" :in 0 :cached 0 :out 0 :reasoning 0 :ttftMs absent :ms absent :outcome (:call :at 6 :profile \"\")\n"

fn ! runTests -> Bool
  (let [(dir "/tmp/ledgerSkipTornTest-scratch")
        (live (str dir "/gatewayCalls.asn"))
        (made (dirCreate dir))
        (gen (fileWrite (str live ".1") (str (goodLine 100) (tornLine) (goodLine 101) (tornLine) (goodLine 102))))
        (cur (fileWrite live (goodLine 200)))
        (read1 (ul/readRows! live))
        (cur2 (fileWrite live (str (goodLine 200) (tornLine) (goodLine 201))))
        (read2 (ul/readRows! live))
        (cleaned (list (pathRemove (str live ".1")) (pathRemove live)))]
    (do
      (assert (and (ok? made) (ok? gen) (ok? cur) (ok? cur2)) "fixture files write")
      (assert (match read1 ((ok rows) (= (listLength rows) 4)) ((err _) false)) "the three good generation rows and the live row are read, the two torn rows skipped")
      (assert (match read2 ((err e) (stringContains? e "corrupt call row")) ((ok _) false)) "a torn row in the live file still fails loudly")
      true))
