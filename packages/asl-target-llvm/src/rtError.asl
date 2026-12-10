(module asl-target-llvm/rtError
  :x [rtErrorDecls rtErrorDefinitions rtErrorDefinitionsWith rtErrorDefinitionsJoin rtErrorDefinitionsJoinKeys refCloseJoinKeys refKeysMore refKeysInto refKeysUnion refCloseJoin refKeysJoin rtErrorPieces RefPiece refPieces refClose refKeys refFirstKey refPlain? rtErrorTrapCodes wasmTrapImport wasmRaiseFunction tailOf]
  :i [(asl-target-llvm/rtValue :a valrt)])

fn rtErrorDecls -> (List String)
  (list
    "declare i32 @snprintf(ptr, i64, ptr, ...)"
    "declare i64 @strlen(ptr)"
    "declare i32 @strcmp(ptr, ptr)"
    "declare ptr @memchr(ptr, i32, i64)"
    "declare i64 @write(i32, ptr, i64)"
    "declare i32 @fflush(ptr)"
    "declare void @exit(i32)"
    "declare ptr @getenv(ptr)"
    "declare i32 @atexit(ptr)"
    "declare i32 @isatty(i32)"
    "declare void @llvm.memcpy.p0.p0.i64(ptr, ptr, i64, i1 immarg)"
    "declare i32 @unsetenv(ptr)"
    "declare void @longjmp(ptr, i32) noreturn")

fn wasmTrapImport -> String
  "declare void @asl.trap(ptr, ptr, i32) \"wasm-import-module\"=\"asl\" \"wasm-import-name\"=\"trap\""

fn wasmRaiseFunction -> String
  "define internal void @rterr.raise(ptr %code, ptr %msg, i64 %len) noreturn {\nentry:\n  %flushed = call i64 @aslOutFlush()\n  %len32 = trunc i64 %len to i32\n  call void @asl.trap(ptr %code, ptr %msg, i32 %len32)\n  unreachable\n}"

fn cText sym: String text: String -> String
  (str sym " = private unnamed_addr constant [" (+ (stringLength text) 1) " x i8] c\"" text "\\00\"")

fn codeSym code: String -> String
  (str "@.rterr.c." code)

fn rtErrorTrapCodes -> (List String)
  (list "ERR_ARG" "ERR_ARITY" "ERR_ASSERT" "ERR_ASSERT_AT_INIT" "ERR_DEPTH" "ERR_DIV_ZERO" "ERR_FIELD"
        "ERR_FOREIGN_CLOSED" "ERR_FOREIGN_ERRNO" "ERR_FOREIGN_HANDLE" "ERR_FOREIGN_NOMEM" "ERR_FOREIGN_NUL" "ERR_FOREIGN_NULL"
        "ERR_HEAP_CYCLE" "ERR_INT_OVERFLOW" "ERR_IO" "ERR_LIMIT" "ERR_MAIN_FAILED"
        "ERR_MATCH_NONEXHAUSTIVE" "ERR_NO_ENTRY" "ERR_NOT_SERIALIZABLE" "ERR_PARQUET"
        "ERR_RANGE" "ERR_REFUTE" "ERR_SERIALIZE_SIZE" "ERR_SHAPE" "ERR_STACK_DEPTH" "ERR_TEST_FAILED" "ERR_TYPE"
        "ERR_UNKNOWN_SYMBOL" "ERR_UNSUPPORTED" "ERR_WORKER_TRAP")

fn tagNames -> (List String)
  (list "Unit" "Bool" "Int" "Float" "Keyword" "String" "List" "Record" "Variant" "Fn" "Builtin" "Bytes" "F64Array" "I64Array" "I8Array" "Handle")

fn coreMessages -> (List (Pair String String))
  (list (pair "add" "Int + leaves int64") (pair "sub" "Int - leaves int64") (pair "mul" "Int * leaves int64") (pair "div" "Int / leaves int64")
        (pair "divZero" "division by zero") (pair "modZero" "mod by zero")
        (pair "narrow" "Int narrow leaves int32") (pair "floatInt" "Float to Int leaves int64")
        (pair "intKind" "unknown integer trap %lld")
        (pair "wantInt" "compiled code expects Int, got %s") (pair "wantFloat" "compiled code expects Float, got %s")
        (pair "wantBool" "condition must be Bool, got %s") (pair "wantVariant" "match expects a variant, got %s")
        (pair "wantKind" "unknown type trap want %lld")
        (pair "noArm" "no arm matches in %s"))

fn valueMessages -> (List (Pair String String))
  (list (pair "noArmValue" "no arm matches %s in %s")
        (pair "mainFailed" "main returned %s, not (ok ...)") (pair "mainRange" "main returned (ok %lld), exit codes are 0..255")
        (pair "trapString" "trap expects String, got %s") (pair "trapCode" "trap: unknown error code %s")
        (pair "trapNewline" "trap: message must not contain a newline")
        (pair "assertBool" "assert condition must be Bool, got %s") (pair "refuteBool" "refute condition must be Bool, got %s")
        (pair "assertFailed" "assertion failed: %s") (pair "refuteFailed" "refutation failed: %s")
        (pair "refuteHeld" "refutation failed: predicate held true")
        (pair "reportFailed" "cannot register the assertion report"))

fn messages -> (List (Pair String String))
  (listAppend (coreMessages) (valueMessages))

fn messageText key: String -> String
  (fold (fn [(acc String) (p (Pair String String))] -> String (if (= (pairFirst p) key) (pairSecond p) acc)) "" (messages))

fn reportText -> String
  "%lld assertion(s) executed, %lld refutation(s) executed"

; (:m :ref TEST-RUNNER-SELECT :do "the report record under asl test --keep-going: the counts of reportText and the failures that execution went on past, on a fresh line; the runner trusts its failed count together with the exit status rterr.exit forces non-zero")
fn keptReportText -> String
  "%lld assertion(s) executed, %lld refutation(s) executed, %lld failed"

