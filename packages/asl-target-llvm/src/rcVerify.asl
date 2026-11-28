(module asl-target-llvm/rcVerify
  :x [verifyText siteOf opNames]
  :i [])

; (:m :ref GCR-RCVERIFY :do "RC verify mode is a text pass over a finished notraceStats module: it replaces the tracing verify (ASL_GC_VERIFY) as the debug checker, catching over-drops, use after free and leaks from the RC headers and the kept page allocator metadata, with no reachability trace")

schema Walk
  fn: String
  runtime: Bool
  alloc: Bool
  k: Int64
  fi: Int64
  names: (List String)
  out: (List String)
  bad: String

fn lines xs: (List String) -> String
  (stringJoin xs "\n")

fn opNames -> (List String)
  (list "?" "dup" "drop" "pin" "defer" "dupKids" "dupSame" "dupShared" "reset" "take" "alloc" "reuse" "release")

fn opRelease -> Int64
  12

; (:m :ref GCR-RCVERIFY :do "specific callees come before their prefixes: aslRcDupKids, aslRcDupSame and aslRcDupShared before aslRcDup, and every aslRcDrop variant (the dropSpec flat drops) counts as a drop")
fn opPatterns -> (List (Pair String Int64))
  (list (pair "call tailcc i64 @aslRcDupKids(" 5) (pair "call tailcc i64 @aslRcDupSame(" 6) (pair "call tailcc i64 @aslRcDupShared(" 7)
        (pair "call tailcc i64 @aslRcDup(" 1) (pair "call tailcc i64 @aslRcDrop" 2) (pair "call tailcc i64 @aslRcPin(" 3)
        (pair "call tailcc i64 @aslRcDefer" 4) (pair "call tailcc i64 @aslRcReset_" 8) (pair "call tailcc i64 @aslRcTake_" 9)
        (pair "call ptr @aslRc.reuseOr" 11) (pair "call ptr @aslRc.alloc" 10) (pair "call ptr @gcAsl.allocFast" 10) (pair "call ptr @asl_alloc" 10))

fn opOf line: String -> Int64
  (if (not (or (stringContains? line " @aslRc") (or (stringContains? line " @gcAsl.alloc") (stringContains? line " @asl_alloc"))))
    0
    (fold (fn [(acc Int64) (p (Pair String Int64))] -> Int64 (if (and (= acc 0) (stringContains? line (pairFirst p))) (pairSecond p) acc)) 0 (opPatterns)))

fn siteLimit -> Int64
  16777216

; (:m :ref GCR-RCVERIFY :do "a site is one i64: function index << 32, op << 24, ordinal of the RC call in its function; one store per call keeps the cost to a store and the table to one string per function")
fn siteOf fi: Int64 op: Int64 k: Int64 -> Int64
  (+ (* fi 4294967296) (+ (* op 16777216) k))

fn defineName line: String -> String
  (match (stringIndexOf line "@")
    ((none) "")
    ((some at) (let [(rest (optionOr (stringSlice line (+ at 1) (stringLength line)) ""))]
                 (match (stringIndexOf rest "(")
                   ((none) rest)
                   ((some p) (optionOr (stringSlice rest 0 p) rest))))))

fn runtimeName? name: String -> Bool
  (or (stringStartsWith? name "aslRc") (stringStartsWith? name "gcAsl."))

fn allocName? name: String -> Bool
  (or (stringStartsWith? name "aslRc.alloc") (or (stringStartsWith? name "aslRc.reuseOr") (stringStartsWith? name "gcAsl.allocFast")))

fn retPtr line: String -> String
  (if (stringStartsWith? line "  ret ptr %") (optionOr (stringSlice line 10 (stringLength line)) "") "")

fn callDest line: String -> String
  (match (stringIndexOf line " = call ptr @asl_alloc")
    ((none) "")
    ((some at) (if (stringStartsWith? line "  %") (optionOr (stringSlice line 2 at) "") "")))

fn bornLine v: String -> String
  (str "  call void @aslRcV.born(ptr " v ")")

