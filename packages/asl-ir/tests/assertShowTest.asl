(module asl-ir/tests/assertShowTest
  :x [runTests]
  :i [(asl-ir/types :a ty)
      (asl-ir/assertShow :a as)])

fn callExpr -> ty/IrExpr
  (ty/IrExpr :kind "call" :op "calculate" :left "" :right "" :args (list "x" "y") :ty (ty/makeIrType "i64" "raw" false) :wrap "wrap" :shiftMask false :divModFloor false :codeLabel "")

fn atomExpr name: Str -> ty/IrExpr
  (ty/IrExpr :kind "atom" :op "" :left name :right "" :args (list) :ty (ty/makeIrType "i64" "raw" false) :wrap "wrap" :shiftMask false :divModFloor false :codeLabel "")

fn testShowAssert -> Bool
  (do
    (assert (= (as/showAssert (callExpr)) "(assert (ir/call calculate [x y]))") "showAssert renders a call expression inside an assert form")
    (assert (= (as/showAssert (atomExpr "n")) "(assert n)") "showAssert renders an atom as its name")
    true)

fn testShowAsserts -> Bool
  (let [(text (as/showAsserts (list (atomExpr "a") (atomExpr "b"))))]
    (do
      (assert (= text "(assert a); (assert b)") "showAsserts joins rendered asserts in order")
      (refute (= text (as/showAsserts (list (atomExpr "a")))) "showAsserts of two differs from one")
      true))

fn runTests -> Bool
  (do
    (assert (testShowAssert) "testShowAssert")
    (assert (testShowAsserts) "testShowAsserts")
    true)
