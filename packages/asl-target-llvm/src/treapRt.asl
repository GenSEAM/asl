(module asl-target-llvm/treapRt
  :x [treapSplice ownedFlags inPlaceMarker]
  :i [])

; (:m :ref MAPREUSE :do "in-place treap writes for the persistent Map under the untraced RC runtime: preludeTreeInsert, preludeTreeReplace, preludeTreeRemove and preludeTreeMerge get a native front whose compiled reference body stays under the name with $ref. A node whose count is 0 is held only by the caller, which owns it, so the front rewrites its child slot, value or rotation links in place with no reset, take or reuse; a shared or stuck node, or a leaf, goes to the reference, which copies, and duplicates the parts it keeps, so every node under a shared one is seen shared and copied too: a map with two live references keeps its old contents")

fn inPlaceMarker -> String
  "; treapRt in place"

fn writeMarker tag: String -> String
  (str "; treapRt write " tag)

fn writeTags -> (List String)
  (list "own" "inA" "inB" "set" "hit")

fn lines xs: (List String) -> String
  (stringJoin xs "\n")

fn mangled name: String -> String
  (str "@prelude$2E" name "(")

fn refSym name: String -> String
  (str "@prelude$2E" name "$ref")

fn names -> (List String)
  (list "preludeTreeInsert" "preludeTreeReplace" "preludeTreeRemove" "preludeTreeMerge" "mapSet" "mapRemove")

fn arityOf name: String -> Int64
  (if (or (= name "preludeTreeMerge") (or (= name "preludeTreeRemove") (= name "mapRemove"))) 2 3)

; (:m :ref MAPSET-ONE-WALK :do "a map front calls the tree fronts it needs by name, so it is spliced only when they are spliced too: mapSet needs insert and replace, mapRemove needs remove, whose front calls merge")
fn needs name: String -> (List String)
  (cond
    ((= name "mapSet") (list "preludeTreeInsert" "preludeTreeReplace"))
    ((= name "mapRemove") (list "preludeTreeRemove" "preludeTreeMerge"))
    (else (list)))

; (:m :ref MAPREUSE :do "every parameter of a front is owned: a unique node is changed only when the callee holds the only reference, and a key or value it stores or passes on is consumed, as the reference bodies consume them")
fn ownedFlags name: String flags: (List Bool) -> (List Bool)
  (if (listContains? (map (fn [(n String)] -> String (str "prelude." n)) (names)) name)
    (map (fn [(f Bool)] -> Bool false) flags)
    flags)

fn beforeFirst s: String sep: String -> String
  (match (stringIndexOf s sep)
    ((none) s)
    ((some at) (optionOr (stringSlice s 0 at) s)))

fn afterFirst s: String sep: String -> String
  (match (stringIndexOf s sep)
    ((none) "")
    ((some at) (optionOr (stringSlice s (+ at (stringLength sep)) (stringLength s)) "")))

; (:m :ref MAPREUSE :do "a front replaces a define only when its header is the compiled tailcc %Val shape with every parameter a Val; any other shape keeps the reference alone")
fn shapeOk? header: String name: String -> Bool
  (let [(inside (beforeFirst (afterFirst header (mangled name)) ")"))
        (ps (stringSplit inside ","))]
    (and (stringContains? header (str "tailcc %Val " (mangled name)))
         (and (= (listLength ps) (arityOf name))
              (listAll? (fn [(p String)] -> Bool (stringStartsWith? (stringTrim p) "%Val ")) ps))))

fn argNames name: String -> (List String)
  (map (fn [(i Int64)] -> String (str "%treapArg" i)) (range 0 (arityOf name)))

fn headerOf header: String name: String -> String
  (str (beforeFirst header (mangled name)) (mangled name)
       (stringJoin (map (fn [(a String)] -> String (str "%Val " a)) (argNames name)) ", ") ") {")

fn argList as: (List String) -> String
  (stringJoin (map (fn [(a String)] -> String (str "%Val " a)) as) ", ")

fn self name: String as: (List String) -> String
  (str "call tailcc %Val " (mangled name) (argList as) ")")

fn slow name: String -> (List String)
  (list "slow:"
        (str "  %refR = tail call tailcc %Val " (refSym name) "(" (argList (argNames name)) ")")
        "  ret %Val %refR")

; (:m :ref MAPREUSE :do "p.o is the node of Val v (a ctor of five fields), branching to yes, else (a leaf or any other value) to no; p.u is set when its count is 0, so the caller holds the only reference; under ASan the header read is checked live")
fn nodeOf p: String v: String yes: String no: String -> (List String)
  (nodeOfN p v 5 yes no)