; (:m :ref TEST-RUNNER-SELECT :do "after a failed assertion has printed its site line: under ASL_ASSERT_KEEP_GOING and no error handler, rterr.keep counts it and execution goes on at pass, otherwise the raise below runs as before")
fn keepOr code: String format: String arg: String raiseLabel: String -> String
  (str "  %kept." raiseLabel " = call i1 @rterr.keep(%Val %site, ptr " code ", ptr " format ", ptr " arg ")\n  br i1 %kept." raiseLabel ", label %pass, label %" raiseLabel)

fn msgSym key: String -> String
  (str "@.rterr.m." key)

fn msgLength key: String -> String
  (str (stringLength (messageText key)))

fn raiseFixed code: String key: String -> String
  (str "  call void @rterr.raise(ptr " (codeSym code) ", ptr " (msgSym key) ", i64 " (msgLength key) ")\n  unreachable")

fn raiseText code: String key: String arg: String -> String
  (str "  call void @rterr.raiseText(ptr " (codeSym code) ", ptr " (msgSym key) ", ptr " arg ")\n  unreachable")

fn raiseNumber code: String key: String arg: String -> String
  (str "  call void @rterr.raiseNumber(ptr " (codeSym code) ", ptr " (msgSym key) ", i64 " arg ")\n  unreachable")

fn coreCodes -> (List String)
  (list "ERR_INTERNAL" "ERR_INT_OVERFLOW" "ERR_DIV_ZERO" "ERR_TYPE" "ERR_MATCH_NONEXHAUSTIVE")

fn valueCodes -> (List String)
  (filter (fn [(c String)] -> Bool (not (listContains? (coreCodes) c))) (rtErrorTrapCodes))

fn textConstants codes: (List String) texts: (List (Pair String String)) -> (List String)
  (listAppend (map (fn [(c String)] -> String (cText (codeSym c) c)) codes)
              (map (fn [(p (Pair String String))] -> String (cText (msgSym (pairFirst p)) (pairSecond p))) texts))

fn constants -> (List String)
  (listAppend
    (textConstants (coreCodes) (coreMessages))
    (listAppend
      (map (fn [(i Int64)] -> String (cText (str "@.rterr.tag." i) (optionOr (listGet (tagNames) i) "?"))) (range 0 (listLength (tagNames))))
      (list
        (cText "@.rterr.tag.unknown" "?")
        (str "@.rterr.tags = private unnamed_addr constant [" (listLength (tagNames)) " x ptr] ["
             (stringJoin (map (fn [(i Int64)] -> String (str "ptr @.rterr.tag." i)) (range 0 (listLength (tagNames)))) ", ") "]")
        (cText "@.rterr.line" "%s: %.*s"))))

fn outBufBytes -> Int64
  65536

; (:m :ref PRINT-BUFFERED :do "stdout of print and println goes through one 64 KiB buffer instead of one write(2) per call (hexyl: about 15% of samples, 1M syscalls at 16 MiB); its first use asks isatty(1) once, so a terminal gets each line as it ends while a pipe or file gets full blocks, and registers the flush with atexit; a spin lock keeps parMap workers that print from tearing the buffer; so every exit() path (main returning, rterr.raise, gcFloorFail) writes it; every stderr write through rterr.writeAll flushes it first, so error text keeps its place after the output that came before it; an atexit that fails turns the buffer off (mode 4, every put writes through) rather than risk losing output. The buffer, its length, its mode and its lock are weak globals, so a multi-module program has one buffer the linker picks once, not one per module flushed at exit in registration order (a piped run of the CLI printed a receipt from one module after two suites from another); the atexit handler each module registers flushes that same buffer, so a repeated flush is a no-op")
fn outBufLlvm -> (List String)
  (list
    (str "@aslOut.buf = weak global [" (outBufBytes) " x i8] zeroinitializer")
    "@aslOut.used = weak global i64 0"
    "@aslOut.mode = weak global i32 0"
    "@aslOut.lock = weak global i32 0"
    ""
    "define internal void @aslOut.acquire() {"
    "entry:"
    "  br label %try"
    "try:"
    "  %pair = cmpxchg ptr @aslOut.lock, i32 0, i32 1 acquire monotonic"
    "  %got = extractvalue { i32, i1 } %pair, 1"
    "  br i1 %got, label %done, label %try"
    "done:"
    "  ret void"
    "}"
    ""
    "define internal void @aslOut.release() {"
    "entry:"
    "  store atomic i32 0, ptr @aslOut.lock release, align 4"
    "  ret void"
    "}"
    ""
    "define internal void @aslOut.drain() {"
    "entry:"
    "  %n = load i64, ptr @aslOut.used"
    "  %empty = icmp eq i64 %n, 0"
    "  br i1 %empty, label %done, label %go"
    "go:"
    "  store i64 0, ptr @aslOut.used"
    "  call void @rterr.writeRaw(i32 1, ptr @aslOut.buf, i64 %n)"
    "  br label %done"
    "done:"
    "  ret void"
    "}"
    ""
    "define internal i64 @aslOutFlush() {"
    "entry:"
    "  call void @aslOut.acquire()"
    "  call void @aslOut.drain()"
    "  call void @aslOut.release()"
    "  ret i64 0"
    "}"
    ""
    "define internal void @aslOutAtExit() {"
    "entry:"
    "  %f = call i64 @aslOutFlush()"
    "  ret void"
    "}"
    ""
    "define internal void @aslOutPut(ptr %data, i64 %len) {"
    "entry:"
    "  call void @aslOut.acquire()"
    "  %mode0 = load i32, ptr @aslOut.mode"
    "  %unset = icmp eq i32 %mode0, 0"
    "  br i1 %unset, label %init, label %ready"
    "init:"
    "  %tty = call i32 @isatty(i32 1)"
    "  %isTty = icmp ne i32 %tty, 0"
    "  %kind = select i1 %isTty, i32 2, i32 1"
    "  %reg = call i32 @atexit(ptr @aslOutAtExit)"
    "  %hooked = icmp eq i32 %reg, 0"
    "  %mode1 = select i1 %hooked, i32 %kind, i32 4"
    "  store i32 %mode1, ptr @aslOut.mode"
    "  br label %ready"
    "ready:"
    "  %mode = phi i32 [ %mode0, %entry ], [ %mode1, %init ]"
    "  %through = icmp eq i32 %mode, 4"
    "  br i1 %through, label %direct, label %room"
    "room:"
    "  %used = load i64, ptr @aslOut.used"
    (str "  %left = sub i64 " (outBufBytes) ", %used")
    "  %fits = icmp ule i64 %len, %left"
    "  br i1 %fits, label %copy, label %spill"
    "spill:"
    "  call void @aslOut.drain()"
    (str "  %big = icmp uge i64 %len, " (outBufBytes))
    "  br i1 %big, label %direct, label %copy"
    "direct:"
    "  call void @aslOut.drain()"
    "  call void @rterr.writeRaw(i32 1, ptr %data, i64 %len)"
    "  br label %done"
    "copy:"
    "  %at = phi i64 [ %used, %room ], [ 0, %spill ]"
    (str "  %dst = getelementptr [" (outBufBytes) " x i8], ptr @aslOut.buf, i64 0, i64 %at")
    "  call void @llvm.memcpy.p0.p0.i64(ptr %dst, ptr %data, i64 %len, i1 false)"
    "  %used1 = add i64 %at, %len"
    "  store i64 %used1, ptr @aslOut.used"
    "  %line = icmp eq i32 %mode, 2"
    "  br i1 %line, label %scan, label %done"
    "scan:"
    "  %nl = call ptr @memchr(ptr %data, i32 10, i64 %len)"
    "  %hasNl = icmp ne ptr %nl, null"
    "  br i1 %hasNl, label %lineEnd, label %done"
    "lineEnd:"
    "  call void @aslOut.drain()"
    "  br label %done"
    "done:"
    "  call void @aslOut.release()"
    "  ret void"
    "}"
    "")