fn walkLine w: Walk line: String -> Walk
  (cond
    ((stringStartsWith? line "define ")
      (let [(name (defineName line))]
        (Walk :fn name :runtime (runtimeName? name) :alloc (allocName? name) :k 0 :fi w.fi :names w.names :out (cons line w.out) :bad w.bad)))
    ((= line "}") (Walk :fn "" :runtime true :alloc false :k 0 :fi w.fi :names w.names :out (cons line w.out) :bad w.bad))
    ((not (stringStartsWith? line "  ")) (Walk :fn w.fn :runtime w.runtime :alloc w.alloc :k w.k :fi w.fi :names w.names :out (cons line w.out) :bad w.bad))
    (else (let [(op (if w.runtime 0 (opOf line)))
          (ret (if w.alloc (retPtr line) ""))]
      (cond
        ((!= op 0)
          (let [(first (= w.k 0))
                (fi (if first (+ w.fi 1) w.fi))
                (names (if first (cons w.fn w.names) w.names))
                (dest (callDest line))
                (sited (cons line (cons (str "  store i64 " (siteOf fi op w.k) ", ptr @aslRcV.site") w.out)))]
            (Walk :fn w.fn :runtime w.runtime :alloc w.alloc :k (+ w.k 1) :fi fi :names names
                  :out (if (stringEmpty? dest) sited (cons (bornLine dest) sited))
                  :bad (if (>= w.k (siteLimit)) (str "function " w.fn " has more than " (siteLimit) " RC sites") w.bad))))
        ((not (stringEmpty? ret)) (Walk :fn w.fn :runtime w.runtime :alloc w.alloc :k w.k :fi w.fi :names w.names :out (cons line (cons (bornLine ret) w.out)) :bad w.bad))
        (else (Walk :fn w.fn :runtime w.runtime :alloc w.alloc :k w.k :fi w.fi :names w.names :out (cons line w.out) :bad w.bad))))))

fn demangled name: String -> String
  (fold (fn [(t String) (p (Pair String String))] -> String (stringReplace t (pairFirst p) (pairSecond p)))
        name
        (list (pair "$2E" ".") (pair "$40" "@") (pair "$2F" "/") (pair "$2D" "-") (pair "$3F" "?") (pair "$21" "!") (pair "$24" "$") (pair "\\" "") (pair "\"" "")))

fn cString name: String plain: String -> String
  (str "@" name " = private unnamed_addr constant [" (+ (stringLength plain) 1) " x i8] c\"" (stringReplace (stringReplace (stringReplace plain "\\" "\\5C") "\"" "\\22") "\n" "\\0A") "\\00\"")

fn tableText name: String elems: (List String) -> String
  (lines (listAppend
           (map (fn [(p (Pair Int64 String))] -> String (cString (str name "." (pairFirst p)) (pairSecond p)))
                (enumerate elems))
           (list (str "@" name " = private constant [" (listLength elems) " x ptr] ["
                      (stringJoin (map (fn [(i Int64)] -> String (str "ptr @" name "." i)) (range 0 (listLength elems))) ", ") "]"))))

fn typeNames -> (List String)
  (list "string" "cons" "record" "ctor" "closure" "bytes" "array" "handle")

fn poisonType -> Int64
  238

fn poisonBits -> Int64
  (* (poisonType) 4294967296)

fn ctorBits -> Int64
  12884901888

fn keepMask -> Int64
  -71777218572845056

fn quarantine -> Int64
  65536

fn dirSize -> Int64
  131072

fn sideSlots -> Int64
  1024

; (:m :ref GCR-RCVERIFY :do "gcAsl page layout read at exit, kept page allocator metadata (gcAsl.asl#newPageFn #poolAllocFn): the class table at state+512, 24 bytes a class whose word 0 lists every page of the class through page word 0; page +24 slot bytes, +56 slots handed out, +72 in-use bits, cells from +512")
fn classTable -> Int64
  512

fn pageBytes -> Int64
  16384

