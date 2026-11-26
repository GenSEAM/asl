(module asl-target-llvm/rcDropSpec
  :x [dropSpec finishText flatName flatKinds flatDrop? arenaUsed? kindOf factsOf]
  :i [(asl-ir/types :a ty)
      (asl-target-llvm/rc :a rc)])

; (:m :ref PERCEUS-DROPSPEC :do "a post-rcModule SSA pass: a drop of a local cell whose operands are all non-heap becomes aslRcDropFlat_<kind>, which is the generic drop with its freeOne call replaced by a direct recycle, so the cell skips the type switch and the kid loop; a dup or drop of a name that is statically an immediate goes away; modules that open an arena are left as rcModule made them")
schema Facts
  types: (Map String ty/SsaTy)
  defs: (Map String ty/SsaOp)
  feeds: (Map String (List String))

fn flatKinds -> (List String)
  (list "cons" "rec" "ctor" "clo")

fn flatName kind: String -> String
  (str (rc/dropName) "Flat_" kind)

fn flatDrop? callee: String -> Bool
  (stringStartsWith? callee (str (rc/dropName) "Flat_"))

; (:m :ref PERCEUS-DROPSPEC :do "the region entries are found through rc's own call text, so the pass sees the same arena modules the runtime does")
fn arenaCallee -> String
  (stringReplace (stringReplace (stringReplace (rc/arenaCallText) "call tailcc %Val @" "") "(" "") "$2E" ".")

fn arenaUsed? m: ty/SsaModule -> Bool
  (let [(entry (arenaCallee))]
    (listAny? (fn [(f ty/SsaFunction)] -> Bool
                (listAny? (fn [(b ty/SsaBlock)] -> Bool
                            (listAny? (fn [(i ty/SsaInstr)] -> Bool
                                        (match i.op ((ty/opCall c _) (stringStartsWith? c entry)) (_ false)))
                                      b.instrs))
                          f.blocks))
              m.functions))

fn blocksOf f: ty/SsaFunction -> (Map String ty/SsaBlock)
  (fold (fn [(m (Map String ty/SsaBlock)) (b ty/SsaBlock)] -> (Map String ty/SsaBlock) (mapSet m b.label b)) (mapEmpty) f.blocks)

fn addType m: (Map String ty/SsaTy) p: ty/SsaParam -> (Map String ty/SsaTy)
  (mapSet m p.name p.ty)

; (:m :ref PERCEUS-DROPSPEC :do "a block parameter is fed by the argument of every edge into its block; its kind is what all feeds agree on")
fn edgeFeeds blocks: (Map String ty/SsaBlock) b: ty/SsaBlock acc: (Map String (List String)) -> (Map String (List String))
  (fold (fn [(m (Map String (List String))) (e ty/SsaEdge)] -> (Map String (List String))
          (match (mapGet blocks e.target)
            ((none) m)
            ((some t) (fold (fn [(m2 (Map String (List String))) (i Int64)] -> (Map String (List String))
                              (match (listGet t.params i)
                                ((none) m2)
                                ((some p) (mapSet m2 p.name (cons (optionOr (listGet e.args i) "") (optionOr (mapGet m2 p.name) (list)))))))
                            m (range 0 (listLength t.params))))))
        acc (ty/termEdges b.term))

fn factsOf f: ty/SsaFunction -> Facts
  (let [(blocks (blocksOf f))
        (t0 (fold addType (mapEmpty) (listAppend f.params f.captures)))
        (types (fold (fn [(m (Map String ty/SsaTy)) (b ty/SsaBlock)] -> (Map String ty/SsaTy)
                       (fold (fn [(m2 (Map String ty/SsaTy)) (i ty/SsaInstr)] -> (Map String ty/SsaTy) (mapSet m2 i.dest i.ty))
                             (fold addType m b.params) b.instrs))
                     t0 f.blocks))
        (defs (fold (fn [(m (Map String ty/SsaOp)) (b ty/SsaBlock)] -> (Map String ty/SsaOp)
                      (fold (fn [(m2 (Map String ty/SsaOp)) (i ty/SsaInstr)] -> (Map String ty/SsaOp) (mapSet m2 i.dest i.op)) m b.instrs))
                    (mapEmpty) f.blocks))
        (feeds (fold (fn [(m (Map String (List String))) (b ty/SsaBlock)] -> (Map String (List String)) (edgeFeeds blocks b m)) (mapEmpty) f.blocks))]
    (Facts :types types :defs defs :feeds feeds))

