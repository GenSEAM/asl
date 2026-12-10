(module asl-target-llvm/target
  :x [TargetFacts nativeTargetFacts windowsTargetFacts wasm32TargetFacts isWasm32 growsLinearMemory usesVirtualAlloc lowerLlvmText]
  :i [])

schema TargetFacts
  triple: String
  pointerWidth: Int64
  pageSource: String
  trapMechanism: String

fn windowsTargetFacts triple: String -> TargetFacts
  (TargetFacts :triple triple :pointerWidth 64 :pageSource "virtualAlloc" :trapMechanism "setjmp")

fn nativeTargetFacts triple: String -> TargetFacts
  (if (stringStartsWith? triple "windows-")
    (windowsTargetFacts triple)
    (TargetFacts :triple triple :pointerWidth 64 :pageSource "mmap" :trapMechanism "setjmp"))

fn wasm32TargetFacts -> TargetFacts
  (TargetFacts :triple "wasm32-unknown-unknown" :pointerWidth 32 :pageSource "memory.grow" :trapMechanism "wasm-trap")

fn isWasm32 facts: TargetFacts -> Bool
  (and (= facts.triple "wasm32-unknown-unknown") (= facts.pointerWidth 32))

fn growsLinearMemory facts: TargetFacts -> Bool
  (= facts.pageSource "memory.grow")

fn usesVirtualAlloc facts: TargetFacts -> Bool
  (= facts.pageSource "virtualAlloc")

fn lowerLlvmLine facts: TargetFacts line: String -> String
  (if (stringStartsWith? line "@")
    line
    (let [(named (if (growsLinearMemory facts) (stringReplace line "llvm$2Ewasm$2Ememory$2Egrow$2Ei32" "llvm.wasm.memory.grow.i32") line))]
      (if (isWasm32 facts)
        (let [(convention (stringReplace named "tailcc " ""))]
          (if (and (stringStartsWith? (stringTrim convention) "define ") (not (stringContains? convention "\"target-features\"=")))
            (stringReplace convention " {" " \"target-features\"=\"+tail-call\" {")
            convention))
        named)))

fn byteIndexOf bs: Bytes byte: Int64 start: Int64 limit: Int64 -> Int64
  (if (>= start limit)
    -1
    (if (= (bytesGet bs start) byte)
      start
      (byteIndexOf bs byte (+ start 1) limit)))

fn findMatchingLoop bs: Bytes i: Int64 len: Int64 depth: Int64 -> Int64
  (if (>= i len)
    -1
    (let [(b (bytesGet bs i))]
      (cond
        ((= b 40) (findMatchingLoop bs (+ i 1) len (+ depth 1)))
        ((= b 41) (if (= depth 1) i (findMatchingLoop bs (+ i 1) len (- depth 1))))
        (else (findMatchingLoop bs (+ i 1) len depth)))))

fn findMatchingParen s: String openIdx: Int64 -> Int64
  (let [(bs (stringToBytes s))]
    (findMatchingLoop bs (+ openIdx 1) (bytesLength bs) 1))

fn splitParamsLoop bs: Bytes i: Int64 len: Int64 depth: Int64 start: Int64 s: String acc: (List String) -> (List String)
  (if (>= i len)
    (let [(tail (stringTrim (optionOr (stringSlice s start len) "")))]
      (listReverse (if (stringEmpty? tail) acc (cons tail acc))))
    (let [(b (bytesGet bs i))]
      (cond
        ((or (= b 40) (or (= b 123) (or (= b 91) (= b 60))))
          (splitParamsLoop bs (+ i 1) len (+ depth 1) start s acc))
        ((or (= b 41) (or (= b 125) (or (= b 93) (= b 62))))
          (splitParamsLoop bs (+ i 1) len (max 0 (- depth 1)) start s acc))
        ((and (= b 44) (= depth 0))
          (let [(part (stringTrim (optionOr (stringSlice s start i) "")))]
            (splitParamsLoop bs (+ i 1) len 0 (+ i 1) s (cons part acc))))
        (else
          (splitParamsLoop bs (+ i 1) len depth start s acc)))))

fn splitParameters s: String -> (List String)
  (let [(bs (stringToBytes s))]
    (splitParamsLoop bs 0 (bytesLength bs) 0 0 s (list)))