fn rtErrorCoreLlvm -> (List String)
  (listAppend
    (listAppend (constants) (outBufLlvm))
    (list
      ""
      "define internal void @rterr.writeAll(i32 %fd, ptr %data, i64 %length) {"
      "entry:"
      "  %flushed = call i64 @aslOutFlush()"
      "  call void @rterr.writeRaw(i32 %fd, ptr %data, i64 %length)"
      "  ret void"
      "}"
      ""
      "define internal void @rterr.writeRaw(i32 %fd, ptr %data, i64 %length) {"
      "entry:"
      "  br label %loop"
      "loop:"
      "  %offset = phi i64 [ 0, %entry ], [ %next, %more ]"
      "  %done = icmp uge i64 %offset, %length"
      "  br i1 %done, label %finish, label %once"
      "once:"
      "  %at = getelementptr i8, ptr %data, i64 %offset"
      "  %rest = sub i64 %length, %offset"
      "  %wrote = call i64 @write(i32 %fd, ptr %at, i64 %rest)"
      "  %progress = icmp sgt i64 %wrote, 0"
      "  br i1 %progress, label %more, label %finish"
      "more:"
      "  %next = add i64 %offset, %wrote"
      "  br label %loop"
      "finish:"
      "  ret void"
      "}"
      ""
      "define internal void @rterr.raise(ptr %code, ptr %msg, i64 %len) noreturn {"
      "entry:"
      "  %buf = alloca [4097 x i8]"
      "  %big = icmp ugt i64 %len, 4096"
      "  %clamped = select i1 %big, i64 4096, i64 %len"
      "  %prec = trunc i64 %clamped to i32"
      "  %slot = call ptr @aslHandlerSlot()"
      "  %handler = load ptr, ptr %slot"
      "  %nested = icmp ne ptr %handler, null"
      "  br i1 %nested, label %rethrow, label %report"
      "rethrow:"
      "  %text = call ptr @aslErrorText()"
      "  %kept = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %text, i64 4096, ptr @.rterr.line, ptr %code, i32 %prec, ptr %msg)"
      "  call void @longjmp(ptr %handler, i32 1)"
      "  unreachable"
      "report:"
      "  %written = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %buf, i64 4096, ptr @.rterr.line, ptr %code, i32 %prec, ptr %msg)"
      "  %negative = icmp slt i32 %written, 0"
      "  %wide = sext i32 %written to i64"
      "  %over = icmp ugt i64 %wide, 4095"
      "  %cut = select i1 %over, i64 4095, i64 %wide"
      "  %count = select i1 %negative, i64 0, i64 %cut"
      "  %end = getelementptr i8, ptr %buf, i64 %count"
      "  store i8 10, ptr %end"
      "  %total = add i64 %count, 1"
      "  %flushed = call i32 @fflush(ptr null)"
      "  call void @rterr.writeAll(i32 2, ptr %buf, i64 %total)"
      "  call void @exit(i32 1)"
      "  unreachable"
      "}"
      ""
      "define internal void @rterr.raiseText(ptr %code, ptr %format, ptr %arg) noreturn {"
      "entry:"
      "  %buf = alloca [4096 x i8]"
      "  store i8 0, ptr %buf"
      "  %written = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %buf, i64 4096, ptr %format, ptr %arg)"
      "  %len = call i64 @strlen(ptr %buf)"
      "  call void @rterr.raise(ptr %code, ptr %buf, i64 %len)"
      "  unreachable"
      "}"
      ""
      "define internal void @rterr.raiseNumber(ptr %code, ptr %format, i64 %arg) noreturn {"
      "entry:"
      "  %buf = alloca [4096 x i8]"
      "  store i8 0, ptr %buf"
      "  %written = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %buf, i64 4096, ptr %format, i64 %arg)"
      "  %len = call i64 @strlen(ptr %buf)"
      "  call void @rterr.raise(ptr %code, ptr %buf, i64 %len)"
      "  unreachable"
      "}"
      ""
      "define internal ptr @rterr.tagName(i32 %tag) {"
      "entry:"
      (str "  %known = icmp ult i32 %tag, " (listLength (tagNames)))
      "  br i1 %known, label %named, label %unnamed"
      "named:"
      "  %index = zext i32 %tag to i64"
      (str "  %slot = getelementptr [" (listLength (tagNames)) " x ptr], ptr @.rterr.tags, i64 0, i64 %index")
      "  %name = load ptr, ptr %slot"
      "  ret ptr %name"
      "unnamed:"
      "  ret ptr @.rterr.tag.unknown"
      "}"
      ""
      "define internal void @rterr.int(i32 %kind) noreturn {"
      "entry:"
      "  switch i32 %kind, label %unknown [ i32 0, label %add i32 1, label %sub i32 2, label %mul i32 3, label %div i32 5, label %divZero i32 6, label %modZero i32 7, label %narrow i32 8, label %floatInt ]"
      "add:" (raiseFixed "ERR_INT_OVERFLOW" "add")
      "sub:" (raiseFixed "ERR_INT_OVERFLOW" "sub")
      "mul:" (raiseFixed "ERR_INT_OVERFLOW" "mul")
      "div:" (raiseFixed "ERR_INT_OVERFLOW" "div")
      "divZero:" (raiseFixed "ERR_DIV_ZERO" "divZero")
      "modZero:" (raiseFixed "ERR_DIV_ZERO" "modZero")
      "narrow:" (raiseFixed "ERR_INT_OVERFLOW" "narrow")
      "floatInt:" (raiseFixed "ERR_INT_OVERFLOW" "floatInt")
      "unknown:"
      "  %wide = sext i32 %kind to i64"
      (raiseNumber "ERR_INTERNAL" "intKind" "%wide")
      "}"
      ""
      "define internal void @rterr.type(i32 %got, i32 %want) noreturn {"
      "entry:"
      "  %name = call ptr @rterr.tagName(i32 %got)"
      "  switch i32 %want, label %unknown [ i32 2, label %int i32 3, label %float i32 1, label %bool i32 8, label %variant ]"
      "int:" (raiseText "ERR_TYPE" "wantInt" "%name")
      "float:" (raiseText "ERR_TYPE" "wantFloat" "%name")
      "bool:" (raiseText "ERR_TYPE" "wantBool" "%name")
      "variant:" (raiseText "ERR_TYPE" "wantVariant" "%name")
      "unknown:"
      "  %wide = sext i32 %want to i64"
      (raiseNumber "ERR_INTERNAL" "wantKind" "%wide")
      "}"
      ""
      "define internal void @rterr.match(ptr %fn) noreturn {"
      "entry:"
      (raiseText "ERR_MATCH_NONEXHAUSTIVE" "noArm" "%fn")
      "}"))

