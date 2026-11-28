(module asl-target-llvm/allocProfile
  :x [profileText profileMarker]
  :i [])

; (:m :ref ALLOC-SITE-PROFILE :do "the allocProfile build counts every allocation call by its emitting function and object kind and prints the top 20 by bytes at exit; it is a text pass over the finished program run only in that mode, so no other build carries a counter")

schema Site
  fn: String
  kind: String

schema Edge
  caller: String
  callee: String

schema Acc
  sites: (List Site)
  index: (Map String Int64)
  edges: (List Edge)
  edgeIndex: (Map String Int64)
  allocating: (Map String Bool)
  calls: Int64
  out: (List String)
  texts: (List String)

fn profileMarker -> String
  "@aslProf.report"

fn lines xs: (List String) -> String
  (stringJoin xs "\n")

fn allocCallees -> (List String)
  (list "@aslRc.alloc(" "@aslRc.allocFastCons(" "@asl_alloc(" "@asl_alloc_raw(" "@aslRc.allocFast." "@gcAsl.allocFast.")

fn allocator? fnName: String -> Bool
  (or (stringStartsWith? fnName "aslRc.") (or (stringStartsWith? fnName "gcAsl.") (stringStartsWith? fnName "asl_alloc")))

fn kindOf t: String -> String
  (cond
    ((= t "0") ":string") ((= t "1") ":cons") ((= t "2") ":record") ((= t "3") ":ctor")
    ((= t "4") ":closure") ((= t "5") ":bytes") ((= t "6") ":array") ((= t "7") ":handle")
    (else ":dynamic"))

fn after s: String sep: String -> String
  (match (stringIndexOf s sep)
    ((none) "")
    ((some at) (optionOr (stringSlice s (+ at (stringLength sep)) (stringLength s)) "")))

fn before s: String sep: String -> String
  (match (stringIndexOf s sep)
    ((none) s)
    ((some at) (optionOr (stringSlice s 0 at) s)))

; (:m :ref ALLOC-SITE-PROFILE :do "an allocation call is an instruction line   %x = call ptr @callee(i32 TYPE, i64 BYTES); the pair is (type, bytes) as operand text; a global string holding IR text (the compiler's own templates) starts with @ and is never one")
fn allocArgs line: String -> (Option (Pair String String))
  (if (and (stringStartsWith? line "  %") (and (stringContains? line " = call ptr @") (listAny? (fn [(c String)] -> Bool (stringContains? line (str "call ptr " c))) (allocCallees))))
    (let [(args (before (after (after line " = call ptr @") "(") ")"))]
      (if (and (stringStartsWith? args "i32 ") (stringContains? args ", i64 "))
        (some (pair (before (after args "i32 ") ",") (after args ", i64 ")))
        (none)))
    (none))

fn demangled name: String -> String
  (stringReplace (fold (fn [(s String) (p (Pair String String))] -> String (stringReplace s (pairFirst p) (pairSecond p)))
                       name
                       (list (pair "$2F" "/") (pair "$2D" "-") (pair "$2E" ".") (pair "$3F" "?") (pair "$21" "!") (pair "$5F" "_") (pair "$22" "'")))
                 "$24" "$")

fn fnNameOf header: String -> String
  (before (after header "@") "(")

fn bump k: Int64 table: String idx: String by: String -> (List String)
  (let [(p (str "%aslProf" k "." table))]
    (list (str "  " p ".p = getelementptr inbounds i64, ptr @aslProf." table ", i64 " idx)
          (str "  " p ".v = load i64, ptr " p ".p")
          (str "  " p ".w = add i64 " p ".v, " by)
          (str "  store i64 " p ".w, ptr " p ".p")))

; (:m :ref EMIT-MEM-TOP :do "a helper is a prelude function or a runtime one (no module qualifier, or a qualifier like valrt, listrt or rterr); a site inside one says only valrt.str, so its allocations are also charged to the nearest module function that called into the helper chain; a package root module (asl-target-llvm.f) is a module, not a helper")
fn helper? fnName: String -> Bool
  (let [(d (demangled fnName))
        (q (before d "."))]
    (cond
      ((stringContains? d "/") false)
      ((stringStartsWith? d "prelude.") true)
      ((not (stringContains? d ".")) true)
      (else (or (stringEndsWith? q "rt") (stringStartsWith? q "rt")))))

fn calleeOf l: String -> String
  (before (after (after l "call ") "@") "(")

; (:m :ref EMIT-MEM-TOP :do "a direct callee is one bare global name; an indirect call through a register yields text with a space, comma or parenthesis and is not charged")
fn named? c: String -> Bool
  (and (not (stringEmpty? c)) (not (listAny? (fn [(x String)] -> Bool (stringContains? c x)) (list " " "," ")" "%" "\"" "="))))