fn pageCells -> Int64
  512

fn poolClasses -> Int64
  63

fn findDefine text: String name: String -> (Option (Pair Int64 Int64))
  (match (stringIndexOf text (str "\ndefine internal " name))
    ((none) (none))
    ((some at) (let [(rest (optionOr (stringSlice text at (stringLength text)) ""))]
                 (match (stringIndexOf rest "\n}")
                   ((none) (none))
                   ((some e) (some (pair (+ at 1) (+ at (+ e 2)))))))))

fn patchDefine text: String name: String old: String new: String -> (Result String String)
  (match (findDefine text name)
    ((none) (err (str "rcVerify: no definition of " name " in the module")))
    ((some span) (let [(a (pairFirst span)) (b (pairSecond span))
                       (body (optionOr (stringSlice text a b) ""))]
                   (if (not (stringContains? body old))
                     (err (str "rcVerify: " name " no longer contains the anchor " (stringReplace old "\n" "\\n") "; the RC runtime changed shape"))
                     (ok (str (optionOr (stringSlice text 0 a) "") (stringReplace body old new) (optionOr (stringSlice text b (stringLength text)) "")))))))

fn andThen r: (Result String String) f: (fn [String] -> (Result String String)) -> (Result String String)
  (match r ((err e) (err e)) ((ok t) (f t)))

fn objOld -> String
  "  %ty8 = and i64 %ty, 255\n  %small = icmp ule i64 %ty8, 4"

fn objNew -> String
  (lines (list "  %ty8 = and i64 %ty, 255"
               (str "  %vPoisoned = icmp eq i64 %ty8, " (poisonType))
               "  br i1 %vPoisoned, label %vFault, label %vLive"
               "vFault:"
               "  call void @aslRcV.fault(ptr %o)"
               "  unreachable"
               "vLive:"
               "  %small = icmp ule i64 %ty8, 4"))

; (:m :ref GCR-RCVERIFY :do "the entry result goes back to the C main through rterr.exit and nothing drops it; verify drops it so the exit walk sees only what the program itself kept")
fn resultOld -> String
  "  %code = call i32 @rterr.exit(%Val %result)\n"

fn resultNew -> String
  (str (resultOld) "  store i64 " (siteOf 0 (opRelease) 0) ", ptr @aslRcV.site\n  %vResult = call tailcc i64 @aslRcDrop(%Val %result)\n")

fn ctorOld -> String
  "define internal void @aslRc.ctor() {\nentry:\n"

fn ctorNew -> String
  "define internal void @aslRc.ctor() {\nentry:\n  %vExit = call i32 @atexit(ptr @aslRcV.exit)\n"

fn recycleDefine -> String
  "define internal void @aslRc.recycle(ptr %o, i64 %h)"

fn recycleNowDefine -> String
  "define internal void @aslRcV.recycleNow(ptr %o, i64 %h)"

fn nodeHeader -> String
  (str "  %h2 = or i64 %h1, " (ctorBits))

fn smallNodeHeader -> String
  (str "  %sh2 = or i64 %sh1, " (ctorBits))

; (:m :ref GCR-RCVERIFY :do "the free paths stamp type 0xEE with count 0 instead of the free-list ctor type 3, so a freed cell stays poisoned on its free list as well as in the quarantine; a rooted runtime (one with aslRc.recycleSlow) must have the pooled node path, an unrooted one sticks freed cells instead and has none")
fn poisoned text: String -> (Result String String)
  (if (and (stringContains? text "\ndefine internal void @aslRc.recycleSlow(") (not (stringContains? text (str "\n" (nodeHeader) "\n"))))
    (err (str "rcVerify: the free path no longer writes " (nodeHeader) "; the RC runtime changed shape"))
    (ok (stringReplace (stringReplace text (str "\n" (nodeHeader) "\n") (str "\n  %h2 = or i64 %h1, " (poisonBits) "\n"))
                       (str "\n" (smallNodeHeader) "\n") (str "\n  %sh2 = or i64 %sh1, " (poisonBits) "\n"))))