; (:m :ref MAPSET-ONE-WALK :do "nodeOf for a ctor of nb fields: the Map record preludeMapOf has two (size, root)")
fn nodeOfN p: String v: String nb: Int64 yes: String no: String -> (List String)
  (list (str "  " p ".t0 = extractvalue %Val " v ", 0")
        (str "  " p ".t = and i64 " p ".t0, 4294967295")
        (str "  " p ".isC = icmp eq i64 " p ".t, 8")
        (str "  br i1 " p ".isC, label %" (stringReplace p "%" "") ".obj, label %" no)
        (str (stringReplace p "%" "") ".obj:")
        (str "  " p ".w = extractvalue %Val " v ", 1")
        (str "  " p ".o = inttoptr i64 " p ".w to ptr")
        (str "  " p ".nz = icmp ne ptr " p ".o, null")
        (str "  br i1 " p ".nz, label %" (stringReplace p "%" "") ".head, label %" no)
        (str (stringReplace p "%" "") ".head:")
        (str "  " p ".h = load i64, ptr " p ".o")
        (str "  call void @aslRc.live(ptr " p ".o, i64 " p ".h)")
        (str "  " p ".c48 = lshr i64 " p ".h, 48")
        (str "  " p ".c8 = and i64 " p ".c48, 255")
        (str "  " p ".u = icmp eq i64 " p ".c8, 0")
        (str "  " p ".nbp = getelementptr inbounds i8, ptr " p ".o, i64 12")
        (str "  " p ".nb = load i32, ptr " p ".nbp")
        (str "  " p ".isN = icmp eq i32 " p ".nb, " nb)
        (str "  br i1 " p ".isN, label %" yes ", label %" no))

fn slotAt d: String o: String i: Int64 -> String
  (str "  " d " = getelementptr inbounds i8, ptr " o ", i64 " (+ 16 (* 16 i)))

fn field d: String o: String i: Int64 -> (List String)
  (list (slotAt (str d "p") o i) (str "  " d " = load %Val, ptr " d "p"))

fn rankOf d: String o: String -> (List String)
  (list (slotAt (str d "p") o 2) (str "  " d "v = load %Val, ptr " d "p") (str "  " d " = extractvalue %Val " d "v, 1"))

; (:m :ref MAPREUSE :do "preludeAbove on raw ranks: r1 above r2 when greater, or equal with key k1 before k2")
fn above d: String r1: String k1: String r2: String k2: String -> (List String)
  (list (str "  " d ".gt = icmp sgt i64 " r1 ", " r2)
        (str "  " d ".eq = icmp eq i64 " r1 ", " r2)
        (str "  " d ".c = call i64 @treapRt.cmp(%Val " k1 ", %Val " k2 ")")
        (str "  " d ".lt = icmp slt i64 " d ".c, 0")
        (str "  " d ".tie = and i1 " d ".eq, " d ".lt")
        (str "  " d " = or i1 " d ".gt, " d ".tie"))

; (:m :ref MAPREUSE :do "the front of a write on one tree: a unique node goes on at own with its key compared to the argument key, anything else to the reference")
fn header3 -> (List String)
  (listAppend (nodeOf "%t" "%treapArg0" "node" "slow")
    (listAppend (list "node:" "  br i1 %t.u, label %own, label %slow" "own:" (inPlaceMarker) (writeMarker "own"))
      (listAppend (field "%nk" "%t.o" 0)
        (list "  %cmp = call i64 @treapRt.cmp(%Val %treapArg1, %Val %nk)"
              (slotAt "%lp" "%t.o" 3)
              (slotAt "%gp" "%t.o" 4)))))

; (:m :ref MAPREUSE :do "insert into a unique node: the child on the key's side is inserted into (owned, so its slot is overwritten after), then stored back, or rotated above the node in place when its rank is above: for the left side the reference builds (preludeNode ck cv cr cl (preludeNode nk nv r cg g)), so the node takes the child's slot 4 and the child's slot 4 takes the node; the right side mirrors it through slot 3; the child is the result of an insert, a node the reference built fresh or a unique one this front changed, so its count is 0 and a shared child traps (no program reaches it)")
fn side s: String slot: String at: Int64 -> (List String)
  (sideWith s slot at (self "preludeTreeInsert" (list (str "%" s "v") "%treapArg1" "%treapArg2")))