fn rtErrorValueLlvm -> (List String)
  (listAppend (textConstants (valueCodes) (valueMessages)) (list
    "@rterr.assertCount = weak global i64 0"
    "@rterr.refuteCount = weak global i64 0"
    "@rterr.siteReport = weak global i1 false"
    "@rterr.keepGoing = weak global i1 false"
    "@rterr.failCount = weak global i64 0"
    (cText "@.rterr.keepEnv" "ASL_ASSERT_KEEP_GOING")
    (cText "@.rterr.noSite" "(no site)")
    (str "@.rterr.keptReport = private unnamed_addr constant [" (+ (stringLength (keptReportText)) 2) " x i8] c\"" (keptReportText) "\\0A\\00\"")
    "@.rterr.nl = private unnamed_addr constant [2 x i8] c\"\\0A\\00\""
    (cText "@.rterr.ok" "ok")
    (cText "@.rterr.reportEnv" "ASL_ASSERT_REPORT")
    (str "@.rterr.reportLine = private unnamed_addr constant [" (+ (stringLength (reportText)) 2) " x i8] c\"" (reportText) "\\0A\\00\"")
    "@.rterr.siteFormat = private unnamed_addr constant [12 x i8] c\"%s: %s: %s\\0A\\00\""
    (str "@.rterr.trapCodes = private unnamed_addr constant [" (listLength (rtErrorTrapCodes)) " x ptr] ["
         (stringJoin (map (fn [(c String)] -> String (str "ptr " (codeSym c))) (rtErrorTrapCodes)) ", ") "]")
    ""
    "define internal ptr @rterr.text(%Val %s) {"
    "entry:"
    "  %word = extractvalue %Val %s, 1"
    "  %obj = inttoptr i64 %word to ptr"
    "  %data = getelementptr i8, ptr %obj, i64 16"
    "  ret ptr %data"
    "}"
    ""
    "define internal void @rterr.matchValue(%Val %v, ptr %fn) noreturn {"
    "entry:"
    "  %buf = alloca [4096 x i8]"
    "  store i8 0, ptr %buf"
    "  %shown = call %Val @asl_rt_format_val(%Val %v, i32 1, i32 8)"
    "  %shownText = call ptr @rterr.text(%Val %shown)"
    (str "  %written = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %buf, i64 4096, ptr " (msgSym "noArmValue") ", ptr %shownText, ptr %fn)")
    "  %len = call i64 @strlen(ptr %buf)"
    (str "  call void @rterr.raise(ptr " (codeSym "ERR_MATCH_NONEXHAUSTIVE") ", ptr %buf, i64 %len)")
    "  unreachable"
    "}"
    ""
    "define internal i32 @rterr.exit(%Val %r) {"
    "entry:"
    "  %word = extractvalue %Val %r, 0"
    "  %tag = trunc i64 %word to i32"
    "  %isCtor = icmp eq i32 %tag, 8"
    "  br i1 %isCtor, label %ctor, label %fail"
    "ctor:"
    "  %objword = extractvalue %Val %r, 1"
    "  %obj = inttoptr i64 %objword to ptr"
    "  %idp = getelementptr i8, ptr %obj, i64 8"
    "  %id = load i32, ptr %idp"
    "  %okId = call i32 @valrt.intern(ptr @.rterr.ok, i64 2)"
    "  %isOk = icmp eq i32 %id, %okId"
    "  br i1 %isOk, label %ok, label %fail"
    "fail:"
    "  %shown = call %Val @asl_rt_format_val(%Val %r, i32 1, i32 8)"
    "  %shownText = call ptr @rterr.text(%Val %shown)"
    (raiseText "ERR_MAIN_FAILED" "mainFailed" "%shownText")
    "ok:"
    "  %np = getelementptr i8, ptr %obj, i64 12"
    "  %n = load i32, ptr %np"
    "  %single = icmp eq i32 %n, 1"
    "  br i1 %single, label %field, label %zero"
    "field:"
    "  %fieldp = getelementptr i8, ptr %obj, i64 16"
    "  %fieldword = load i64, ptr %fieldp"
    "  %fieldtag = trunc i64 %fieldword to i32"
    "  %isInt = icmp eq i32 %fieldtag, 2"
    "  br i1 %isInt, label %int, label %zero"
    "int:"
    "  %valuep = getelementptr i8, ptr %obj, i64 24"
    "  %code = load i64, ptr %valuep"
    "  %inRange = icmp ule i64 %code, 255"
    "  br i1 %inRange, label %exit, label %range"
    "range:"
    (raiseNumber "ERR_RANGE" "mainRange" "%code")
    "exit:"
    "  %code32 = trunc i64 %code to i32"
    "  br label %status"
    "zero:"
    "  br label %status"
    "status:"
    "  %plain = phi i32 [ %code32, %exit ], [ 0, %zero ]"
    "  %keptN = load i64, ptr @rterr.failCount"
    "  %anyKept = icmp sgt i64 %keptN, 0"
    "  %wasZero = icmp eq i32 %plain, 0"
    "  %force = and i1 %anyKept, %wasZero"
    "  %final = select i1 %force, i32 1, i32 %plain"
    "  ret i32 %final"
    "}"
    ""
    "define internal %Val @rterr.trap(%Val %code, %Val %msg) {"
    "entry:"
    "  %cword = extractvalue %Val %code, 0"
    "  %ctag = trunc i64 %cword to i32"
    "  %cstr = icmp eq i32 %ctag, 5"
    "  br i1 %cstr, label %codeString, label %codeType"
    "codeType:"
    "  %cname = call ptr @rterr.tagName(i32 %ctag)"
    (raiseText "ERR_TYPE" "trapString" "%cname")
    "codeString:"
    "  %mword = extractvalue %Val %msg, 0"
    "  %mtag = trunc i64 %mword to i32"
    "  %mstr = icmp eq i32 %mtag, 5"
    "  br i1 %mstr, label %msgString, label %msgType"
    "msgType:"
    "  %mname = call ptr @rterr.tagName(i32 %mtag)"
    (raiseText "ERR_TYPE" "trapString" "%mname")
    "msgString:"
    "  %ctext = call ptr @rterr.text(%Val %code)"
    "  br label %scan"
    "scan:"
    "  %i = phi i64 [ 0, %msgString ], [ %inext, %next ]"
    (str "  %exhausted = icmp uge i64 %i, " (listLength (rtErrorTrapCodes)))
    "  br i1 %exhausted, label %unknown, label %probe"
    "probe:"
    (str "  %slot = getelementptr [" (listLength (rtErrorTrapCodes)) " x ptr], ptr @.rterr.trapCodes, i64 0, i64 %i")
    "  %known = load ptr, ptr %slot"
    "  %cmp = call i32 @strcmp(ptr %ctext, ptr %known)"
    "  %same = icmp eq i32 %cmp, 0"
    "  br i1 %same, label %checkMsg, label %next"
    "next:"
    "  %inext = add i64 %i, 1"
    "  br label %scan"
    "unknown:"
    (raiseText "ERR_TYPE" "trapCode" "%ctext")
    "checkMsg:"
    "  %mobjword = extractvalue %Val %msg, 1"
    "  %mobj = inttoptr i64 %mobjword to ptr"
    "  %mlenp = getelementptr i8, ptr %mobj, i64 8"
    "  %mlen = load i64, ptr %mlenp"
    "  %mtext = getelementptr i8, ptr %mobj, i64 16"
    "  %newline = call ptr @memchr(ptr %mtext, i32 10, i64 %mlen)"
    "  %hasNewline = icmp ne ptr %newline, null"
    "  br i1 %hasNewline, label %badMsg, label %raise"
    "badMsg:"
    (raiseFixed "ERR_TYPE" "trapNewline")
    "raise:"
    "  call void @rterr.raise(ptr %ctext, ptr %mtext, i64 %mlen)"
    "  unreachable"
    "}"
    ""
    "define internal void @rterr.assert(%Val %c, %Val %m, %Val %site) {"
    "entry:"
    "  %word = extractvalue %Val %c, 0"
    "  %tag = trunc i64 %word to i32"
    "  %isBool = icmp eq i32 %tag, 1"
    "  br i1 %isBool, label %count, label %type"
    "type:"
    "  %name = call ptr @rterr.tagName(i32 %tag)"
    (raiseText "ERR_TYPE" "assertBool" "%name")
    "count:"
    "  %before = load i64, ptr @rterr.assertCount"
    "  %after = add i64 %before, 1"
    "  store i64 %after, ptr @rterr.assertCount"
    "  %bits = extractvalue %Val %c, 1"
    "  %held = icmp ne i64 %bits, 0"
    "  br i1 %held, label %pass, label %fail"
    "pass:"
    "  ret void"
    "fail:"
    "  %shown = call %Val @asl_rt_format_val(%Val %m, i32 0, i32 8)"
    "  %shownText = call ptr @rterr.text(%Val %shown)"
    (str "  call void @rterr.siteLine(%Val %site, ptr " (codeSym "ERR_ASSERT") ", ptr " (msgSym "assertFailed") ", ptr %shownText)")
    (keepOr (codeSym "ERR_ASSERT") (msgSym "assertFailed") "%shownText" "raise")
    "raise:"
    (raiseText "ERR_ASSERT" "assertFailed" "%shownText")
    "}"
    ""
    "define internal void @rterr.refute(%Val %c, %Val %m, %Val %site) {"
    "entry:"
    "  %word = extractvalue %Val %c, 0"
    "  %tag = trunc i64 %word to i32"
    "  %isBool = icmp eq i32 %tag, 1"
    "  br i1 %isBool, label %count, label %type"
    "type:"
    "  %name = call ptr @rterr.tagName(i32 %tag)"
    (raiseText "ERR_TYPE" "refuteBool" "%name")
    "count:"
    "  %before = load i64, ptr @rterr.refuteCount"
    "  %after = add i64 %before, 1"
    "  store i64 %after, ptr @rterr.refuteCount"
    "  %bits = extractvalue %Val %c, 1"
    "  %held = icmp ne i64 %bits, 0"
    "  br i1 %held, label %fail, label %pass"
    "pass:"
    "  ret void"
    "fail:"
    "  %mword = extractvalue %Val %m, 0"
    "  %mtag = trunc i64 %mword to i32"
    "  %bare = icmp eq i32 %mtag, 0"
    "  br i1 %bare, label %held.bare, label %held.message"
    "held.bare:"
    (str "  call void @rterr.siteLine(%Val %site, ptr " (codeSym "ERR_REFUTE") ", ptr " (msgSym "refuteHeld") ", ptr null)")
    (keepOr (codeSym "ERR_REFUTE") (msgSym "refuteHeld") "null" "raise.bare")
    "raise.bare:"
    (raiseFixed "ERR_REFUTE" "refuteHeld")
    "held.message:"
    "  %shown = call %Val @asl_rt_format_val(%Val %m, i32 0, i32 8)"
    "  %shownText = call ptr @rterr.text(%Val %shown)"
    (str "  call void @rterr.siteLine(%Val %site, ptr " (codeSym "ERR_REFUTE") ", ptr " (msgSym "refuteFailed") ", ptr %shownText)")
    (keepOr (codeSym "ERR_REFUTE") (msgSym "refuteFailed") "%shownText" "raise.message")
    "raise.message:"
    (raiseText "ERR_REFUTE" "refuteFailed" "%shownText")
    "}"
    ""
    "define internal i1 @rterr.keep(%Val %site, ptr %code, ptr %format, ptr %arg) {"
    "entry:"
    "  %msg = alloca [4096 x i8]"
    "  %line = alloca [8192 x i8]"
    "  %on = load i1, ptr @rterr.keepGoing"
    "  br i1 %on, label %check, label %no"
    "check:"
    "  %slot = call ptr @aslHandlerSlot()"
    "  %handler = load ptr, ptr %slot"
    "  %caught = icmp ne ptr %handler, null"
    "  br i1 %caught, label %no, label %count"
    "count:"
    "  %before = load i64, ptr @rterr.failCount"
    "  %after = add i64 %before, 1"
    "  store i64 %after, ptr @rterr.failCount"
    "  %word = extractvalue %Val %site, 0"
    "  %tag = trunc i64 %word to i32"
    "  %named = icmp eq i32 %tag, 5"
    "  br i1 %named, label %yes, label %bare"
    "bare:"
    "  %shown = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %msg, i64 4096, ptr %format, ptr %arg)"
    "  %written = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %line, i64 8192, ptr @.rterr.siteFormat, ptr @.rterr.noSite, ptr %code, ptr %msg)"
    "  %len = call i64 @strlen(ptr %line)"
    "  %flushed = call i32 @fflush(ptr null)"
    "  call void @rterr.freshLine()"
    "  call void @rterr.writeAll(i32 2, ptr %line, i64 %len)"
    "  br label %yes"
    "yes:"
    "  ret i1 true"
    "no:"
    "  ret i1 false"
    "}"
    ""
    "define internal void @rterr.freshLine() {"
    "entry:"
    "  %on = load i1, ptr @rterr.keepGoing"
    "  br i1 %on, label %emit, label %done"
    "emit:"
    "  call void @rterr.writeAll(i32 2, ptr @.rterr.nl, i64 1)"
    "  br label %done"
    "done:"
    "  ret void"
    "}"
    ""
    "define internal void @rterr.siteLine(%Val %site, ptr %code, ptr %format, ptr %arg) {"
    "entry:"
    "  %msg = alloca [4096 x i8]"
    "  %line = alloca [8192 x i8]"
    "  %word = extractvalue %Val %site, 0"
    "  %tag = trunc i64 %word to i32"
    "  %named = icmp eq i32 %tag, 5"
    "  %testing = load i1, ptr @rterr.siteReport"
    "  %wanted = and i1 %named, %testing"
    "  br i1 %wanted, label %check, label %done"
    "check:"
    "  %slot = call ptr @aslHandlerSlot()"
    "  %handler = load ptr, ptr %slot"
    "  %caught = icmp ne ptr %handler, null"
    "  br i1 %caught, label %done, label %emit"
    "emit:"
    "  %where = call ptr @rterr.text(%Val %site)"
    "  %shown = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %msg, i64 4096, ptr %format, ptr %arg)"
    "  %written = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %line, i64 8192, ptr @.rterr.siteFormat, ptr %where, ptr %code, ptr %msg)"
    "  %len = call i64 @strlen(ptr %line)"
    "  %flushed = call i32 @fflush(ptr null)"
    "  call void @rterr.freshLine()"
    "  call void @rterr.writeAll(i32 2, ptr %line, i64 %len)"
    "  br label %done"
    "done:"
    "  ret void"
    "}"
    ""
    "define internal void @rterr.report() {"
    "entry:"
    "  %buf = alloca [128 x i8]"
    "  store i8 0, ptr %buf"
    "  %asserts = load i64, ptr @rterr.assertCount"
    "  %refutes = load i64, ptr @rterr.refuteCount"
    "  %on = load i1, ptr @rterr.keepGoing"
    "  br i1 %on, label %kept, label %plain"
    "kept:"
    "  call void @rterr.writeAll(i32 2, ptr @.rterr.nl, i64 1)"
    "  %failed = load i64, ptr @rterr.failCount"
    "  %keptLen = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %buf, i64 128, ptr @.rterr.keptReport, i64 %asserts, i64 %refutes, i64 %failed)"
    "  br label %write"
    "plain:"
    "  %written = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %buf, i64 128, ptr @.rterr.reportLine, i64 %asserts, i64 %refutes)"
    "  br label %write"
    "write:"
    "  %len = call i64 @strlen(ptr %buf)"
    "  call void @rterr.writeAll(i32 2, ptr %buf, i64 %len)"
    "  ret void"
    "}"
    ""
    "define internal void @rterr.reportInit() {"
    "entry:"
    "  %env = call ptr @getenv(ptr @.rterr.reportEnv)"
    "  %set = icmp ne ptr %env, null"
    "  br i1 %set, label %check, label %done"
    "check:"
    "  %first = load i8, ptr %env"
    "  %one = icmp eq i8 %first, 49"
    "  br i1 %one, label %install, label %done"
    "install:"
    "  %rc = call i32 @atexit(ptr @rterr.report)"
    "  store i1 true, ptr @rterr.siteReport"
    "  %uc = call i32 @unsetenv(ptr @.rterr.reportEnv)"
    "  %keepEnv = call ptr @getenv(ptr @.rterr.keepEnv)"
    "  %keepSet = icmp ne ptr %keepEnv, null"
    "  br i1 %keepSet, label %keepCheck, label %installed"
    "keepCheck:"
    "  %keepFirst = load i8, ptr %keepEnv"
    "  %keepOne = icmp eq i8 %keepFirst, 49"
    "  store i1 %keepOne, ptr @rterr.keepGoing"
    "  %ku = call i32 @unsetenv(ptr @.rterr.keepEnv)"
    "  br label %installed"
    "installed:"
    "  %failed = icmp ne i32 %rc, 0"
    "  br i1 %failed, label %fail, label %done"
    "fail:"
    (raiseFixed "ERR_INTERNAL" "reportFailed")
    "done:"
    "  ret void"
    "}"))

