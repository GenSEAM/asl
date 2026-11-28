(module asl-target-llvm/cpuProfile
  :x [profileText abiOf withFramePointer bufferWords hz]
  :i [])

; (:m :ref PROF-SAMPLE :do "the cpuProfile build samples the running thread at 1 kHz with SIGPROF and ITIMER_PROF, walks frame pointers into a preallocated buffer from the handler, and at exit names each address and prints the top 20 functions by self samples plus folded stacks for flamegraphs; it is a text pass run only in that mode, so no other build carries profiler code")

; (:m :ref PROF-SAMPLE :do "ucontext and sigaction offsets per triple: Darwin keeps a pointer to the machine context at uc+48 and a 16-byte sigaction, glibc keeps the context inline and a 152-byte sigaction with the flags at 136; Linux has no async-signal-safe stack-top query, so the walk there is bounded by sp + 1 GiB, the body thread's stack size")
schema Abi
  darwin: Bool
  mcAt: Int64
  fp: Int64
  sp: Int64
  pc: Int64
  saMask: Int64
  saFlags: Int64
  flags: Int64
  openFlags: Int64

schema Fn
  ref: String
  name: String

schema Scan
  fns: (List Fn)
  known: (Map String Bool)
  triple: String
  out: (List String)

fn hz -> Int64
  1000

fn bufferWords -> Int64
  2097152

fn depth -> Int64
  64

fn foreignCap -> Int64
  4096

fn cacheSlots -> Int64
  65536

fn abiOf triple: String -> (Option Abi)
  (cond
    ((or (stringStartsWith? triple "arm64-apple") (= triple "darwin-arm64")) (some (Abi :darwin true :mcAt 48 :fp 248 :sp 264 :pc 272 :saMask 8 :saFlags 12 :flags 66 :openFlags 1537)))
    ((stringStartsWith? triple "x86_64-apple") (some (Abi :darwin true :mcAt 48 :fp 64 :sp 72 :pc 144 :saMask 8 :saFlags 12 :flags 66 :openFlags 1537)))
    ((or (stringStartsWith? triple "x86_64-unknown-linux") (= triple "linux-x86_64")) (some (Abi :darwin false :mcAt -1 :fp 120 :sp 160 :pc 168 :saMask 8 :saFlags 136 :flags 268435460 :openFlags 577)))
    ((or (stringStartsWith? triple "aarch64-unknown-linux") (= triple "linux-aarch64")) (some (Abi :darwin false :mcAt -1 :fp 416 :sp 432 :pc 440 :saMask 8 :saFlags 136 :flags 268435460 :openFlags 577)))
    (else (none)))

fn lines xs: (List String) -> String
  (stringJoin xs "\n")

fn after s: String sep: String -> String
  (match (stringIndexOf s sep)
    ((none) "")
    ((some at) (optionOr (stringSlice s (+ at (stringLength sep)) (stringLength s)) "")))

fn before s: String sep: String -> String
  (match (stringIndexOf s sep)
    ((none) s)
    ((some at) (optionOr (stringSlice s 0 at) s)))

fn refOf header: String -> String
  (str "@" (before (after header "@") "("))

fn demangled name: String -> String
  (stringReplace (fold (fn [(s String) (p (Pair String String))] -> String (stringReplace s (pairFirst p) (pairSecond p)))
                       (stringReplace name "\"" "")
                       (list (pair "$2F" "/") (pair "$2D" "-") (pair "$2E" ".") (pair "$3F" "?") (pair "$21" "!") (pair "$5F" "_") (pair "$22" "'")))
                 "$24" "$")

fn closeAt s: String i: Int64 open: Int64 -> (Option Int64)
  (if (>= i (stringLength s))
    (none)
    (let [(c (optionOr (stringSlice s i (+ i 1)) ""))]
      (cond
        ((= c "(") (closeAt s (+ i 1) (+ open 1)))
        ((and (= c ")") (= open 1)) (some i))
        ((= c ")") (closeAt s (+ i 1) (- open 1)))
        (else (closeAt s (+ i 1) open)))))

; (:m :ref PROF-SAMPLE :do "the frame-pointer attribute goes right after the parameter list, where function attributes start, so a define line with an attribute group, section or personality stays valid; a line whose list does not close is left as it was")
fn withFramePointer header: String -> String
  (match (stringIndexOf header "@")
    ((none) header)
    ((some at)
      (match (stringIndexOf (optionOr (stringSlice header at (stringLength header)) "") "(")
        ((none) header)
        ((some rel)
          (match (closeAt header (+ at rel) 0)
            ((none) header)
            ((some close) (str (optionOr (stringSlice header 0 (+ close 1)) "") " \"frame-pointer\"=\"all\"" (optionOr (stringSlice header (+ close 1) (stringLength header)) ""))))))))

fn groupWithAll l: String -> String
  (stringReplace (stringReplace l "\"frame-pointer\"=\"none\"" "\"frame-pointer\"=\"all\"") "\"frame-pointer\"=\"non-leaf\"" "\"frame-pointer\"=\"all\"")

fn ctorEntry -> String
  "{ i32, ptr, ptr } { i32 65535, ptr @aslCpu.start, ptr null }"

; (:m :ref PROF-SAMPLE :do "a program that already has constructors (the RC modes register their stats report) gets one more entry in the same appending array, since a module may define it only once")
fn withCtor l: String -> String
  (let [(n (stringToInt64 (before (after l "appending global [") " x ")))]
    (match n
      ((none) l)
      ((some count) (str "@llvm.global_ctors = appending global [" (+ count 1) " x " (before (after (after l "appending global [") " x ") "] [") "] [" (ctorEntry) ", " (after l "] [")))))

fn scanLine acc: Scan l: String -> Scan
  (cond
    ((stringStartsWith? l "define ")
      (let [(ref (refOf l))
            (own (stringStartsWith? ref "@aslCpu."))]
        (Scan :fns (if own acc.fns (cons (Fn :ref ref :name (demangled (optionOr (stringSlice ref 1 (stringLength ref)) ""))) acc.fns))
              :known (mapSet acc.known ref true) :triple acc.triple :out (cons (withFramePointer l) acc.out))))
    ((stringStartsWith? l "declare ") (Scan :fns acc.fns :known (mapSet acc.known (refOf l) true) :triple acc.triple :out (cons l acc.out)))
    ((stringStartsWith? l "attributes #") (Scan :fns acc.fns :known acc.known :triple acc.triple :out (cons (groupWithAll l) acc.out)))
    ((stringStartsWith? l "target triple = \"") (Scan :fns acc.fns :known acc.known :triple (before (after l "\"") "\"") :out (cons l acc.out)))
    ((stringStartsWith? l "@llvm.global_ctors = appending global [") (Scan :fns acc.fns :known (mapSet acc.known "@llvm.global_ctors" true) :triple acc.triple :out (cons (withCtor l) acc.out)))
    (else (Scan :fns acc.fns :known acc.known :triple acc.triple :out (cons l acc.out))))

fn cStr name: String text: String -> String
  (str name " = private unnamed_addr constant [" (+ (stringLength text) 1) " x i8] c\"" (stringReplace (stringReplace (stringReplace text "\\" "\\5C") "\"" "\\22") "\n" "\\0A") "\\00\"")

fn decls known: (Map String Bool) darwin: Bool -> (List String)
  (filter (fn [(d String)] -> Bool (not (mapHas? known (refOf d))))
          (listAppend
            (list "declare i32 @sigaction(i32, ptr, ptr)" "declare i32 @sigemptyset(ptr)" "declare i32 @setitimer(i32, ptr, ptr)"
                  "declare i32 @atexit(ptr)" "declare i32 @dprintf(i32, ptr, ...)" "declare ptr @getenv(ptr)" "declare i32 @open(ptr, i32, ...)"
                  "declare i32 @close(i32)" "declare i64 @write(i32, ptr, i64)" "declare i64 @strlen(ptr)" "declare i32 @snprintf(ptr, i64, ptr, ...)"
                  "declare i32 @dladdr(ptr, ptr)" "declare ptr @malloc(i64)" "declare i32 @getrusage(i32, ptr)" "declare i32 @sscanf(ptr, ptr, ...)" "declare ptr @strstr(ptr, ptr)" "declare void @llvm.memcpy.p0.p0.i64(ptr, ptr, i64, i1)")
            (if darwin (list "declare ptr @pthread_self()" "declare ptr @pthread_get_stackaddr_np(ptr)") (list))))