fn rawName? fx: Facts name: String -> Bool
  (match (mapGet fx.types name)
    ((some t) (and (ty/ssaIsRaw? t) (not (ty/ssaIsRec? t))))
    ((none) false))

; (:m :ref PERCEUS-DROPSPEC :do "any is the neutral kind of a block parameter already being resolved on this query, so a loop-carried cell that is rebuilt flat on every turn resolves to its kind")
fn merge a: String b: String -> String
  (cond
    ((= a "any") b)
    ((= b "any") a)
    ((= a b) a)
    (else ""))

fn allImm fx: Facts names: (List String) seen: (Map String Bool) depth: Int64 -> Bool
  (listAll? (fn [(n String)] -> Bool (= (kindResolve fx n seen depth) "imm")) names)

fn opKind fx: Facts op: ty/SsaOp seen: (Map String Bool) depth: Int64 -> String
  (match op
    ((ty/opBox _) "imm")
    ((ty/opConst c) (match c
                      ((ty/constInt _) "imm")
                      ((ty/constFloat _) "imm")
                      ((ty/constBool _) "imm")
                      ((ty/constUnit) "imm")
                      (_ "")))
    ((ty/opList items) (if (listEmpty? items) "imm" ""))
    ((ty/opBuiltin n args) (if (and (= n "cons") (and (= (listLength args) 2) (allImm fx args seen depth))) "cons" ""))
    ((ty/opConstruct _ _ fields) (if (and (not (listEmpty? fields)) (allImm fx fields seen depth)) "ctor" ""))
    ((ty/opRecord _ _ values) (if (and (not (listEmpty? values)) (allImm fx values seen depth)) "rec" ""))
    ((ty/opMakeClosure _ caps) (if (and (not (listEmpty? caps)) (allImm fx caps seen depth)) "clo" ""))
    (_ ""))

fn kindResolve fx: Facts name: String seen: (Map String Bool) depth: Int64 -> String
  (cond
    ((> depth 12) "")
    ((rawName? fx name) "imm")
    ((mapHas? fx.feeds name)
      (if (mapHas? seen name)
        "any"
        (let [(s (mapSet seen name true))]
          (fold (fn [(acc String) (a String)] -> String (if (= acc "") "" (merge acc (kindResolve fx a s (+ depth 1)))))
                "any" (optionOr (mapGet fx.feeds name) (list))))))
    (else (match (mapGet fx.defs name)
            ((none) "")
            ((some op) (opKind fx op seen (+ depth 1))))))

; (:m :ref PERCEUS-DROPSPEC :do "imm: no heap object, so a dup or drop is a no-op; cons rec ctor clo: a cell this function built whose operands are all immediates, so its count is the only thing a drop has to look at; empty: anything else")
fn kindOf fx: Facts name: String -> String
  (let [(k (kindResolve fx name (mapEmpty) 0))]
    (if (= k "any") "" k))

fn termUses t: ty/SsaTerm -> (List String)
  (match t
    ((ty/termReturn v) (list v))
    ((ty/termBranch c _ _) (list c))
    ((ty/termSwitch s _ _ _) (list s))
    (_ (list)))

fn usedNames f: ty/SsaFunction -> (Map String Bool)
  (fold (fn [(m (Map String Bool)) (b ty/SsaBlock)] -> (Map String Bool)
          (let [(ns (listAppend (listFlatMap (fn [(i ty/SsaInstr)] -> (List String) (ty/opOperands i.op)) b.instrs)
                                (listAppend (termUses b.term)
                                            (listFlatMap (fn [(e ty/SsaEdge)] -> (List String) e.args) (ty/termEdges b.term)))))]
            (fold (fn [(m2 (Map String Bool)) (n String)] -> (Map String Bool) (mapSet m2 n true)) m ns)))
        (mapEmpty) f.blocks)

fn rewriteInstr fx: Facts used: (Map String Bool) i: ty/SsaInstr -> (List ty/SsaInstr)
  (match i.op
    ((ty/opCall c args)
      (if (and (or (= c (rc/dropName)) (= c (rc/dupName))) (= (listLength args) 1))
        (let [(k (kindOf fx (optionOr (listHead args) "")))]
          (cond
            ((= k "imm") (if (mapHas? used i.dest) (list (ty/ssaInstr i.dest i.ty (ty/opConst (ty/constInt 0)))) (list)))
            ((and (= c (rc/dropName)) (listContains? (flatKinds) k)) (list (ty/ssaInstr i.dest i.ty (ty/opCall (flatName k) args))))
            (else (list i))))
        (list i)))
    (_ (list i)))

