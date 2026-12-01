(module asl-forms/tests/memMoveTest
  :x [runTests]
  :i [(asl-forms/memOp :a m)
      (asl-forms/vfs :a v)
      (asl-forms/kernel :a k)])

fn kw n: (List (Pair String String)) -> (Map String String)
  (fold (fn [(acc (Map String String)) (p (Pair String String))] -> (Map String String) (mapSet acc (pairFirst p) (pairSecond p))) (mapEmpty) n)

fn firstLine out: k/EditOutcome -> String
  (optionOr (listHead out.lines) "")

fn stagedOf root: String path: String -> String
  (match (v/vfsContext! root) ((ok ctx) (optionOr (v/stagedContent! ctx path) "")) ((err _) ""))

fn mv root: String id: Int64 target: String to: String extra: (List (Pair String String)) -> k/EditOutcome
  (m/memStep! root id (kw (listAppend (list (pair "op" "move") (pair "file" "t.asn") (pair "id" target) (pair "to" to) (pair "at" "100")) extra)) (list) (list))

fn bad? out: k/EditOutcome code: String -> Bool
  (and (= out.errCount 1) (stringContains? (firstLine out) code))

fn ! runTests -> Bool
  (let [(root (str (resultOr (realPath "/tmp") "/tmp") "/memMoveTest" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs))))
        (memDir (k/joinPath (k/joinPath root ".asl") "mem"))
        (path (k/joinPath memDir "t.asn"))
        (jpath (k/joinPath memDir "t.journal.asn"))
        (mk (dirCreate memDir))
        (wr (fileWrite path "(:u :id A :do \"w\" :src \"s\" :p p1 :state open)\n(:u :id B :do \"w\" :src \"s\" :p p1 :state open)\n(:u :id C :do \"w\" :src \"s\" :p p1 :state done)\n(:j :id J)\n"))
        (m1 (mv root 1 "A" "claimed" (list (pair "by" "w1") (pair "ev" "(X1)"))))
        (m2 (mv root 2 "A" "writing" (list)))
        (m3 (mv root 3 "A" "landed" (list)))
        (m4 (mv root 4 "A" "review" (list)))
        (m5 (mv root 5 "A" "landed" (list (pair "ev" "(C1 C2)"))))
        (tr (stagedOf root path))
        (jr (stagedOf root jpath))
        (m6 (mv root 6 "A" "open" (list)))
        (m7 (mv root 7 "B" "superseded" (list)))
        (m8 (mv root 8 "B" "parked" (list)))
        (m9 (mv root 9 "B" "superseded" (list (pair "by" "A2"))))
        (m10 (mv root 10 "C" "open" (list)))
        (m11 (mv root 11 "B" "bogus" (list)))
        (m12 (mv root 12 "J" "open" (list)))
        (m13 (mv root 13 "ZZ" "open" (list)))
        (tr2 (stagedOf root path))
        (m14 (mv root 14 "B" "parked" (list (pair "why" "waiting on X"))))
        (tr3 (stagedOf root path))]
    (do
      (assert (and (ok? mk) (ok? wr)) "the task ledger fixture is written")
      (assert (and (= m1.errCount 0) (= m2.errCount 0) (= m4.errCount 0) (= m5.errCount 0)) "open -> claimed -> writing -> review -> landed succeed in one transaction")
      (assert (bad? m3 "ERR_ILLEGAL_TRANSITION") "writing -> landed is an illegal transition")
      (assert (and (stringContains? tr ":id A") (stringContains? tr ":state landed") (not (stringContains? tr ":state open :state"))) "the ledger row ends in state landed")
      (assert (and (stringContains? jr "(:t :id \"A\" :from open :to claimed :by \"w1\" :at 100 :ev (X1))")
                   (stringContains? jr ":from claimed :to writing")
                   (stringContains? jr ":from review :to landed :by \"agent\" :at 100 :ev (C1 C2))"))
              "each move appended a (:t :id :from :to :by :at :ev) journal row next to the ledger")
      (assert (bad? m6 "ERR_ILLEGAL_TRANSITION") "a landed row cannot move again")
      (assert (bad? m7 "ERR_TASK_SCHEMA") "superseded requires :by")
      (assert (bad? m8 "ERR_TASK_SCHEMA") "parked requires :why")
      (assert (and (= m9.errCount 0) (stringContains? (stagedOf root path) ":by A2")) "superseded with :by is accepted and records the superseding id")
      (assert (bad? m10 "ERR_ILLEGAL_TRANSITION") "a row in a legacy state (done) cannot move")
      (assert (bad? m11 "ERR_TASK_SCHEMA") "an unknown target state is refused")
      (assert (bad? m12 "ERR_INVALID_ROW") "a non-task row cannot move")
      (assert (bad? m13 "ERR_NOT_FOUND") "an unknown id is ERR_NOT_FOUND")
      (assert (and (stringContains? tr2 ":by A2") (not (stringContains? (stagedOf root jpath) ":id \"ZZ\"")) (not (stringContains? (stagedOf root jpath) ":to bogus"))) "refused moves leave the journal untouched")
      (assert (bad? m14 "ERR_ILLEGAL_TRANSITION") "superseded is terminal")
      (assert (and (= tr3 tr3) (stringContains? tr3 ":id B")) "the ledger still has row B")
      true))