fn globalNames text: String -> (List String)
  (filter (fn [(n String)] -> Bool (not (stringEmpty? n)))
          (map (fn [(l String)] -> String
                 (if (and (or (stringStartsWith? l "@global.") (stringStartsWith? l "@strVal.")) (stringContains? l " = internal global %Val zeroinitializer"))
                   (optionOr (stringSlice l 1 (optionOr (stringIndexOf l " = ") 1)) "")
                   ""))
               (stringLines text)))

fn releaseText globals: (List String) -> (List String)
  (cons (str "  store i64 " (siteOf 0 (opRelease) 0) ", ptr @aslRcV.site")
        (listFlatMap (fn [(p (Pair Int64 String))] -> (List String)
                       (let [(i (pairFirst p)) (g (pairSecond p))]
                         (list (str "  %g" i " = load %Val, ptr @" g)
                               (str "  store %Val zeroinitializer, ptr @" g)
                               (str "  %gd" i " = call tailcc i64 @aslRcDrop(%Val %g" i ")"))))
                     (enumerate globals)))

fn siteArgs v: String -> (List String)
  (list (str "  %" v ".fi = lshr i64 %" v ", 32")
        (str "  %" v ".fiOk = icmp ult i64 %" v ".fi, %fnCount")
        (str "  %" v ".fix = select i1 %" v ".fiOk, i64 %" v ".fi, i64 0")
        (str "  %" v ".fnp = getelementptr ptr, ptr @aslRcV.fns, i64 %" v ".fix")
        (str "  %" v ".fn = load ptr, ptr %" v ".fnp")
        (str "  %" v ".op0 = lshr i64 %" v ", 24")
        (str "  %" v ".op1 = and i64 %" v ".op0, 255")
        (str "  %" v ".opOk = icmp ult i64 %" v ".op1, " (listLength (opNames)))
        (str "  %" v ".opx = select i1 %" v ".opOk, i64 %" v ".op1, i64 0")
        (str "  %" v ".opp = getelementptr ptr, ptr @aslRcV.ops, i64 %" v ".opx")
        (str "  %" v ".op = load ptr, ptr %" v ".opp")
        (str "  %" v ".k = and i64 %" v ", " (- (siteLimit) 1)))