fn dataLines fns: (List Fn) -> (List String)
  (let [(n (listLength fns))
        (idx (range 0 n))
        (slots (+ n (+ (foreignCap) 1)))]
    (listAppend
      (list "@aslCpu.on = internal global i32 0, align 4"
            (str "@aslCpu.buf = internal global [" (bufferWords) " x i64] zeroinitializer, align 8")
            "@aslCpu.used = internal global i64 0, align 8"
            "@aslCpu.dropped = internal global i64 0, align 8"
            "@aslCpu.sa = internal global [256 x i8] zeroinitializer, align 8"
            "@aslCpu.timer = internal global [4 x i64] zeroinitializer, align 8"
            "@aslCpu.dl = internal global [4 x ptr] zeroinitializer, align 8"
            (str "@aslCpu.sorted = internal global [" n " x i64] zeroinitializer, align 8")
            (str "@aslCpu.order = internal global [" n " x i64] zeroinitializer, align 8")
            (str "@aslCpu.cacheKey = internal global [" (cacheSlots) " x i64] zeroinitializer, align 8")
            (str "@aslCpu.cacheVal = internal global [" (cacheSlots) " x i64] zeroinitializer, align 8")
            (str "@aslCpu.fsaddr = internal global [" (foreignCap) " x i64] zeroinitializer, align 8")
            (str "@aslCpu.fname = internal global [" (foreignCap) " x ptr] zeroinitializer, align 8")
            "@aslCpu.nforeign = internal global i64 0, align 8"
            (str "@aslCpu.self = internal global [" slots " x i64] zeroinitializer, align 8")
            (str "@aslCpu.total = internal global [" slots " x i64] zeroinitializer, align 8")
            (str "@aslCpu.stamp = internal global [" slots " x i64] zeroinitializer, align 8")
            (str "@aslCpu.printed = internal global [" slots " x i8] zeroinitializer, align 1")
            "@aslCpu.out = internal global [65536 x i8] zeroinitializer, align 1"
            "@aslCpu.outLen = internal global i64 0, align 8"
            "@aslCpu.num = internal global [32 x i8] zeroinitializer, align 1"
            (cStr "@aslCpu.headFmt" "(:cpuProfile :samples %llu :cpuMs %llu :hz %llu :hzRequested %llu :dropped %llu :sites %llu)\n")
            (cStr "@aslCpu.rowFmt" "(:cpuSite :rank %llu :fn \"%s\" :self %llu :total %llu :selfPct %llu.%llu :totalPct %llu.%llu)\n")
            (cStr "@aslCpu.footFmt" "(:cpuProfile :shown %llu :total %llu :page %llu :pages %llu :hidden %llu :hiddenPct %llu.%llu :next \"%s\")\n")
            (cStr "@aslCpu.nextFmt" "asl profile show %s --page %llu%s")
            (cStr "@aslCpu.foldFmt" "%s.folded")
            (cStr "@aslCpu.strFmt" "%s")
            (cStr "@aslCpu.viewFmt" "%lld %lld %lld %lld %lld")
            (cStr "@aslCpu.empty" "")
            (cStr "@aslCpu.viewVar" "ASL_CPU_PROFILE_VIEW")
            (cStr "@aslCpu.fnVar" "ASL_CPU_PROFILE_FN")
            (cStr "@aslCpu.nextVar" "ASL_CPU_PROFILE_NEXT")
            "@aslCpu.ru = internal global [32 x i64] zeroinitializer, align 8"
            "@aslCpu.view = internal global [5 x i64] [i64 20, i64 1, i64 5, i64 0, i64 0], align 8"
            "@aslCpu.headBuf = internal global [512 x i8] zeroinitializer, align 1"
            "@aslCpu.pathBuf = internal global [4096 x i8] zeroinitializer, align 1"
            "@aslCpu.nextBuf = internal global [8192 x i8] zeroinitializer, align 1"
            (str "@aslCpu.rank = internal global [" slots " x i64] zeroinitializer, align 8")
            (cStr "@aslCpu.failFmt" "(:cpuProfile :error \"cannot open the folded stacks file %s\")\n")
            (cStr "@aslCpu.countFmt" " %llu\n")
            (cStr "@aslCpu.semi" ";")
            (cStr "@aslCpu.unknown" "?")
            (cStr "@aslCpu.outVar" "ASL_CPU_PROFILE_OUT"))
      (listAppend
        (map (fn [(i Int64)] -> String (cStr (str "@aslCpu.n." i) (match (listGet fns i) ((none) "?") ((some f) f.name)))) idx)
        (list (str "@aslCpu.addrs = internal constant [" n " x ptr] " (if (= n 0) "zeroinitializer" (str "[" (stringJoin (map (fn [(f Fn)] -> String (str "ptr " f.ref)) fns) ", ") "]")))
              (str "@aslCpu.names = internal constant [" n " x ptr] " (if (= n 0) "zeroinitializer" (str "[" (stringJoin (map (fn [(i Int64)] -> String (str "ptr @aslCpu.n." i)) idx) ", ") "]")))))))

fn contextLines a: Abi -> (List String)
  (listAppend
    (if (< a.mcAt 0)
      (list "  %mc = getelementptr i8, ptr %uc, i64 0")
      (list (str "  %mcAt = getelementptr i8, ptr %uc, i64 " a.mcAt) "  %mc = load ptr, ptr %mcAt"))
    (listAppend
      (list (str "  %pcAt = getelementptr i8, ptr %mc, i64 " a.pc) "  %pc = load i64, ptr %pcAt"
            (str "  %fpAt = getelementptr i8, ptr %mc, i64 " a.fp) "  %fp0 = load i64, ptr %fpAt"
            (str "  %spAt = getelementptr i8, ptr %mc, i64 " a.sp) "  %sp = load i64, ptr %spAt"
            "  store i64 %pc, ptr %stk")
      (if a.darwin
        (list "  %self = call ptr @pthread_self()" "  %topP = call ptr @pthread_get_stackaddr_np(ptr %self)" "  %top = ptrtoint ptr %topP to i64")
        (list "  %top = add i64 %sp, 1073741824"))))

; (:m :ref PROF-SAMPLE :do "each frame record is (saved fp, return address); a link is followed only while it lies inside [sp, stack top), is 8-aligned and moves up the stack, so a garbage fp from code without frame pointers ends the walk instead of faulting; return addresses are stored minus one so a call at the end of a function names its caller")
fn walkLines -> (List String)
  (list "walk:"
        "  %n = phi i64 [ 1, %go ], [ %n1, %step ]"
        "  %fp = phi i64 [ %fp0, %go ], [ %next, %step ]"
        (str "  %roomy = icmp ult i64 %n, " (depth))
        "  %low = icmp uge i64 %fp, %sp"
        "  %end = add i64 %fp, 16"
        "  %high = icmp ule i64 %end, %top"
        "  %mis = and i64 %fp, 7"
        "  %aligned = icmp eq i64 %mis, 0"
        "  %c1 = and i1 %roomy, %low"
        "  %c2 = and i1 %c1, %high"
        "  %c3 = and i1 %c2, %aligned"
        "  br i1 %c3, label %read, label %keep"
        "read:"
        "  %frame = inttoptr i64 %fp to ptr"
        "  %next = load i64, ptr %frame"
        "  %raAt = getelementptr i8, ptr %frame, i64 8"
        "  %ra = load i64, ptr %raAt"
        "  %raZero = icmp eq i64 %ra, 0"
        "  br i1 %raZero, label %keep, label %step"
        "step:"
        "  %ra1 = sub i64 %ra, 1"
        "  %slot = getelementptr i64, ptr %stk, i64 %n"
        "  store i64 %ra1, ptr %slot"
        "  %n1 = add i64 %n, 1"
        "  %up = icmp ugt i64 %next, %fp"
        "  br i1 %up, label %walk, label %keep")

