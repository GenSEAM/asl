(module asl-forms/tests/memStrictWriteTest
  :x [runTests]
  :i [(asl-forms/memOp :a m)
      (asl-forms/vfs :a v)
      (asl-forms/kernel :a k)])

fn kw n: (List (Pair String String)) -> (Map String String)
  (fold (fn [(acc (Map String String)) (p (Pair String String))] -> (Map String String) (mapSet acc (pairFirst p) (pairSecond p))) (mapEmpty) n)

fn firstLine out: k/EditOutcome -> String
  (optionOr (listHead out.lines) "")

fn op root: String id: Int64 pairs: (List (Pair String String)) -> k/EditOutcome
  (m/memStep! root id (kw (cons (pair "file" "t.asn") pairs)) (list) (list))

fn hint? out: k/EditOutcome idText: String tok: String -> Bool
  (and (= out.errCount 1) (stringContains? (firstLine out) "ERR_INVALID_ROW") (stringContains? (firstLine out) idText)
       (stringContains? (firstLine out) (str "token " tok " is not strict ASN")) (stringContains? (firstLine out) (str "quote it as \\\"" tok)))

fn ! runTests -> Bool
  (let [(root (str (resultOr (realPath "/tmp") "/tmp") "/memStrictWriteTest" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs))))
        (memDir (k/joinPath (k/joinPath root ".asl") "mem"))
        (mk (dirCreate memDir))
        (wr (fileWrite (k/joinPath memDir "t.asn") "(:u :id Z1 :do \"x\" :src \"s\" :p p1 :state open :file tools.fleet.asl)\n(:u :id Z2 :do \"x\" :src \"s\" :p p1 :state open)\n"))
        (bareAdd (op root 1 (list (pair "op" "add") (pair "row" "(:u :id N1 :do \"x\" :src \"s\" :p p1 :state open :sha 4f3ce9719 :f a.b.c)"))))
        (quotedAdd (op root 2 (list (pair "op" "add") (pair "row" "(:u :id N2 :do \"x\" :src \"s\" :p p1 :state open :sha \"4f3ce9719\" :f \"a.b.c\")"))))
        (barePut (op root 3 (list (pair "op" "put") (pair "row" "(:j :id P1 :f a.b.c)"))))
        (setLenient (op root 4 (list (pair "op" "set") (pair "id" "Z1") (pair "field" "p") (pair "value" "p2"))))
        (moveLenient (op root 5 (list (pair "op" "move") (pair "id" "Z1") (pair "to" "claimed"))))
        (setValue (op root 6 (list (pair "op" "set") (pair "id" "Z2") (pair "field" "f") (pair "value" "x.y"))))
        (setQuoted (op root 7 (list (pair "op" "set") (pair "id" "Z2") (pair "field" "f") (pair "value" "\"x.y\""))))
        (moveOk (op root 8 (list (pair "op" "move") (pair "id" "Z2") (pair "to" "claimed"))))]
    (do
      (assert (and (ok? mk) (ok? wr)) "the fixture with one lenient-only row is written")
      (assert (hint? bareAdd "N1" "4f3ce9719") "add of a row with a bare digit-leading token is refused with the row id, the token and a quoted fix")
      (assert (= quotedAdd.errCount 0) "the same row with quoted tokens is accepted")
      (assert (hint? barePut "P1" "a.b.c") "put of a row with a bare dotted token is refused with a hint")
      (assert (hint? setLenient "Z1" "tools.fleet.asl") "set on a stored row only the lenient reader accepts names the row id and the token")
      (assert (hint? moveLenient "Z1" "tools.fleet.asl") "move on such a row names the row id and the token")
      (assert (and (= setValue.errCount 1) (stringContains? (firstLine setValue) "ERR_INVALID_ARG") (stringContains? (firstLine setValue) "x.y") (stringContains? (firstLine setValue) "quote it as"))
              "set refuses a bare dotted :value with a quoted fix")
      (assert (and (= setQuoted.errCount 0) (= moveOk.errCount 0)) "set with a quoted value and move on a strict row succeed")
      true))
