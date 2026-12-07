(module asl/tools/coord/tests/readStreakBriefTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd)])

; (:m :ref LEON-READSTREAK-PIN :do "priorNote! lifts :checkpoint from runs/<id>-leon.asn into the retry brief, preserving parens and escaped quotes, and omits empty checkpoints")
fn ! runTests -> Bool
  (let [tmpRoot (str "/tmp/lrp-brief-test-" (stringFromInt64 (monotonicNs)))
        _d (dirCreate (str tmpRoot "/runs"))]
    (do
      (let [id1 "U-CP-1"
            _w1 (fileWrite (str tmpRoot "/runs/" id1 "-leon.asn")
                  "(:agentReceipt :status :escalated :stop readStreak :checkpoint (:read (\"a.asl\" \"b.asl\") :intent \"(:gate :cmd \\\"./bin/asl test x.asl\\\" :exit 1)\"))\n")
            note1 (cd/priorNote! tmpRoot id1)]
        (assert (stringContains? note1 "(:prior :checkpoint (:read (\"a.asl\" \"b.asl\") :intent \"(:gate :cmd \\\"./bin/asl test x.asl\\\" :exit 1)\") :branchHas commits)")
          (str "case 1 priorNote! carries checkpoint: " note1)))

      (let [id2 "U-CP-2"
            _p2 (fileWrite (str tmpRoot "/runs/" id2 "-prior.txt") "1\t(:stall :kind readStreak)\n")
            _w2 (fileWrite (str tmpRoot "/runs/" id2 "-leon.asn")
                  "(:agentReceipt :status :escalated :stop readStreak :checkpoint (:read (\"c.asl\") :intent \"fix c\"))\n")
            note2 (cd/priorNote! tmpRoot id2)]
        (assert (and (stringContains? note2 ":last") (and (stringContains? note2 ":history") (stringContains? note2 ":checkpoint (:read (\"c.asl\") :intent \"fix c\")")))
          (str "case 2 priorNote! includes last, history, and checkpoint: " note2)))

      (let [id3 "U-CP-3"
            _w3 (fileWrite (str tmpRoot "/runs/" id3 "-leon.asn")
                  "(:agentReceipt :status :escalated :stop readStreak :checkpoint (:read () :intent \"\"))\n")
            note3 (cd/priorNote! tmpRoot id3)]
        (assert (not (stringContains? note3 ":checkpoint")) (str "case 3 empty checkpoint omitted: " note3)))

      (let [_rm (pathRemove tmpRoot)] true)))