; (:m :ref PROF-SAMPLE :do "the handler is async-signal-safe: no allocation and no libc beyond pthread_self; the walk goes to a stack array, then one atomic add reserves count+1 words of the buffer so threads never interleave, and a sample that no longer fits is counted as dropped")
fn handlerLines a: Abi -> (List String)
  (listAppend
    (listAppend
      (list "define internal void @aslCpu.handler(i32 %sig, ptr %info, ptr %uc) {"
            "entry:"
            (str "  %stk = alloca [" (depth) " x i64], align 8")
            "  %on = load volatile i32, ptr @aslCpu.on"
            "  %off = icmp eq i32 %on, 0"
            "  br i1 %off, label %out, label %go"
            "go:")
      (listAppend (contextLines a) (cons "  br label %walk" (walkLines))))
    (list "keep:"
          "  %cnt = phi i64 [ %n, %walk ], [ %n, %read ], [ %n1, %step ]"
          "  %words = add i64 %cnt, 1"
          "  %at = atomicrmw add ptr @aslCpu.used, i64 %words monotonic"
          "  %endAt = add i64 %at, %words"
          (str "  %fits = icmp ule i64 %endAt, " (bufferWords))
          "  br i1 %fits, label %copy, label %drop"
          "drop:"
          "  %dropped = atomicrmw add ptr @aslCpu.dropped, i64 1 monotonic"
          "  br label %out"
          "copy:"
          "  %headAt = getelementptr i64, ptr @aslCpu.buf, i64 %at"
          "  store i64 %cnt, ptr %headAt"
          "  %first = add i64 %at, 1"
          "  br label %move"
          "move:"
          "  %j = phi i64 [ 0, %copy ], [ %j1, %move ]"
          "  %src = getelementptr i64, ptr %stk, i64 %j"
          "  %v = load i64, ptr %src"
          "  %dIx = add i64 %first, %j"
          "  %dst = getelementptr i64, ptr @aslCpu.buf, i64 %dIx"
          "  store i64 %v, ptr %dst"
          "  %j1 = add i64 %j, 1"
          "  %more = icmp ult i64 %j1, %cnt"
          "  br i1 %more, label %move, label %out"
          "out:"
          "  ret void"
          "}"))

fn startLines a: Abi -> (List String)
  (list "define internal void @aslCpu.start() {"
        "entry:"
        "  store ptr @aslCpu.handler, ptr @aslCpu.sa"
        (str "  %maskAt = getelementptr i8, ptr @aslCpu.sa, i64 " a.saMask)
        "  %emptied = call i32 @sigemptyset(ptr %maskAt)"
        (str "  %flagsAt = getelementptr i8, ptr @aslCpu.sa, i64 " a.saFlags)
        (str "  store i32 " a.flags ", ptr %flagsAt")
        "  %set = call i32 @sigaction(i32 27, ptr @aslCpu.sa, ptr null)"
        "  %registered = call i32 @atexit(ptr @aslCpu.report)"
        "  store volatile i32 1, ptr @aslCpu.on"
        "  %intervalAt = getelementptr i8, ptr @aslCpu.timer, i64 8"
        (str "  store i32 " (/ 1000000 (hz)) ", ptr %intervalAt")
        "  %valueAt = getelementptr i8, ptr @aslCpu.timer, i64 24"
        (str "  store i32 " (/ 1000000 (hz)) ", ptr %valueAt")
        "  %armed = call i32 @setitimer(i32 2, ptr @aslCpu.timer, ptr null)"
        "  ret void"
        "}")

fn sortLines n: Int64 -> (List String)
  (if (= n 0) (list "define internal void @aslCpu.sort() {" "entry:" "  ret void" "}") (sortLoopLines n))

fn sortLoopLines n: Int64 -> (List String)
  (list "define internal void @aslCpu.sort() {"
        "entry:"
        "  br label %fill"
        "fill:"
        "  %i = phi i64 [ 0, %entry ], [ %i1, %fill ]"
        "  %ap = getelementptr ptr, ptr @aslCpu.addrs, i64 %i"
        "  %a = load ptr, ptr %ap"
        "  %ai = ptrtoint ptr %a to i64"
        "  %sp = getelementptr i64, ptr @aslCpu.sorted, i64 %i"
        "  store i64 %ai, ptr %sp"
        "  %op = getelementptr i64, ptr @aslCpu.order, i64 %i"
        "  store i64 %i, ptr %op"
        "  %i1 = add i64 %i, 1"
        (str "  %filling = icmp ult i64 %i1, " n)
        "  br i1 %filling, label %fill, label %outer"
        "outer:"
        "  %k = phi i64 [ 1, %fill ], [ %k1, %placed ]"
        (str "  %go = icmp ult i64 %k, " n)
        "  br i1 %go, label %pick, label %done"
        "pick:"
        "  %kp = getelementptr i64, ptr @aslCpu.sorted, i64 %k"
        "  %key = load i64, ptr %kp"
        "  %kop = getelementptr i64, ptr @aslCpu.order, i64 %k"
        "  %kid = load i64, ptr %kop"
        "  br label %shift"
        "shift:"
        "  %j = phi i64 [ %k, %pick ], [ %jm, %moved ]"
        "  %jz = icmp eq i64 %j, 0"
        "  br i1 %jz, label %placed, label %cmp"
        "cmp:"
        "  %jm = sub i64 %j, 1"
        "  %pp = getelementptr i64, ptr @aslCpu.sorted, i64 %jm"
        "  %pv = load i64, ptr %pp"
        "  %gt = icmp ugt i64 %pv, %key"
        "  br i1 %gt, label %moved, label %placed"
        "moved:"
        "  %dp = getelementptr i64, ptr @aslCpu.sorted, i64 %j"
        "  store i64 %pv, ptr %dp"
        "  %pop = getelementptr i64, ptr @aslCpu.order, i64 %jm"
        "  %po = load i64, ptr %pop"
        "  %dop = getelementptr i64, ptr @aslCpu.order, i64 %j"
        "  store i64 %po, ptr %dop"
        "  br label %shift"
        "placed:"
        "  %at = getelementptr i64, ptr @aslCpu.sorted, i64 %j"
        "  store i64 %key, ptr %at"
        "  %aot = getelementptr i64, ptr @aslCpu.order, i64 %j"
        "  store i64 %kid, ptr %aot"
        "  %k1 = add i64 %k, 1"
        "  br label %outer"
        "done:"
        "  ret void"
        "}")

