(module asl-ir/assertShow
  :x [showAssert showAsserts]
  :i [(asl-ir/types :a ty)
      (asl-ir/printer :a prn)])

fn showAssert e: ty/IrExpr -> Str
  (str "(assert " (prn/printExpr e) ")")

fn showAsserts es: (List ty/IrExpr) -> Str
  (stringJoin (map showAssert es) "; ")
