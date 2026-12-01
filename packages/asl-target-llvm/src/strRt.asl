(module asl-target-llvm/strRt
  :x [strSplice joinFront splitFront splitHeader ownCall]
  :i [])

; (:m :ref STRING-JOIN-SPLIT :do "stringJoin and stringSplit build their result by repeated stringConcat and stringSlice in the prelude (every join level copies the whole text again, a split copies the text to Bytes and scans it byte by byte in ASL); on the untraced RC build the compiled preludeJoinAll and preludeSplit get a native front that sums the part lengths and allocates once, and that finds each separator with memmem and cuts every piece once, the reference bodies stay as $ref for every shape the front does not handle (fewer than two parts, an element that is not a String, an empty separator, a split with a start or an accumulator)")
fn mangled name: String -> String
  (str "@prelude$2E" name)

fn joinHeader -> String
  (str "\ndefine tailcc %Val " (mangled "preludeJoinAll") "(%Val %xs, %Val %sep) {\n")

fn splitHeader -> String
  (str "\ndefine tailcc %Val " (mangled "preludeSplit") "(%Val %s, %Val %sep, i64 %start, i64 %i) {\n")

fn flat parts: (List (List String)) -> (List String)
  (listFlatMap (fn [(p (List String))] -> (List String) p) parts)

fn lines xs: (List String) -> String
  (stringJoin xs "\n")

fn tagIs d: String v: String tag: Int64 -> (List String)
  (list (str "  " d ".w = extractvalue %Val " v ", 0")
        (str "  " d ".t = and i64 " d ".w, 4294967295")
        (str "  " d " = icmp eq i64 " d ".t, " tag))

fn ptrOf d: String v: String -> (List String)
  (list (str "  " d ".w = extractvalue %Val " v ", 1")
        (str "  " d " = inttoptr i64 " d ".w to ptr"))

