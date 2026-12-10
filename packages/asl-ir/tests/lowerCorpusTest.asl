(module asl-ir/tests/lowerCorpusTest
  :x [startingTable remainingTable entryPath expectedModules runTests]
  :i [(asl-ir/types :a ty)
      (asl-ir/link :a lk)])

fn entryPath -> String
  "asl/packages/asl-compiler/src/compiler.asl"

fn startingTable -> (List (Pair String Int64))
  (list (pair "ERR_LOWER_UNSUPPORTED" 448) (pair "ERR_LOWER_ARITY" 139) (pair "ERR_LOWER_MISSING_FIELD" 11)
        (pair "ERR_LOWER_UNKNOWN_CONSTRUCTOR" 6) (pair "ERR_LOWER_UNKNOWN_SYMBOL" 2))

fn remainingTable -> (List (Pair String Int64))
  (list (pair "preludePairEnum" 86) (pair "predicateTry" 85) (pair "schemaFieldsOmitted" 14)
        (pair "fnTypedParams" 6) (pair "braceInString" 2))

fn firstQuoted text: String -> String
  (optionOr (listGet (stringSplit text "'") 1) "")

fn ! sourcesOf units: (List lk/LinkUnit) -> (Map String String)
  (fold (fn [(acc (Map String String)) (u lk/LinkUnit)] -> (Map String String) (match (fileReadString u.path) ((ok src) (mapSet acc u.path src)) ((err _) acc)))
        (mapEmpty) units)

fn distinctPathsOf units: (List lk/LinkUnit) -> (List String)
  (mapKeys (fold (fn [(acc (Map String Bool)) (u lk/LinkUnit)] -> (Map String Bool) (mapSet acc u.path true)) (mapEmpty) units))

fn locusPath locus: String -> String
  (let [(file (optionOr (listGet (stringSplit locus "@") 1) ""))
        (parts (stringSplit file ":"))]
    (stringJoin (optionOr (listSlice parts 0 (- (listLength parts) 2)) (list)) ":"))

fn blockerOf sources: (Map String String) d: ty/IrDiag -> String
  (let [(quoted (firstQuoted d.message))
        (src (optionOr (mapGet sources (locusPath d.locus)) ""))]
    (cond
      ((= d.code "ERR_LOWER_MISSING_FIELD") "schemaFieldsOmitted")
      ((and (= d.code "ERR_LOWER_UNSUPPORTED") (= quoted "pair")) "preludePairEnum")
      ((and (= d.code "ERR_LOWER_ARITY") (stringContains? d.message "'listAny?' takes 1 argument(s), got 2")) "fnTypedParams")
      ((and (= d.code "ERR_LOWER_UNKNOWN_SYMBOL") (= quoted "i64, i1")) "braceInString")
      ((and (= d.code "ERR_LOWER_UNKNOWN_SYMBOL") (stringContains? src (str quoted "?"))) "predicateTry")
      (else (str "lowerer " d.code " " d.locus ": " d.message))))

fn countOf blockers: (List String) key: String -> Int64
  (listLength (filter (fn [(b String)] -> Bool (= b key)) blockers))

fn expectedModules -> (List String)
  (list        "asl/packages/asl-checker/src/check.asl"        "asl/packages/asl-checker/src/constAssert.asl"        "asl/packages/asl-checker/src/foreign.asl"        "asl/packages/asl-checker/src/hints.asl"        "asl/packages/asl-checker/src/lowLevelSigs.asl"        "asl/packages/asl-checker/src/numKinds.asl"        "asl/packages/asl-checker/src/resolve.asl"        "asl/packages/asl-checker/src/tailPos.asl"        "asl/packages/asl-checker/src/types.asl"        "asl/packages/asl-checker/src/unify.asl"        "asl/packages/asl-codegen/src/c99Emit.asl"        "asl/packages/asl-codegen/src/c99Expr.asl"        "asl/packages/asl-codegen/src/c99Mangle.asl"        "asl/packages/asl-codegen/src/c99Type.asl"        "asl/packages/asl-compiler/src/compiler.asl"        "asl/packages/asl-ir/src/anf.asl"        "asl/packages/asl-ir/src/link.asl"        "asl/packages/asl-ir/src/lower.asl"        "asl/packages/asl-ir/src/types.asl"        "asl/packages/asl-ir/src/verify.asl"        "asl/packages/asl-parser/src/ast.asl"        "asl/packages/asl-parser/src/fnHeader.asl"        "asl/packages/asl-parser/src/indentLexer.asl"        "asl/packages/asl-parser/src/indentParser.asl"        "asl/packages/asl-parser/src/lexer.asl"        "asl/packages/asl-parser/src/reader.asl"        "asl/packages/asl-syntax/src/core/tree.asl"        "asl/packages/asl-target-llvm/src/allocProfile.asl"        "asl/packages/asl-target-llvm/src/arrayRoute.asl"        "asl/packages/asl-target-llvm/src/arrays.asl"        "asl/packages/asl-target-llvm/src/closureSpec.asl"        "asl/packages/asl-target-llvm/src/cpuProfile.asl"        "asl/packages/asl-target-llvm/src/emit.asl"        "asl/packages/asl-target-llvm/src/ffiRoute.asl"        "asl/packages/asl-target-llvm/src/ffiRt.asl"        "asl/packages/asl-target-llvm/src/gcAsl.asl"        "asl/packages/asl-target-llvm/src/gcRoute.asl"        "asl/packages/asl-target-llvm/src/hashRt.asl"        "asl/packages/asl-target-llvm/src/libc.asl"        "asl/packages/asl-target-llvm/src/listFusion.asl"        "asl/packages/asl-target-llvm/src/loopGuard.asl"        "asl/packages/asl-target-llvm/src/lowLevelRoute.asl"        "asl/packages/asl-target-llvm/src/main.asl"        "asl/packages/asl-target-llvm/src/parallel.asl"        "asl/packages/asl-target-llvm/src/parRoute.asl"        "asl/packages/asl-target-llvm/src/rc.asl"        "asl/packages/asl-target-llvm/src/rcDropSpec.asl"        "asl/packages/asl-target-llvm/src/rcPieces.asl"        "asl/packages/asl-target-llvm/src/recordScalar.asl"        "asl/packages/asl-target-llvm/src/regionInfer.asl"        "asl/packages/asl-target-llvm/src/rtError.asl"        "asl/packages/asl-target-llvm/src/rtFormat.asl"        "asl/packages/asl-target-llvm/src/rtObject.asl"        "asl/packages/asl-target-llvm/src/rtOps.asl"        "asl/packages/asl-target-llvm/src/rtValue.asl"        "asl/packages/asl-target-llvm/src/ssa.asl"        "asl/packages/asl-target-llvm/src/ssaOpt.asl"        "asl/packages/asl-target-llvm/src/strRt.asl"        "asl/packages/asl-target-llvm/src/sys.asl"        "asl/packages/asl-target-llvm/src/sysNet.asl"        "asl/packages/asl-target-llvm/src/sysProc.asl"        "asl/packages/asl-target-llvm/src/sysRoute.asl"        "asl/packages/asl-target-llvm/src/target.asl"        "asl/packages/asl-target-llvm/src/treapRt.asl"        "asl/packages/asl-target-llvm/src/types.asl"        "asl/packages/asl-target-llvm/src/wasmAlloc.asl"        "asl/packages/asl-target-llvm/src/wasmFormat.asl"        "asl/packages/asl-target-llvm/src/wasmRuntime.asl"        "asl/packages/asl-target-llvm/src/winSys.asl"        "asl/packages/asl-target-llvm/src/winSysIr.asl")