fn specFunction f: ty/SsaFunction -> ty/SsaFunction
  (let [(fx (factsOf f))
        (used (usedNames f))]
    (ty/ssaFunction f.name f.captures f.params f.retTy
      (map (fn [(b ty/SsaBlock)] -> ty/SsaBlock
             (ty/ssaBlock b.label b.params (listFlatMap (fn [(i ty/SsaInstr)] -> (List ty/SsaInstr) (rewriteInstr fx used i)) b.instrs) b.term))
           f.blocks)))

fn flatCalls f: ty/SsaFunction -> (List String)
  (listFlatMap (fn [(b ty/SsaBlock)] -> (List String)
                 (listFlatMap (fn [(i ty/SsaInstr)] -> (List String) (match i.op ((ty/opCall c _) (if (flatDrop? c) (list c) (list))) (_ (list)))) b.instrs))
               f.blocks)

fn dropSpec m: ty/SsaModule -> ty/SsaModule
  (if (arenaUsed? m)
    m
    (let [(fns (map specFunction m.functions))
          (called (fold (fn [(acc (Map String Bool)) (f ty/SsaFunction)] -> (Map String Bool)
                          (fold (fn [(a (Map String Bool)) (c String)] -> (Map String Bool) (mapSet a c true)) acc (flatCalls f)))
                        (mapEmpty) fns))
          (have (fold (fn [(acc (Map String Bool)) (e ty/SsaExtern)] -> (Map String Bool) (mapSet acc e.name true)) (mapEmpty) m.externs))
          (fresh (filter (fn [(k String)] -> Bool (and (mapHas? called (flatName k)) (not (mapHas? have (flatName k))))) (flatKinds)))]
      (ty/ssaModule m.name m.strings m.types m.records
        (listAppend m.externs (map (fn [(k String)] -> ty/SsaExtern (ty/ssaExternTyped (flatName k) (list (ty/tyVal)) (ty/tyI64))) fresh))
        m.globals fns)))

fn dropHead -> String
  (str "define internal tailcc i64 @" (rc/dropName) "(%Val %v) alwaysinline {")

; (:m :ref PERCEUS-DROPSPEC :do "the helper is the finished generic drop with its name changed and its free arm calling recycle on the header it already loaded, so the stats the generic drop bumps under asan and the freed counter recycle bumps stay the same")
fn flatDef generic: String kind: String -> (Option String)
  (let [(freeOne "  call void @aslRc.freeOne(ptr %o)")]
    (if (stringContains? generic freeOne)
      (some (stringReplace (stringReplace generic (str "@" (rc/dropName) "(") (str "@" (flatName kind) "(")) freeOne "  call void @aslRc.recycle(ptr %o, i64 %h)"))
      (none)))

fn dropDef text: String -> (Option String)
  (match (stringIndexOf text (dropHead))
    ((none) (none))
    ((some at) (let [(rest (optionOr (stringSlice text at (stringLength text)) ""))]
                 (match (stringIndexOf rest "\n}")
                   ((none) (none))
                   ((some e) (some (optionOr (stringSlice rest 0 (+ e 2)) "")))))))

; (:m :ref PERCEUS-DROPSPEC :do "run after rcFinishTextCounted: the declarations the externs produced give way to a definition of each helper the module calls")
fn finishText text: String -> (Result String String)
  (let [(used (filter (fn [(k String)] -> Bool (stringContains? text (str "@" (flatName k) "("))) (flatKinds)))]
    (if (listEmpty? used)
      (ok text)
      (match (dropDef text)
        ((none) (err "rcDropSpec: the generic aslRcDrop definition is missing from the finished module"))
        ((some generic)
          (let [(defs (map (fn [(k String)] -> (Option String) (flatDef generic k)) used))]
            (if (listAny? (fn [(d (Option String))] -> Bool (not (some? d))) defs)
              (err "rcDropSpec: the generic aslRcDrop no longer frees through aslRc.freeOne")
              (ok (str (fold (fn [(t String) (k String)] -> String (stringReplace t (str "declare tailcc i64 @" (flatName k) "(%Val)\n") "")) text used)
                       "\n" (stringJoin (map (fn [(d (Option String))] -> String (optionOr d "")) defs) "\n") "\n"))))))))