; (:m :ref MAPSET-ONE-WALK :do "side with the recursive call given: the upsert recurses into treapRt.set; a replace below leaves the child's rank and key, so its rotation test stays false and only a fresh insert rotates")
fn sideWith s: String slot: String at: Int64 call: String -> (List String)
  (let [(c (str "%" s "2"))]
    (listAppend
      (list (str s ":")
            (str "  %" s "v = load %Val, ptr " slot)
            (str "  " c " = " call)
            (str "  %" s ".cw = extractvalue %Val " c ", 1")
            (str "  %" s ".o = inttoptr i64 %" s ".cw to ptr"))
      (listAppend (rankOf (str "%" s ".cr") (str "%" s ".o"))
        (listAppend (field (str "%" s ".ck") (str "%" s ".o") 0)
          (listAppend (above (str "%" s ".up") (str "%" s ".cr") (str "%" s ".ck") "%r" "%nk")
            (listAppend
              (list (str "  br i1 %" s ".up, label %" s "Rot, label %" s "Keep")
                    (str s "Keep:")
                    (str "  store %Val " c ", ptr " slot)
                    "  ret %Val %treapArg0"
                    (str s "Rot:")
                    (str "  %" s ".h2 = load i64, ptr %" s ".o")
                    (str "  %" s ".c2 = lshr i64 %" s ".h2, 48")
                    (str "  %" s ".k2 = and i64 %" s ".c2, 255")
                    (str "  %" s ".u2 = icmp eq i64 %" s ".k2, 0")
                    (str "  br i1 %" s ".u2, label %" s "In, label %" s "Shared")
                    (str s "In:"))
              (listAppend (field (str "%" s ".x") (str "%" s ".o") at)
                (listAppend
                  (list (str "  store %Val %" s ".x, ptr " slot)
                        (str "  store %Val %treapArg0, ptr %" s ".xp")
                        (str "  ret %Val " c))
                  (list (str s "Shared:") "  call void @llvm.trap()" "  unreachable")))))))))

fn insertBody -> (List String)
  (listAppend (header3)
    (listAppend (rankOf "%r" "%t.o")
      (listAppend (list "  %goLeft = icmp slt i64 %cmp, 0" "  br i1 %goLeft, label %left, label %right")
        (listAppend (side "left" "%lp" 4)
          (listAppend (side "right" "%gp" 3) (slow "preludeTreeInsert"))))))

; (:m :ref MAPREUSE :do "replace in a unique node: the node holding the key takes the new key and value and drops the old ones, as the reference's (preludeNode k v r l g) does; above it the child slot takes the result in place")
fn replaceBody -> (List String)
  (listAppend (header3)
    (listAppend
      (list "  switch i64 %cmp, label %right [ i64 0, label %here i64 -1, label %left ]"
            "here:"
            "  store %Val %treapArg1, ptr %nkp")
      (listAppend (field "%nv" "%t.o" 1)
        (listAppend
          (list "  store %Val %treapArg2, ptr %nvp"
                "  %dk = call tailcc i64 @aslRcDrop(%Val %nk)"
                "  %dv = call tailcc i64 @aslRcDrop(%Val %nv)"
                "  ret %Val %treapArg0"
                "left:"
                "  %lv = load %Val, ptr %lp"
                (str "  %l2 = " (self "preludeTreeReplace" (list "%lv" "%treapArg1" "%treapArg2")))
                "  store %Val %l2, ptr %lp"
                "  ret %Val %treapArg0"
                "right:"
                "  %gv = load %Val, ptr %gp"
                (str "  %g2 = " (self "preludeTreeReplace" (list "%gv" "%treapArg1" "%treapArg2")))
                "  store %Val %g2, ptr %gp"
                "  ret %Val %treapArg0")
          (slow "preludeTreeReplace")))))