; (:m :ref EMIT-MEM-TOP :do "a call from a module function to a helper, defined in the text or in the C runtime (whose strings come back through @mkStr and valrt.str), as a plain instruction line")
fn helperCall? acc: Acc fnName: String l: String -> Bool
  (and (stringStartsWith? l "  ")
       (and (stringContains? l "call ")
            (and (not (helper? fnName))
                 (let [(c (calleeOf l))]
                   (and (named? c) (and (helper? c) (and (not (allocator? c)) (mapHas? acc.allocating c))))))))

fn callsIn c: String -> (List String)
  (filter named? (map calleeOf (filter (fn [(l String)] -> Bool (and (stringStartsWith? l "  ") (stringContains? l "call "))) (stringSplit c "\n"))))

fn sitesIn? c: String -> Bool
  (listAny? (fn [(l String)] -> Bool (some? (allocArgs l))) (stringSplit c "\n"))

; (:m :ref EMIT-MEM-TOP :do "a C function of the runtime (asl_ prefix) may return a heap value through mkStr; any other extern (libc, llvm intrinsics) does not allocate on the ASL heap")
fn externAllocates? c: String -> Bool
  (stringStartsWith? c "asl_")

fn spread rev: (Map String (List String)) seen: (Map String Bool) queue: (List String) -> (Map String Bool)
  (match (listHead queue)
    ((none) seen)
    ((some f)
      (let [(fresh (filter (fn [(c String)] -> Bool (not (mapHas? seen c))) (mapGetOr rev f (list))))]
        (spread rev (fold (fn [(m (Map String Bool)) (c String)] -> (Map String Bool) (mapSet m c true)) seen fresh) (listAppend fresh (optionOr (listTail queue) (list)))))))

; (:m :ref EMIT-MEM-TOP :do "the functions that may allocate: those with a site, the asl_ externs, and every function calling one of them, to a fixed point over reverse call edges; only calls into this set are charged, which keeps the profile build linkable (charging every call made emitAllocTest's text 128 MB and its link timed out)")
fn allocating chunks: (List String) -> (Map String Bool)
  (let [(fns (map (fn [(c String)] -> (Pair String String) (pair (fnNameOf (before c "\n")) c)) (optionOr (listTail chunks) (list))))
        (defined (fold (fn [(m (Map String Bool)) (p (Pair String String))] -> (Map String Bool) (mapSet m (pairFirst p) true)) (mapEmpty) fns))
        (edges (listFlatMap (fn [(p (Pair String String))] -> (List (Pair String String)) (map (fn [(c String)] -> (Pair String String) (pair c (pairFirst p))) (callsIn (pairSecond p)))) fns))
        (rev (fold (fn [(m (Map String (List String))) (e (Pair String String))] -> (Map String (List String)) (mapSet m (pairFirst e) (cons (pairSecond e) (mapGetOr m (pairFirst e) (list))))) (mapEmpty) edges))
        (roots (listAppend (map pairFirst (filter (fn [(p (Pair String String))] -> Bool (and (not (allocator? (pairFirst p))) (sitesIn? (pairSecond p)))) fns))
                           (filter (fn [(c String)] -> Bool (and (externAllocates? c) (not (mapHas? defined c)))) (map pairFirst edges))))
        (seen (fold (fn [(m (Map String Bool)) (r String)] -> (Map String Bool) (mapSet m r true)) (mapEmpty) roots))]
    (spread rev seen roots))


fn edgeIndex acc: Acc caller: String callee: String -> (Pair Acc Int64)
  (let [(key (str caller " " callee))]
    (match (mapGet acc.edgeIndex key)
      ((some i) (pair acc i))
      ((none) (let [(i (+ (listLength acc.edges) 1))]
                (pair (Acc :sites acc.sites :index acc.index :edges (listAppend acc.edges (list (Edge :caller caller :callee callee))) :edgeIndex (mapSet acc.edgeIndex key i) :allocating acc.allocating :calls acc.calls :out acc.out :texts acc.texts) i)))))

fn siteIndex acc: Acc fnName: String kind: String -> (Pair Acc Int64)
  (let [(key (str fnName " " kind))]
    (match (mapGet acc.index key)
      ((some i) (pair acc i))
      ((none) (let [(i (listLength acc.sites))]
                (pair (Acc :sites (listAppend acc.sites (list (Site :fn fnName :kind kind))) :index (mapSet acc.index key i) :edges acc.edges :edgeIndex acc.edgeIndex :allocating acc.allocating :calls acc.calls :out acc.out :texts acc.texts) i)))))