; (:m :ref PROF-SAMPLE :do "an address names the ASL function with the greatest start at or below it, unless dladdr knows a closer symbol (runtime C, libc), which then gets one of 512 foreign ids by its start address; the rest is ?")
fn lookupLines n: Int64 -> (List String)
  (let [(unknown (+ n (foreignCap)))]
    (list "define internal i64 @aslCpu.lookup(i64 %pc) {"
          "entry:"
          "  br label %bs"
          "bs:"
          "  %lo = phi i64 [ 0, %entry ], [ %lo1, %bsStep ]"
          (str "  %hi = phi i64 [ " n ", %entry ], [ %hi1, %bsStep ]")
          "  %open = icmp ult i64 %lo, %hi"
          "  br i1 %open, label %bsStep, label %found"
          "bsStep:"
          "  %sum = add i64 %lo, %hi"
          "  %mid = lshr i64 %sum, 1"
          "  %mp = getelementptr i64, ptr @aslCpu.sorted, i64 %mid"
          "  %mv = load i64, ptr %mp"
          "  %le = icmp ule i64 %mv, %pc"
          "  %mid1 = add i64 %mid, 1"
          "  %lo1 = select i1 %le, i64 %mid1, i64 %lo"
          "  %hi1 = select i1 %le, i64 %hi, i64 %mid"
          "  br label %bs"
          "found:"
          "  %has = icmp ne i64 %lo, 0"
          "  %ix = sub i64 %lo, 1"
          "  %ixs = select i1 %has, i64 %ix, i64 0"
          "  %ap = getelementptr i64, ptr @aslCpu.sorted, i64 %ixs"
          "  %aaddr0 = load i64, ptr %ap"
          "  %aaddr = select i1 %has, i64 %aaddr0, i64 0"
          "  %oip = getelementptr i64, ptr @aslCpu.order, i64 %ixs"
          "  %oid = load i64, ptr %oip"
          (str "  %aslId = select i1 %has, i64 %oid, i64 " unknown)
          "  %pcp = inttoptr i64 %pc to ptr"
          "  %ok = call i32 @dladdr(ptr %pcp, ptr @aslCpu.dl)"
          "  %okb = icmp ne i32 %ok, 0"
          "  br i1 %okb, label %named, label %asl"
          "named:"
          "  %snp = getelementptr i8, ptr @aslCpu.dl, i64 16"
          "  %sn = load ptr, ptr %snp"
          "  %sap = getelementptr i8, ptr @aslCpu.dl, i64 24"
          "  %sa = load ptr, ptr %sap"
          "  %sai = ptrtoint ptr %sa to i64"
          "  %snull = icmp eq ptr %sn, null"
          "  %closer = icmp uge i64 %aaddr, %sai"
          "  %useAsl1 = and i1 %has, %closer"
          "  %useAsl = or i1 %useAsl1, %snull"
          "  br i1 %useAsl, label %asl, label %foreign"
          "asl:"
          "  ret i64 %aslId"
          "foreign:"
          "  %nf = load i64, ptr @aslCpu.nforeign"
          "  br label %fscan"
          "fscan:"
          "  %f = phi i64 [ 0, %foreign ], [ %f1, %fnext ]"
          "  %fin = icmp ult i64 %f, %nf"
          "  br i1 %fin, label %fcmp, label %fadd"
          "fcmp:"
          "  %fp = getelementptr i64, ptr @aslCpu.fsaddr, i64 %f"
          "  %fv = load i64, ptr %fp"
          "  %same = icmp eq i64 %fv, %sai"
          "  br i1 %same, label %fhit, label %fnext"
          "fnext:"
          "  %f1 = add i64 %f, 1"
          "  br label %fscan"
          "fhit:"
          (str "  %hitId = add i64 %f, " n)
          "  ret i64 %hitId"
          "fadd:"
          (str "  %room = icmp ult i64 %nf, " (foreignCap))
          "  br i1 %room, label %fnew, label %funknown"
          "fnew:"
          "  %np = getelementptr i64, ptr @aslCpu.fsaddr, i64 %nf"
          "  store i64 %sai, ptr %np"
          "  %nnp = getelementptr ptr, ptr @aslCpu.fname, i64 %nf"
          "  %dn = call ptr @aslCpu.demangle(ptr %sn)"
          "  store ptr %dn, ptr %nnp"
          "  %nf1 = add i64 %nf, 1"
          "  store i64 %nf1, ptr @aslCpu.nforeign"
          (str "  %newId = add i64 %nf, " n)
          "  ret i64 %newId"
          "funknown:"
          (str "  ret i64 " unknown)
          "}"))

fn resolveLines n: Int64 -> (List String)
  (list "define internal i64 @aslCpu.resolve(i64 %pc) {"
        "entry:"
        "  %zero = icmp eq i64 %pc, 0"
        "  br i1 %zero, label %nothing, label %hash"
        "nothing:"
        (str "  ret i64 " (+ n (foreignCap)))
        "hash:"
        "  %h0 = mul i64 %pc, -7046029254386353131"
        "  %h1 = lshr i64 %h0, 48"
        "  br label %probe"
        "probe:"
        "  %h = phi i64 [ %h1, %hash ], [ %hn, %next ]"
        "  %tries = phi i64 [ 0, %hash ], [ %t1, %next ]"
        "  %kp = getelementptr i64, ptr @aslCpu.cacheKey, i64 %h"
        "  %kv = load i64, ptr %kp"
        "  %hit = icmp eq i64 %kv, %pc"
        "  br i1 %hit, label %cached, label %emptyChk"
        "emptyChk:"
        "  %empty = icmp eq i64 %kv, 0"
        "  br i1 %empty, label %fill, label %next"
        "next:"
        "  %t1 = add i64 %tries, 1"
        "  %hp1 = add i64 %h, 1"
        (str "  %hn = and i64 %hp1, " (- (cacheSlots) 1))
        "  %again = icmp ult i64 %t1, 64"
        "  br i1 %again, label %probe, label %slow"
        "cached:"
        "  %vp = getelementptr i64, ptr @aslCpu.cacheVal, i64 %h"
        "  %v = load i64, ptr %vp"
        "  ret i64 %v"
        "fill:"
        "  %id = call i64 @aslCpu.lookup(i64 %pc)"
        "  store i64 %pc, ptr %kp"
        "  %vp2 = getelementptr i64, ptr @aslCpu.cacheVal, i64 %h"
        "  store i64 %id, ptr %vp2"
        "  ret i64 %id"
        "slow:"
        "  %id2 = call i64 @aslCpu.lookup(i64 %pc)"
        "  ret i64 %id2"
        "}")

fn limitLines -> (List String)
  (list "  %used = load i64, ptr @aslCpu.used"
        (str "  %over = icmp ugt i64 %used, " (bufferWords))
        (str "  %limit = select i1 %over, i64 " (bufferWords) ", i64 %used"))

; (:m :ref PROF-SAMPLE :do "tally replaces each address in the buffer by its function id, counts the leaf as self and every distinct function of the stack once as total (a stamp per sample keeps recursion from counting twice), and returns the sample count")
fn tallyLines -> (List String)
  (listAppend
    (cons "define internal i64 @aslCpu.tally() {" (cons "entry:" (limitLines)))
    (list "  br label %sample"
          "sample:"
          "  %pos = phi i64 [ 0, %entry ], [ %pos1, %frameDone ]"
          "  %k = phi i64 [ 0, %entry ], [ %k1, %frameDone ]"
          "  %inRange = icmp ult i64 %pos, %limit"
          "  br i1 %inRange, label %head, label %done"
          "head:"
          "  %hp = getelementptr i64, ptr @aslCpu.buf, i64 %pos"
          "  %cnt = load i64, ptr %hp"
          "  %emptyHead = icmp eq i64 %cnt, 0"
          "  br i1 %emptyHead, label %done, label %begin"
          "begin:"
          "  %k1 = add i64 %k, 1"
          "  %first = add i64 %pos, 1"
          "  br label %frame"
          "frame:"
          "  %j = phi i64 [ 0, %begin ], [ %j1, %counted ]"
          "  %more = icmp ult i64 %j, %cnt"
          "  br i1 %more, label %name, label %frameDone"
          "name:"
          "  %ix = add i64 %first, %j"
          "  %fp = getelementptr i64, ptr @aslCpu.buf, i64 %ix"
          "  %pc = load i64, ptr %fp"
          "  %id = call i64 @aslCpu.resolve(i64 %pc)"
          "  store i64 %id, ptr %fp"
          "  %isLeaf = icmp eq i64 %j, 0"
          "  br i1 %isLeaf, label %leaf, label %dedupe"
          "leaf:"
          "  %sp = getelementptr i64, ptr @aslCpu.self, i64 %id"
          "  %sv = load i64, ptr %sp"
          "  %sv1 = add i64 %sv, 1"
          "  store i64 %sv1, ptr %sp"
          "  br label %dedupe"
          "dedupe:"
          "  %stp = getelementptr i64, ptr @aslCpu.stamp, i64 %id"
          "  %st = load i64, ptr %stp"
          "  %seen = icmp eq i64 %st, %k1"
          "  br i1 %seen, label %counted, label %total"
          "total:"
          "  store i64 %k1, ptr %stp"
          "  %tp = getelementptr i64, ptr @aslCpu.total, i64 %id"
          "  %tv = load i64, ptr %tp"
          "  %tv1 = add i64 %tv, 1"
          "  store i64 %tv1, ptr %tp"
          "  br label %counted"
          "counted:"
          "  %j1 = add i64 %j, 1"
          "  br label %frame"
          "frameDone:"
          "  %pos1 = add i64 %first, %cnt"
          "  br label %sample"
          "done:"
          "  %kk = phi i64 [ %k, %sample ], [ %k, %head ]"
          "  ret i64 %kk"
          "}"))