; (:m :ref MAPREUSE :do "remove from a unique node: the key's node gives its two kids to the merge, its kid slots are cleared to Unit and it is dropped, which frees it with its key and value, and the argument key is dropped as the reference drops it; above it the child slot takes the result in place")
fn removeBody -> (List String)
  (listAppend (header3)
    (listAppend
    (list "  switch i64 %cmp, label %right [ i64 0, label %here i64 -1, label %left ]"
          "here:"
          "  %lv0 = load %Val, ptr %lp"
          "  %gv0 = load %Val, ptr %gp"
          "  store %Val { i64 0, i64 0 }, ptr %lp"
          "  store %Val { i64 0, i64 0 }, ptr %gp"
          "  %dt = call tailcc i64 @aslRcDrop(%Val %treapArg0)"
          "  %dk = call tailcc i64 @aslRcDrop(%Val %treapArg1)"
          (str "  %m = " (self "preludeTreeMerge" (list "%lv0" "%gv0")))
          "  ret %Val %m"
          "left:"
          "  %lv = load %Val, ptr %lp"
          (str "  %l2 = " (self "preludeTreeRemove" (list "%lv" "%treapArg1")))
          "  store %Val %l2, ptr %lp"
          "  ret %Val %treapArg0"
          "right:"
          "  %gv = load %Val, ptr %gp"
          (str "  %g2 = " (self "preludeTreeRemove" (list "%gv" "%treapArg1")))
          "  store %Val %g2, ptr %gp"
          "  ret %Val %treapArg0")
      (slow "preludeTreeRemove")))

; (:m :ref MAPREUSE :do "merge of two owned trees: the one whose root is above keeps its root and takes the merge of the rest into its inner slot (a's slot 4, b's slot 3), in place when that root is unique; a leaf on either side, or a shared root that would change, goes to the reference")
fn mergeBody -> (List String)
  (listAppend (nodeOf "%a" "%treapArg0" "aNode" "slow")
    (listAppend (list "aNode:")
      (listAppend (nodeOf "%b" "%treapArg1" "bNode" "slow")
        (listAppend (list "bNode:")
          (listAppend (rankOf "%ar" "%a.o")
            (listAppend (field "%ak" "%a.o" 0)
              (listAppend (rankOf "%br" "%b.o")
                (listAppend (field "%bk" "%b.o" 0)
                  (listAppend (above "%aUp" "%ar" "%ak" "%br" "%bk")
                    (listAppend
                      (list "  br i1 %aUp, label %keepA, label %keepB"
                            "keepA:"
                            "  br i1 %a.u, label %inA, label %slow"
                            "inA:"
                            (inPlaceMarker)
                            (writeMarker "inA")
                            (slotAt "%agp" "%a.o" 4)
                            "  %ag = load %Val, ptr %agp"
                            (str "  %am = " (self "preludeTreeMerge" (list "%ag" "%treapArg1")))
                            "  store %Val %am, ptr %agp"
                            "  ret %Val %treapArg0"
                            "keepB:"
                            "  br i1 %b.u, label %inB, label %slow"
                            "inB:"
                            (writeMarker "inB")
                            (slotAt "%blp" "%b.o" 3)
                            "  %bl = load %Val, ptr %blp"
                            (str "  %bm = " (self "preludeTreeMerge" (list "%treapArg0" "%bl")))
                            "  store %Val %bm, ptr %blp"
                            "  ret %Val %treapArg1")
                      (slow "preludeTreeMerge")))))))))))

; (:m :ref MAPSET-ONE-WALK :do "mapSet on a unique Map record: one descent of treapRt.set inserts or replaces in the root slot, and the size grows by what set wrote to the out slot; a shared or stuck record goes to the reference (mapHas? then the copying replace or insert), so a map with a second reference keeps its contents")
fn mapSetBody -> (List String)
  (listAppend (list "  %grew = alloca i64")
    (listAppend (nodeOfN "%m" "%treapArg0" 2 "mNode" "slow")
      (listAppend
        (list "mNode:" "  br i1 %m.u, label %own, label %slow" "own:" (inPlaceMarker)
              (writeMarker "set")
              (slotAt "%tp" "%m.o" 1)
              "  %t = load %Val, ptr %tp"
              "  %t2 = call fastcc %Val @treapRt.set(%Val %t, %Val %treapArg1, %Val %treapArg2, ptr %grew)"
              "  store %Val %t2, ptr %tp"
              (slotAt "%np" "%m.o" 0)
              "  %nv = load %Val, ptr %np"
              "  %n = extractvalue %Val %nv, 1"
              "  %g = load i64, ptr %grew"
              "  %n2 = add i64 %n, %g"
              "  %nv2 = insertvalue %Val %nv, i64 %n2, 1"
              "  store %Val %nv2, ptr %np"
              "  ret %Val %treapArg0")
        (slow "mapSet"))))