fn lastSpaceAtDepthZeroLoop bs: Bytes i: Int64 depth: Int64 lastSp: Int64 -> Int64
  (if (< i 0)
    lastSp
    (let [(b (bytesGet bs i))]
      (cond
        ((or (= b 41) (or (= b 125) (or (= b 93) (= b 62))))
          (lastSpaceAtDepthZeroLoop bs (- i 1) (+ depth 1) lastSp))
        ((or (= b 40) (or (= b 123) (or (= b 91) (= b 60))))
          (lastSpaceAtDepthZeroLoop bs (- i 1) (max 0 (- depth 1)) lastSp))
        ((and (or (= b 32) (= b 9)) (= depth 0))
          (if (< lastSp 0)
            (lastSpaceAtDepthZeroLoop bs (- i 1) 0 i)
            (lastSpaceAtDepthZeroLoop bs (- i 1) 0 lastSp)))
        (else
          (lastSpaceAtDepthZeroLoop bs (- i 1) depth lastSp)))))

fn isParamOrArgName? s: String -> Bool
  (if (stringEmpty? s)
    false
    (let [(first (optionOr (stringSlice s 0 1) ""))]
      (or (= first "%")
          (or (= first "@")
              (or (= first "-")
                  (or (and (>= first "0") (<= first "9"))
                      (or (= s "true")
                          (or (= s "false")
                              (or (= s "null")
                                  (or (= s "undef")
                                      (or (= s "poison")
                                          (= s "zeroinitializer"))))))))))))

fn extractParameterType raw: String -> String
  (let [(param (stringTrim raw))
        (bs (stringToBytes param))
        (lastSp (lastSpaceAtDepthZeroLoop bs (- (bytesLength bs) 1) 0 -1))]
    (if (< lastSp 0)
      param
      (let [(valPart (stringTrim (optionOr (stringSlice param (+ lastSp 1) (stringLength param)) "")))
            (typePart (stringTrim (optionOr (stringSlice param 0 lastSp) "")))]
        (if (and (isParamOrArgName? valPart) (not (stringEmpty? typePart)))
          typePart
          param))))

fn stripModifiersLoop words: (List String) modifiers: (List String) -> (List String)
  (match (listHead words)
    ((none) (list))
    ((some w)
      (if (listContains? modifiers w)
        (stripModifiersLoop (optionOr (listTail words) (list)) modifiers)
        words)))

fn llvmModifiers -> (List String)
  (list "tailcc" "fastcc" "coldcc" "ccc" "internal" "private" "external"
        "linkonce" "linkonce_odr" "weak" "weak_odr" "common" "appending"
        "extern_weak" "available_externally" "dso_local" "dso_preemptable"
        "default" "hidden" "protected" "zeroext" "signext" "inreg")

fn extractReturnType prefix: String -> String
  (let [(trimmed (stringTrim prefix))
        (cleanPrefix (if (stringStartsWith? trimmed "define ")
                       (stringTrim (optionOr (stringSlice trimmed 7 (stringLength trimmed)) ""))
                       (match (stringIndexOf trimmed "musttail call ")
                         ((some at) (stringTrim (optionOr (stringSlice trimmed (+ at 14) (stringLength trimmed)) "")))
                         ((none) (match (stringIndexOf trimmed "call ")
                                   ((some at) (stringTrim (optionOr (stringSlice trimmed (+ at 5) (stringLength trimmed)) "")))
                                   ((none) trimmed))))))
        (words (stringSplit cleanPrefix " "))
        (restWords (stripModifiersLoop words (llvmModifiers)))]
    (stringJoin restWords " "))

fn llvmDefineSignature line: String -> (Option (Pair String (List String)))
  (let [(bs (stringToBytes line))
        (len (bytesLength bs))
        (atIdx (byteIndexOf bs 64 0 len))]
    (if (< atIdx 0)
      (none)
      (let [(openIdx (byteIndexOf bs 40 atIdx len))]
        (if (< openIdx 0)
          (none)
          (let [(closeIdx (findMatchingParen line openIdx))]
            (if (< closeIdx 0)
              (none)
              (let [(prefix (optionOr (stringSlice line 0 atIdx) ""))
                    (retTy (extractReturnType prefix))
                    (paramsStr (optionOr (stringSlice line (+ openIdx 1) closeIdx) ""))
                    (paramTypes (if (stringEmpty? (stringTrim paramsStr))
                                  (list)
                                  (map extractParameterType (splitParameters paramsStr))))]
                (some (pair retTy paramTypes)))))))))

fn llvmCallSignature line: String -> (Option (Pair String (List String)))
  (let [(bs (stringToBytes line))
        (len (bytesLength bs))
        (atIdx (byteIndexOf bs 64 0 len))]
    (if (< atIdx 0)
      (none)
      (let [(openIdx (byteIndexOf bs 40 atIdx len))]
        (if (< openIdx 0)
          (none)
          (let [(closeIdx (findMatchingParen line openIdx))]
            (if (< closeIdx 0)
              (none)
              (let [(prefix (optionOr (stringSlice line 0 atIdx) ""))
                    (retTy (extractReturnType prefix))
                    (paramsStr (optionOr (stringSlice line (+ openIdx 1) closeIdx) ""))
                    (paramTypes (if (stringEmpty? (stringTrim paramsStr))
                                  (list)
                                  (map extractParameterType (splitParameters paramsStr))))]
                (some (pair retTy paramTypes)))))))))