fn nameLines n: Int64 -> (List String)
  (list "define internal ptr @aslCpu.name(i64 %id) {"
        "entry:"
        (str "  %isAsl = icmp ult i64 %id, " n)
        "  br i1 %isAsl, label %asl, label %other"
        "asl:"
        "  %p = getelementptr ptr, ptr @aslCpu.names, i64 %id"
        "  %nm = load ptr, ptr %p"
        "  ret ptr %nm"
        "other:"
        (str "  %isForeign = icmp ult i64 %id, " (+ n (foreignCap)))
        "  br i1 %isForeign, label %foreign, label %unknown"
        "foreign:"
        (str "  %fi = sub i64 %id, " n)
        "  %fp = getelementptr ptr, ptr @aslCpu.fname, i64 %fi"
        "  %fn = load ptr, ptr %fp"
        "  ret ptr %fn"
        "unknown:"
        "  ret ptr @aslCpu.unknown"
        "}")

fn flushLines -> (List String)
  (list "define internal void @aslCpu.flush(i32 %fd) {"
        "entry:"
        "  %len = load i64, ptr @aslCpu.outLen"
        "  %some = icmp ne i64 %len, 0"
        "  br i1 %some, label %write, label %done"
        "write:"
        "  %w = call i64 @write(i32 %fd, ptr @aslCpu.out, i64 %len)"
        "  store i64 0, ptr @aslCpu.outLen"
        "  br label %done"
        "done:"
        "  ret void"
        "}"
        ""
        "define internal void @aslCpu.put(i32 %fd, ptr %s) {"
        "entry:"
        "  %len = call i64 @strlen(ptr %s)"
        "  %have = load i64, ptr @aslCpu.outLen"
        "  %sum = add i64 %have, %len"
        "  %fits = icmp ule i64 %sum, 65536"
        "  br i1 %fits, label %copy, label %spill"
        "spill:"
        "  call void @aslCpu.flush(i32 %fd)"
        "  %big = icmp ugt i64 %len, 65536"
        "  br i1 %big, label %direct, label %copy"
        "direct:"
        "  %w = call i64 @write(i32 %fd, ptr %s, i64 %len)"
        "  ret void"
        "copy:"
        "  %cur = load i64, ptr @aslCpu.outLen"
        "  %dst = getelementptr i8, ptr @aslCpu.out, i64 %cur"
        "  call void @llvm.memcpy.p0.p0.i64(ptr %dst, ptr %s, i64 %len, i1 false)"
        "  %grown = add i64 %cur, %len"
        "  store i64 %grown, ptr @aslCpu.outLen"
        "  ret void"
        "}")

; (:m :ref PROF-SAMPLE :do "a folded line is the stack outermost first, names joined by ;, then the count; consecutive equal stacks (a hot loop) merge into one line")
fn lineLines -> (List String)
  (list "define internal i1 @aslCpu.same(i64 %a, i64 %b) {"
        "entry:"
        "  %none = icmp slt i64 %a, 0"
        "  br i1 %none, label %no, label %heads"
        "heads:"
        "  %ap = getelementptr i64, ptr @aslCpu.buf, i64 %a"
        "  %an = load i64, ptr %ap"
        "  %bp = getelementptr i64, ptr @aslCpu.buf, i64 %b"
        "  %bn = load i64, ptr %bp"
        "  %eqn = icmp eq i64 %an, %bn"
        "  br i1 %eqn, label %loop, label %no"
        "loop:"
        "  %j = phi i64 [ 1, %heads ], [ %j1, %step ]"
        "  %past = icmp ugt i64 %j, %an"
        "  br i1 %past, label %yes, label %cmp"
        "cmp:"
        "  %ai = add i64 %a, %j"
        "  %bi = add i64 %b, %j"
        "  %aq = getelementptr i64, ptr @aslCpu.buf, i64 %ai"
        "  %av = load i64, ptr %aq"
        "  %bq = getelementptr i64, ptr @aslCpu.buf, i64 %bi"
        "  %bv = load i64, ptr %bq"
        "  %eq = icmp eq i64 %av, %bv"
        "  br i1 %eq, label %step, label %no"
        "step:"
        "  %j1 = add i64 %j, 1"
        "  br label %loop"
        "yes:"
        "  ret i1 true"
        "no:"
        "  ret i1 false"
        "}"
        ""
        "define internal void @aslCpu.line(i32 %fd, i64 %at, i64 %run) {"
        "entry:"
        "  %none = icmp slt i64 %at, 0"
        "  br i1 %none, label %done, label %start"
        "start:"
        "  %hp = getelementptr i64, ptr @aslCpu.buf, i64 %at"
        "  %cnt = load i64, ptr %hp"
        "  br label %frame"
        "frame:"
        "  %j = phi i64 [ %cnt, %start ], [ %jm, %named ]"
        "  %more = icmp ugt i64 %j, 0"
        "  br i1 %more, label %emit, label %count"
        "emit:"
        "  %jm = sub i64 %j, 1"
        "  %outer = icmp eq i64 %j, %cnt"
        "  br i1 %outer, label %named, label %sep"
        "sep:"
        "  call void @aslCpu.put(i32 %fd, ptr @aslCpu.semi)"
        "  br label %named"
        "named:"
        "  %ix0 = add i64 %at, 1"
        "  %ix = add i64 %ix0, %jm"
        "  %ip = getelementptr i64, ptr @aslCpu.buf, i64 %ix"
        "  %id = load i64, ptr %ip"
        "  %nm = call ptr @aslCpu.name(i64 %id)"
        "  call void @aslCpu.put(i32 %fd, ptr %nm)"
        "  br label %frame"
        "count:"
        "  %c = call i32 (ptr, i64, ptr, ...) @snprintf(ptr @aslCpu.num, i64 32, ptr @aslCpu.countFmt, i64 %run)"
        "  call void @aslCpu.put(i32 %fd, ptr @aslCpu.num)"
        "  br label %done"
        "done:"
        "  ret void"
        "}")

fn foldedLines a: Abi -> (List String)
  (listAppend
    (list "define internal void @aslCpu.folded(ptr %path) {"
          "entry:"
          (str "  %fd = call i32 (ptr, i32, ...) @open(ptr %path, i32 " a.openFlags ", i32 420)")
          "  %bad = icmp slt i32 %fd, 0"
          "  br i1 %bad, label %fail, label %walk"
          "fail:"
          "  %e = call i32 (i32, ptr, ...) @dprintf(i32 2, ptr @aslCpu.failFmt, ptr %path)"
          "  br label %done"
          "walk:")
    (listAppend
      (limitLines)
      (list "  br label %sample"
            "sample:"
            "  %pos = phi i64 [ 0, %walk ], [ %pos1, %next ]"
            "  %prev = phi i64 [ -1, %walk ], [ %prev1, %next ]"
            "  %run = phi i64 [ 0, %walk ], [ %run1, %next ]"
            "  %inRange = icmp ult i64 %pos, %limit"
            "  br i1 %inRange, label %head, label %last"
            "head:"
            "  %hp = getelementptr i64, ptr @aslCpu.buf, i64 %pos"
            "  %cnt = load i64, ptr %hp"
            "  %emptyHead = icmp eq i64 %cnt, 0"
            "  br i1 %emptyHead, label %last, label %compare"
            "compare:"
            "  %same = call i1 @aslCpu.same(i64 %prev, i64 %pos)"
            "  br i1 %same, label %bump, label %emit"
            "bump:"
            "  %runb = add i64 %run, 1"
            "  br label %next"
            "emit:"
            "  call void @aslCpu.line(i32 %fd, i64 %prev, i64 %run)"
            "  br label %next"
            "next:"
            "  %prev1 = phi i64 [ %prev, %bump ], [ %pos, %emit ]"
            "  %run1 = phi i64 [ %runb, %bump ], [ 1, %emit ]"
            "  %pos0 = add i64 %pos, 1"
            "  %pos1 = add i64 %pos0, %cnt"
            "  br label %sample"
            "last:"
            "  %lp = phi i64 [ %prev, %sample ], [ %prev, %head ]"
            "  %lr = phi i64 [ %run, %sample ], [ %run, %head ]"
            "  call void @aslCpu.line(i32 %fd, i64 %lp, i64 %lr)"
            "  call void @aslCpu.flush(i32 %fd)"
            "  %closed = call i32 @close(i32 %fd)"
            "  br label %done"
            "done:"
            "  ret void"
            "}")))

