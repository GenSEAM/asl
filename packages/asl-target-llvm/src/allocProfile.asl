(module asl-target-llvm/allocProfile
  :x [profileText profileMarker]
  :i [])

; (:m :ref ALLOC-SITE-PROFILE :do "the allocProfile build counts every allocation call by its emitting function and object kind and prints the top 20 by bytes at exit; it is a text pass over the finished program run only in that mode, so no other build carries a counter")

schema Site
  fn: String
  kind: String

schema Acc
  sites: (List Site)
  index: (Map String Int64)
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

fn bump k: Int64 table: String idx: Int64 by: String -> (List String)
  (let [(p (str "%aslProf" k "." table))]
    (list (str "  " p ".p = getelementptr inbounds i64, ptr @aslProf." table ", i64 " idx)
          (str "  " p ".v = load i64, ptr " p ".p")
          (str "  " p ".w = add i64 " p ".v, " by)
          (str "  store i64 " p ".w, ptr " p ".p")))

fn siteIndex acc: Acc fnName: String kind: String -> (Pair Acc Int64)
  (let [(key (str fnName " " kind))]
    (match (mapGet acc.index key)
      ((some i) (pair acc i))
      ((none) (let [(i (listLength acc.sites))]
                (pair (Acc :sites (listAppend acc.sites (list (Site :fn fnName :kind kind))) :index (mapSet acc.index key i) :calls acc.calls :out acc.out :texts acc.texts) i)))))

fn line acc: Acc fnName: String l: String -> Acc
  (match (if (allocator? fnName) (none) (allocArgs l))
    ((none) (Acc :sites acc.sites :index acc.index :calls acc.calls :out (cons l acc.out) :texts acc.texts))
    ((some tb)
      (let [(at (siteIndex acc fnName (kindOf (pairFirst tb))))
            (a (pairFirst at))
            (i (pairSecond at))
            (k a.calls)]
        (Acc :sites a.sites :index a.index :calls (+ k 1)
             :out (listAppend (listReverse (listAppend (bump k "cells" i "1") (bump k "bytes" i (pairSecond tb)))) (cons l a.out)) :texts a.texts))))

fn chunk fnName: String acc: Acc c: String -> Acc
  (let [(done (fold (fn [(a Acc) (l String)] -> Acc (line a fnName l)) acc (stringSplit c "\n")))]
    (Acc :sites done.sites :index done.index :calls done.calls :out (list) :texts (cons (stringJoin (listReverse done.out) "\n") done.texts)))

fn cStr name: String text: String -> String
  (str name " = private unnamed_addr constant [" (+ (stringLength text) 1) " x i8] c\"" (stringReplace (stringReplace text "\\" "\\5C") "\"" "\\22") "\\00\"")

fn tables sites: (List Site) -> (List String)
  (let [(n (listLength sites))
        (idx (range 0 n))]
    (listAppend
      (list (str "@aslProf.cells = internal global [" n " x i64] zeroinitializer")
            (str "@aslProf.bytes = internal global [" n " x i64] zeroinitializer")
            (str "@aslProf.done = internal global [" n " x i8] zeroinitializer")
            (cStr "@aslProf.fmt" "(:allocSite :fn \"%s\" :kind %s :cells %llu :bytes %llu)\n")
            (cStr "@aslProf.head" "(:allocProfile :sites %llu :top 20)\n"))
      (listAppend
        (listFlatMap (fn [(i Int64)] -> (List String)
                       (match (listGet sites i)
                         ((none) (list))
                         ((some s) (list (cStr (str "@aslProf.fn." i) (demangled s.fn)) (cStr (str "@aslProf.kind." i) s.kind)))))
                     idx)
        (list (str "@aslProf.fns = internal constant [" n " x ptr] [" (stringJoin (map (fn [(i Int64)] -> String (str "ptr @aslProf.fn." i)) idx) ", ") "]")
              (str "@aslProf.kinds = internal constant [" n " x ptr] [" (stringJoin (map (fn [(i Int64)] -> String (str "ptr @aslProf.kind." i)) idx) ", ") "]")))))

; (:m :ref ALLOC-SITE-PROFILE :do "twenty rounds, each picks the unprinted site with the most bytes and a nonzero count and prints it; no sort buffer, no allocation at exit")
fn reportText n: Int64 -> (List String)
  (list "define internal void @aslProf.report() {"
        "entry:"
        (str "  %h = call i32 (i32, ptr, ...) @dprintf(i32 2, ptr @aslProf.head, i64 " n ")")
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
        "  %dp = getelementptr inbounds i8, ptr @aslProf.done, i64 %j"
        "  %d = load i8, ptr %dp"
        "  %cp = getelementptr inbounds i64, ptr @aslProf.cells, i64 %j"
        "  %c = load i64, ptr %cp"
        "  %bp = getelementptr inbounds i64, ptr @aslProf.bytes, i64 %j"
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
        "  %mp = getelementptr inbounds i8, ptr @aslProf.done, i64 %best"
        "  store i8 1, ptr %mp"
        "  %fp = getelementptr inbounds ptr, ptr @aslProf.fns, i64 %best"
        "  %f = load ptr, ptr %fp"
        "  %kp = getelementptr inbounds ptr, ptr @aslProf.kinds, i64 %best"
        "  %k = load ptr, ptr %kp"
        "  %pcp = getelementptr inbounds i64, ptr @aslProf.cells, i64 %best"
        "  %pc = load i64, ptr %pcp"
        "  %w = call i32 (i32, ptr, ...) @dprintf(i32 2, ptr @aslProf.fmt, ptr %f, ptr %k, i64 %pc, i64 %top)"
        "  %r1 = add i64 %r, 1"
        "  br label %round"
        "done:"
        "  ret void"
        "}")

fn ctorHead -> String
  "define internal void @aslRc.ctor() {\nentry:\n"

; (:m :ref ALLOC-SITE-PROFILE :do "text is a finished RC program (its @aslRc.ctor registers the stats report); every allocation call outside the allocator itself gets two counter bumps, and the ctor registers the profile report unconditionally; a text without the ctor is returned unchanged")
fn profileText text: String -> String
  (if (not (stringContains? text (ctorHead)))
    text
    (let [(chunks (stringSplit text "\ndefine "))
          (start (Acc :sites (list) :index (mapEmpty) :calls 0 :out (list) :texts (list)))
          (first (chunk "" start (optionOr (listHead chunks) "")))
          (acc (fold (fn [(a Acc) (c String)] -> Acc (chunk (fnNameOf (before c "\n")) a c)) first (optionOr (listTail chunks) (list))))
          (body (stringJoin (listReverse acc.texts) "\ndefine "))]
      (str (stringReplace body (ctorHead) (str (ctorHead) "  %aslProf.at = call i32 @atexit(ptr @aslProf.report)\n"))
           "\n" (lines (tables acc.sites)) "\n" (lines (reportText (listLength acc.sites))) "\n")))