(schema PieceScan (:f done (List (Pair String String))) (:f name String) (:f body (List String)))

(schema RefPiece (:f name String) (:f body String) (:f keys (List String)) (:f plain Bool))

fn pieceName line: String -> String
  (let [(at (optionOr (stringIndexOf line "@") 0))
        (rest (optionOr (stringSlice line at (stringLength line)) ""))
        (stop (if (stringStartsWith? line "@")
                (optionOr (stringIndexOf rest " = ") (stringLength rest))
                (optionOr (stringIndexOf rest "(") (stringLength rest))))]
    (optionOr (stringSlice rest 0 stop) rest))

fn scanLine acc: PieceScan line: String -> PieceScan
  (cond
    ((not (stringEmpty? acc.name))
      (if (= line "}")
        (PieceScan :done (cons (pair acc.name (stringJoin (listReverse (cons line acc.body)) "\n")) acc.done) :name "" :body (list))
        (with acc :body (cons line acc.body))))
    ((stringStartsWith? line "define ") (with acc :name (pieceName line) :body (list line)))
    ((stringStartsWith? line "@") (PieceScan :done (cons (pair (pieceName line) line) acc.done) :name "" :body (list)))
    (else acc))

fn piecesOf lines: (List String) -> (List (Pair String String))
  (listReverse (fold scanLine (PieceScan :done (list) :name "" :body (list)) (stringSplit (stringJoin lines "\n") "\n")).done)

