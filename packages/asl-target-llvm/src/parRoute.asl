(module asl-target-llvm/parRoute
  :x [parCalls routes? routeModule routeHost! routeHostLinked! routeTargetLinked! routedNames? finishText helperDefinitions]
  :i [(asl-ir/types :a ty)
      (asl-ir/verify :a vfy)
      (asl-target-llvm/libc :a libc)
      (asl-target-llvm/parallel :a par)
      (asl-target-llvm/sysRoute :a rt)])

fn routedNames -> (List String)
  (list "parMap" "parFold")

fn parCalls m: ty/SsaModule -> (List (Pair String Int64))
  (fold (fn [(acc (List (Pair String Int64))) (f ty/SsaFunction)] -> (List (Pair String Int64))
          (fold (fn [(acc2 (List (Pair String Int64))) (b ty/SsaBlock)] -> (List (Pair String Int64))
                  (fold (fn [(acc3 (List (Pair String Int64))) (i ty/SsaInstr)] -> (List (Pair String Int64))
                          (match i.op
                            ((ty/opBuiltin n args)
                              (let [(p (pair n (listLength args)))]
                                (if (and (listContains? (routedNames) n) (not (listContains? acc3 p))) (listAppend acc3 (list p)) acc3)))
                            (_ acc3)))
                        acc2 b.instrs))
                acc f.blocks))
        (list) m.functions)

fn routes? m: ty/SsaModule -> Bool
  (not (listEmpty? (parCalls m)))

fn rewriteOp op: ty/SsaOp -> ty/SsaOp
  (match op
    ((ty/opBuiltin n args) (if (listContains? (routedNames) n) (ty/opCall (par/wrapperName n (listLength args)) args) op))
    (_ op))

fn rewriteFunction f: ty/SsaFunction -> ty/SsaFunction
  (ty/ssaFunction f.name f.captures f.params f.retTy
    (map (fn [(b ty/SsaBlock)] -> ty/SsaBlock
           (ty/ssaBlock b.label b.params
             (map (fn [(i ty/SsaInstr)] -> ty/SsaInstr (ty/ssaInstr i.dest i.ty (rewriteOp i.op))) b.instrs)
             b.term))
         f.blocks))

fn diag code: String message: String locus: String -> ty/IrDiag
  (ty/makeIrDiag code message locus)

fn poolWith strings: (List String) wanted: (List String) -> (Pair (List String) (Map String Int64))
  (fold (fn [(acc (Pair (List String) (Map String Int64))) (s String)] -> (Pair (List String) (Map String Int64))
          (let [(have (pairFirst acc))]
            (match (listIndexOf have s)
              ((some i) (pair have (mapSet (pairSecond acc) s i)))
              ((none) (pair (listAppend have (list s)) (mapSet (pairSecond acc) s (listLength have)))))))
        (pair strings (mapEmpty)) wanted)

fn mergeExterns own: (List ty/SsaExtern) added: (List ty/SsaExtern) locus: String -> (Result (List ty/SsaExtern) (List ty/IrDiag))
  (let [(clashes (filter (fn [(e ty/SsaExtern)] -> Bool (listAny? (fn [(o ty/SsaExtern)] -> Bool (and (= o.name e.name) (not (rt/sameSignature? o e)))) own)) added))
        (fresh (filter (fn [(e ty/SsaExtern)] -> Bool (not (listAny? (fn [(o ty/SsaExtern)] -> Bool (= o.name e.name)) own))) added))]
    (if (listEmpty? clashes)
      (ok (listAppend (map (fn [(o ty/SsaExtern)] -> ty/SsaExtern (rt/nativeIfAny o added)) own) fresh))
      (err (map (fn [(e ty/SsaExtern)] -> ty/IrDiag (diag "ERR_LLVM_PARROUTE_EXTERN" (str "extern '" e.name "' is declared with another signature than asl-target-llvm/parallel needs") locus)) clashes))))