; (:m :ref STRING-JOIN-SPLIT :do "the compiled preludeJoinAll owns its list (the reference drops it) and only reads its separator; the front walks the cells once to add the lengths, allocates the whole String, copies each part and separator, then drops the list")
fn joinBody -> (List String)
  (flat (list
    (tagIs "%xList" "%joinArg0" 6)
    (tagIs "%sStr" "%joinArg1" 5)
    (list "  %ok0 = and i1 %xList, %sStr"
          "  br i1 %ok0, label %scanInit, label %slow"
          "scanInit:")
    (ptrOf "%xo" "%joinArg0")
    (ptrOf "%so" "%joinArg1")
    (list "  %slp = getelementptr inbounds i8, ptr %so, i64 8"
          "  %slen = load i64, ptr %slp"
          "  %stx = getelementptr inbounds i8, ptr %so, i64 16"
          "  br label %scan"
          "scan:"
          "  %c = phi ptr [ %xo, %scanInit ], [ %cn, %scanLen ]"
          "  %n = phi i64 [ 0, %scanInit ], [ %n1, %scanLen ]"
          "  %tot = phi i64 [ 0, %scanInit ], [ %tot1, %scanLen ]"
          "  %end = icmp eq ptr %c, null"
          "  br i1 %end, label %scanDone, label %scanBody"
          "scanBody:"
          "  %hp = getelementptr inbounds i8, ptr %c, i64 8"
          "  %hv = load %Val, ptr %hp")
    (tagIs "%hStr" "%hv" 5)
    (list "  br i1 %hStr, label %scanLen, label %slow"
          "scanLen:")
    (ptrOf "%ho" "%hv")
    (list "  %hlp = getelementptr inbounds i8, ptr %ho, i64 8"
          "  %hl = load i64, ptr %hlp"
          "  %tot1 = add i64 %tot, %hl"
          "  %n1 = add i64 %n, 1"
          "  %tp = getelementptr inbounds i8, ptr %c, i64 24"
          "  %tv = load %Val, ptr %tp"
          "  %tw0 = extractvalue %Val %tv, 0"
          "  %tw = and i64 %tw0, 4294967295"
          "  %tList = icmp eq i64 %tw, 6"
          "  %tow = extractvalue %Val %tv, 1"
          "  %cn = inttoptr i64 %tow to ptr"
          "  br i1 %tList, label %scan, label %slow"
          "scanDone:"
          "  %few = icmp ult i64 %n, 2"
          "  br i1 %few, label %slow, label %build"
          "build:"
          "  %nm1 = sub i64 %n, 1"
          "  %sepTot = mul i64 %nm1, %slen"
          "  %total = add i64 %tot, %sepTot"
          "  %bytes = add i64 %total, 17"
          "  %new = call ptr @asl_alloc(i32 0, i64 %bytes)"
          "  %nlp = getelementptr inbounds i8, ptr %new, i64 8"
          "  store i64 %total, ptr %nlp"
          "  %dst0 = getelementptr inbounds i8, ptr %new, i64 16"
          "  br label %copy"
          "copy:"
          "  %c2 = phi ptr [ %xo, %build ], [ %cn2, %copySep ]"
          "  %d = phi ptr [ %dst0, %build ], [ %d2, %copySep ]"
          "  %hp2 = getelementptr inbounds i8, ptr %c2, i64 8"
          "  %hv2 = load %Val, ptr %hp2")
    (ptrOf "%ho2" "%hv2")
    (list "  %hlp2 = getelementptr inbounds i8, ptr %ho2, i64 8"
          "  %hl2 = load i64, ptr %hlp2"
          "  %htx2 = getelementptr inbounds i8, ptr %ho2, i64 16"
          "  call void @llvm.memcpy.p0.p0.i64(ptr %d, ptr %htx2, i64 %hl2, i1 false)"
          "  %d1 = getelementptr inbounds i8, ptr %d, i64 %hl2"
          "  %tp2 = getelementptr inbounds i8, ptr %c2, i64 24"
          "  %tv2 = load %Val, ptr %tp2"
          "  %tow2 = extractvalue %Val %tv2, 1"
          "  %cn2 = inttoptr i64 %tow2 to ptr"
          "  %more = icmp ne ptr %cn2, null"
          "  br i1 %more, label %copySep, label %fin"
          "copySep:"
          "  call void @llvm.memcpy.p0.p0.i64(ptr %d1, ptr %stx, i64 %slen, i1 false)"
          "  %d2 = getelementptr inbounds i8, ptr %d1, i64 %slen"
          "  br label %copy"
          "fin:"
          "  store i8 0, ptr %d1"
          "  %dk = call tailcc i64 @aslRcDrop(%Val %joinArg0)"
          "  %nw = ptrtoint ptr %new to i64"
          "  %r = insertvalue %Val { i64 5, i64 0 }, i64 %nw, 1"
          "  ret %Val %r"
          "slow:"
          (str "  %refR = tail call tailcc %Val " (mangled "preludeJoinAll") "$ref(%Val %joinArg0, %Val %joinArg1)")
          "  ret %Val %refR")))