fn refDelimiters -> (List String)
  (list "(" ")" "," " " "]" "\n")

fn refStop? c: Int64 -> Bool
  (or (= c 64) (or (= c 40) (or (= c 41) (or (= c 44) (or (= c 32) (or (= c 93) (= c 10)))))))

fn refEnd b: Bytes n: Int64 j: Int64 -> Int64
  (cond
    ((>= j n) n)
    ((refStop? (bytesGet b j)) j)
    (else (refEnd b n (+ j 1))))

; (:m :ref COMPILEHOT :do "refNextAt: the byte scan over the whole definitions text is a three-argument loop (index of the next @, or n), not refKeysFrom's six-argument one")
fn refNextAt b: Bytes n: Int64 i: Int64 -> Int64
  (cond
    ((>= i n) n)
    ((= (bytesGet b i) 64) i)
    (else (refNextAt b n (+ i 1))))

fn refAdd acc: (HashMap String Bool) k: String -> (HashMap String Bool)
  (if (hashMapHas? acc k) acc (hashMapSet acc k true))

fn refKeysFrom text: String b: Bytes n: Int64 endNl: Bool i: Int64 acc: (HashMap String Bool) -> (HashMap String Bool)
  (cond
    ((>= i n) acc)
    ((!= (bytesGet b i) 64) (refKeysFrom text b n endNl (refNextAt b n (+ i 1)) acc))
    (else (let [(j (refEnd b n (+ i 1)))]
            (cond
              ((and (< j n) (!= (bytesGet b j) 64)) (refKeysFrom text b n endNl (refNextAt b n (+ j 1)) (refAdd acc (optionOr (stringSlice text i (+ j 1)) ""))))
              ((and (>= j n) endNl) (refAdd acc (str (optionOr (stringSlice text i n) "") "\n")))
              (else (refKeysFrom text b n endNl (refNextAt b n j) acc))))))