fn runtimeText fnCount: Int64 globals: (List String) flushTy: String exitTy: String -> String
  (lines (list
    "@aslRcV.site = internal global i64 0"
    (str "@aslRcV.q = internal global [" (quarantine) " x ptr] zeroinitializer")
    "@aslRcV.qi = internal global i64 0"
    (str "@aslRcV.dir = internal global [" (dirSize) " x ptr] zeroinitializer")
    (cString "aslRcV.faultFmt" "(:rcVerify :fault %s :op %s :site \"%s#%llu\" :freedBy %s :freedAt \"%s#%llu\" :cell %p)\n")
    (cString "aslRcV.leakFmt" "(:rcVerify :leak :type %s :refs %llu :op %s :site \"%s#%llu\" :cell %p)\n")
    (cString "aslRcV.leaksFmt" "(:rcVerify :leaks %llu :cells %llu)\n")
    (cString "aslRcV.okFmt" "(:rcVerify :ok :cells %llu)\n")
    (cString "aslRcV.dropKind" "dropBelowZero")
    (cString "aslRcV.useKind" "useAfterFree")
    (tableText "aslRcV.ops" (opNames))
    (tableText "aslRcV.types" (typeNames))
    "define internal ptr @aslRcV.side(i64 %page, i1 %make) {"
    "entry:"
    "  %key = lshr i64 %page, 14"
    "  %hi = lshr i64 %key, 17"
    (str "  %inRange = icmp ult i64 %hi, " (dirSize))
    "  br i1 %inRange, label %dir, label %none"
    "dir:"
    (str "  %dp = getelementptr [" (dirSize) " x ptr], ptr @aslRcV.dir, i64 0, i64 %hi")
    "  %d = load ptr, ptr %dp"
    "  %dz = icmp eq ptr %d, null"
    "  br i1 %dz, label %noDir, label %haveDir"
    "noDir:"
    "  br i1 %make, label %makeDir, label %none"
    "makeDir:"
    (str "  %nd = call ptr @calloc(i64 " (dirSize) ", i64 8)")
    "  %ndz = icmp eq ptr %nd, null"
    "  br i1 %ndz, label %oom, label %dirMade"
    "dirMade:"
    "  store ptr %nd, ptr %dp"
    "  br label %haveDir"
    "haveDir:"
    "  %dd = phi ptr [ %d, %dir ], [ %nd, %dirMade ]"
    (str "  %lo = and i64 %key, " (- (dirSize) 1))
    "  %sp = getelementptr ptr, ptr %dd, i64 %lo"
    "  %s = load ptr, ptr %sp"
    "  %sz = icmp eq ptr %s, null"
    "  br i1 %sz, label %noSide, label %have"
    "noSide:"
    "  br i1 %make, label %makeSide, label %none"
    "makeSide:"
    (str "  %ns = call ptr @calloc(i64 " (sideSlots) ", i64 8)")
    "  %nsz = icmp eq ptr %ns, null"
    "  br i1 %nsz, label %oom, label %sideMade"
    "sideMade:"
    "  store ptr %ns, ptr %sp"
    "  ret ptr %ns"
    "have:"
    "  ret ptr %s"
    "none:"
    "  ret ptr null"
    "oom:"
    "  call void @llvm.trap()"
    "  unreachable"
    "}"
    "define internal void @aslRcV.mark(ptr %o) {"
    "entry:"
    "  %oi = ptrtoint ptr %o to i64"
    (str "  %page = and i64 %oi, " (- 0 (pageBytes)))
    "  %side = call ptr @aslRcV.side(i64 %page, i1 true)"
    "  %none = icmp eq ptr %side, null"
    "  br i1 %none, label %done, label %put"
    "put:"
    "  %off = sub i64 %oi, %page"
    "  %slot = lshr i64 %off, 4"
    "  %at = getelementptr i64, ptr %side, i64 %slot"
    "  %site = load i64, ptr @aslRcV.site"
    "  store i64 %site, ptr %at"
    "  br label %done"
    "done:"
    "  ret void"
    "}"
    "define internal i64 @aslRcV.siteAt(ptr %o) {"
    "entry:"
    "  %oi = ptrtoint ptr %o to i64"
    (str "  %page = and i64 %oi, " (- 0 (pageBytes)))
    "  %side = call ptr @aslRcV.side(i64 %page, i1 false)"
    "  %none = icmp eq ptr %side, null"
    "  br i1 %none, label %unknown, label %get"
    "get:"
    "  %off = sub i64 %oi, %page"
    "  %slot = lshr i64 %off, 4"
    "  %at = getelementptr i64, ptr %side, i64 %slot"
    "  %site = load i64, ptr %at"
    "  ret i64 %site"
    "unknown:"
    "  ret i64 0"
    "}"
    "define internal void @aslRcV.born(ptr %o) {"
    "entry:"
    "  %z = icmp eq ptr %o, null"
    "  br i1 %z, label %done, label %look"
    "look:"
    "  %h = load i64, ptr %o"
    "  %cls = lshr i64 %h, 56"
    (str "  %pooled = icmp ult i64 %cls, " (poolClasses))
    "  br i1 %pooled, label %mark, label %done"
    "mark:"
    "  call void @aslRcV.mark(ptr %o)"
    "  br label %done"
    "done:"
    "  ret void"
    "}"
    ; (:m :ref GCR-RCVERIFY :do "a freed pooled cell is poisoned and held in a FIFO quarantine before its free list sees it, so a stale use long after the free still finds the poison instead of a reused cell")
    "define internal void @aslRc.recycle(ptr %o, i64 %h) {"
    "entry:"
    "  %cls = lshr i64 %h, 56"
    (str "  %pooled = icmp ult i64 %cls, " (poolClasses))
    "  br i1 %pooled, label %hold, label %now"
    "now:"
    "  call void @aslRcV.recycleNow(ptr %o, i64 %h)"
    "  ret void"
    "hold:"
    (str "  %keep = and i64 %h, " (keepMask))
    (str "  %hp = or i64 %keep, " (poisonBits))
    "  store i64 %hp, ptr %o"
    "  call void @aslRcV.mark(ptr %o)"
    "  %i = load i64, ptr @aslRcV.qi"
    (str "  %slot = and i64 %i, " (- (quarantine) 1))
    (str "  %at = getelementptr [" (quarantine) " x ptr], ptr @aslRcV.q, i64 0, i64 %slot")
    "  %old = load ptr, ptr %at"
    "  store ptr %o, ptr %at"
    "  %i1 = add i64 %i, 1"
    "  store i64 %i1, ptr @aslRcV.qi"
    "  %has = icmp ne ptr %old, null"
    "  br i1 %has, label %evict, label %done"
    "evict:"
    "  %oh = load i64, ptr %old"
    "  call void @aslRcV.recycleNow(ptr %old, i64 %oh)"
    "  br label %done"
    "done:"
    "  ret void"
    "}"
    (str "define internal void @aslRcV.fault(ptr %o) noinline cold {")
    "entry:"
    (str "  %fnCount = add i64 0, " fnCount)
    "  %cur = load i64, ptr @aslRcV.site"
    "  %was = call i64 @aslRcV.siteAt(ptr %o)"
    (lines (siteArgs "cur"))
    (lines (siteArgs "was"))
    "  %isDrop = icmp eq i64 %cur.opx, 2"
    "  %kind = select i1 %isDrop, ptr @aslRcV.dropKind, ptr @aslRcV.useKind"
    "  %p = call i32 (i32, ptr, ...) @dprintf(i32 2, ptr @aslRcV.faultFmt, ptr %kind, ptr %cur.op, ptr %cur.fn, i64 %cur.k, ptr %was.op, ptr %was.fn, i64 %was.k, ptr %o)"
    "  call void @llvm.trap()"
    "  unreachable"
    "}"
    ; (:m :ref GCR-RCVERIFY :do "at exit the globals are dropped, then every in-use cell of every gcAsl page that is neither poisoned nor sticky is a leak, listed with its type and alloc site; any leak exits 70 after flushing stdio")
    "define internal void @aslRcV.exit() {"
    "entry:"
    (str "  %fnCount = add i64 0, " fnCount)
    (lines (releaseText globals))
    "  %s = load ptr, ptr @asl_gc_state_ptr"
    "  %unpublished = icmp eq ptr %s, null"
    "  br i1 %unpublished, label %report, label %classes"
    "classes:"
    "  br label %cls"
    "cls:"
    "  %sc = phi i64 [ 0, %classes ], [ %sc1, %clsNext ]"
    "  %n0 = phi i64 [ 0, %classes ], [ %nP, %clsNext ]"
    "  %c0 = phi i64 [ 0, %classes ], [ %cP, %clsNext ]"
    (str "  %clsMore = icmp ult i64 %sc, " (poolClasses))
    "  br i1 %clsMore, label %clsBody, label %report"
    "clsBody:"
    "  %caOff = mul i64 %sc, 24"
    (str "  %caOff1 = add i64 %caOff, " (classTable))
    "  %ca = getelementptr inbounds i8, ptr %s, i64 %caOff1"
    "  %first = load ptr, ptr %ca"
    "  br label %page"
    "page:"
    "  %p = phi ptr [ %first, %clsBody ], [ %pNext, %cellsDone ]"
    "  %n1 = phi i64 [ %n0, %clsBody ], [ %n3, %cellsDone ]"
    "  %c1 = phi i64 [ %c0, %clsBody ], [ %c3, %cellsDone ]"
    "  %pz = icmp eq ptr %p, null"
    "  br i1 %pz, label %clsNext, label %pageBody"
    "pageBody:"
    "  %ssp = getelementptr inbounds i8, ptr %p, i64 24"
    "  %ss = load i64, ptr %ssp"
    "  %limp = getelementptr inbounds i8, ptr %p, i64 56"
    "  %lim = load i64, ptr %limp"
    "  br label %cell"
    "cell:"
    "  %i = phi i64 [ 0, %pageBody ], [ %i1, %cellNext ]"
    "  %n2 = phi i64 [ %n1, %pageBody ], [ %n4, %cellNext ]"
    "  %c2 = phi i64 [ %c1, %pageBody ], [ %c4, %cellNext ]"
    "  %more = icmp slt i64 %i, %lim"
    "  br i1 %more, label %cellBody, label %cellsDone"
    "cellBody:"
    "  %word = lshr i64 %i, 6"
    "  %wo = shl i64 %word, 3"
    "  %wo1 = add i64 %wo, 72"
    "  %wp = getelementptr inbounds i8, ptr %p, i64 %wo1"
    "  %w = load i64, ptr %wp"
    "  %bitn = and i64 %i, 63"
    "  %wb = lshr i64 %w, %bitn"
    "  %b = and i64 %wb, 1"
    "  %inUse = icmp ne i64 %b, 0"
    "  br i1 %inUse, label %look, label %cellNext"
    "look:"
    "  %off = mul i64 %i, %ss"
    (str "  %off1 = add i64 %off, " (pageCells))
    "  %o = getelementptr inbounds i8, ptr %p, i64 %off1"
    "  %h = load i64, ptr %o"
    "  %ty0 = lshr i64 %h, 32"
    "  %ty = and i64 %ty0, 255"
    "  %rc0 = lshr i64 %h, 48"
    "  %rc = and i64 %rc0, 255"
    (str "  %dead = icmp eq i64 %ty, " (poisonType))
    "  %sticky = icmp eq i64 %rc, 255"
    "  %skip = or i1 %dead, %sticky"
    "  %c5 = add i64 %c2, 1"
    "  br i1 %skip, label %cellNext, label %leak"
    "leak:"
    "  %n5 = add i64 %n2, 1"
    "  %loud = icmp ule i64 %n5, 64"
    "  br i1 %loud, label %say, label %cellNext"
    "say:"
    "  %tyOk = icmp ult i64 %ty, 8"
    "  %tyx = select i1 %tyOk, i64 %ty, i64 0"
    "  %tnp = getelementptr ptr, ptr @aslRcV.types, i64 %tyx"
    "  %tn = load ptr, ptr %tnp"
    "  %refs = add i64 %rc, 1"
    "  %at = call i64 @aslRcV.siteAt(ptr %o)"
    (lines (siteArgs "at"))
    "  %sd = call i32 (i32, ptr, ...) @dprintf(i32 2, ptr @aslRcV.leakFmt, ptr %tn, i64 %refs, ptr %at.op, ptr %at.fn, i64 %at.k, ptr %o)"
    "  br label %cellNext"
    "cellNext:"
    "  %n4 = phi i64 [ %n2, %cellBody ], [ %n2, %look ], [ %n5, %leak ], [ %n5, %say ]"
    "  %c4 = phi i64 [ %c2, %cellBody ], [ %c5, %look ], [ %c5, %leak ], [ %c5, %say ]"
    "  %i1 = add i64 %i, 1"
    "  br label %cell"
    "cellsDone:"
    "  %n3 = phi i64 [ %n2, %cell ]"
    "  %c3 = phi i64 [ %c2, %cell ]"
    "  %pNext = load ptr, ptr %p"
    "  br label %page"
    "clsNext:"
    "  %nP = phi i64 [ %n1, %page ]"
    "  %cP = phi i64 [ %c1, %page ]"
    "  %sc1 = add i64 %sc, 1"
    "  br label %cls"
    "report:"
    "  %nR = phi i64 [ 0, %entry ], [ %n0, %cls ]"
    "  %cR = phi i64 [ 0, %entry ], [ %c0, %cls ]"
    "  %clean = icmp eq i64 %nR, 0"
    "  br i1 %clean, label %ok, label %leaky"
    "ok:"
    "  %so = call i32 (i32, ptr, ...) @dprintf(i32 2, ptr @aslRcV.okFmt, i64 %cR)"
    "  ret void"
    "leaky:"
    "  %sl = call i32 (i32, ptr, ...) @dprintf(i32 2, ptr @aslRcV.leaksFmt, i64 %nR, i64 %cR)"
    (callLine flushTy "%fl" "@fflush(ptr null)")
    (callLine exitTy "%ex" "@_exit(i32 70)")
    "  unreachable"
    "}"))