fn routeVerified facts: libc/TripleFacts m: ty/SsaModule calls: (List (Pair String Int64)) -> (Result rt/Routed (List ty/IrDiag))
  (let [(pooled (poolWith m.strings (par/parStrings)))]
    (match (par/parFunctions facts (pairSecond pooled) calls)
      ((err e) (err (list (diag "ERR_LLVM_PARROUTE_FACTS" e m.name))))
      ((ok added)
        (let [(names (map (fn [(f ty/SsaFunction)] -> String f.name) added))
              (clashes (filter (fn [(f ty/SsaFunction)] -> Bool (listContains? names f.name)) m.functions))]
          (if (not (listEmpty? clashes))
            (err (map (fn [(f ty/SsaFunction)] -> ty/IrDiag (diag "ERR_LLVM_PARROUTE_NAME" (str "module function '" f.name "' has the name of a routed parallel function") f.name)) clashes))
            (match (mergeExterns m.externs (par/parExterns facts) m.name)
              ((err ds) (err ds))
              ((ok externs)
                (ok (rt/Routed :result (ty/ssaModule m.name (pairFirst pooled) m.types m.records externs (listAppend m.globals (par/parGlobals))
                                         (listAppend (map rewriteFunction m.functions) added))
                               :internal names)))))))))

fn routeModule facts: libc/TripleFacts m: ty/SsaModule -> (Result rt/Routed (List ty/IrDiag))
  (routeModuleAs facts m true)

; (:m :ref PERF-VERIFY-ONCE :do "check false skips the input verify: the native entry routes a linked module, which the link verified, and the emit verifies the routed, RC-rewritten module again")
fn routeModuleAs facts: libc/TripleFacts m: ty/SsaModule check: Bool -> (Result rt/Routed (List ty/IrDiag))
  (let [(calls (parCalls m))]
    (if (listEmpty? calls)
      (ok (rt/Routed :result m :internal (list)))
      (match (if check (vfy/verifySsa m) (ok ()))
        ((err ds) (err ds))
        ((ok _) (routeVerified facts m calls)))))

fn ! routeHost! m: ty/SsaModule -> (Result rt/Routed (List ty/IrDiag))
  (routeTargetAs! m true "")

fn ! routeHostLinked! m: ty/SsaModule -> (Result rt/Routed (List ty/IrDiag))
  (routeTargetAs! m false "")

fn ! routeTargetLinked! m: ty/SsaModule target: String -> (Result rt/Routed (List ty/IrDiag))
  (routeTargetAs! m false target)

fn ! routeTargetAs! m: ty/SsaModule check: Bool target: String -> (Result rt/Routed (List ty/IrDiag))
  (if (routes? m)
    (match (rt/targetFacts! target)
      ((err e) (err (list (diag "ERR_LLVM_PARROUTE_HOST" e m.name))))
      ((ok found) (match found
                    ((none) (ok (rt/Routed :result m :internal (list))))
                    ((some facts) (routeModuleAs facts m check)))))
    (ok (rt/Routed :result m :internal (list))))

fn helperDefinitions -> (List (Pair String String))
  (list (pair "declare ptr @aslParWord0(%Val)"
              "define internal ptr @aslParWord0(%Val %v) {\n  %w = extractvalue %Val %v, 0\n  %p = inttoptr i64 %w to ptr\n  ret ptr %p\n}")
        (pair "declare ptr @aslParWord1(%Val)"
              "define internal ptr @aslParWord1(%Val %v) {\n  %w = extractvalue %Val %v, 1\n  %p = inttoptr i64 %w to ptr\n  ret ptr %p\n}")
        (pair "declare %Val @aslParMakeVal(ptr, ptr)"
              "define internal %Val @aslParMakeVal(ptr %a, ptr %b) {\n  %x = ptrtoint ptr %a to i64\n  %y = ptrtoint ptr %b to i64\n  %v0 = insertvalue %Val undef, i64 %x, 0\n  %v1 = insertvalue %Val %v0, i64 %y, 1\n  ret %Val %v1\n}")
        (pair "declare ptr @aslParAlloc(i32, i64)"
              "define internal ptr @aslParAlloc(i32 %t, i64 %n) {\n  %o = call ptr @asl_alloc(i32 %t, i64 %n)\n  ret ptr %o\n}")
        (pair "declare ptr @aslParErrorMsg()"
              "define internal ptr @aslParErrorMsg() {\n  %text = call ptr @aslErrorText()\n  ret ptr %text\n}")
        (pair "declare i32 @setjmp(ptr)" "declare i32 @setjmp(ptr) returns_twice"))

