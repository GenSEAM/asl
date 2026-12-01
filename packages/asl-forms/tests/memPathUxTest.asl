(module asl-forms/tests/memPathUxTest
  :x [runTests]
  :i [(asl-forms/memOp :a m)
      (asl-forms/ops :a ops)
      (asl-forms/kernel :a k)])

fn kw n: (List (Pair String String)) -> (Map String String)
  (fold (fn [(acc (Map String String)) (p (Pair String String))] -> (Map String String) (mapSet acc (pairFirst p) (pairSecond p))) (mapEmpty) n)

fn firstLine out: k/EditOutcome -> String
  (optionOr (listHead out.lines) "")

fn ! runTests -> Bool
  (let [(root (str (resultOr (realPath "/tmp") "/tmp") "/memPathUxTest" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs))))
        (memDir (k/joinPath (k/joinPath root ".asl") "mem"))
        (mk (dirCreate memDir))
        (wr (fileWrite (k/joinPath memDir "t.asn") "(:u :id A :do \"w\" :src \"s\" :p p1 :state open)\n"))
        (getMem (m/memStep! root 1 (kw (list (pair "op" "get") (pair "file" "t.asn") (pair "id" "A"))) (list) (list)))
        (getRepo (m/memStep! root 2 (kw (list (pair "op" "get") (pair "file" ".asl/mem/t.asn") (pair "id" "A"))) (list) (list)))
        (getDot (m/memStep! root 3 (kw (list (pair "op" "get") (pair "file" "./.asl/mem/t.asn") (pair "id" "A"))) (list) (list)))
        (bad (m/memStep! root 4 (kw (list (pair "op" "get") (pair "file" "../x.asn") (pair "id" "A"))) (list) (list)))
        (tg (m/flushTargets "move" ".asl/mem/t.asn"))
        (tg2 (m/flushTargets "add" "t.asn"))
        (viaFlush (ops/runStep! root 5 "(:mem :op add :file \".asl/mem/t.asn\" :flush true :row \"(:u :id B :do w :src s :p p1 :state open)\")"))
        (disk (resultOr (fileReadString (k/joinPath memDir "t.asn")) ""))
        (viaMove (ops/runStep! root 6 "(:mem :op move :file \"t.asn\" :id B :to claimed :flush true)"))
        (disk2 (resultOr (fileReadString (k/joinPath memDir "t.asn")) ""))
        (journal (resultOr (fileReadString (k/joinPath memDir "t.journal.asn")) ""))
        (noFlush (ops/runStep! root 7 "(:mem :op add :file \"t.asn\" :row \"(:u :id C :do w :src s :p p1 :state open)\")"))
        (disk3 (resultOr (fileReadString (k/joinPath memDir "t.asn")) ""))]
    (do
      (assert (and (ok? mk) (ok? wr)) "fixture ledger written")
      (assert (and (= getMem.errCount 0) (= getRepo.errCount 0) (= getDot.errCount 0) (stringContains? (firstLine getRepo) ":id A") (stringContains? (firstLine getMem) ":file \"t.asn\"") (stringContains? (firstLine getRepo) ":file \"t.asn\"") (stringContains? (firstLine getDot) ":file \"t.asn\""))
              "mem-relative, repo-relative and ./repo-relative :file resolve to the same row")
      (assert (and (= bad.errCount 1) (stringContains? (firstLine bad) "work/SH/x.asn") (stringContains? (firstLine bad) ".asl/mem/work/SH/x.asn")) "a refusal names both path forms")
      (assert (and (= tg (list ".asl/mem/t.asn" ".asl/mem/t.journal.asn")) (= tg2 (list ".asl/mem/t.asn"))) "flush targets are the ledger, plus the journal for move")
      (assert (and (= viaFlush.errCount 0) (stringContains? disk ":id B")) "add with :flush true persists in one form")
      (assert (and (= viaMove.errCount 0) (stringContains? disk2 ":state claimed") (stringContains? journal ":from open :to claimed")) "move with :flush true persists the ledger and the journal in one form")
      (assert (and (= noFlush.errCount 0) (not (stringContains? disk3 ":id C"))) "without :flush the add stays staged")
      true))