; (:m :ref GCR-RCVERIFY :do "an extern the module already declares keeps its declaration and its return type (asl1 declares _exit returning i64); only lines that start with declare count, since a compiler module carries declare texts as string constants")
fn declaredType decls: (List String) sym: String -> (Option String)
  (match (listHead (filter (fn [(l String)] -> Bool (stringContains? l (str " @" sym "("))) decls))
    ((none) (none))
    ((some l) (some (optionOr (stringSlice l 8 (optionOr (stringIndexOf l (str " @" sym "(")) 8)) "void"))))

fn externs -> (List (Pair String String))
  (list (pair "calloc" "declare ptr @calloc(i64, i64)") (pair "fflush" "declare i32 @fflush(ptr)") (pair "_exit" "declare void @_exit(i32)")
        (pair "atexit" "declare i32 @atexit(ptr)") (pair "dprintf" "declare i32 @dprintf(i32, ptr, ...)") (pair "llvm.trap" "declare void @llvm.trap()"))

fn declsText text: String decls: (List String) -> String
  (lines (listAppend
           (map pairSecond (filter (fn [(p (Pair String String))] -> Bool (none? (declaredType decls (pairFirst p)))) (externs)))
           (if (stringContains? text "\n@asl_gc_state_ptr = ") (list) (list "@asl_gc_state_ptr = weak global ptr null, align 8"))))