; (:m :ref MAPSET-ONE-WALK :do "mapRemove on a unique Map record: a borrowed native walk finds the key; a miss drops the key and returns the map as the reference does, a hit removes through the remove front in the root slot and shrinks the size; a shared or stuck record goes to the reference")
fn mapRemoveBody -> (List String)
  (listAppend (nodeOfN "%m" "%treapArg0" 2 "mNode" "slow")
    (listAppend
      (list "mNode:" "  br i1 %m.u, label %own, label %slow" "own:" (inPlaceMarker)
            (slotAt "%tp" "%m.o" 1)
            "  %t = load %Val, ptr %tp"
            "  %has = call i1 @treapRt.has(%Val %t, %Val %treapArg1)"
            "  br i1 %has, label %hit, label %miss"
            "miss:"
            "  %dk = call tailcc i64 @aslRcDrop(%Val %treapArg1)"
            "  ret %Val %treapArg0"
            "hit:"
            (writeMarker "hit")
            (str "  %t2 = " (self "preludeTreeRemove" (list "%t" "%treapArg1")))
            "  store %Val %t2, ptr %tp"
            (slotAt "%np" "%m.o" 0)
            "  %nv = load %Val, ptr %np"
            "  %n = extractvalue %Val %nv, 1"
            "  %n2 = sub i64 %n, 1"
            "  %nv2 = insertvalue %Val %nv, i64 %n2, 1"
            "  store %Val %nv2, ptr %np"
            "  ret %Val %treapArg0")
      (slow "mapRemove")))

fn bodyFor name: String -> (List String)
  (cond
    ((= name "mapSet") (mapSetBody))
    ((= name "mapRemove") (mapRemoveBody))
    ((= name "preludeTreeInsert") (insertBody))
    ((= name "preludeTreeReplace") (replaceBody))
    ((= name "preludeTreeRemove") (removeBody))
    (else (mergeBody)))

; (:m :ref MAPREUSE :do "the three-way key order of opsrt.keyCmp with the two-Int case inline")
fn cmpText -> String
  (lines (list "define internal i64 @treapRt.cmp(%Val %a, %Val %b) alwaysinline {"
               "entry:"
               "  %at0 = extractvalue %Val %a, 0"
               "  %at = trunc i64 %at0 to i32"
               "  %bt0 = extractvalue %Val %b, 0"
               "  %bt = trunc i64 %bt0 to i32"
               "  %ai = icmp eq i32 %at, 2"
               "  %bi = icmp eq i32 %bt, 2"
               "  %ints = and i1 %ai, %bi"
               "  br i1 %ints, label %int, label %other"
               "int:"
               "  %x = extractvalue %Val %a, 1"
               "  %y = extractvalue %Val %b, 1"
               "  %lt = icmp slt i64 %x, %y"
               "  %gt = icmp sgt i64 %x, %y"
               "  %up = zext i1 %gt to i64"
               "  %r = select i1 %lt, i64 -1, i64 %up"
               "  ret i64 %r"
               "other:"
               "  %c = call %Val @opsrt.keyCmp(%Val %a, %Val %b)"
               "  %cr = extractvalue %Val %c, 1"
               "  ret i64 %cr"
               "}"))

; (:m :ref MAPSET-ONE-WALK :do "membership on a borrowed tree as a loop: no count changes, no Option, the key compared by treapRt.cmp")
fn hasText -> String
  (lines (listAppend (list "define internal i1 @treapRt.has(%Val %h0, %Val %hk) {"
                           "entry:"
                           "  br label %loop"
                           "loop:"
                           "  %h = phi %Val [ %h0, %entry ], [ %hl, %goL ], [ %hg, %goG ]")
           (listAppend (nodeOf "%c" "%h" "hNode" "hMiss")
             (listAppend (list "hNode:")
               (listAppend (field "%ck" "%c.o" 0)
                 (list "  %hc = call i64 @treapRt.cmp(%Val %hk, %Val %ck)"
                       "  switch i64 %hc, label %goG [ i64 0, label %hHit i64 -1, label %goL ]"
                       "goL:"
                       (slotAt "%hlp" "%c.o" 3)
                       "  %hl = load %Val, ptr %hlp"
                       "  br label %loop"
                       "goG:"
                       (slotAt "%hgp" "%c.o" 4)
                       "  %hg = load %Val, ptr %hgp"
                       "  br label %loop"
                       "hHit:"
                       "  ret i1 true"
                       "hMiss:"
                       "  ret i1 false"
                       "}"))))))