fn profilerText a: Abi fns: (List Fn) known: (Map String Bool) -> String
  (let [(table (if a.darwin (list) fns))
        (n (listLength table))
        (memset (if (mapHas? known "@llvm.memset.p0.i64") (list) (list "declare void @llvm.memset.p0.i64(ptr, i8, i64, i1)")))]
    (lines (listAppend (listAppend (dataLines table) (listAppend (decls known a.darwin) memset))
                       (listFlatMap (fn [(part (List String))] -> (List String) (cons "" part))
                                    (list (handlerLines a) (startLines a) (sortLines n) (lookupLines n) (resolveLines n) (tallyLines) (nameLines n)
                                          (viewLines n) (flushLines) (lineLines) (foldedLines a) (reportLines a) (demangleLines))))))

; (:m :ref PROF-SAMPLE :do "text is a finished native program; every defined function gets frame pointers and an entry in the address table, a constructor arms the timer and registers the report; host is the libc.asl triple (darwin-arm64) used when the text names none, as the tracing build leaves the triple to clang; a triple without a known ucontext layout (Windows, wasm) is returned unchanged")
fn profileText text: String host: String -> String
  (let [(scan (fold (fn [(a Scan) (l String)] -> Scan (scanLine a l)) (Scan :fns (list) :known (mapEmpty) :triple "" :out (list)) (stringSplit text "\n")))
        (fns (listReverse scan.fns))]
    (match (abiOf (if (stringEmpty? scan.triple) host scan.triple))
      ((none) text)
      ((some a)
        (if (listEmpty? fns)
          text
          (str (lines (listReverse scan.out)) "\n"
               (if (mapHas? scan.known "@llvm.global_ctors") "" (str "@llvm.global_ctors = appending global [1 x { i32, ptr, ptr }] [" (ctorEntry) "]\n"))
               (profilerText a fns scan.known) "\n")))))

; (:m :ref PROF-SAMPLE :do "dladdr names a function by its symbol, which carries the emitter's $HH escapes (asl$2Fpackages...); the report decodes them into a malloc'd copy once per symbol, at exit, so the names read as source paths")
fn demangleLines -> (List String)
  (list "define internal i32 @aslCpu.hexVal(i8 %c) {"
        "entry:"
        "  %z = zext i8 %c to i32"
        "  %d0 = sub i32 %z, 48"
        "  %isD = icmp ult i32 %d0, 10"
        "  %a0 = sub i32 %z, 65"
        "  %isA = icmp ult i32 %a0, 6"
        "  %av = add i32 %a0, 10"
        "  %r1 = select i1 %isA, i32 %av, i32 -1"
        "  %r = select i1 %isD, i32 %d0, i32 %r1"
        "  ret i32 %r"
        "}"
        ""
        "define internal ptr @aslCpu.demangle(ptr %s) {"
        "entry:"
        "  %len = call i64 @strlen(ptr %s)"
        "  %size = add i64 %len, 1"
        "  %d = call ptr @malloc(i64 %size)"
        "  %null = icmp eq ptr %d, null"
        "  br i1 %null, label %raw, label %loop"
        "raw:"
        "  ret ptr %s"
        "loop:"
        "  %i = phi i64 [ 0, %entry ], [ %i1, %plain ], [ %i3, %coded ]"
        "  %o = phi i64 [ 0, %entry ], [ %o1, %plain ], [ %o1, %coded ]"
        "  %cp = getelementptr i8, ptr %s, i64 %i"
        "  %c = load i8, ptr %cp"
        "  %end = icmp eq i8 %c, 0"
        "  br i1 %end, label %done, label %char"
        "char:"
        "  %dp = getelementptr i8, ptr %d, i64 %o"
        "  %o1 = add i64 %o, 1"
        "  %dollar = icmp eq i8 %c, 36"
        "  br i1 %dollar, label %hex, label %plain"
        "hex:"
        "  %i1h = add i64 %i, 1"
        "  %h1p = getelementptr i8, ptr %s, i64 %i1h"
        "  %h1 = load i8, ptr %h1p"
        "  %v1 = call i32 @aslCpu.hexVal(i8 %h1)"
        "  %ok1 = icmp sge i32 %v1, 0"
        "  br i1 %ok1, label %hex2, label %plain"
        "hex2:"
        "  %i2h = add i64 %i, 2"
        "  %h2p = getelementptr i8, ptr %s, i64 %i2h"
        "  %h2 = load i8, ptr %h2p"
        "  %v2 = call i32 @aslCpu.hexVal(i8 %h2)"
        "  %ok2 = icmp sge i32 %v2, 0"
        "  br i1 %ok2, label %coded, label %plain"
        "coded:"
        "  %hi = shl i32 %v1, 4"
        "  %byte32 = or i32 %hi, %v2"
        "  %byte = trunc i32 %byte32 to i8"
        "  store i8 %byte, ptr %dp"
        "  %i3 = add i64 %i, 3"
        "  br label %loop"
        "plain:"
        "  store i8 %c, ptr %dp"
        "  %i1 = add i64 %i, 1"
        "  br label %loop"
        "done:"
        "  %tp = getelementptr i8, ptr %d, i64 %o"
        "  store i8 0, ptr %tp"
        "  ret ptr %d"
        "}")

fn slotsOf n: Int64 -> Int64
  (+ n (+ (foreignCap) 1))

; (:m :ref PROF-SAMPLE :do "the sites with samples go to one rank array sorted by a primary then a secondary count, both descending, ties by id: stable insertion sort, so the self order written to the table and the order asl profile show rebuilds agree")
fn orderLines n: Int64 -> (List String)
  (list "define internal i64 @aslCpu.collect() {"
        "entry:"
        "  br label %loop"
        "loop:"
        "  %id = phi i64 [ 0, %entry ], [ %id1, %next ]"
        "  %a = phi i64 [ 0, %entry ], [ %a1, %next ]"
        (str "  %in = icmp ult i64 %id, " (slotsOf n))
        "  br i1 %in, label %test, label %done"
        "test:"
        "  %tp = getelementptr i64, ptr @aslCpu.total, i64 %id"
        "  %t = load i64, ptr %tp"
        "  %used = icmp ne i64 %t, 0"
        "  br i1 %used, label %add, label %next"
        "add:"
        "  %rp = getelementptr i64, ptr @aslCpu.rank, i64 %a"
        "  store i64 %id, ptr %rp"
        "  %aa = add i64 %a, 1"
        "  br label %next"
        "next:"
        "  %a1 = phi i64 [ %a, %test ], [ %aa, %add ]"
        "  %id1 = add i64 %id, 1"
        "  br label %loop"
        "done:"
        "  ret i64 %a"
        "}"
        ""
        "define internal void @aslCpu.rankBy(i64 %n, ptr %p, ptr %s) {"
        "entry:"
        "  br label %outer"
        "outer:"
        "  %k = phi i64 [ 1, %entry ], [ %k1, %placed ]"
        "  %go = icmp ult i64 %k, %n"
        "  br i1 %go, label %pick, label %done"
        "pick:"
        "  %kp = getelementptr i64, ptr @aslCpu.rank, i64 %k"
        "  %x = load i64, ptr %kp"
        "  %xpP = getelementptr i64, ptr %p, i64 %x"
        "  %xp = load i64, ptr %xpP"
        "  %xsP = getelementptr i64, ptr %s, i64 %x"
        "  %xs = load i64, ptr %xsP"
        "  br label %shift"
        "shift:"
        "  %j = phi i64 [ %k, %pick ], [ %jm, %moved ]"
        "  %jz = icmp eq i64 %j, 0"
        "  br i1 %jz, label %placed, label %cmp"
        "cmp:"
        "  %jm = sub i64 %j, 1"
        "  %yq = getelementptr i64, ptr @aslCpu.rank, i64 %jm"
        "  %y = load i64, ptr %yq"
        "  %ypP = getelementptr i64, ptr %p, i64 %y"
        "  %yp = load i64, ptr %ypP"
        "  %ysP = getelementptr i64, ptr %s, i64 %y"
        "  %ys = load i64, ptr %ysP"
        "  %lessP = icmp ult i64 %yp, %xp"
        "  %eqP = icmp eq i64 %yp, %xp"
        "  %lessS = icmp ult i64 %ys, %xs"
        "  %tieLess = and i1 %eqP, %lessS"
        "  %after = or i1 %lessP, %tieLess"
        "  br i1 %after, label %moved, label %placed"
        "moved:"
        "  %dp = getelementptr i64, ptr @aslCpu.rank, i64 %j"
        "  store i64 %y, ptr %dp"
        "  br label %shift"
        "placed:"
        "  %at = getelementptr i64, ptr @aslCpu.rank, i64 %j"
        "  store i64 %x, ptr %at"
        "  %k1 = add i64 %k, 1"
        "  br label %outer"
        "done:"
        "  ret void"
        "}")