fn signaturesMatch? callerSig: (Option (Pair String (List String))) calleeSig: (Option (Pair String (List String))) -> Bool
  (match callerSig
    ((none) false)
    ((some c)
      (match calleeSig
        ((none) false)
        ((some k)
          (and (= (pairFirst c) (pairFirst k))
               (= (pairSecond c) (pairSecond k)))))))

fn lowerLlvmLinesLoop facts: TargetFacts lines: (List String) currentSig: (Option (Pair String (List String))) acc: (List String) -> (List String)
  (match (listHead lines)
    ((none) (listReverse acc))
    ((some line)
      (let [(definition (stringTrim line))
            (sig (if (stringStartsWith? definition "define ") (llvmDefineSignature definition) currentSig))
            (lowered (lowerLlvmLine facts line))
            (safeLine (if (and (isWasm32 facts)
                               (stringContains? line "musttail call")
                               (not (signaturesMatch? sig (llvmCallSignature line))))
                        (stringReplace lowered "musttail " "")
                        lowered))]
        (lowerLlvmLinesLoop facts (optionOr (listTail lines) (list)) sig (cons safeLine acc)))))

fn lowerLlvmLines facts: TargetFacts lines: (List String) currentSig: (Option (Pair String (List String))) -> (List String)
  (lowerLlvmLinesLoop facts lines currentSig (list))

fn hasDeclLine text: String sig: String -> Bool
  (or (stringStartsWith? text sig) (stringContains? text (str "\n" sig)))

fn prependDeclIfMissing text: String sig: String -> String
  (if (hasDeclLine text sig) "" (str sig "\n"))

fn replaceDeclOnce text: String sig: String body: String -> String
  (if (not (hasDeclLine text sig))
    text
    (let [(stripped (stringReplace (stringReplace text (str "\n" sig "\n") "\n") (str "\n" sig) ""))]
      (if (stringStartsWith? stripped (str sig "\n"))
        (str body "\n" (optionOr (stringSlice stripped (+ (stringLength sig) 1) (stringLength stripped)) ""))
        (if (= stripped sig)
          body
          (str stripped "\n" body "\n")))))

fn winWriteShim text: String -> String
  (let [(sig "declare i64 @write(i32, ptr, i64)")]
    (replaceDeclOnce text sig
      (str (prependDeclIfMissing text "declare i32 @_write(i32, ptr, i32)")
           "define internal i64 @write(i32 %fd, ptr %p, i64 %n) {\n"
           "entry:\n"
           "  %big = icmp ugt i64 %n, 2147483647\n"
           "  %clamped = select i1 %big, i64 2147483647, i64 %n\n"
           "  %n32 = trunc i64 %clamped to i32\n"
           "  %w = call i32 @_write(i32 %fd, ptr %p, i32 %n32)\n"
           "  %w64 = sext i32 %w to i64\n"
           "  ret i64 %w64\n"
           "}")))

fn winIsattyShim text: String -> String
  (let [(sig "declare i32 @isatty(i32)")]
    (replaceDeclOnce text sig
      (str (prependDeclIfMissing text "declare i32 @_isatty(i32)")
           "define internal i32 @isatty(i32 %fd) {\n"
           "  %r = call i32 @_isatty(i32 %fd)\n"
           "  ret i32 %r\n"
           "}")))

fn winUnsetenvShim text: String -> String
  (let [(sig "declare i32 @unsetenv(ptr)")]
    (replaceDeclOnce text sig
      (str (prependDeclIfMissing text "declare i32 @SetEnvironmentVariableA(ptr, ptr)")
           "define internal i32 @unsetenv(ptr %name) {\n"
           "  %r = call i32 @SetEnvironmentVariableA(ptr %name, ptr null)\n"
           "  ret i32 0\n"
           "}")))

fn winGetcwdShim text: String -> String
  (let [(sig "declare ptr @getcwd(ptr, i64)")]
    (replaceDeclOnce text sig
      (str (prependDeclIfMissing text "declare ptr @_getcwd(ptr, i32)")
           "define internal ptr @getcwd(ptr %buf, i64 %sz) {\n"
           "  %big = icmp ugt i64 %sz, 2147483647\n"
           "  %clamped = select i1 %big, i64 2147483647, i64 %sz\n"
           "  %sz32 = trunc i64 %clamped to i32\n"
           "  %r = call ptr @_getcwd(ptr %buf, i32 %sz32)\n"
           "  ret ptr %r\n"
           "}")))