fn emit acc: Acc calls: Int64 xs: (List String) -> Acc
  (Acc :sites acc.sites :index acc.index :edges acc.edges :edgeIndex acc.edgeIndex :allocating acc.allocating :calls calls :out (listAppend (listReverse xs) acc.out) :texts acc.texts)

; (:m :ref EMIT-MEM-TOP :do "@aslProf.edge holds the edge of the innermost module-to-helper call in flight: the call site saves it, sets its own and restores it after the call; a musttail call (nothing may follow it) only sets it, so a helper frame that called this function may charge its later allocations to that edge; an allocation inside a helper charges the current edge as well as its own site")
fn line acc: Acc fnName: String l: String -> Acc
  (if (helperCall? acc fnName l)
    (let [(at (edgeIndex acc fnName (calleeOf l)))
          (a (pairFirst at))
          (k a.calls)
          (o (str "%aslPE" k ".o"))]
      (if (stringContains? l "musttail ")
        (emit a (+ k 1) (list (str "  store i64 " (pairSecond at) ", ptr @aslProf.edge") l))
        (emit a (+ k 1) (list (str "  " o " = load i64, ptr @aslProf.edge") (str "  store i64 " (pairSecond at) ", ptr @aslProf.edge") l (str "  store i64 " o ", ptr @aslProf.edge")))))
    (match (if (allocator? fnName) (none) (allocArgs l))
      ((none) (emit acc acc.calls (list l)))
      ((some tb)
        (let [(at (siteIndex acc fnName (kindOf (pairFirst tb))))
              (a (pairFirst at))
              (k a.calls)
              (own (listAppend (bump k "cells" (str (pairSecond at)) "1") (bump k "bytes" (str (pairSecond at)) (pairSecond tb))))
              (e (str "%aslProf" k ".e"))
              (charged (if (helper? fnName)
                         (cons (str "  " e " = load i64, ptr @aslProf.edge") (listAppend (bump k "ecells" e "1") (bump k "ebytes" e (pairSecond tb))))
                         (list)))]
          (emit a (+ k 1) (cons l (listAppend own charged)))))))

fn chunk fnName: String acc: Acc c: String -> Acc
  (let [(done (fold (fn [(a Acc) (l String)] -> Acc (line a fnName l)) acc (stringSplit c "\n")))]
    (Acc :sites done.sites :index done.index :edges done.edges :edgeIndex done.edgeIndex :allocating done.allocating :calls done.calls :out (list) :texts (cons (stringJoin (listReverse done.out) "\n") done.texts)))

fn cStr name: String text: String -> String
  (str name " = private unnamed_addr constant [" (+ (stringLength text) 1) " x i8] c\"" (stringReplace (stringReplace text "\\" "\\5C") "\"" "\\22") "\\00\"")

; (:m :ref EMIT-MEM-TOP :do "one ranked table: p prefixes its globals (empty for sites, e for caller edges), each row names two strings printed by fmt before its cells and bytes")
fn tableText p: String rows: (List (Pair String String)) fmt: String head: String -> (List String)
  (let [(n (listLength rows))
        (idx (range 0 n))
        (g (str "@aslProf." p))]
    (listAppend
      (list (str g "cells = internal global [" n " x i64] zeroinitializer")
            (str g "bytes = internal global [" n " x i64] zeroinitializer")
            (str g "done = internal global [" n " x i8] zeroinitializer")
            (cStr (str g "fmt") fmt)
            (cStr (str g "head") head))
      (listAppend
        (listFlatMap (fn [(i Int64)] -> (List String)
                       (match (listGet rows i)
                         ((none) (list))
                         ((some r) (list (cStr (str g "a." i) (pairFirst r)) (cStr (str g "b." i) (pairSecond r))))))
                     idx)
        (list (str g "as = internal constant [" n " x ptr] [" (stringJoin (map (fn [(i Int64)] -> String (str "ptr " g "a." i)) idx) ", ") "]")
              (str g "bs = internal constant [" n " x ptr] [" (stringJoin (map (fn [(i Int64)] -> String (str "ptr " g "b." i)) idx) ", ") "]")))))

fn tables sites: (List Site) edges: (List Edge) -> (List String)
  (listAppend
    (tableText "" (map (fn [(s Site)] -> (Pair String String) (pair (demangled s.fn) s.kind)) sites)
               "(:allocSite :fn \"%s\" :kind %s :cells %llu :bytes %llu)\n" "(:allocProfile :sites %llu :top 20)\n")
    (cons "@aslProf.edge = internal global i64 0"
          (tableText "e" (cons (pair "?" "?") (map (fn [(e Edge)] -> (Pair String String) (pair (demangled e.caller) (demangled e.callee))) edges))
                     "(:allocCaller :caller \"%s\" :callee \"%s\" :cells %llu :bytes %llu)\n" "(:allocCallers :slots %llu :top 20)\n")))