fn allocDecl -> String
  "declare ptr @asl_alloc(i32, i64)"

; (:m :ref FINISHTEXT-ONEPASS :do "one split on the declare anchor (thousands of pieces) replaces the split into millions of lines, the per-helper filters and the rejoin")
fn pieceLine piece: String -> String
  (str "declare " (match (stringIndexOf piece "\n") ((some i) (optionOr (stringSlice piece 0 i) piece)) ((none) piece)))

fn pieceTail piece: String -> String
  (match (stringIndexOf piece "\n") ((some i) (optionOr (stringSlice piece i (stringLength piece)) "")) ((none) ""))

fn lineExists text: String line: String -> Bool
  (or (stringContains? text (str "\n" line "\n")) (= text line) (stringStartsWith? text (str line "\n")) (stringEndsWith? text (str "\n" line)))

fn declaredOnce lines: (List String) helpers: (List (Pair String String)) -> (List String)
  (map (fn [(d (Pair String String))] -> String (pairFirst d))
       (filter (fn [(d (Pair String String))] -> Bool (!= (listLength (filter (fn [(l String)] -> Bool (= l (pairFirst d))) lines)) 1)) helpers))

fn bodyOf line: String helpers: (List (Pair String String)) -> (Option String)
  (fold (fn [(acc (Option String)) (d (Pair String String))] -> (Option String) (if (= line (pairFirst d)) (some (pairSecond d)) acc)) (none) helpers)

fn spliceDeclares pieces: (List String) lines: (List String) helpers: (List (Pair String String)) -> String
  (stringJoin (listAppend (list (optionOr (listHead pieces) ""))
                          (listFlatMap (fn [(p String)] -> (List String)
                                     (match (bodyOf (pieceLine p) helpers)
                                       ((some body) (list "\n" body (pieceTail p)))
                                       ((none) (list "\ndeclare " p))))
                                   (listDrop pieces 1)))
              "")

fn finishDeclares text: String helpers: (List (Pair String String)) extras: (List String) check: (Fn String -> Bool) -> (Result String String)
  (let [(lead (stringStartsWith? text "declare "))
        (pieces (stringSplit (if lead (str "\n" text) text) "\ndeclare "))
        (lines (map pieceLine (listDrop pieces 1)))
        (missing (declaredOnce lines helpers))]
    (cond
      ((not (listEmpty? missing))
        (err (str "the emitted text does not declare exactly once: " (stringJoin missing "; "))))
      ((not (check text))
        (err "the emitted text does not define rterr.raise, which aslArrRaise calls"))
      (else
        (let [(spliced (spliceDeclares pieces lines helpers))
              (out (if lead (optionOr (stringSlice spliced 1 (stringLength spliced)) spliced) spliced))]
          (ok (fold (fn [(acc String) (d String)] -> String (if (listContains? lines d) acc (str acc "\n" d))) out extras))))))

fn helperDefinitionsFor text: String -> (List (Pair String String))
  (if (or (stringContains? text "\ndeclare i32 @_setjmp(ptr, ptr)") (stringStartsWith? text "declare i32 @_setjmp(ptr, ptr)"))
    (map (fn [(d (Pair String String))] -> (Pair String String)
           (if (= (pairFirst d) "declare i32 @setjmp(ptr)")
             (pair "declare i32 @_setjmp(ptr, ptr)" "declare i32 @_setjmp(ptr, ptr) returns_twice")
             d))
         (helperDefinitions))
    (helperDefinitions))

fn finishLines text: String -> (Result String String)
  (finishDeclares text (helperDefinitionsFor text) (list (allocDecl)) (fn [(t String)] -> Bool true))

fn routedNames? internal: (List String) -> Bool
  (listAny? (fn [(n String)] -> Bool (stringStartsWith? n "asl-target-llvm/parallel.")) internal)

fn finishText routed: Bool res: (Result String (List ty/IrDiag)) -> (Result String (List ty/IrDiag))
  (match res
    ((err ds) (err ds))
    ((ok text)
      (if (not routed)
        (ok text)
        (match (finishLines text)
          ((err e) (err (list (diag "ERR_LLVM_PARROUTE_TEXT" e "asl-target-llvm/parRoute"))))
          ((ok out) (ok out))))))