fn callLine ty: String dest: String rest: String -> String
  (if (= ty "void") (str "  call void " rest) (str "  " dest " = call " ty " " rest))

; (:m :ref GCR-RCVERIFY :do "the input is a finished notraceStats module (rc/rcFinishTextCounted notrace, counted); an anchor the pass rewrites that is missing is an error naming it, never a silently unchecked build")
fn verifyText text: String -> (Result String String)
  (let [(w (fold walkLine (Walk :fn "" :runtime true :alloc false :k 0 :fi 0 :names (list) :out (list) :bad "") (stringLines text)))]
    (if (not (stringEmpty? w.bad))
      (err (str "rcVerify: " w.bad))
      (let [(sited (lines (listReverse w.out)))
            (fns (cons "?" (map demangled (listReverse w.names))))
            (decls (filter (fn [(l String)] -> Bool (stringStartsWith? l "declare ")) (stringLines text)))]
        (andThen (andThen (andThen (andThen (andThen (patchDefine sited "ptr @aslRc.obj(" (objOld) (objNew)) (fn [(t String)] -> (Result String String) (patchDefine t "i32 @asl.main(" (resultOld) (resultNew))))
                                            (fn [(t String)] -> (Result String String) (patchDefine t "void @aslRc.ctor(" (ctorOld) (ctorNew))))
                                   (fn [(t String)] -> (Result String String)
                                     (if (stringContains? t (str "\n" (recycleDefine)))
                                       (ok (stringReplace t (str "\n" (recycleDefine)) (str "\n" (recycleNowDefine))))
                                       (err "rcVerify: no definition of @aslRc.recycle in the module"))))
                          poisoned)
                 (fn [(t String)] -> (Result String String)
                   (ok (str t "\n" (tableText "aslRcV.fns" fns) "\n" (runtimeText (listLength fns) (globalNames t) (optionOr (declaredType decls "fflush") "i32") (optionOr (declaredType decls "_exit") "void")) "\n" (declsText t decls) "\n")))))))
