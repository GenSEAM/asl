(module asl-forms/tests/parinferWriteTest :x [runTests] :i [(asl-forms/indent :a ind) (asl-forms/tests/parinferCorpus :a pc)])

; (:m :ref PARINFER-WRITE :do "indentation-authoritative closers without the write path: the corpus lands on the intended tree except the cases indentation cannot decide, balanced texts come back byte-identical, rows name the closer run, an edit repairs only the items it touched, and a refusal names the item")

fn outcome k: pc/Case -> String
  (let [(r (ind/inferIn k.broken -1 -1 (!= (pc/fileOf k) "t.asn")))]
    (cond
      ((stringEmpty? k.broken) "badcase")
      ((= k.broken k.intended) "noop")
      ((= r.status "repaired") (cond ((= (pc/squash r.text) (pc/squash k.intended)) "landed") ((pc/undecidable? k) "undecidable") (else "wrong")))
      ((= r.status "rejected") (if (stringContains? (ind/itemDiag k.broken) ":item (:kind") "rejected" "rejectedUnnamed"))
      (else "none")))

fn named ks: (List pc/Case) os: (List String) want: String -> String
  (stringJoin (map (fn [(i Int64)] -> String (optionOr (optionMap (fn [(k pc/Case)] -> String k.name) (listGet ks i)) "")) (filter (fn [(i Int64)] -> Bool (= (optionOr (listGet os i) "") want)) (range 0 (listLength ks)))) "; ")

fn count os: (List String) want: String -> Int64
  (listLength (filter (fn [(o String)] -> Bool (= o want)) os))

fn testCorpus -> Bool
  (let [(ks (pc/cases))
        (os (map outcome ks))
        (n (listLength ks))
        (landed (count os "landed"))]
    (do
      (assert (>= n 30) (str "the corpus holds at least 30 broken edits: " (stringFromInt64 n)))
      (assert (= (count os "badcase") 0) (str "every case finds its anchor: " (named ks os "badcase")))
      (assert (= (count os "noop") 0) (str "every case breaks its program: " (named ks os "noop")))
      (assert (= (count os "wrong") 0) (str "no repair lands on a tree other than the intended one: " (named ks os "wrong")))
      (assert (= (count os "rejectedUnnamed") 0) (str "every refusal names the item: " (named ks os "rejectedUnnamed")))
      (assert (= (count os "none") 0) (str "every broken case is seen as unbalanced: " (named ks os "none")))
      (assert (>= (* landed 100) (* n 95)) (str "at least 95% land on the intended tree: " (stringFromInt64 landed) "/" (stringFromInt64 n) " refused: " (named ks os "rejected")))
      true))

fn testBalancedByteIdentical -> Bool
  (let [(real (map (fn [(p String)] -> String (resultOr (fileReadString p) "")) (list "asl/packages/asl-forms/src/indent.asl" "asl/packages/asl-forms/src/edit.asl" "asl/packages/asl-forms/src/gate.asl" "asl/grammar/rules.asn")))
        (texts (listAppend (list (pc/p1) (pc/p2) (pc/p3) (pc/p4) (pc/p5) (pc/p6) (pc/p7)) real))
        (same (filter (fn [(t String)] -> Bool (let [(r (ind/infer t -1 -1))] (and (= r.status "none") (= r.text t)))) texts))]
    (do
      (assert (listAll? (fn [(t String)] -> Bool (> (stringLength t) 100)) real) "the real files were read")
      (assert (= (listLength same) (listLength texts)) (str "every balanced text comes back unchanged: " (stringFromInt64 (listLength same)) "/" (stringFromInt64 (listLength texts))))
      true))

fn testRowsNameTheTrail -> Bool
  (let [(r (ind/infer (pc/breakAt (pc/p1) "(- z 1)))" "(- z 1))))") -1 -1))
        (rows (ind/rowsAsn r.rows))]
    (do
      (assert (= r.status "repaired") (str "the over-closed body is repaired: " r.message))
      (assert (= rows "((:line 6 :was \"))))\" :now \")))\"))") (str "one row per changed line names the closer run before and after: " rows))
      true))

fn testEditWindow -> Bool
  (let [(broken (pc/breakAt (pc/p3) "\"small\"))))" "\"small\")))"))
        (inside (ind/infer broken 6 6))
        (outside (ind/infer broken 10 10))]
    (do
      (assert (= inside.status "repaired") (str "an edit of the broken item is repaired: " inside.message))
      (assert (= outside.status "rejected") (str "an edit of another item does not repair this one: " outside.status))
      (assert (stringContains? outside.message "at line 7, outside the items the edit touched") (str "and says so: " outside.message))
      true))

fn testTabRefusedWithItem -> Bool
  (let [(broken "fn f x: Int64 -> Int64\n\t(let [(y x)]\n\t  (+ y 1)\n")
        (r (ind/infer broken -1 -1))
        (d (ind/itemDiag broken))]
    (do
      (assert (= r.status "rejected") (str "a tab-indented unbalanced item is refused: " r.status))
      (assert (stringContains? r.message "line 2 indents with a tab") (str "naming the line: " r.message))
      (assert (= d " :item (:kind \"fn\" :name \"f\" :lines (1 3)) :closerDelta 1") (str "the item, its lines and the closers its end lacks are named: " d))
      true))

fn testItemDiagExtra -> Bool
  (let [(d (ind/itemDiag (pc/breakAt (pc/p3) "\"small\"))))" "\"small\")))))")))]
    (do
      (assert (= d " :item (:kind \"fn\" :name \"classify\" :lines (1 7)) :closerDelta -1") (str "an extra closer is a negative delta at the item end: " d))
      (assert (= (ind/itemDiag (pc/p3)) "") "a balanced text names no item")
      true))

fn testItemDiagString -> Bool
  (let [(d (ind/itemDiag "fn u -> String\n  (str \"a (\n  b ((\"\n"))]
    (do
      (assert (= d " :item (:kind \"fn\" :name \"u\" :lines (1 3)) :closerDelta 1") (str "parens inside a multi-line string do not count toward the delta: " d))
      true))

fn runTests -> Bool
  (and (testCorpus) (testBalancedByteIdentical) (testRowsNameTheTrail) (testEditWindow) (testTabRefusedWithItem) (testItemDiagExtra) (testItemDiagString))