fn pctLines tag: String v: String -> (List String)
  (list (str "  %" tag "10 = mul i64 " v ", 1000")
        (str "  %" tag "Per = udiv i64 %" tag "10, %kd")
        (str "  %" tag "Int = udiv i64 %" tag "Per, 10")
        (str "  %" tag "Frac = urem i64 %" tag "Per, 10"))

fn rowLines -> (List String)
  (listAppend
    (list "define internal void @aslCpu.row(i32 %fd, i64 %rank, i64 %id, i64 %k) {"
          "entry:"
          "  %nm = call ptr @aslCpu.name(i64 %id)"
          "  %sp = getelementptr i64, ptr @aslCpu.self, i64 %id"
          "  %s = load i64, ptr %sp"
          "  %tp = getelementptr i64, ptr @aslCpu.total, i64 %id"
          "  %t = load i64, ptr %tp"
          "  %kz = icmp eq i64 %k, 0"
          "  %kd = select i1 %kz, i64 1, i64 %k")
    (listAppend
      (listAppend (pctLines "s" "%s") (pctLines "t" "%t"))
      (list "  %w = call i32 (i32, ptr, ...) @dprintf(i32 %fd, ptr @aslCpu.rowFmt, i64 %rank, ptr %nm, i64 %s, i64 %t, i64 %sInt, i64 %sFrac, i64 %tInt, i64 %tFrac)"
            "  ret void"
            "}"
            ""
            "define internal void @aslCpu.rows(i32 %fd, i64 %a, i64 %k) {"
            "entry:"
            "  br label %loop"
            "loop:"
            "  %r = phi i64 [ 0, %entry ], [ %r1, %body ]"
            "  %in = icmp ult i64 %r, %a"
            "  br i1 %in, label %body, label %done"
            "body:"
            "  %rp = getelementptr i64, ptr @aslCpu.rank, i64 %r"
            "  %id = load i64, ptr %rp"
            "  %r1 = add i64 %r, 1"
            "  call void @aslCpu.row(i32 %fd, i64 %r1, i64 %id, i64 %k)"
            "  br label %loop"
            "done:"
            "  ret void"
            "}"
            ""
            "define internal i1 @aslCpu.present(ptr %s) {"
            "entry:"
            "  %null = icmp eq ptr %s, null"
            "  br i1 %null, label %no, label %look"
            "look:"
            "  %c = load i8, ptr %s"
            "  %some = icmp ne i8 %c, 0"
            "  ret i1 %some"
            "no:"
            "  ret i1 false"
            "}"
            ""
            "define internal void @aslCpu.readView() {"
            "entry:"
            "  %p0 = getelementptr i64, ptr @aslCpu.view, i64 0"
            "  %p1 = getelementptr i64, ptr @aslCpu.view, i64 1"
            "  %p2 = getelementptr i64, ptr @aslCpu.view, i64 2"
            "  %p3 = getelementptr i64, ptr @aslCpu.view, i64 3"
            "  %p4 = getelementptr i64, ptr @aslCpu.view, i64 4"
            "  %v = call ptr @getenv(ptr @aslCpu.viewVar)"
            "  %has = call i1 @aslCpu.present(ptr %v)"
            "  br i1 %has, label %parse, label %clamp"
            "parse:"
            "  %got = call i32 (ptr, ptr, ...) @sscanf(ptr %v, ptr @aslCpu.viewFmt, ptr %p0, ptr %p1, ptr %p2, ptr %p3, ptr %p4)"
            "  br label %clamp"
            "clamp:"
            "  %t = load i64, ptr %p0"
            "  %tBad = icmp slt i64 %t, 1"
            "  %t1 = select i1 %tBad, i64 20, i64 %t"
            "  store i64 %t1, ptr %p0"
            "  %g = load i64, ptr %p1"
            "  %gBad = icmp slt i64 %g, 1"
            "  %g1 = select i1 %gBad, i64 1, i64 %g"
            "  store i64 %g1, ptr %p1"
            "  ret void"
            "}")))