fn winMemmemShim text: String -> String
  (let [(sig "declare ptr @memmem(ptr, i64, ptr, i64)")]
    (replaceDeclOnce text sig
      (str (prependDeclIfMissing text "declare ptr @memchr(ptr, i32, i64)")
           (prependDeclIfMissing text "declare i32 @memcmp(ptr, ptr, i64)")
           "define internal ptr @memmem(ptr %hay, i64 %hlen, ptr %nee, i64 %nlen) {\n"
           "entry:\n"
           "  %nz = icmp eq i64 %nlen, 0\n"
           "  br i1 %nz, label %ret_hay, label %check_len\n"
           "ret_hay:\n"
           "  ret ptr %hay\n"
           "check_len:\n"
           "  %too_short = icmp ugt i64 %nlen, %hlen\n"
           "  br i1 %too_short, label %not_found, label %prep\n"
           "prep:\n"
           "  %first_i8 = load i8, ptr %nee\n"
           "  %first = zext i8 %first_i8 to i32\n"
           "  %end_off = sub i64 %hlen, %nlen\n"
           "  %limit = add i64 %end_off, 1\n"
           "  br label %loop\n"
           "loop:\n"
           "  %off = phi i64 [ 0, %prep ], [ %next_off, %step ]\n"
           "  %rem = sub i64 %limit, %off\n"
           "  %cur = getelementptr i8, ptr %hay, i64 %off\n"
           "  %hit = call ptr @memchr(ptr %cur, i32 %first, i64 %rem)\n"
           "  %null = icmp eq ptr %hit, null\n"
           "  br i1 %null, label %not_found, label %cmp\n"
           "cmp:\n"
           "  %eq = call i32 @memcmp(ptr %hit, ptr %nee, i64 %nlen)\n"
           "  %matched = icmp eq i32 %eq, 0\n"
           "  br i1 %matched, label %found, label %step\n"
           "found:\n"
           "  ret ptr %hit\n"
           "step:\n"
           "  %hi = ptrtoint ptr %hit to i64\n"
           "  %bi = ptrtoint ptr %hay to i64\n"
           "  %rel = sub i64 %hi, %bi\n"
           "  %next_off = add i64 %rel, 1\n"
           "  %done = icmp uge i64 %next_off, %limit\n"
           "  br i1 %done, label %not_found, label %loop\n"
           "not_found:\n"
           "  ret ptr null\n"
           "}")))

fn winDprintfShim text: String -> String
  (let [(sig "declare i32 @dprintf(i32, ptr, ...)")]
    (replaceDeclOnce text sig
      (str (prependDeclIfMissing text "declare i32 @_write(i32, ptr, i32)")
           (prependDeclIfMissing text "declare i32 @vsnprintf(ptr, i64, ptr, ptr)")
           (prependDeclIfMissing text "declare void @llvm.va_start(ptr)")
           (prependDeclIfMissing text "declare void @llvm.va_end(ptr)")
           "define internal i32 @dprintf(i32 %fd, ptr %fmt, ...) {\n"
           "entry:\n"
           "  %buf = alloca [4096 x i8], align 16\n"
           "  %va = alloca ptr, align 8\n"
           "  call void @llvm.va_start(ptr %va)\n"
           "  %ap = load ptr, ptr %va\n"
           "  %n = call i32 @vsnprintf(ptr %buf, i64 4096, ptr %fmt, ptr %ap)\n"
           "  call void @llvm.va_end(ptr %va)\n"
           "  %neg = icmp sle i32 %n, 0\n"
           "  br i1 %neg, label %done, label %send\n"
           "send:\n"
           "  %big = icmp sgt i32 %n, 4095\n"
           "  %wn = select i1 %big, i32 4095, i32 %n\n"
           "  %w = call i32 @_write(i32 %fd, ptr %buf, i32 %wn)\n"
           "  ret i32 %w\n"
           "done:\n"
           "  ret i32 %n\n"
           "}")))

fn lowerWindowsText text: String -> String
  (winDprintfShim (winMemmemShim (winGetcwdShim (winUnsetenvShim (winIsattyShim (winWriteShim text))))))

fn lowerLlvmText text: String facts: TargetFacts -> String
  (cond
    ((or (growsLinearMemory facts) (isWasm32 facts))
      (stringJoin (lowerLlvmLines facts (stringSplit text "\n") (none)) "\n"))
    ((usesVirtualAlloc facts)
      (lowerWindowsText text))
    (else text))