; (:m :ref STRING-JOIN-SPLIT :do "the compiled preludeSplit only reads its text and separator; the front takes the call with start 0, index 0 and an empty accumulator in the first spill slot (what stringSplit and stringReplace pass), cuts each piece with memmem into a fresh String and links its cons cell behind the previous one, so the list comes out in order with no reverse")
fn splitBody -> (List String)
  (flat (list
    (list "  %accp = getelementptr inbounds [1024 x %Val], ptr @asl_rt_spill, i64 0, i64 0"
          "  %acc = load %Val, ptr %accp")
    (tagIs "%sStr" "%splitArg0" 5)
    (tagIs "%pStr" "%splitArg1" 5)
    (tagIs "%aList" "%acc" 6)
    (list "  %aw = extractvalue %Val %acc, 1"
          "  %aEmpty = icmp eq i64 %aw, 0"
          "  %z = or i64 %splitArg2, %splitArg3"
          "  %zero = icmp eq i64 %z, 0"
          "  %ok0 = and i1 %sStr, %pStr"
          "  %ok1 = and i1 %aList, %aEmpty"
          "  %ok2 = and i1 %ok0, %ok1"
          "  %ok3 = and i1 %ok2, %zero"
          "  br i1 %ok3, label %go, label %slow"
          "go:")
    (ptrOf "%so" "%splitArg0")
    (ptrOf "%po" "%splitArg1")
    (list "  %slp = getelementptr inbounds i8, ptr %so, i64 8"
          "  %slen = load i64, ptr %slp"
          "  %stx = getelementptr inbounds i8, ptr %so, i64 16"
          "  %plp = getelementptr inbounds i8, ptr %po, i64 8"
          "  %plen = load i64, ptr %plp"
          "  %ptx = getelementptr inbounds i8, ptr %po, i64 16"
          "  %pPos = icmp ugt i64 %plen, 0"
          "  br i1 %pPos, label %loop, label %slow"
          "loop:"
          "  %pos = phi i64 [ 0, %go ], [ %npos, %join ]"
          "  %prev = phi ptr [ null, %go ], [ %cell, %join ]"
          "  %head = phi ptr [ null, %go ], [ %head1, %join ]"
          "  %rem = sub i64 %slen, %pos"
          "  %cur = getelementptr inbounds i8, ptr %stx, i64 %pos"
          "  %hit = call ptr @memmem(ptr %cur, i64 %rem, ptr %ptx, i64 %plen)"
          "  %found = icmp ne ptr %hit, null"
          "  %hi = ptrtoint ptr %hit to i64"
          "  %ci = ptrtoint ptr %cur to i64"
          "  %off = sub i64 %hi, %ci"
          "  %pl = select i1 %found, i64 %off, i64 %rem"
          "  %bytes = add i64 %pl, 17"
          "  %str = call ptr @asl_alloc(i32 0, i64 %bytes)"
          "  %nlp = getelementptr inbounds i8, ptr %str, i64 8"
          "  store i64 %pl, ptr %nlp"
          "  %dst = getelementptr inbounds i8, ptr %str, i64 16"
          "  call void @llvm.memcpy.p0.p0.i64(ptr %dst, ptr %cur, i64 %pl, i1 false)"
          "  %endp = getelementptr inbounds i8, ptr %dst, i64 %pl"
          "  store i8 0, ptr %endp"
          "  %cell = call ptr @gcAsl.allocFastCons(i32 1, i64 40)"
          "  %carp = getelementptr inbounds i8, ptr %cell, i64 8"
          "  %strw = ptrtoint ptr %str to i64"
          "  %carv = insertvalue %Val { i64 5, i64 0 }, i64 %strw, 1"
          "  store %Val %carv, ptr %carp"
          "  %cdrp = getelementptr inbounds i8, ptr %cell, i64 24"
          "  store %Val { i64 6, i64 0 }, ptr %cdrp"
          "  %first = icmp eq ptr %prev, null"
          "  br i1 %first, label %join, label %link"
          "link:"
          "  %pcdr = getelementptr inbounds i8, ptr %prev, i64 24"
          "  %cellw = ptrtoint ptr %cell to i64"
          "  %cv = insertvalue %Val { i64 6, i64 0 }, i64 %cellw, 1"
          "  store %Val %cv, ptr %pcdr"
          "  br label %join"
          "join:"
          "  %head1 = select i1 %first, ptr %cell, ptr %head"
          "  %adv = add i64 %pl, %plen"
          "  %npos = add i64 %pos, %adv"
          "  br i1 %found, label %loop, label %fin"
          "fin:"
          "  %hw = ptrtoint ptr %head1 to i64"
          "  %res = insertvalue %Val { i64 6, i64 0 }, i64 %hw, 1"
          "  ret %Val %res"
          "slow:"
          (str "  %refR = tail call tailcc %Val " (mangled "preludeSplit") "$ref(%Val %splitArg0, %Val %splitArg1, i64 %splitArg2, i64 %splitArg3)")
          "  ret %Val %refR")))

fn joinFront -> String
  (str "\ndefine tailcc %Val " (mangled "preludeJoinAll") "(%Val %joinArg0, %Val %joinArg1) {\nentry:\n" (lines (joinBody)) "\n}\n"
       "\ndefine tailcc %Val " (mangled "preludeJoinAll") "$ref(%Val %xs, %Val %sep) {\n")

fn splitFront -> String
  (str "\ndefine tailcc %Val " (mangled "preludeSplit") "(%Val %splitArg0, %Val %splitArg1, i64 %splitArg2, i64 %splitArg3) {\nentry:\n" (lines (splitBody)) "\n}\n"
       "\ndefine tailcc %Val " (mangled "preludeSplit") "$ref(%Val %s, %Val %sep, i64 %start, i64 %i) {\n")