; (:m :ref MAPSET-ONE-WALK :do "insert-or-replace in one descent, grew through an out slot (an i64 the map front allocates on its stack: no Val, no allocation, the tree result stays one register pair): a unique node holding the key takes the new key and value as the replace front does and writes 0; a unique node above recurses into its key's side and rotates like the insert front; a leaf writes 1 and goes to the insert front, which builds the node with preludeRank; a shared or stuck node is walked once by treapRt.has, then copied by the replace (0) or insert (1) reference through their fronts")
fn setText -> String
  (lines (listAppend (list "define internal fastcc %Val @treapRt.set(%Val %treapArg0, %Val %treapArg1, %Val %treapArg2, ptr %grew) {" "entry:")
           (listAppend (nodeOf "%t" "%treapArg0" "node" "leaf")
             (listAppend (list "node:" "  br i1 %t.u, label %own, label %shared" "own:")
               (listAppend (field "%nk" "%t.o" 0)
                 (listAppend (list "  %cmp = call i64 @treapRt.cmp(%Val %treapArg1, %Val %nk)" (slotAt "%lp" "%t.o" 3) (slotAt "%gp" "%t.o" 4))
                   (listAppend (rankOf "%r" "%t.o")
                     (listAppend
                       (list "  switch i64 %cmp, label %right [ i64 0, label %here i64 -1, label %left ]"
                             "here:"
                             "  store i64 0, ptr %grew"
                             "  store %Val %treapArg1, ptr %nkp")
                       (listAppend (field "%nv" "%t.o" 1)
                         (listAppend
                           (list "  store %Val %treapArg2, ptr %nvp"
                                 "  %dk = call tailcc i64 @aslRcDrop(%Val %nk)"
                                 "  %dv = call tailcc i64 @aslRcDrop(%Val %nv)"
                                 "  ret %Val %treapArg0")
                           (listAppend (sideWith "left" "%lp" 4 "call fastcc %Val @treapRt.set(%Val %leftv, %Val %treapArg1, %Val %treapArg2, ptr %grew)")
                             (listAppend (sideWith "right" "%gp" 3 "call fastcc %Val @treapRt.set(%Val %rightv, %Val %treapArg1, %Val %treapArg2, ptr %grew)")
                               (list "leaf:"
                                     "  store i64 1, ptr %grew"
                                     (str "  %ins = " (self "preludeTreeInsert" (list "%treapArg0" "%treapArg1" "%treapArg2")))
                                     "  ret %Val %ins"
                                     "shared:"
                                     "  %has = call i1 @treapRt.has(%Val %treapArg0, %Val %treapArg1)"
                                     "  br i1 %has, label %sharedRep, label %leaf"
                                     "sharedRep:"
                                     "  store i64 0, ptr %grew"
                                     (str "  %rep = " (self "preludeTreeReplace" (list "%treapArg0" "%treapArg1" "%treapArg2")))
                                     "  ret %Val %rep"
                                     "}")))))))))))))

; (:m :ref NATIVE-RANK :do "preludeRank formats the key as text and hashes its bytes in ASL, the costliest step of every insert; the front ranks an Int by a 64-bit mix of its bits and a String by FNV-1a over its bytes with a final mix, both masked to 62 bits, and sends any other key to the reference; a program gets the front for every call, so a key's rank is the same at every insert and one key set still has one shape; the rank values differ from the reference's, which only the tree shape can see, and the key order of every walk is unchanged")
fn rankName -> String "preludeRank"

fn rankShapeOk? header: String -> Bool
  (let [(inside (beforeFirst (afterFirst header (mangled (rankName))) ")"))]
    (and (stringContains? header (str "tailcc i64 " (mangled (rankName))))
         (and (stringStartsWith? inside "%Val ") (not (stringContains? inside ",")))))