; (:m :ref PROF-SAMPLE :do "the stderr page: a site passes when self*1000 >= minPermille*samples, self >= minSamples and its name holds the --fn text; passing sites are numbered and only the asked page is printed; the footer counts every site, the hidden ones and their self share, and names the command for the next page")
fn pageLines -> (List String)
  (list "define internal void @aslCpu.page(i64 %a, i64 %k, ptr %path) {"
        "entry:"
        "  %top = load i64, ptr @aslCpu.view"
        "  %pgP = getelementptr i64, ptr @aslCpu.view, i64 1"
        "  %pg = load i64, ptr %pgP"
        "  %permP = getelementptr i64, ptr @aslCpu.view, i64 2"
        "  %perm = load i64, ptr %permP"
        "  %minP = getelementptr i64, ptr @aslCpu.view, i64 3"
        "  %minS = load i64, ptr %minP"
        "  %fnv = call ptr @getenv(ptr @aslCpu.fnVar)"
        "  %hasFn = call i1 @aslCpu.present(ptr %fnv)"
        "  %pg1 = sub i64 %pg, 1"
        "  %start = mul i64 %pg1, %top"
        "  %end = add i64 %start, %top"
        "  %need = mul i64 %perm, %k"
        "  br label %loop"
        "loop:"
        "  %r = phi i64 [ 0, %entry ], [ %r1, %next ]"
        "  %p = phi i64 [ 0, %entry ], [ %p2, %next ]"
        "  %shown = phi i64 [ 0, %entry ], [ %shown2, %next ]"
        "  %hid = phi i64 [ 0, %entry ], [ %hid2, %next ]"
        "  %hidS = phi i64 [ 0, %entry ], [ %hidS2, %next ]"
        "  %in = icmp ult i64 %r, %a"
        "  br i1 %in, label %test, label %done"
        "test:"
        "  %rp = getelementptr i64, ptr @aslCpu.rank, i64 %r"
        "  %id = load i64, ptr %rp"
        "  %sp = getelementptr i64, ptr @aslCpu.self, i64 %id"
        "  %s = load i64, ptr %sp"
        "  %s1000 = mul i64 %s, 1000"
        "  %pctOk = icmp uge i64 %s1000, %need"
        "  %cntOk = icmp sge i64 %s, %minS"
        "  %ok1 = and i1 %pctOk, %cntOk"
        "  br i1 %hasFn, label %fnTest, label %decide"
        "fnTest:"
        "  %nm = call ptr @aslCpu.name(i64 %id)"
        "  %hit = call ptr @strstr(ptr %nm, ptr %fnv)"
        "  %found = icmp ne ptr %hit, null"
        "  br label %decide"
        "decide:"
        "  %fnOk = phi i1 [ true, %test ], [ %found, %fnTest ]"
        "  %pass = and i1 %ok1, %fnOk"
        "  br i1 %pass, label %passed, label %hidden"
        "passed:"
        "  %ge = icmp uge i64 %p, %start"
        "  %lt = icmp ult i64 %p, %end"
        "  %onPage = and i1 %ge, %lt"
        "  br i1 %onPage, label %print, label %passNext"
        "print:"
        "  %rank = add i64 %r, 1"
        "  call void @aslCpu.row(i32 2, i64 %rank, i64 %id, i64 %k)"
        "  %sh1 = add i64 %shown, 1"
        "  br label %passNext"
        "passNext:"
        "  %shownP = phi i64 [ %shown, %passed ], [ %sh1, %print ]"
        "  %pp = add i64 %p, 1"
        "  br label %next"
        "hidden:"
        "  %hd = add i64 %hid, 1"
        "  %hs = add i64 %hidS, %s"
        "  br label %next"
        "next:"
        "  %p2 = phi i64 [ %pp, %passNext ], [ %p, %hidden ]"
        "  %shown2 = phi i64 [ %shownP, %passNext ], [ %shown, %hidden ]"
        "  %hid2 = phi i64 [ %hid, %passNext ], [ %hd, %hidden ]"
        "  %hidS2 = phi i64 [ %hidS, %passNext ], [ %hs, %hidden ]"
        "  %r1 = add i64 %r, 1"
        "  br label %loop"
        "done:"
        "  %pz = icmp eq i64 %p, 0"
        "  %pt = add i64 %p, %top"
        "  %pt1 = sub i64 %pt, 1"
        "  %pgs0 = udiv i64 %pt1, %top"
        "  %pages = select i1 %pz, i64 1, i64 %pgs0"
        "  %kz = icmp eq i64 %k, 0"
        "  %kd = select i1 %kz, i64 1, i64 %k"
        "  %h10 = mul i64 %hidS, 1000"
        "  %hPer0 = udiv i64 %h10, %kd"
        "  %hPer = select i1 %kz, i64 0, i64 %hPer0"
        "  %hInt = udiv i64 %hPer, 10"
        "  %hFrac = urem i64 %hPer, 10"
        "  %hasPath = icmp ne ptr %path, null"
        "  %more = icmp ult i64 %pg, %pages"
        "  %nextOk = and i1 %hasPath, %more"
        "  br i1 %nextOk, label %mkNext, label %noNext"
        "mkNext:"
        "  %sfx = call ptr @getenv(ptr @aslCpu.nextVar)"
        "  %sfxOk = call i1 @aslCpu.present(ptr %sfx)"
        "  %sfx1 = select i1 %sfxOk, ptr %sfx, ptr @aslCpu.empty"
        "  %pgn = add i64 %pg, 1"
        "  %nl = call i32 (ptr, i64, ptr, ...) @snprintf(ptr @aslCpu.nextBuf, i64 8192, ptr @aslCpu.nextFmt, ptr %path, i64 %pgn, ptr %sfx1)"
        "  br label %foot"
        "noNext:"
        "  store i8 0, ptr @aslCpu.nextBuf"
        "  br label %foot"
        "foot:"
        "  %w = call i32 (i32, ptr, ...) @dprintf(i32 2, ptr @aslCpu.footFmt, i64 %shown, i64 %a, i64 %pg, i64 %pages, i64 %hid, i64 %hInt, i64 %hFrac, ptr @aslCpu.nextBuf)"
        "  ret void"
        "}")

fn viewLines n: Int64 -> (List String)
  (listAppend (orderLines n) (cons "" (listAppend (rowLines) (cons "" (pageLines)))))

; (:m :ref PROF-SAMPLE :do "at exit: the header carries samples, cpu ms from getrusage, the measured rate beside the asked one; the whole table by self goes to ASL_CPU_PROFILE_OUT, the asked page to stderr, folded stacks to OUT.folded")
fn reportLines a: Abi -> (List String)
  (list "define internal void @aslCpu.report() {"
        "entry:"
        "  store volatile i32 0, ptr @aslCpu.on"
        "  call void @llvm.memset.p0.i64(ptr @aslCpu.timer, i8 0, i64 32, i1 false)"
        "  %stopped = call i32 @setitimer(i32 2, ptr @aslCpu.timer, ptr null)"
        "  call void @aslCpu.sort()"
        "  %k = call i64 @aslCpu.tally()"
        "  %d = load i64, ptr @aslCpu.dropped"
        "  %ru = call i32 @getrusage(i32 0, ptr @aslCpu.ru)"
        "  %uS = load i64, ptr @aslCpu.ru"
        "  %uUp = getelementptr i8, ptr @aslCpu.ru, i64 8"
        "  %uU32 = load i32, ptr %uUp"
        "  %uU = sext i32 %uU32 to i64"
        "  %sSp = getelementptr i8, ptr @aslCpu.ru, i64 16"
        "  %sS = load i64, ptr %sSp"
        "  %sUp = getelementptr i8, ptr @aslCpu.ru, i64 24"
        "  %sU32 = load i32, ptr %sUp"
        "  %sU = sext i32 %sU32 to i64"
        "  %t1 = add i64 %uS, %sS"
        "  %t2 = mul i64 %t1, 1000000"
        "  %t3 = add i64 %t2, %uU"
        "  %us = add i64 %t3, %sU"
        "  %cpuMs = udiv i64 %us, 1000"
        "  %usZero = icmp eq i64 %us, 0"
        "  %us1 = select i1 %usZero, i64 1, i64 %us"
        "  %kM = mul i64 %k, 1000000"
        "  %hz0 = udiv i64 %kM, %us1"
        "  %hz = select i1 %usZero, i64 0, i64 %hz0"
        "  %a = call i64 @aslCpu.collect()"
        "  call void @aslCpu.rankBy(i64 %a, ptr @aslCpu.self, ptr @aslCpu.total)"
        (str "  %hl = call i32 (ptr, i64, ptr, ...) @snprintf(ptr @aslCpu.headBuf, i64 512, ptr @aslCpu.headFmt, i64 %k, i64 %cpuMs, i64 %hz, i64 " (hz) ", i64 %d, i64 %a)")
        "  %path = call ptr @getenv(ptr @aslCpu.outVar)"
        "  %has = call i1 @aslCpu.present(ptr %path)"
        "  br i1 %has, label %table, label %view"
        "table:"
        (str "  %fd = call i32 (ptr, i32, ...) @open(ptr %path, i32 " a.openFlags ", i32 420)")
        "  %fdOk = icmp sge i32 %fd, 0"
        "  br i1 %fdOk, label %write, label %tableFail"
        "tableFail:"
        "  %e = call i32 (i32, ptr, ...) @dprintf(i32 2, ptr @aslCpu.failFmt, ptr %path)"
        "  br label %view"
        "write:"
        "  %w = call i32 (i32, ptr, ...) @dprintf(i32 %fd, ptr @aslCpu.strFmt, ptr @aslCpu.headBuf)"
        "  call void @aslCpu.rows(i32 %fd, i64 %a, i64 %k)"
        "  %closed = call i32 @close(i32 %fd)"
        "  br label %view"
        "view:"
        "  call void @aslCpu.readView()"
        "  %sortP = getelementptr i64, ptr @aslCpu.view, i64 4"
        "  %sortT = load i64, ptr %sortP"
        "  %byTotal = icmp ne i64 %sortT, 0"
        "  br i1 %byTotal, label %resort, label %show"
        "resort:"
        "  call void @aslCpu.rankBy(i64 %a, ptr @aslCpu.total, ptr @aslCpu.self)"
        "  br label %show"
        "show:"
        "  %w2 = call i32 (i32, ptr, ...) @dprintf(i32 2, ptr @aslCpu.strFmt, ptr @aslCpu.headBuf)"
        "  %pathOrNull = select i1 %has, ptr %path, ptr null"
        "  call void @aslCpu.page(i64 %a, i64 %k, ptr %pathOrNull)"
        "  br i1 %has, label %fold, label %done"
        "fold:"
        "  %fl = call i32 (ptr, i64, ptr, ...) @snprintf(ptr @aslCpu.pathBuf, i64 4096, ptr @aslCpu.foldFmt, ptr %path)"
        "  call void @aslCpu.folded(ptr @aslCpu.pathBuf)"
        "  br label %done"
        "done:"
        "  ret void"
        "}")
