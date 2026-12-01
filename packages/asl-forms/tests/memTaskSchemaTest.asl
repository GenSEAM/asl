(module asl-forms/tests/memTaskSchemaTest
  :x [runTests]
  :i [(asl-forms/memOp :a m)
      (asl-forms/vfs :a v)
      (asl-forms/kernel :a k)])

fn kw n: (List (Pair String String)) -> (Map String String)
  (fold (fn [(acc (Map String String)) (p (Pair String String))] -> (Map String String) (mapSet acc (pairFirst p) (pairSecond p))) (mapEmpty) n)

fn firstLine out: k/EditOutcome -> String
  (optionOr (listHead out.lines) "")

fn addRow root: String id: Int64 row: String -> k/EditOutcome
  (m/memStep! root id (kw (list (pair "op" "add") (pair "file" "t.asn") (pair "row" row))) (list) (list))

fn setF root: String id: Int64 target: String field: String val: String -> k/EditOutcome
  (m/memStep! root id (kw (list (pair "op" "set") (pair "file" "t.asn") (pair "id" target) (pair "field" field) (pair "value" val))) (list) (list))

fn refused? out: k/EditOutcome text: String -> Bool
  (and (= out.errCount 1) (stringContains? (firstLine out) "ERR_TASK_SCHEMA") (stringContains? (firstLine out) text))

fn ! runTests -> Bool
  (let [(root (str (resultOr (realPath "/tmp") "/tmp") "/memTaskSchemaTest" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs))))
        (memDir (k/joinPath (k/joinPath root ".asl") "mem"))
        (mk (dirCreate memDir))
        (wr (fileWrite (k/joinPath memDir "t.asn") "(:u :id L1 :do \"legacy\" :src \"s\" :p p1 :state open)\n(:u :id L2 :do \"no state\")\n(:u :id L3 :do \"x\" :src \"s\" :p p2 :state done)\n(:j :id J1)\n"))
        (good (addRow root 1 "(:u :id N1 :what \"w\" :why \"y\" :p p0 :state open)"))
        (goodAlt (addRow root 2 "(:u :id N2 :do \"w\" :src \"s\" :p p1 :state parked)"))
        (noWhy (addRow root 3 "(:u :id N3 :what \"w\" :p p0 :state open)"))
        (noWhat (addRow root 4 "(:u :id N4 :why \"y\" :p p0 :state open)"))
        (noP (addRow root 5 "(:u :id N5 :what \"w\" :why \"y\" :state open)"))
        (noState (addRow root 6 "(:u :id N6 :what \"w\" :why \"y\" :p p0)"))
        (badState (addRow root 7 "(:u :id N7 :what \"w\" :why \"y\" :p p0 :state finished)"))
        (other (addRow root 8 "(:j :id J2 :note 1)"))
        (setBad (setF root 9 "L1" "state" "claimed"))
        (setGood (setF root 10 "L1" "p" "p9"))
        (setEmpty (setF root 11 "L1" "src" "\"\""))
        (audit (m/memStep! root 12 (kw (list (pair "op" "audit") (pair "file" "t.asn") (pair "limit" "1"))) (list) (list)))
        (auditLine (firstLine audit))]
    (do
      (assert (and (ok? mk) (ok? wr)) "the task ledger fixture is written")
      (assert (and (= good.errCount 0) (= goodAlt.errCount 0)) "add accepts a complete row with :what/:why and one with :do/:src")
      (assert (refused? noWhy ":why or :src") "add refuses a task row without :why or :src with ERR_TASK_SCHEMA")
      (assert (refused? noWhat ":what or :do") "add refuses a task row without :what or :do")
      (assert (refused? noP "missing :p") "add refuses a task row without :p")
      (assert (refused? noState "missing :state") "add refuses a task row without :state")
      (assert (refused? badState "unknown state finished") "add refuses an unknown state")
      (assert (= other.errCount 0) "add leaves rows of other kinds unvalidated")
      (assert (and (= setBad.errCount 1) (stringContains? (firstLine setBad) "ERR_USE_MOVE")) "set refuses :state, which only move changes")
      (assert (= setGood.errCount 0) "set accepts a non-state field on a legacy row that misses other fields")
      (assert (refused? setEmpty "missing :src") "set refuses to empty a required field")
      (assert (and (= audit.errCount 0) (stringContains? auditLine ":tasks 5") (stringContains? auditLine ":invalid 2") (stringContains? auditLine ":shown 1")
                   (stringContains? auditLine "L2") (not (stringContains? auditLine "L3")))
              "audit counts task rows, invalid rows (L2 misses fields, L3 has a legacy state, N-rows valid) and pages by :limit")
      true))
