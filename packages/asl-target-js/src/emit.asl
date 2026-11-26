(module asl-target-js/emit
  :x [jsIdent jsString emitJsModule emitJsModuleFor supportedBuiltins]
  :i [(asl-ir/types :a ty) (asl-ir/blocks :a bl) (asl-target-js/runtime :a rt) (asl-target-js/foreign :a fj)])

fn jsIdent prefix: String name: String -> String
  (bl/mangle prefix "$" name)

fn jsString s: String -> String
  (bl/quoted s)

fn v name: String -> String
  (jsIdent "v_" name)

fn f name: String -> String
  (jsIdent "f_" name)

fn args xs: (List String) -> String
  (stringJoin (map v xs) ", ")

fn floatLiteral x: Float64 -> String
  (let [(s (stringFromFloat64 x))]
    (cond ((= s "inf") "Infinity") ((= s "-inf") "-Infinity") ((= s "nan") "NaN") (else s)))

fn constText c: ty/SsaConst -> String
  (match c
    ((ty/constInt n) (str (stringFromInt64 n) "n"))
    ((ty/constFloat x) (floatLiteral x))
    ((ty/constBool b) (if b "true" "false"))
    ((ty/constStr i) (str "$S[" (stringFromInt64 i) "]"))
    ((ty/constUnit) "$.UNIT")
    ((ty/constKeyword name) (str "$.kw(" (jsString name) ")"))
    ((ty/constSymbol name) (str "$.sym(" (jsString name) ")")))

fn infix op: String xs: (List String) -> String
  (str "(" (stringJoin (map v xs) (str " " op " ")) ")")

fn primText name: String xs: (List String) -> String
  (cond
    ((or (= name "eqInt") (or (= name "eqBool") (= name "eqFloat"))) (infix "===" xs))
    ((or (= name "neInt") (or (= name "neBool") (= name "neFloat"))) (infix "!==" xs))
    ((or (= name "ltInt") (= name "ltFloat")) (infix "<" xs))
    ((or (= name "leInt") (= name "leFloat")) (infix "<=" xs))
    ((or (= name "gtInt") (= name "gtFloat")) (infix ">" xs))
    ((or (= name "geInt") (= name "geFloat")) (infix ">=" xs))
    ((= name "andBool") (infix "&&" xs))
    ((= name "orBool") (infix "||" xs))
    ((= name "notBool") (str "(!" (args xs) ")"))
    ((= name "addFloat") (infix "+" xs))
    ((= name "subFloat") (infix "-" xs))
    ((= name "mulFloat") (infix "*" xs))
    ((= name "divFloat") (infix "/" xs))
    ((= name "negFloat") (str "(-" (args xs) ")"))
    ((= name "intToFloat") (str "Number(" (args xs) ")"))
    (else (str "$.prims." name "(" (args xs) ")")))

fn supportedBuiltins -> (List String)
  (rt/builtinNames)

fn closureText callee: String caps: (List String) -> String
  (if (listEmpty? caps) (f callee) (str "((...a) => " (f callee) "(" (args caps) ", ...a))"))

fn awaited yes: Bool text: String -> String
  (if yes (str "(await " text ")") text)

; (:m :ref NODE-GLUE :do "the twin of a closure-calling function is its async copy: same body, awaited calls, closure calls through $js.callAny")
fn twinName name: String -> String
  (str (f name) "$$a")

fn callText c: fj/Coloring mode: String callee: String xs: (List String) -> String
  (cond
    ((!= mode "async") (str (f callee) "(" (args xs) ")"))
    ((mapHas? c.async callee) (awaited true (str (f callee) "(" (args xs) ")")))
    ((mapHas? c.hofs callee) (awaited true (str (twinName callee) "(" (args xs) ")")))
    (else (str (f callee) "(" (args xs) ")")))