; (:m :ref NATIVE-RANK :do "the compiled preludeRank owns its key (callers dup it first), so both native paths drop it, as the reference drops the list cell that holds it")
fn rankBody -> (List String)
  (list "  %tagw = extractvalue %Val %rankArg0, 0"
        "  %tag = trunc i64 %tagw to i32"
        "  %isStr = icmp eq i32 %tag, 5"
        "  br i1 %isStr, label %str, label %chkInt"
        "chkInt:"
        "  %isInt = icmp eq i32 %tag, 2"
        "  br i1 %isInt, label %int, label %slow"
        "int:"
        "  %x = extractvalue %Val %rankArg0, 1"
        "  %m1 = mul i64 %x, -7046029254386353131"
        "  %s1 = lshr i64 %m1, 29"
        "  %x1 = xor i64 %m1, %s1"
        "  %m2 = mul i64 %x1, -4658895280553007687"
        "  %s2 = lshr i64 %m2, 32"
        "  %x2 = xor i64 %m2, %s2"
        "  %ri = and i64 %x2, 4611686018427387903"
        "  ret i64 %ri"
        "str:"
        "  %objw = extractvalue %Val %rankArg0, 1"
        "  %obj = inttoptr i64 %objw to ptr"
        "  %lenp = getelementptr inbounds i8, ptr %obj, i64 8"
        "  %len = load i64, ptr %lenp"
        "  %txt = getelementptr inbounds i8, ptr %obj, i64 16"
        "  br label %loop"
        "loop:"
        "  %i = phi i64 [ 0, %str ], [ %i1, %body ]"
        "  %h = phi i64 [ -3750763034362895579, %str ], [ %h2, %body ]"
        "  %more = icmp ult i64 %i, %len"
        "  br i1 %more, label %body, label %fin"
        "body:"
        "  %p = getelementptr inbounds i8, ptr %txt, i64 %i"
        "  %b = load i8, ptr %p"
        "  %bz = zext i8 %b to i64"
        "  %h1 = xor i64 %h, %bz"
        "  %h2 = mul i64 %h1, 1099511628211"
        "  %i1 = add i64 %i, 1"
        "  br label %loop"
        "fin:"
        "  %f1 = lshr i64 %h, 31"
        "  %f2 = xor i64 %h, %f1"
        "  %f3 = mul i64 %f2, -7046029254386353131"
        "  %f4 = lshr i64 %f3, 29"
        "  %f5 = xor i64 %f3, %f4"
        "  %rs = and i64 %f5, 4611686018427387903"
        "  %dk = call tailcc i64 @aslRcDrop(%Val %rankArg0)"
        "  ret i64 %rs"
        "slow:"
        (str "  %r = tail call tailcc i64 " (refSym (rankName)) "(%Val %rankArg0)")
        "  ret i64 %r")

; (:m :ref MAP-GET-FRONT :do "mapGet, mapGetOr and mapHas? walk preludeTreeGet, preludeTreeGetOr and preludeTreeHas? down to the node holding the key or to a leaf; the compiled walk tests the ctor and arity, dups and drops nothing but runs one call per level, so the front is a loop over borrowed nodes with the five-field arity as the node test (the other fronts use it too; importing rtValue for the ctor id moved the prelude into an arena bucket of the parts build, which turns every treap front off there) and the key order of treapRt.cmp, and hands the node it stops at to the reference, which builds the some, dups the value or takes the default exactly as its own recursion would; a hit in has? returns true without the call")
fn getNames -> (List String)
  (list "preludeTreeGet" "preludeTreeGetOr" "preludeTreeHas$3F")

fn getArity name: String -> Int64
  (if (= name "preludeTreeGetOr") 3 2)

fn getRet name: String -> String
  (if (= name "preludeTreeHas$3F") "i1" "%Val")

fn getShapeOk? header: String name: String -> Bool
  (let [(inside (beforeFirst (afterFirst header (mangled name)) ")"))
        (ps (stringSplit inside ","))]
    (and (stringContains? header (str "tailcc " (getRet name) " " (mangled name)))
         (and (= (listLength ps) (getArity name))
              (listAll? (fn [(p String)] -> Bool (stringStartsWith? (stringTrim p) "%Val ")) ps))))

fn getArgs name: String -> (List String)
  (map (fn [(i Int64)] -> String (str "%treapArg" i)) (range 0 (getArity name)))

fn getBody name: String -> (List String)
  (let [(rest (optionOr (listTail (getArgs name)) (list)))
        (refCall (str "  %r = musttail call tailcc " (getRet name) " " (refSym name) "(" (argList (cons "%h" rest)) ")"))]
    (list "  br label %loop"
          "loop:"
          "  %h = phi %Val [ %treapArg0, %entry ], [ %hl, %goL ], [ %hg, %goG ]"
          "  %t0 = extractvalue %Val %h, 0"
          "  %t = and i64 %t0, 4294967295"
          "  %isC = icmp eq i64 %t, 8"
          "  br i1 %isC, label %obj, label %stop"
          "obj:"
          "  %w = extractvalue %Val %h, 1"
          "  %o = inttoptr i64 %w to ptr"
          "  %nz = icmp ne ptr %o, null"
          "  br i1 %nz, label %ctor, label %stop"
          "ctor:"
          "  %nbp = getelementptr inbounds i8, ptr %o, i64 12"
          "  %nb = load i32, ptr %nbp"
          "  %isN = icmp eq i32 %nb, 5"
          "  br i1 %isN, label %node, label %stop"
          "node:"
          (slotAt "%ckp" "%o" 0)
          "  %ck = load %Val, ptr %ckp"
          "  %c = call i64 @treapRt.cmp(%Val %treapArg1, %Val %ck)"
          (str "  switch i64 %c, label %goG [ i64 0, label %" (if (= name "preludeTreeHas$3F") "hit" "stop") " i64 -1, label %goL ]")
          "goL:"
          (slotAt "%hlp" "%o" 3)
          "  %hl = load %Val, ptr %hlp"
          "  br label %loop"
          "goG:"
          (slotAt "%hgp" "%o" 4)
          "  %hg = load %Val, ptr %hgp"
          "  br label %loop"
          (if (= name "preludeTreeHas$3F") "hit:" "")
          (if (= name "preludeTreeHas$3F") "  ret i1 true" "")
          "stop:"
          refCall
          (str "  ret " (getRet name) " %r")))

