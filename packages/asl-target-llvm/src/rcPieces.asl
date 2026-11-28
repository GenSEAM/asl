(module asl-target-llvm/rcPieces
  :x [dropName oneCharText pairText]
  :i [])

; (:m :ref RC-TEXT-REWRITE-FRAGILE :do "runtime pieces ssa emits only under RC, chosen by EmitOpts at piece selection instead of patched into the emitted text by rc.asl; rc.asl imports dropName from here because ssa, which drops the formatted print text by it, sits below rc")
fn dropName -> String
  "aslRcDrop"

fn lines xs: (List String) -> String
  (stringJoin xs "\n")

; (:m :ref QW-ALLOC :do "the one-byte string table: strrt.single, called where a slice has length 1, returns one of 256 static cells whose count is stuck (255) and class is unpooled (255), so dup, drop, claim and pin leave it alone and no allocation happens; under untraced RC ssa selects this piece for strrt.single in place of the generic one that allocates")
fn oneCharHead -> String
  (str "define internal ptr @strrt." "single(ptr %src) {")

fn hexDigit d: Int64 -> String
  (optionOr (stringSlice "0123456789ABCDEF" d (+ d 1)) "0")

fn hexByte b: Int64 -> String
  (str "\\" (hexDigit (/ b 16)) (hexDigit (mod b 16)))

; (:m :ref QW-ALLOC :do "the table is one byte-string constant of 256 cells of 24 bytes, little-endian: header word 0xFFFF000000000012 (class 255, count 255, type string, size 18), length 1, then the byte and a zero; one trailing token keeps irSplit's extern declaration of an internal global, which drops the last word of the initializer, valid")
fn oneCharCell b: Int64 -> String
  (str "\\12\\00\\00\\00\\00\\00\\FF\\FF\\01\\00\\00\\00\\00\\00\\00\\00" (hexByte b) "\\00\\00\\00\\00\\00\\00\\00")

fn oneCharText -> String
  (lines (list (str "@strrt.one = internal global [6144 x i8] c\"" (stringJoin (map oneCharCell (range 0 256)) "") "\", align 16")
               (oneCharHead)
               "entry:"
               "  %b = load i8, ptr %src"
               "  %i = zext i8 %b to i64"
               "  %off = mul i64 %i, 24"
               "  %p = getelementptr inbounds i8, ptr @strrt.one, i64 %off"
               "  ret ptr %p"
               "}"))

; (:m :ref SMALL-SLICE-INTERN :do "two-byte slices (hex pairs in hexyl, one per input byte) are interned under untraced RC: a lazy table of 65536 slots indexed by the two bytes holds one immortal cell each, header 0xFFFF000000000013 (class 255, count 255, type string, size 19), so dup, drop and reuse leave it alone; a racing fill keeps the first cell by cmpxchg and frees its own. Only touched pages of the table become resident; under untraced RC ssa selects this piece for strrt.pair in place of the generic copy")
fn pairHead -> String
  (str "define internal ptr @strrt." "pair(ptr %src) {")

fn pairText -> String
  (lines (list "@strrt.pairs = internal global [65536 x ptr] zeroinitializer, align 8"
               (pairHead)
               "entry:"
               "  %b = load i16, ptr %src, align 1"
               "  %i = zext i16 %b to i64"
               "  %slot = getelementptr inbounds [65536 x ptr], ptr @strrt.pairs, i64 0, i64 %i"
               "  %have = load atomic ptr, ptr %slot acquire, align 8"
               "  %hit = icmp ne ptr %have, null"
               "  br i1 %hit, label %done, label %make"
               "make:"
               "  %c = call ptr @realloc(ptr null, i64 24)"
               "  store i64 -281474976710637, ptr %c"
               "  %lenp = getelementptr inbounds i8, ptr %c, i64 8"
               "  store i64 2, ptr %lenp"
               "  %data = getelementptr inbounds i8, ptr %c, i64 16"
               "  store i16 %b, ptr %data, align 1"
               "  %end = getelementptr inbounds i8, ptr %c, i64 18"
               "  store i8 0, ptr %end"
               "  %x = cmpxchg ptr %slot, ptr null, ptr %c acq_rel acquire"
               "  %prev = extractvalue { ptr, i1 } %x, 0"
               "  %won = extractvalue { ptr, i1 } %x, 1"
               "  br i1 %won, label %done, label %lost"
               "lost:"
               "  call void @free(ptr %c)"
               "  br label %done"
               "done:"
               "  %r = phi ptr [ %have, %entry ], [ %c, %make ], [ %prev, %lost ]"
               "  ret ptr %r"
               "}"))

