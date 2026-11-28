(module asl-target-llvm/tests/emitAllocTes
  :x [runTests main]
  :i [(asl-ir/types :a irTy)
      (asl-ir/lower :a low)
      (asl-ir/link :a lk)
      (asl-target-llvm :a nat)
      (asl-target-llvm/libc :a libc)
      (asl-target-llvm/sysRoute :a route)
      (asl-tools/nativeTest :a nt)
      (asl-tools/fleet/run :a fr)])

fn thisFile -> String
  "asl/packages/asl-target-llvm/tests/emitAllocTest.asl"

fn entryPath -> String
  "asl/packages/asl-target-llvm/tests/fixtures/emitAlloc/entry.asl"

fn facts -> (Option libc/TripleFacts)
  (match (route/hostFactsOf "Darwin arm64")
    ((ok o) o)
    ((err _) (none)))

fn lowerUnit units: (List lk/LinkUnit) prelude: lk/LinkUnit acc: lk/LinkAcc u: lk/LinkUnit -> lk/LinkAcc
  (match (low/lowerLinked u.forms u.positions (low/LinkScope :path u.path :imports (lk/importForms units u) :prelude prelude.forms :strings acc.strings :only (none)))
    ((ok m) (lk/LinkAcc :strings m.strings :modules (listAppend acc.modules (list m)) :requested acc.requested :diags acc.diags))
    ((err ds) (lk/LinkAcc :strings acc.strings :modules acc.modules :requested acc.requested :diags (listAppend acc.diags ds))))

fn emitted res: (Result String (List irTy/IrDiag)) -> Int64
  (match res ((ok text) (stringLength text)) ((err _) -1))

fn ! emittedBytes emit: Bool -> Int64
  (match (lk/loadClosure! (entryPath))
    ((err _) -1)
    ((ok units)
      (match (lk/loadClosure! (lk/preludePath))
        ((err _) -1)
        ((ok pUnits)
          (match (facts)
            ((none) -1)
            ((some f)
              (let [(prelude (optionOr (listHead pUnits) (lk/emptyUnit "prelude")))
                    (entryName (optionOr (listHead (map (fn [(u lk/LinkUnit)] -> String u.name) (filter (fn [(u lk/LinkUnit)] -> Bool (= u.path (entryPath))) units))) ""))
                    (lowered (fold (fn [(acc lk/LinkAcc) (u lk/LinkUnit)] -> lk/LinkAcc (lowerUnit units prelude acc u))
                                   (lk/LinkAcc :strings (list) :modules (list) :requested (list) :diags (list)) units))
                    (withPrelude (lk/lowerPrelude prelude lowered))
                    (preludeMods (filter (fn [(m irTy/SsaModule)] -> Bool (= m.name prelude.name)) withPrelude.modules))
                    (preludeMod (irTy/ssaModule "prelude" withPrelude.strings (lk/firstByName (fold (fn [(a (List irTy/SsaTypeDecl)) (m irTy/SsaModule)] -> (List irTy/SsaTypeDecl) (listAppend a m.types)) (list) preludeMods))
                                                (lk/firstRecordByName (fold (fn [(a (List irTy/SsaRecordDecl)) (m irTy/SsaModule)] -> (List irTy/SsaRecordDecl) (listAppend a m.records)) (list) preludeMods))
                                                (list) (list) (lk/allFunctions preludeMods)))
                    (sizes (cons (if emit (emitted (nat/emitLlvmModuleFor f preludeMod)) 0)
                                 (map (fn [(m irTy/SsaModule)] -> Int64
                                        (cond
                                          ((not emit) 0)
                                          ((= m.name entryName) (emitted (nat/emitLlvmProgramFor f m (str m.name ".main"))))
                                          (else (emitted (nat/emitLlvmModuleFor f m)))))
                                      lowered.modules)))]
                (cond
                  ((not (listEmpty? withPrelude.diags)) -1)
                  ((listAny? (fn [(n Int64)] -> Bool (< n 0)) sizes) -1)
                  (else (fold (fn [(a Int64) (n Int64)] -> Int64 (+ a n)) 0 sizes))))))))))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(n (emittedBytes (!= (listHead args) (some "lower"))))]
    (if (< n 0) (err "corpus lowering or emission failed") (do (println (str "emitted " n)) (ok 0))))

fn statsLine text: String -> String
  (optionOr (listHead (filter (fn [(line String)] -> Bool (stringStartsWith? line "(:gcStats ")) (stringSplit text "\n"))) "")

fn bytesAllocated line: String -> Int64
  (let [(tokens (filter (fn [(t String)] -> Bool (not (stringEmpty? t))) (stringSplit line " ")))]
    (match (listIndexOf tokens ":bytesAllocated")
      ((some i) (optionOr (stringToInt64 (stringReplace (optionOr (listGet tokens (+ i 1)) "") ")" "")) -1))
      ((none) -1)))

fn ! runMode mode: String -> Int64
  (let [(built (nt/prepareRun (thisFile) (nt/fingerprint)))]
    (match built.binary
      ((none) (do (assert false (str "emitAllocTest builds natively: " built.reason)) -1))
      ((some bin)
       (let [(done (fr/runOneLimited (fr/job (list bin mode) "." (fr/childEnv (list "ASL_GC_STATS=1"))) (fr/limits 300 4)))]
         (do (assert (= done.exit 0) (str mode " run exits 0 (" done.verdict "): " done.out))
             (bytesAllocated (statsLine done.out)))))))

; (:m :ref EMIT-MEM-TOP :do "limit adopted 2026-11-27: emit minus lower measured 226827707 B (tracing gcStats bytesAllocated, Darwin arm64, after the EMIT-MEM-TOP cuts) plus 2%")
fn ! runTests -> Bool
  (let [(lowerOnly (runMode "lower"))
        (full (runMode "emit"))
        (emitBytes (- full lowerOnly))]
    (do
      (println (str "emitAlloc lower " lowerOnly " emit " full " delta " emitBytes))
      (assert (and (> lowerOnly 0) (> full lowerOnly)) "both runs report bytesAllocated and emission allocates")
      (assert (< emitBytes 231400000) (str "jsonTest corpus emit allocates < 231.4 MB, got " emitBytes))
      true))