fn addFront text: String header: String front: String -> String
  (if (stringContains? text header) (stringReplace text header front) text)

fn ownCall -> String
  "call %Val @aslStr.own("

fn ownHeader -> String
  "define internal %Val @aslStr.own(ptr %args, i64 %count) {"

; (:m :ref STR-CONCAT-FAST :do "the items after the first are Strings (the caller checked every tag); their bytes go one after another from dst, and the end is returned for the NUL")
fn copyRestText -> String
  (lines (list "define internal ptr @aslStr.copyRest(ptr %args, i64 %count, ptr %dst) {"
               "entry:"
               "  br label %loop"
               "loop:"
               "  %i = phi i64 [ 1, %entry ], [ %i1, %body ]"
               "  %d = phi ptr [ %dst, %entry ], [ %d1, %body ]"
               "  %end = icmp uge i64 %i, %count"
               "  br i1 %end, label %done, label %body"
               "body:"
               "  %ip = getelementptr %Val, ptr %args, i64 %i"
               "  %iv = load %Val, ptr %ip"
               "  %iow = extractvalue %Val %iv, 1"
               "  %io = inttoptr i64 %iow to ptr"
               "  %ilp = getelementptr inbounds i8, ptr %io, i64 8"
               "  %il = load i64, ptr %ilp"
               "  %itx = getelementptr inbounds i8, ptr %io, i64 16"
               "  call void @llvm.memcpy.p0.p0.i64(ptr %d, ptr %itx, i64 %il, i1 false)"
               "  %d1 = getelementptr inbounds i8, ptr %d, i64 %il"
               "  %i1 = add i64 %i, 1"
               "  br label %loop"
               "done:"
               "  ret ptr %d"
               "}"))

