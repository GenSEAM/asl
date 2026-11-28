(module asl-forms/tests/parinferCorpus :x [Case cases squash breakAt fileOf undecidable? p1 p2 p3 p4 p5 p6 p7 p8] :i [])

; (:m :ref PARINFER-WRITE :do "the corpus gate of indentation-authoritative closers: realistic broken edits of seven programs (over- and under-closed fn bodies, let, match and cond nests, a multi-line string and comments holding parens, a fold lambda, a multi-line ASN plan) either land on the intended tree or are refused with the item named; balanced texts stay byte-identical")
(schema Case (:f name String) (:f intended String) (:f broken String))

fn p1 -> String
  "fn h x: Int64 -> Int64\n  (let [(y (+ x 1))\n        (z (* y 2))]\n    (if (> z 2)\n      (+ z 1)\n      (- z 1)))\n\nfn k x: Int64 -> Int64\n  (h (h x))\n"

fn p2 -> String
  "fn f o: (Option Int64) -> Int64\n  (match o\n    ((none) 0)\n    ((some v) (+ v 1)))\n"

fn p3 -> String
  "fn classify n: Int64 -> String\n  (cond\n    ((< n 0) \"negative\")\n    ((= n 0) \"zero\")\n    (else\n      (let [(big (> n 100))]\n        (if big \"big\" \"small\"))))\n\nfn main -> Int64\n  (do\n    (print (classify 5))\n    0)\n"

fn p4 -> String
  "fn usage -> String\n  (str \"usage: tool (opts)\n  ) more ( text\"\n       \" end\")\n\nfn twice -> String\n  (str (usage) (usage))\n"

fn p5 -> String
  "; (:m :do \"a (b c) note with ) and ( in its string\")\nfn g x: Int64 -> Int64\n  ; (:m :do \"inside: an unclosed ( and a stray ) in a string\")\n  (let [(y (+ x 1))]\n    (* y 2))\n"

fn p6 -> String
  "fn total xs: (List Int64) -> Int64\n  (fold (fn [(a Int64) (x Int64)] -> Int64\n          (+ a x))\n        0 xs)\n"

fn p7 -> String
  "(:plan :id x\n  :rows ((:r :id a :v 1)\n         (:r :id b :v 2))\n  :end true)\n(:plan :id y :end false)\n"

fn p8 -> String
  "fn pick o: (Option Int64) -> Int64\n  (match o\n    ((some v)\n      (+ v 1))\n    ((none) 0))\n\nfn twice o: (Option Int64) -> Int64\n  (* 2 (pick o))\n"

fn breakAt text: String old: String new: String -> String
  (match (stringIndexOf text old)
    ((none) "")
    ((some i) (str (optionOr (stringSlice text 0 i) "") new (optionOr (stringSlice text (+ i (stringLength old)) (stringLength text)) ""))))

fn c name: String prog: String old: String new: String -> Case
  (Case :name name :intended prog :broken (breakAt prog old new))

; (:m :ref PARINFER-WRITE :do "two texts have the same tree when their tokens match with whitespace collapsed and none before a closer")
fn squash s: String -> String
  (let [(one (stringJoin (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit (stringReplace s "\n" " ") " ")) " "))]
    (stringReplace (stringReplace (stringReplace one " )" ")") " ]" "]") " }" "}"))

fn cases -> (List Case)
  (list
    (c "p1 over-closed fn body end" (p1) "(- z 1)))" "(- z 1))))")
    (c "p1 under-closed fn body end" (p1) "(- z 1)))" "(- z 1))")
    (c "p1 two closers short at body end" (p1) "(- z 1)))" "(- z 1)")
    (c "p1 over-closed if branch" (p1) "(+ z 1)\n" "(+ z 1))\n")
    (c "p1 under-closed let binding" (p1) "(y (+ x 1))" "(y (+ x 1)")
    (c "p1 binding vector closer missing" (p1) "(z (* y 2))]" "(z (* y 2))")
    (c "p1 extra paren before the vector closer" (p1) "(z (* y 2))]" "(z (* y 2)))]")
    (c "p1 over-closed last fn" (p1) "(h (h x))" "(h (h x)))")
    (c "p1 under-closed last fn at eof" (p1) "(h (h x))" "(h (h x)")
    (c "p2 over-closed match arm" (p2) "((none) 0)" "((none) 0))")
    (c "p2 under-closed match arm" (p2) "((none) 0)" "((none) 0")
    (c "p2 over-closed match end" (p2) "(+ v 1)))" "(+ v 1))))")
    (c "p2 under-closed match end" (p2) "(+ v 1)))" "(+ v 1))")
    (c "p3 over-closed cond arm" (p3) "((< n 0) \"negative\")" "((< n 0) \"negative\"))")
    (c "p3 under-closed cond arm" (p3) "((= n 0) \"zero\")" "((= n 0) \"zero\"")
    (c "p3 under-closed let in else before next fn" (p3) "\"small\"))))" "\"small\")))")
    (c "p3 over-closed let in else before next fn" (p3) "\"small\"))))" "\"small\")))))")
    (c "p3 wrong-kind closer in let binding" (p3) "[(big (> n 100))]" "[(big (> n 100)]")
    (c "p3 over-closed print in do" (p3) "(print (classify 5))" "(print (classify 5)))")
    (c "p3 under-closed do at eof" (p3) "    0)" "    0")
    (c "p4 over-closed str after multi-line string" (p4) "\" end\")" "\" end\"))")
    (c "p4 under-closed str after multi-line string" (p4) "\" end\")" "\" end\"")
    (c "p4 under-closed call after string fn" (p4) "(str (usage) (usage))" "(str (usage) (usage)")
    (c "p4 over-closed call after string fn" (p4) "(str (usage) (usage))" "(str (usage) (usage)))")
    (c "p5 over-closed body under paren comments" (p5) "(* y 2))" "(* y 2)))")
    (c "p5 under-closed body under paren comments" (p5) "(* y 2))" "(* y 2)")
    (c "p5 over-closed binding under a meta comment" (p5) "[(y (+ x 1))]" "[(y (+ x 1)))]")
    (c "p6 over-closed fold lambda" (p6) "(+ a x))" "(+ a x)))")
    (c "p6 under-closed fold lambda" (p6) "(+ a x))" "(+ a x)")
    (c "p6 over-closed fold end" (p6) "0 xs)" "0 xs))")
    (c "p6 under-closed lambda param vector" (p6) "[(a Int64) (x Int64)]" "[(a Int64) (x Int64)")
    (c "p7 over-closed asn row" (p7) "(:r :id a :v 1)" "(:r :id a :v 1))")
    (c "p7 under-closed asn rows" (p7) "(:r :id b :v 2))" "(:r :id b :v 2)")
    (c "p7 over-closed asn plan" (p7) ":end true)" ":end true))")
    (c "p8 over-closed match with a multi-line arm" (p8) "((none) 0))" "((none) 0)))")
    (c "p8 under-closed multi-line arm body" (p8) "(+ v 1))" "(+ v 1)")
    (c "p8 over-closed fn after a multi-line arm" (p8) "(* 2 (pick o))" "(* 2 (pick o)))"))

fn fileOf kase: Case -> String
  (if (stringStartsWith? kase.name "p7") "t.asn" "t.asl")

; (:m :ref PARINFER-WRITE :do "a closer missing in the middle of a line leaves no trace in indentation: inferred at the line end it yields a balanced tree the checker refuses, so the write falls back and is refused with the item named")
fn undecidable? kase: Case -> Bool
  (= kase.name "p6 under-closed lambda param vector")