fn hasModule? paths: (List String) rel: String -> Bool
  (listAny? (fn [(p String)] -> Bool (or (= p rel) (stringEndsWith? p (str "/" rel)))) paths)

fn isExpected? p: String -> Bool
  (listAny? (fn [(m String)] -> Bool (or (= p m) (stringEndsWith? p (str "/" m)))) (expectedModules))

fn namesOf xs: (List String) -> String
  (stringJoin xs " ")

fn ! testCorpus -> Bool
  (let [(res (lk/linkEntry! (entryPath)))
        (units (optionOr (resultToOption (lk/loadClosure! (entryPath))) (list)))
        (prelude (optionOr (resultToOption (lk/loadClosure! (lk/preludePath))) (list)))
        (sources (sourcesOf (listAppend units prelude)))
        (diags (match res ((ok _) (list)) ((err ds) ds)))
        (blockers (map (fn [(d ty/IrDiag)] -> String (blockerOf sources d)) diags))
        (known (map (fn [(p (Pair String Int64))] -> String (pairFirst p)) (remainingTable)))
        (unknown (filter (fn [(b String)] -> Bool (not (listContains? known b))) blockers))
        (starting (fold (fn [(acc Int64) (p (Pair String Int64))] -> Int64 (+ acc (pairSecond p))) 0 (startingTable)))
        (ratchet (fold (fn [(acc Int64) (p (Pair String Int64))] -> Int64 (+ acc (pairSecond p))) 0 (remainingTable)))]
    (do
      (assert (listEmpty? (filter (fn [(p String)] -> Bool (not (isExpected? p))) (map (fn [(u lk/LinkUnit)] -> String u.path) units))) (str "a module joined the compiler closure and is not in expectedModules (add it there with its reason): " (namesOf (filter (fn [(p String)] -> Bool (not (isExpected? p))) (map (fn [(u lk/LinkUnit)] -> String u.path) units)))))
      (assert (listEmpty? (filter (fn [(m String)] -> Bool (not (hasModule? (map (fn [(u lk/LinkUnit)] -> String u.path) units) m))) (expectedModules))) (str "an expected module left the compiler closure: " (namesOf (filter (fn [(m String)] -> Bool (not (hasModule? (map (fn [(u lk/LinkUnit)] -> String u.path) units) m))) (expectedModules)))))
      (assert (= (listLength (mapKeys sources)) (listLength (distinctPathsOf (listAppend units prelude))))
              (str "every closure and prelude source is readable, got " (listLength (mapKeys sources)) " of " (listLength (distinctPathsOf (listAppend units prelude)))))
      (assert (listEmpty? unknown) (str "every remaining diagnostic has a blocker outside the lowerer: " (stringJoin unknown "\n")))
      (assert (fold (fn [(acc Bool) (p (Pair String Int64))] -> Bool (and acc (<= (countOf blockers (pairFirst p)) (pairSecond p)))) true (remainingTable))
              (str "no blocker grows past its ratchet: " (stringJoin (map (fn [(p (Pair String Int64))] -> String (str (pairFirst p) " " (countOf blockers (pairFirst p)) "/" (pairSecond p))) (remainingTable)) ", ")))
      (assert (<= (listLength diags) ratchet) (str "at most " ratchet " diagnostics remain, got " (listLength diags)))
      (assert (< ratchet starting) (str "the ratchet " ratchet " is below the starting " starting))
      true))

fn ! runTests -> Bool
  (do (assert (testCorpus) "testCorpus")
      true)