; (:m :ref STR-CONCAT-FAST :do "a str whose first argument RC hands over (rc strOwned): when every argument is a String the result is built from the summed lengths with memcpy, no format buffer; a first argument held only here (count 0, a plain String cell, and under the traced runtime a pooled one, since large cells are not counted there) takes the rest in place when its cell has room, and otherwise moves to a cell with a quarter more room plus 16 bytes, so n appends to one accumulator copy O(n) bytes in all; the room is the header's allocated size, which every String allocation stamps; a shared first argument is copied to an exact cell and released; any other argument, or a result past 1 GiB, goes to asl_rt_format_many as before and the first argument is released after")
fn ownText notrace: Bool -> String
  (lines (list (ownHeader)
               "entry:"
               "  %a0 = load %Val, ptr %args"
               "  %w0 = extractvalue %Val %a0, 0"
               "  %t0 = and i64 %w0, 4294967295"
               "  %ow = extractvalue %Val %a0, 1"
               "  %s0 = icmp eq i64 %t0, 5"
               "  %n0 = icmp ne i64 %ow, 0"
               "  %ok0 = and i1 %s0, %n0"
               "  br i1 %ok0, label %scan, label %slow"
               "scan:"
               "  %i = phi i64 [ 1, %entry ], [ %i1, %scanLen ]"
               "  %tot = phi i64 [ 0, %entry ], [ %tot1, %scanLen ]"
               "  %end = icmp uge i64 %i, %count"
               "  br i1 %end, label %sized, label %scanItem"
               "scanItem:"
               "  %ip = getelementptr %Val, ptr %args, i64 %i"
               "  %iv = load %Val, ptr %ip"
               "  %iw = extractvalue %Val %iv, 0"
               "  %it = and i64 %iw, 4294967295"
               "  %iow = extractvalue %Val %iv, 1"
               "  %is = icmp eq i64 %it, 5"
               "  %inz = icmp ne i64 %iow, 0"
               "  %iok = and i1 %is, %inz"
               "  br i1 %iok, label %scanLen, label %slow"
               "scanLen:"
               "  %io = inttoptr i64 %iow to ptr"
               "  %ilp = getelementptr inbounds i8, ptr %io, i64 8"
               "  %il = load i64, ptr %ilp"
               "  %tot1 = add i64 %tot, %il"
               "  %i1 = add i64 %i, 1"
               "  br label %scan"
               "sized:"
               "  %o = inttoptr i64 %ow to ptr"
               "  %alp = getelementptr inbounds i8, ptr %o, i64 8"
               "  %alen = load i64, ptr %alp"
               "  %need = add i64 %alen, %tot"
               "  %big = icmp ugt i64 %need, 1073741823"
               "  br i1 %big, label %slow, label %head"
               "head:"
               "  %h = load i64, ptr %o"
               "  %ty = lshr i64 %h, 32"
               "  %ty8 = and i64 %ty, 255"
               "  %cnt = lshr i64 %h, 48"
               "  %cnt8 = and i64 %cnt, 255"
               "  %plain = icmp eq i64 %ty8, 0"
               "  %one = icmp eq i64 %cnt8, 0"
               "  %own0 = and i1 %plain, %one"
               (if notrace
                 "  %own = and i1 %own0, true"
                 "  %cls = lshr i64 %h, 56\n  %pooled = icmp ne i64 %cls, 255\n  %own = and i1 %own0, %pooled")
               "  %n32 = and i64 %h, 4294967295"
               "  %sane = icmp uge i64 %n32, 17"
               "  %cap = sub i64 %n32, 17"
               "  %room0 = icmp ule i64 %need, %cap"
               "  %room = and i1 %sane, %room0"
               "  %fits = and i1 %own, %room"
               "  br i1 %fits, label %inPlace, label %fresh"
               "inPlace:"
               "  %d0 = getelementptr inbounds i8, ptr %o, i64 16"
               "  %dst = getelementptr inbounds i8, ptr %d0, i64 %alen"
               "  %e = call ptr @aslStr.copyRest(ptr %args, i64 %count, ptr %dst)"
               "  store i8 0, ptr %e"
               "  store i64 %need, ptr %alp"
               "  ret %Val %a0"
               "fresh:"
               "  %slack = lshr i64 %need, 2"
               "  %grown = add i64 %need, %slack"
               "  %grown16 = add i64 %grown, 16"
               "  %ncap = select i1 %own, i64 %grown16, i64 %need"
               "  %bytes = add i64 %ncap, 17"
               "  %new = call ptr @asl_alloc(i32 0, i64 %bytes)"
               "  %nlp = getelementptr inbounds i8, ptr %new, i64 8"
               "  store i64 %need, ptr %nlp"
               "  %nd = getelementptr inbounds i8, ptr %new, i64 16"
               "  %od = getelementptr inbounds i8, ptr %o, i64 16"
               "  call void @llvm.memcpy.p0.p0.i64(ptr %nd, ptr %od, i64 %alen, i1 false)"
               "  %nd1 = getelementptr inbounds i8, ptr %nd, i64 %alen"
               "  %ne = call ptr @aslStr.copyRest(ptr %args, i64 %count, ptr %nd1)"
               "  store i8 0, ptr %ne"
               "  %dk = call tailcc i64 @aslRcDrop(%Val %a0)"
               "  %nw = ptrtoint ptr %new to i64"
               "  %r = insertvalue %Val { i64 5, i64 0 }, i64 %nw, 1"
               "  ret %Val %r"
               "slow:"
               "  %sr = call %Val @asl_rt_format_many(ptr %args, i64 %count, i32 0)"
               "  %dk2 = call tailcc i64 @aslRcDrop(%Val %a0)"
               "  ret %Val %sr"
               "}"))

; (:m :ref STR-CONCAT-FAST :do "the helper is added once, only to a text that calls it, under both RC runtimes (its ownership test reads the runtime); the call and the define are matched at the start of an instruction and of a line, since a module that compiles this file (the CLI) holds both texts as string constants")
fn ownSplice text: String notrace: Bool -> String
  (if (and (stringContains? text (str " = " (ownCall) "ptr ")) (not (stringContains? text (str "\n" (ownHeader)))))
    (str text "\n" (ownText notrace) "\n" (copyRestText) "\n")
    text)

; (:m :ref STRING-JOIN-SPLIT :do "a text without the compiled define (the exact header, so a changed prelude parameter list drops the front) is returned unchanged; the memmem declaration is not added here: the module assembler declares it whenever the text carries the split header (ssa strFrontDecls), so a declare section and this text never hold two")
fn strSplice text: String notrace: Bool -> String
  (ownSplice
    (if (not notrace) text
      (let [(joined (addFront text (joinHeader) (joinFront)))
            (both (addFront joined (splitHeader) (splitFront)))]
        both))
    notrace)