fn refKeysInto acc: (HashMap String Bool) text: String endNl: Bool -> (HashMap String Bool)
  (let [(b (stringToBytes text))]
    (refKeysFrom text b (bytesLength b) endNl 0 acc))

fn refKeys text: String -> (HashMap String Bool)
  (refKeysInto (hashMapEmpty) text false)

fn refKeysJoin acc: (HashMap String Bool) chunks: (List String) -> (HashMap String Bool)
  (match (listHead chunks)
    ((none) acc)
    ((some c) (let [(rest (optionOr (listTail chunks) (list)))]
                (refKeysJoin (refKeysInto acc c (not (listEmpty? rest))) rest))))

; (:m :ref TEXTPASS :do "refKeysMore: keys of chunks that are followed by more text, added to keys already computed; the module's chunk list grows by appending (format helpers, reached pieces), so its key map is extended instead of rescanning every chunk")
fn refKeysMore acc: (HashMap String Bool) chunks: (List String) -> (HashMap String Bool)
  (fold (fn [(m (HashMap String Bool)) (c String)] -> (HashMap String Bool) (refKeysInto m c true)) acc chunks)

fn refKeysUnion acc: (HashMap String Bool) more: (HashMap String Bool) -> (HashMap String Bool)
  (hashMapFold more acc (fn [(m (HashMap String Bool)) (k String) (v Bool)] -> (HashMap String Bool) (hashMapSet m k true)))