; (:m :ref ALLOC-SITE-PROFILE :do "twenty rounds, each picks the unprinted row with the most bytes and a nonzero count and prints it; no sort buffer, no allocation at exit")
fn reportText p: String n: Int64 -> (List String)
  (let [(g (str "@aslProf." p))]
    (list (str "define internal void " g "top() {")
          "entry:"
          (str "  %h = call i32 (i32, ptr, ...) @dprintf(i32 2, ptr " g "head, i64 " n ")")
          "  br label %round"
          "round:"
          "  %r = phi i64 [ 0, %entry ], [ %r1, %print ]"
          "  %more = icmp ult i64 %r, 20"
          "  br i1 %more, label %scan, label %done"
          "scan:"
          "  br label %look"
          "look:"
          "  %j = phi i64 [ 0, %scan ], [ %j1, %next ]"
          "  %best = phi i64 [ -1, %scan ], [ %best1, %next ]"
          "  %top = phi i64 [ 0, %scan ], [ %top1, %next ]"
          (str "  %in = icmp ult i64 %j, " n)
          "  br i1 %in, label %test, label %chosen"
          "test:"
          (str "  %dp = getelementptr inbounds i8, ptr " g "done, i64 %j")
          "  %d = load i8, ptr %dp"
          (str "  %cp = getelementptr inbounds i64, ptr " g "cells, i64 %j")
          "  %c = load i64, ptr %cp"
          (str "  %bp = getelementptr inbounds i64, ptr " g "bytes, i64 %j")
          "  %b = load i64, ptr %bp"
          "  %open = icmp eq i8 %d, 0"
          "  %used = icmp ne i64 %c, 0"
          "  %bigger = icmp ugt i64 %b, %top"
          "  %first = icmp eq i64 %best, -1"
          "  %wins = or i1 %bigger, %first"
          "  %ok1 = and i1 %open, %used"
          "  %ok = and i1 %ok1, %wins"
          "  %best1 = select i1 %ok, i64 %j, i64 %best"
          "  %top1 = select i1 %ok, i64 %b, i64 %top"
          "  br label %next"
          "next:"
          "  %j1 = add i64 %j, 1"
          "  br label %look"
          "chosen:"
          "  %none = icmp eq i64 %best, -1"
          "  br i1 %none, label %done, label %print"
          "print:"
          (str "  %mp = getelementptr inbounds i8, ptr " g "done, i64 %best")
          "  store i8 1, ptr %mp"
          (str "  %fp = getelementptr inbounds ptr, ptr " g "as, i64 %best")
          "  %f = load ptr, ptr %fp"
          (str "  %kp = getelementptr inbounds ptr, ptr " g "bs, i64 %best")
          "  %k = load ptr, ptr %kp"
          (str "  %pcp = getelementptr inbounds i64, ptr " g "cells, i64 %best")
          "  %pc = load i64, ptr %pcp"
          (str "  %w = call i32 (i32, ptr, ...) @dprintf(i32 2, ptr " g "fmt, ptr %f, ptr %k, i64 %pc, i64 %top)")
          "  %r1 = add i64 %r, 1"
          "  br label %round"
          "done:"
          "  ret void"
          "}"))

fn ctorHead -> String
  "define internal void @aslRc.ctor() {\nentry:\n"

; (:m :ref ALLOC-SITE-PROFILE :do "text is a finished RC program (its @aslRc.ctor registers the stats report); every allocation call outside the allocator itself gets counter bumps, and the ctor registers the profile report unconditionally; a text without the ctor is returned unchanged")
fn profileText text: String -> String
  (if (not (stringContains? text (ctorHead)))
    text
    (let [(chunks (stringSplit text "\ndefine "))
          (start (Acc :sites (list) :index (mapEmpty) :edges (list) :edgeIndex (mapEmpty) :allocating (allocating chunks) :calls 0 :out (list) :texts (list)))
          (first (chunk "" start (optionOr (listHead chunks) "")))
          (acc (fold (fn [(a Acc) (c String)] -> Acc (chunk (fnNameOf (before c "\n")) a c)) first (optionOr (listTail chunks) (list))))
          (body (stringJoin (listReverse acc.texts) "\ndefine "))]
      (str (stringReplace body (ctorHead) (str (ctorHead) "  %aslProf.at = call i32 @atexit(ptr @aslProf.report)\n"))
           "\n" (lines (tables acc.sites acc.edges))
           "\n" (lines (reportText "" (listLength acc.sites)))
           "\n" (lines (reportText "e" (+ (listLength acc.edges) 1)))
           "\ndefine internal void @aslProf.report() {\nentry:\n  call void @aslProf.top()\n  call void @aslProf.etop()\n  ret void\n}\n")))