fn opText c: fj/Coloring mode: String op: ty/SsaOp -> (Result String String)
  (match op
    ((ty/opConst c) (ok (constText c)))
    ((ty/opCall callee xs) (ok (callText c mode callee xs)))
    ((ty/opBuiltin name xs) (if (listContains? (rt/entryNames) name) (ok (str "$.entries[" (jsString name) "](" (args xs) ")")) (err name)))
    ((ty/opEntry name xs) (if (listContains? (rt/entryNames) name) (ok (str "$.entries[" (jsString name) "](" (args xs) ")")) (err name)))
    ((ty/opCallClosure k xs) (ok (if (= mode "async") (awaited true (str "$js.callAny(" (v k) (if (listEmpty? xs) "" (str ", " (args xs))) ")")) (str "$.callClosure(" (v k) (if (listEmpty? xs) "" (str ", " (args xs))) ")"))))
    ((ty/opMakeClosure callee caps) (ok (if (mapHas? c.async callee) (str "$js.mark(" (closureText callee caps) ")") (closureText callee caps))))
    ((ty/opConstruct typeName variant fields) (ok (str "new $.Variant(" (jsString typeName) ", " (jsString variant) ", [" (args fields) "])")))
    ((ty/opRecord schemaName keys values) (ok (str "new $.Rec(" (jsString schemaName) ", [" (stringJoin (map jsString keys) ", ") "], [" (args values) "])")))
    ((ty/opField base field) (ok (str (v base) "[" (jsString field) "]")))
    ((ty/opVariantField base i) (ok (str (v base) ".fields[" (stringFromInt64 i) "]")))
    ((ty/opList items) (ok (str "$.list(" (args items) ")")))
    ((ty/opGlobal name) (err (str "global " name)))
    ((ty/opLoadGlobal name) (err (str "load-global " name)))
    ((ty/opBox x) (ok (v x)))
    ((ty/opUnbox x) (ok (v x)))
    ((ty/opPrim name xs) (ok (primText name xs))))

fn assignAll targets: (List String) values: (List String) -> String
  (if (listEmpty? targets)
    ""
    (let [(temps (map (fn [(t String)] -> String (str "t" (v t))) targets))]
      (str "const [" (stringJoin temps ", ") "] = [" (args values) "]; "
           (stringJoin (map (fn [(t String)] -> String (str (v t) " = t" (v t) "; ")) targets) ""))))

fn edgeText ctx: bl/BlockCtx e: ty/SsaEdge -> String
  (str "{ " (assignAll (optionOr (mapGet ctx.params0 e.target) []) e.args) "$b = " (bl/labelIndex ctx e.target) "; continue; }")

fn termText ctx: bl/BlockCtx t: ty/SsaTerm -> String
  (match t
    ((ty/termReturn x) (str "return " (v x) ";"))
    ((ty/termJump e) (edgeText ctx e))
    ((ty/termBranch c a b) (str "if (" (v c) ") " (edgeText ctx a) " else " (edgeText ctx b)))
    ((ty/termSwitch s typeName cases d)
      (str "switch (" (v s) ".name) { "
           (stringJoin (map (fn [(k ty/SsaCase)] -> String (str "case " (jsString k.variant) ": " (edgeText ctx k.edge) " ")) cases) "")
           "default: " (match d ((some e) (edgeText ctx e)) ((none) "$.unreachable();")) " }"))
    ((ty/termUnreachable) "$.unreachable();"))

fn instrLine c: fj/Coloring mode: String i: ty/SsaInstr -> (Result String String)
  (match (opText c mode i.op) ((ok text) (ok (str (v i.dest) " = " text "; "))) ((err e) (err e)))

fn blockText c: fj/Coloring mode: String ctx: bl/BlockCtx index: Int64 b: ty/SsaBlock -> (Result String (List String))
  (match (bl/tailCall ctx b)
    ((some xs)
      (match (bl/collect (map (fn [(i ty/SsaInstr)] -> (Result String String) (instrLine c mode i)) (optionOr (listSlice b.instrs 0 (- (listLength b.instrs) 1)) [])))
        ((err es) (err es))
        ((ok lines) (ok (str "case " (stringFromInt64 index) ": { " (stringJoin lines "") (assignAll ctx.params xs) "$b = 0; continue; }")))))
    ((none)
      (match (bl/collect (map (fn [(i ty/SsaInstr)] -> (Result String String) (instrLine c mode i)) b.instrs))
        ((err es) (err es))
        ((ok lines) (ok (str "case " (stringFromInt64 index) ": { " (stringJoin lines "") (termText ctx b.term) " }"))))))