fn tailSuffix rev: (List String) acc: (List String) size: Int64 -> (List String)
  (match (listHead rev)
    ((none) acc)
    ((some c) (if (>= size 256)
                acc
                (tailSuffix (optionOr (listTail rev) (list)) (cons c acc) (+ size (+ (stringLength c) 1))))))

fn tailOfJoin chunks: (List String) -> String
  (tailOf (stringJoin (tailSuffix (listReverse chunks) (list) 0) "\n"))

fn refFirstFrom text: String b: Bytes n: Int64 i: Int64 -> (Option String)
  (cond
    ((>= i n) (none))
    ((!= (bytesGet b i) 64) (refFirstFrom text b n (+ i 1)))
    (else (let [(j (refEnd b n (+ i 1)))]
            (if (and (< j n) (!= (bytesGet b j) 64))
              (stringSlice text i (+ j 1))
              (refFirstFrom text b n j)))))

fn refFirstKey text: String -> (Option String)
  (let [(b (stringToBytes text))]
    (refFirstFrom text b (bytesLength b) 0))

fn refPlain? name: String -> Bool
  (and (stringStartsWith? name "@")
       (let [(b (stringToBytes name))]
         (= (refEnd b (bytesLength b) 1) (bytesLength b))))

fn refPiece delims: (List String) p: (Pair String String) -> RefPiece
  (RefPiece :name (pairFirst p) :body (pairSecond p) :keys (map (fn [(d String)] -> String (str (pairFirst p) d)) delims) :plain (refPlain? (pairFirst p)))

fn refPieces delims: (List String) pieces: (List (Pair String String)) -> (List RefPiece)
  (map (fn [(p (Pair String String))] -> RefPiece (refPiece delims p)) pieces)

fn refersVia? keys: (HashMap String Bool) text: String p: RefPiece -> Bool
  (if p.plain
    (listAny? (fn [(k String)] -> Bool (hashMapHas? keys k)) p.keys)
    (listAny? (fn [(k String)] -> Bool (stringContains? text k)) p.keys))

fn tailOf text: String -> String
  (optionOr (stringSlice text (if (> (stringLength text) 256) (- (stringLength text) 256) 0) (stringLength text)) text)

fn refClose text: String chosen: (Map String Bool) pieces: (List RefPiece) -> (Map String Bool)
  (refCloseStep (refKeys text) text (tailOf text) chosen pieces)

fn refCloseStep keys: (HashMap String Bool) text: String tail: String chosen: (Map String Bool) pieces: (List RefPiece) -> (Map String Bool)
  (let [(fresh (filter (fn [(p RefPiece)] -> Bool (and (not (mapHas? chosen p.name)) (refersVia? keys text p))) pieces))]
    (if (listEmpty? fresh)
      chosen
      (refClose (str tail "\n" (stringJoin (map (fn [(p RefPiece)] -> String p.body) fresh) "\n"))
                (fold (fn [(m (Map String Bool)) (p RefPiece)] -> (Map String Bool) (mapSet m p.name true)) chosen fresh)
                pieces)))

fn refCloseJoin chunks: (List String) pieces: (List RefPiece) -> (Map String Bool)
  (refCloseStep (refKeysJoin (hashMapEmpty) chunks)
                (if (listAll? (fn [(p RefPiece)] -> Bool p.plain) pieces) "" (stringJoin chunks "\n"))
                (tailOfJoin chunks) (mapEmpty) pieces)

fn refCloseJoinKeys keys: (HashMap String Bool) chunks: (List String) pieces: (List RefPiece) -> (Map String Bool)
  (refCloseStep keys
                (if (listAll? (fn [(p RefPiece)] -> Bool p.plain) pieces) "" (stringJoin chunks "\n"))
                (tailOfJoin chunks) (mapEmpty) pieces)

fn rtErrorDefinitionsJoinKeys pieces: (List RefPiece) keys: (HashMap String Bool) chunks: (List String) -> (List String)
  (rtErrorChosen pieces (refCloseJoinKeys keys chunks pieces))

fn rtErrorPieces -> (List RefPiece)
  (refPieces (refDelimiters) (piecesOf (listAppend (listAppend (rtErrorCoreLlvm) (rtErrorValueLlvm)) (valrt/rtValueLlvm))))

fn rtErrorChosen pieces: (List RefPiece) chosen: (Map String Bool) -> (List String)
  (map (fn [(p RefPiece)] -> String (if (stringStartsWith? p.body "@") p.body (str "\n" p.body)))
       (filter (fn [(p RefPiece)] -> Bool (mapHas? chosen p.name)) pieces))

fn rtErrorDefinitionsJoin pieces: (List RefPiece) chunks: (List String) -> (List String)
  (rtErrorChosen pieces (refCloseJoin chunks pieces))

fn rtErrorDefinitionsWith pieces: (List RefPiece) text: String -> (List String)
  (let [(chosen (refClose text (mapEmpty) pieces))]
    (map (fn [(p RefPiece)] -> String (if (stringStartsWith? p.body "@") p.body (str "\n" p.body)))
         (filter (fn [(p RefPiece)] -> Bool (mapHas? chosen p.name)) pieces)))

fn rtErrorDefinitions text: String -> (List String)
  (rtErrorDefinitionsWith (rtErrorPieces) text)
