(module asl-target-llvm/tests/externAbiTest
  :x [runTests]
  :i [(asl-ir/types :a ty)
      (asl-target-llvm :a llvm)])

fn flushModule ext: ty/SsaExtern -> ty/SsaModule
  (ty/ssaModule "fixture" (list) (list) (list) (list ext) (list)
    (list (ty/ssaFunction "run" (list) (list) (ty/tyI64)
            (list (ty/ssaBlock "entry" (list) (list (ty/ssaInstr "n" (ty/tyI64) (ty/opCall ext.name (list)))) (ty/termReturn "n"))))))

fn codesOf r: (Result String (List ty/IrDiag)) -> (List String)
  (match r ((ok _) (list)) ((err ds) (map (fn [(d ty/IrDiag)] -> String d.code) ds)))

fn messagesOf r: (Result String (List ty/IrDiag)) -> String
  (match r ((ok _) "") ((err ds) (stringJoin (map (fn [(d ty/IrDiag)] -> String d.message) ds) "; ")))

; (:m :ref EXTERN-ABI-CHECK :do "aslOutFlush is a C function the runtime defines (a host piece); declared as a typed ASL extern it was called with tailcc, and LLVM turned each call into a trap (the CLI self-probe died with SIGTRAP); emit now refuses that module with a named error, and the native declaration and an ordinary typed extern still emit")
fn ! testHostDefined -> Bool
  (let [(typed (llvm/emitLlvmModule (flushModule (ty/ssaExternTyped "aslOutFlush" (list) (ty/tyI64)))))
        (spawnLog (llvm/emitLlvmModule (flushModule (ty/ssaExternTyped "aslLogSpawn" (list) (ty/tyI64)))))
        (native (llvm/emitLlvmModule (flushModule (ty/ssaExternNative "aslOutFlush" (list) (ty/tyI64)))))
        (plain (llvm/emitLlvmModule (flushModule (ty/ssaExternTyped "userCounter" (list) (ty/tyI64)))))
        (nativeText (resultOr native ""))
        (plainText (resultOr plain ""))]
    (do (assert (listContains? (codesOf typed) "ERR_LLVM_EXTERN_ABI") (str "a typed extern named like a runtime C function is refused: " (codesOf typed)))
        (assert (stringContains? (messagesOf typed) "'aslOutFlush'") (str "the error names the extern: " (messagesOf typed)))
        (assert (listContains? (codesOf spawnLog) "ERR_LLVM_EXTERN_ABI") (str "every host-defined name is checked, aslLogSpawn too: " (codesOf spawnLog)))
        (assert (ok? native) (str "the native declaration emits: " (messagesOf native)))
        (assert (stringContains? nativeText "call i64 () @aslOutFlush()") (str "the native extern is called with the C convention: " nativeText))
        (refute (stringContains? nativeText "tailcc i64 @aslOutFlush(") "no tailcc call to the C function")
        (assert (ok? plain) (str "a typed extern the runtime does not define still emits: " (messagesOf plain)))
        (assert (stringContains? plainText "declare tailcc i64 @userCounter()") "it is declared with tailcc, so a C definition elsewhere would clash at link time")
        true))

fn ! runTests -> Bool
  (do (assert (testHostDefined) "typed externs of runtime C functions are refused")
      true)