fn functionText c: fj/Coloring mode: String fn0: ty/SsaFunction -> (Result String (List String))
  (let [(indexed (enumerate fn0.blocks))
        (ctx (bl/blockCtx fn0))
        (blocks (map (fn [(p (Pair Int64 ty/SsaBlock))] -> (Result String (List String)) (blockText c mode ctx (pairFirst p) (pairSecond p))) indexed))
        (bad (fold (fn [(acc (List String)) (r (Result String (List String)))] -> (List String) (match r ((err es) (listAppend acc es)) ((ok _) acc))) [] blocks))
        (vars (bl/locals fn0))]
    (if (not (listEmpty? bad))
      (err bad)
      (ok (str (if (= mode "async") "async function " "function ") (if (and (= mode "async") (not (mapHas? c.async fn0.name))) (twinName fn0.name) (f fn0.name)) "(" (args (listAppend (bl/paramNames fn0.captures) (bl/paramNames fn0.params))) ") {\n"
               (if (listEmpty? vars) "" (str "  let " (args vars) ";\n"))
               "  let $b = 0;\n  for (;;) switch ($b) {\n"
               (stringJoin (map (fn [(r (Result String (List String)))] -> String (match r ((ok s) (str "    " s "\n")) ((err _) ""))) blocks) "")
               "    default: $.unreachable();\n  }\n}\n"))))

fn exportsText m: ty/SsaModule -> String
  (let [(pairs (fold (fn [(acc (List String)) (fn0 ty/SsaFunction)] -> (List String)
                       (match (bl/exportName m.name fn0.name) ((some short) (cons (str (f fn0.name) " as " (jsString short)) acc)) ((none) acc)))
                     [] m.functions))]
    (str "export { " (stringJoin (listReverse pairs) ", ") " };\n"))

fn emitJsModule m: ty/SsaModule -> (Result String (List ty/IrDiag))
  (emitJsModuleFor m "")

fn stubFor stubs: (List fj/JsStub) name: String -> (Option fj/JsStub)
  (listFind (fn [(s fj/JsStub)] -> Bool (= s.name name)) stubs)

; (:m :ref VS-JS-EXTERN :do "projectDir is where relative JS modules live; empty leaves them relative to the emitted file")
fn emitJsModuleFor m: ty/SsaModule projectDir: String -> (Result String (List ty/IrDiag))
  (match (fj/stubsOf m)
    ((err es) (err (map (fn [(e String)] -> ty/IrDiag (ty/makeIrDiag "ERR_FOREIGN_SIG" e m.name)) es)))
    ((ok stubs) (let [(c (fj/coloring m stubs)) (bad (fj/callbackDiags m stubs c))]
                  (if (listEmpty? bad) (emitWith m projectDir stubs c)
                    (err (map (fn [(e String)] -> ty/IrDiag (ty/makeIrDiag "ERR_JS_ASYNC_CALLBACK" e m.name)) bad))))))

fn emitWith m: ty/SsaModule projectDir: String stubs: (List fj/JsStub) c: fj/Coloring -> (Result String (List ty/IrDiag))
  (let [(fns (map (fn [(fn0 ty/SsaFunction)] -> (Result String (List String)) (match (stubFor stubs fn0.name) ((some s) (ok (fj/stubText s))) ((none) (bodiesText c fn0)))) m.functions))
        (bad (fold (fn [(acc (List String)) (r (Result String (List String)))] -> (List String) (match r ((err es) (listAppend acc es)) ((ok _) acc))) [] fns))]
    (if (not (listEmpty? bad))
      (err (map (fn [(name String)] -> ty/IrDiag (ty/makeIrDiag "ERR_CAPABILITY_ABSENT" (str name " is absent on target js") m.name)) bad))
      (ok (str "// Generated by asl-target-js from " m.name ".\n"
               (fj/importsText projectDir stubs)
               (rt/runtimeText)
               (if (listEmpty? stubs) "" (fj/bridgeText))
               "const $S = [" (stringJoin (map jsString m.strings) ", ") "];\n"
               (stringJoin (map (fn [(r (Result String (List String)))] -> String (match r ((ok s) s) ((err _) ""))) fns) "")
               (exportsText m)
               (if (listEmpty? stubs) "" "export const jsBridge = $js;\n")
               "export const setOutput = $.setOutput;\nexport const AslTrap = $.AslTrap;\nexport const counts = $.counts;\nexport const asl = $.asl;\n"))))

fn bodiesText c: fj/Coloring fn0: ty/SsaFunction -> (Result String (List String))
  (if (mapHas? c.async fn0.name)
    (functionText c "async" fn0)
    (match (functionText c "sync" fn0)
      ((err es) (err es))
      ((ok plain) (if (mapHas? c.twins fn0.name)
                    (match (functionText c "async" fn0) ((ok twin) (ok (str plain twin))) ((err es) (err es)))
                    (ok plain)))))