fn getChunk chunk: String -> String
  (let [(header (beforeFirst chunk "\n"))]
    (match (listFind (fn [(n String)] -> Bool (stringContains? header (mangled n))) (getNames))
      ((none) chunk)
      ((some n)
        (if (not (getShapeOk? header n)) chunk
          (str (defineText (str (beforeFirst header (mangled n)) (mangled n) (argList (getArgs n)) ") {") (getBody n))
               "\ndefine " (stringReplace chunk header (stringReplace header (mangled n) (str (refSym n) "("))))))))

fn rankChunk chunk: String -> String
  (let [(header (beforeFirst chunk "\n"))]
    (if (or (not (stringContains? header (mangled (rankName)))) (not (rankShapeOk? header))) chunk
      (str (defineText (str (beforeFirst header (mangled (rankName))) (mangled (rankName)) "%Val %rankArg0) {") (rankBody))
           "\ndefine " (stringReplace chunk header (stringReplace header (mangled (rankName)) (str (refSym (rankName)) "("))))))

fn targetOf header: String -> (Option String)
  (listFind (fn [(n String)] -> Bool (stringContains? header (mangled n))) (names))

fn defineText header: String body: (List String) -> String
  (str header "\nentry:\n" (lines (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) body)) "\n}\n")

fn spliceChunk present: (List String) chunk: String -> String
  (let [(header (beforeFirst chunk "\n"))]
    (match (targetOf header)
      ((none) chunk)
      ((some n)
        (if (or (not (shapeOk? header n)) (not (listAll? (fn [(d String)] -> Bool (listContains? present d)) (needs n)))) chunk
          (str (defineText (headerOf header n) (bodyFor n))
               "\ndefine " (stringReplace chunk header (stringReplace header (mangled n) (str (refSym n) "("))))))))

fn counted text: String bump: String -> String
  (fold (fn [(acc String) (tag String)] -> String (stringReplace acc (str "\n" (writeMarker tag)) (if (stringEmpty? bump) "" (str "\n" (stringReplace bump "TAG" tag))))) text (writeTags))

; (:m :ref MAPREUSE :do "a front needs its compiled reference body, the RC runtime (aslRcDup, aslRcDrop, aslRc.live, present in every RC text) and opsrt.keyCmp in the same text; every present write gets its front, since the remove front calls the merge, which the reference remove calls too; a text without opsrt.keyCmp or with none of the names is returned unchanged, as is every text when the runtime is not the untraced one; bump, the counted runtime's stat increment with TAG in its names or empty, replaces each write marker, one per function and tag, so stats builds count the writes done in place, which leave no free or reset behind, and a mapRemove miss counts none")
fn treapSplice text: String notrace: Bool bump: String -> String
  (let [(chunks (stringSplit text "\ndefine "))
        (headers (map (fn [(c String)] -> String (beforeFirst c "\n")) (optionOr (listTail chunks) (list))))
        (present (filter (fn [(n String)] -> Bool (listAny? (fn [(h String)] -> Bool (and (stringContains? h (mangled n)) (shapeOk? h n))) headers)) (names)))]
    (if (or (not notrace) (or (listEmpty? present) (not (stringContains? text "@opsrt.keyCmp(%Val %a, %Val %b) {"))))
      text
      (str (counted (stringJoin (cons (optionOr (listHead chunks) "") (map (fn [(c String)] -> String (getChunk (rankChunk (spliceChunk present c)))) (optionOr (listTail chunks) (list)))) "\ndefine ") bump)
           "\n" (cmpText) "\n" (hasText) "\n"
           (if (and (listContains? present "mapSet") (listAll? (fn [(d String)] -> Bool (listContains? present d)) (needs "mapSet"))) (str (setText) "\n") ""))))
