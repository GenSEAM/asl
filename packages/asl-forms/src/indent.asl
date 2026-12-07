(module asl-forms/indent
  :x [IndentEdit Guided Inferred guide guideBroken editsAsn editsAsnIn infer inferIn itemDiag rowsAsn multiLineBroken? indentFields!]
  :i [(asl-gates/dyck :a dyck)])

; (:m :ref PAREN-CHECK-DIAG :do "an unbalanced file's receipt carries the closer edits its indentation implies, each naming its opener and deciding line, and the (:fix) form that stages them; none when indentation implies no edit")
fn ! indentFields! shown: String actual: String -> String
  (match (fileReadString actual)
    ((err _) "")
    ((ok text)
      (let [(g (guideBroken text))]
        (if (listEmpty? g.edits)
          (itemDiag text)
          (str (itemDiag text) " :indent " (editsAsnIn text g.edits) " :fix \"(:fix :file \\\"" (dyck/esc (dyck/esc shown)) "\\\" :by :indent :apply true)\"")))))

; (:m :ref PAREN-DESIGN :do "indentation-guided closer repair: every closer the indentation agrees with is kept; a line at column x closes the open frames whose column is >= x (a missing closer, inserted at the previous code line's trail) and reopens the frames the previous trail closed whose column + 2 <= x (an extra closer, removed); a closer with nothing open is deleted and a closer of the wrong kind is replaced; each edit names its opener and the line that decided it")

(schema Frame (:f col Int64) (:f ch Int64) (:f line Int64) (:f at Int64) (:f head String))

(schema Closed (:f frame Frame) (:f line Int64) (:f col Int64))

(schema LineLex (:f first Int64) (:f codeEnd Int64) (:f delims (List (Pair Int64 Int64))) (:f inStr Bool))

(schema IndentEdit (:f kind String) (:f line Int64) (:f col Int64) (:f tok String) (:f was String) (:f openLine Int64) (:f openCol Int64) (:f head String) (:f byLine Int64))

(schema Guided (:f text String) (:f edits (List IndentEdit)) (:f skipped (List IndentEdit)))

(schema St (:f stack (List Frame)) (:f lastCode Int64) (:f lastEnd Int64) (:f lastClosed (List Closed)) (:f edits (List IndentEdit)) (:f inStr Bool))

fn opener? c: Int64 -> Bool
  (or (= c 40) (or (= c 91) (= c 123)))

fn closer? c: Int64 -> Bool
  (or (= c 41) (or (= c 93) (= c 125)))

fn closerOf c: Int64 -> String
  (cond ((= c 40) ")") ((= c 91) "]") (else "}"))

fn openerFor c: Int64 -> Int64
  (cond ((= c 41) 40) ((= c 93) 91) (else 123))

fn charText c: Int64 -> String
  (closerOf (openerFor c))

fn lexLoop b: Bytes n: Int64 i: Int64 inStr: Bool first: Int64 codeEnd: Int64 acc: (List (Pair Int64 Int64)) -> LineLex
  (if (>= i n)
    (LineLex :first first :codeEnd (if inStr n codeEnd) :delims (listReverse acc) :inStr inStr)
    (let [(c (bytesGet b i))]
      (cond
        (inStr
          (cond
            ((= c 92) (lexLoop b n (+ i 2) true first codeEnd acc))
            ((= c 34) (lexLoop b n (+ i 1) false first (+ i 1) acc))
            (else (lexLoop b n (+ i 1) true first codeEnd acc))))
        ((= c 34) (lexLoop b n (+ i 1) true (if (< first 0) i first) (+ i 1) acc))
        ((= c 59) (LineLex :first first :codeEnd codeEnd :delims (listReverse acc) :inStr false))
        ((or (= c 32) (or (= c 9) (= c 13))) (lexLoop b n (+ i 1) false first codeEnd acc))
        (else
          (lexLoop b n (+ i 1) false (if (< first 0) i first) (+ i 1)
                   (if (or (opener? c) (closer? c)) (cons (pair i c) acc) acc))))))

fn trailFrom? b: Bytes i: Int64 end: Int64 -> Bool
  (cond
    ((>= i end) true)
    ((let [(c (bytesGet b i))] (or (= c 32) (closer? c))) (trailFrom? b (+ i 1) end))
    (else false))

fn headEnd b: Bytes n: Int64 j: Int64 -> Int64
  (if (and (< j n) (let [(c (bytesGet b j))] (not (or (or (= c 32) (= c 9)) (or (opener? c) (or (closer? c) (= c 34)))))))
    (headEnd b n (+ j 1))
    j)

fn edit kind: String line: Int64 col: Int64 tok: String was: String f: (Option Frame) by: Int64 -> IndentEdit
  (match f
    ((some fr) (IndentEdit :kind kind :line line :col col :tok tok :was was :openLine fr.line :openCol fr.at :head fr.head :byLine by))
    ((none) (IndentEdit :kind kind :line line :col col :tok tok :was was :openLine -1 :openCol -1 :head "" :byLine by)))

fn reopenLoop st: St closed: (List Closed) x: Int64 li: Int64 -> St
  (match (listHead closed)
    ((none) st)
    ((some c)
     (if (<= (+ c.frame.at 2) x)
       (reopenLoop (with st :stack (cons c.frame st.stack) :edits (cons (edit "delete" c.line c.col "" (closerOf c.frame.ch) (some c.frame) li) st.edits))
                   (optionOr (listTail closed) (list)) x li)
       st)))

fn closeLoop st: St x: Int64 li: Int64 -> St
  (match (listHead st.stack)
    ((none) st)
    ((some f)
     (if (>= f.col x)
       (closeLoop (with st :stack (optionOr (listTail st.stack) (list))
                           :edits (cons (edit "insert" st.lastCode st.lastEnd (closerOf f.ch) "" (some f) li) st.edits))
                  x li)
       st)))

fn scanDelims ln: String st: St b: Bytes lx: LineLex li: Int64 cont: Bool ds: (List (Pair Int64 Int64)) -> St
  (match (listHead ds)
    ((none) st)
    ((some d)
     (let [(col (pairFirst d))
           (c (pairSecond d))
           (rest (optionOr (listTail ds) (list)))]
       (if (opener? c)
         (let [(eol (and (not cont) (= lx.codeEnd (+ col 1))))
               (fr (Frame :col (if eol lx.first col) :ch c :line li :at col :head (optionOr (stringSlice ln (+ col 1) (min (headEnd b lx.codeEnd (+ col 1)) (+ col 25))) "")))]
           (scanDelims ln (with st :stack (cons fr st.stack)) b lx li cont rest))
         (match (listHead st.stack)
           ((none) (scanDelims ln (with st :edits (cons (edit "delete" li col "" (charText c) (none) li) st.edits)) b lx li cont rest))
           ((some top)
            (let [(popped (with st :stack (optionOr (listTail st.stack) (list))))]
              (cond
                ((= top.ch (openerFor c))
                 (scanDelims ln (if (trailFrom? b col lx.codeEnd) (with popped :lastClosed (cons (Closed :frame top :line li :col col) popped.lastClosed)) popped) b lx li cont rest))
                (else (scanDelims ln (with popped :edits (cons (edit "replace" li col (closerOf top.ch) (charText c) (some top) li) popped.edits)) b lx li cont rest))))))))))

fn step st: St li: Int64 ln: String -> St
  (let [(b (stringToBytes ln))
        (lx (lexLoop b (bytesLength b) 0 st.inStr (if st.inStr 0 -1) 0 (list)))]
    (if (< lx.first 0)
      (with st :inStr lx.inStr)
      (let [(cont st.inStr)
            (judged (and (not cont) (and (>= st.lastCode 0) (not (closer? (bytesGet b lx.first))))))
            (st1 (if judged (closeLoop (reopenLoop st st.lastClosed lx.first li) lx.first li) st))
            (st2 (scanDelims ln (with st1 :lastClosed (list)) b lx li cont lx.delims))]
        (with st2 :lastCode li :lastEnd lx.codeEnd :inStr lx.inStr))))

fn walk st: St li: Int64 lines: (List String) -> St
  (match (listHead lines)
    ((none) st)
    ((some ln) (walk (step st li ln) (+ li 1) (optionOr (listTail lines) (list)))))

fn atCol? e: IndentEdit kind: String col: Int64 -> Bool
  (and (= e.kind kind) (= e.col col))

fn insertsAt es: (List IndentEdit) col: Int64 -> String
  (stringJoin (map (fn [(e IndentEdit)] -> String e.tok) (filter (fn [(e IndentEdit)] -> Bool (atCol? e "insert" col)) es)) "")

fn byteOut ln: String es: (List IndentEdit) i: Int64 -> String
  (match (listHead (filter (fn [(e IndentEdit)] -> Bool (and (!= e.kind "insert") (= e.col i))) es))
    ((some e) e.tok)
    ((none) (optionOr (stringSlice ln i (+ i 1)) "")))

fn applyLine ln: String es: (List IndentEdit) -> String
  (if (listEmpty? es)
    ln
    (let [(n (bytesLength (stringToBytes ln)))]
      (str (stringJoin (map (fn [(i Int64)] -> String (str (insertsAt es i) (byteOut ln es i))) (range 0 n)) "") (insertsAt es n))))

fn applyLines lines: (List String) li: Int64 edits: (List IndentEdit) acc: (List String) -> (List String)
  (match (listHead lines)
    ((none) (listReverse acc))
    ((some ln) (applyLines (optionOr (listTail lines) (list)) (+ li 1) edits
                           (cons (applyLine ln (filter (fn [(e IndentEdit)] -> Bool (= e.line li)) edits)) acc))))

fn allEdits lines: (List String) -> (List IndentEdit)
  (let [(st0 (St :stack (list) :lastCode -1 :lastEnd 0 :lastClosed (list) :edits (list) :inStr false))
        (st1 (walk st0 0 lines))
        (st2 (if (>= st1.lastCode 0) (closeLoop st1 -1 -1) st1))]
    (listReverse st2.edits))

fn applied text: String lines: (List String) edits: (List IndentEdit) skipped: (List IndentEdit) -> Guided
  (if (listEmpty? edits)
    (Guided :text text :edits edits :skipped skipped)
    (Guided :text (stringJoin (applyLines lines 0 edits (list)) "\n") :edits edits :skipped skipped))

; (:m :ref PAREN-DESIGN :do "closers still open at the end of the text go to the last code line; with no code line there is nothing to close")
fn guide text: String -> Guided
  (let [(lines (stringSplit text "\n"))]
    (applied text lines (allEdits lines) (list)))

; (:m :ref PAREN-DESIGN :do "a segment starts at a column-0 code line outside a string that is not a closer; its delimiters balance when a plain stack check of its own lines passes")
fn segWalk lines: (List String) inStr: Bool seg: Int64 stack: (List Int64) bad: Bool acc: (List Int64) badAcc: (List Int64) -> (Pair (List Int64) (List Int64))
  (match (listHead lines)
    ((none) (pair (listReverse acc) (if (or bad (not (listEmpty? stack))) (cons seg badAcc) badAcc)))
    ((some ln)
     (let [(b (stringToBytes ln))
           (lx (lexLoop b (bytesLength b) 0 inStr (if inStr 0 -1) 0 (list)))
           (starts (and (not inStr) (and (= lx.first 0) (not (closer? (bytesGet b 0))))))
           (closing (and starts (or bad (not (listEmpty? stack)))))
           (seg1 (if starts (+ seg 1) seg))
           (bad0 (if starts false bad))
           (stack0 (if starts (list) stack))
           (res (fold (fn [(sb (Pair (List Int64) Bool)) (d (Pair Int64 Int64))] -> (Pair (List Int64) Bool)
                        (let [(c (pairSecond d)) (st (pairFirst sb))]
                          (cond
                            ((opener? c) (pair (cons c st) (pairSecond sb)))
                            ((= (optionOr (listHead st) 0) (openerFor c)) (pair (optionOr (listTail st) (list)) (pairSecond sb)))
                            (else (pair st true)))))
                      (pair stack0 bad0) lx.delims))]
       (segWalk (optionOr (listTail lines) (list)) lx.inStr seg1 (pairFirst res) (pairSecond res) (cons seg1 acc) (if closing (cons seg badAcc) badAcc)))))

fn segOf segs: (List Int64) line: Int64 -> Int64
  (optionOr (listGet segs line) -1)

; (:m :ref PAREN-DESIGN :do "applies only the edits inside segments whose delimiters do not balance; edits in balanced segments, where the parens are right and the indentation is house style or a misnest the parens hide, come back as skipped")
fn guideBroken text: String -> Guided
  (let [(lines (stringSplit text "\n"))
        (sb (segWalk lines false -1 (list) false (list) (list)))
        (segs (pairFirst sb))
        (broken (pairSecond sb))
        (es (allEdits lines))
        (inBroken (fn [(e IndentEdit)] -> Bool (listContains? broken (segOf segs e.line))))]
    (applied text lines (filter inBroken es) (filter (fn [(e IndentEdit)] -> Bool (not (inBroken e))) es)))

fn quoteTok s: String -> String
  (str "\"" s "\"")

fn editAsn e: IndentEdit -> String
  (str "(:" e.kind " " (quoteTok (if (= e.kind "insert") e.tok e.was))
       (if (= e.kind "replace") (str " :with " (quoteTok e.tok)) "")
       " :line " (stringFromInt64 (+ e.line 1)) " :col " (stringFromInt64 (+ e.col 1))
       (if (>= e.openLine 0)
         (str " :opener (:line " (stringFromInt64 (+ e.openLine 1)) " :col " (stringFromInt64 (+ e.openCol 1)) " :head " (quoteTok e.head) ")")
         " :stray true")
       (cond ((< e.byLine 0) " :by :eof") ((= e.byLine e.line) "") (else (str " :by (:line " (stringFromInt64 (+ e.byLine 1)) ")")))
       ")")

fn editsAsn es: (List IndentEdit) -> String
  (str "(" (stringJoin (map editAsn es) " ") ")")

; (:m :ref unbalancedFormDiagnostic :do "the top-level item enclosing a line: the nearest line at or above it that starts at column 0 with code, not a closer, comment or string; none above means -1")
fn itemLine lines: (List String) li: Int64 -> Int64
  (if (< li 0)
    -1
    (let [(b (stringToBytes (optionOr (listGet lines li) "")))
          (c (if (> (bytesLength b) 0) (bytesGet b 0) 32))]
      (if (or (or (= c 32) (= c 9)) (or (= c 59) (or (= c 34) (or (= c 13) (closer? c)))))
        (itemLine lines (- li 1))
        li)))

fn itemWords ln: String -> (List String)
  (filter (fn [(w String)] -> Bool (not (or (stringEmpty? w) (= w "!"))))
          (stringSplit (stringReplace (stringReplace (stringReplace ln "(" " ") "[" " ") "\t" " ") " "))

; (:m :ref unbalancedFormDiagnostic :do "an edit with an opener also names the item it sits in, (:item (:line L :kind \"fn\" :name \"h\")), so a missing closer deep in one fn points at that fn; a stray closer or an opener above every item adds nothing")
fn itemAsn lines: (List String) e: IndentEdit -> String
  (let [(at (if (>= e.openLine 0) (itemLine lines e.openLine) -1))
        (ws (itemWords (optionOr (listGet lines at) "")))]
    (if (< at 0)
      ""
      (str " :item (:line " (stringFromInt64 (+ at 1)) " :kind " (quoteTok (optionOr (listGet ws 0) "")) " :name " (quoteTok (optionOr (listGet ws 1) "")) ")")))

fn editAsnIn lines: (List String) e: IndentEdit -> String
  (let [(base (editAsn e))]
    (str (optionOr (stringSlice base 0 (- (stringLength base) 1)) base) (itemAsn lines e) ")"))

fn editsAsnIn text: String es: (List IndentEdit) -> String
  (let [(lines (stringSplit text "\n"))]
    (str "(" (stringJoin (map (fn [(e IndentEdit)] -> String (editAsnIn lines e)) es) " ") ")"))

; (:m :ref PARINFER-WRITE :do "a staged write or edit of unbalanced ASL takes its closers from indentation (parinfer indent mode, r3 of research wave2 parenTools): writers over-closed and under-closed fn bodies and lost rounds; status none leaves the text alone, repaired carries the text and one row per changed line, rejected says why the indentation does not decide")
(schema Inferred (:f status String) (:f text String) (:f rows (List String)) (:f message String))

fn segsOf lines: (List String) -> (Pair (List Int64) (List Int64))
  (segWalk lines false -1 (list) false (list) (list))

fn inSegs? segs: (List Int64) set: (List Int64) line: Int64 -> Bool
  (listContains? set (segOf segs line))

fn tabLed? b: Bytes n: Int64 i: Int64 -> Bool
  (cond ((>= i n) false) ((= (bytesGet b i) 9) true) ((= (bytesGet b i) 32) (tabLed? b n (+ i 1))) (else false))

fn firstTabLine lines: (List String) segs: (List Int64) broken: (List Int64) -> Int64
  (optionOr (listHead (filter (fn [(li Int64)] -> Bool (and (inSegs? segs broken li) (let [(b (stringToBytes (optionOr (listGet lines li) "")))] (tabLed? b (bytesLength b) 0))))
                              (range 0 (listLength lines))))
            -1)

fn trailStart b: Bytes i: Int64 lo: Int64 -> Int64
  (if (and (> i lo) (let [(c (bytesGet b (- i 1)))] (or (= c 32) (closer? c)))) (trailStart b (- i 1) lo) i)

; (:m :ref PARINFER-WRITE :do "trail closers that close an opener of their own line stay: ((some c) over an arm body indented past it is a closed pattern, not an open form; only closers reaching into earlier lines are inferred again")
fn localClosers ds: (List (Pair Int64 Int64)) t: Int64 stack: (List Int64) acc: String -> String
  (match (listHead ds)
    ((none) acc)
    ((some d)
      (let [(rest (optionOr (listTail ds) (list)))
            (c (pairSecond d))
            (top (optionOr (listHead stack) 0))]
        (cond
          ((opener? c) (localClosers rest t (cons c stack) acc))
          ((= top (openerFor c)) (localClosers rest t (optionOr (listTail stack) (list)) (if (>= (pairFirst d) t) (str acc (charText c)) acc)))
          (else (localClosers rest t stack acc))))))

; (:m :ref PARINFER-WRITE :do "the paren trail of a code line, the closers ending its code, is dropped so indentation alone puts the outer ones back; a line that ends inside a string, has no code or starts with a closer keeps its bytes")
fn stripLine ln: String inStr: Bool code: Bool -> (Pair String Bool)
  (let [(b (stringToBytes ln))
        (n (bytesLength b))
        (lx (lexLoop b n 0 inStr (if inStr 0 -1) 0 (list)))
        (keep (or lx.inStr (or (< lx.first 0) (and (not inStr) (closer? (bytesGet b lx.first))))))
        (t (if keep lx.codeEnd (trailStart b lx.codeEnd lx.first)))]
    (pair (if (or keep (= t lx.codeEnd)) ln (str (optionOr (stringSlice ln 0 t) "") (if code (localClosers lx.delims t (list) "") "") (optionOr (stringSlice ln lx.codeEnd n) "")))
          lx.inStr))

fn stripBroken lines: (List String) li: Int64 segs: (List Int64) broken: (List Int64) inStr: Bool code: Bool acc: (List String) -> (List String)
  (match (listHead lines)
    ((none) (listReverse acc))
    ((some ln)
     (let [(r (stripLine ln inStr code))]
       (stripBroken (optionOr (listTail lines) (list)) (+ li 1) segs broken (pairSecond r) code
                    (cons (if (inSegs? segs broken li) (pairFirst r) ln) acc)))))

fn fixLines lines: (List String) segs: (List Int64) broken: (List Int64) -> (List String)
  (applyLines lines 0 (filter (fn [(e IndentEdit)] -> Bool (inSegs? segs broken e.line)) (allEdits lines)) (list))

fn changedLines a: (List String) b: (List String) -> (List Int64)
  (filter (fn [(li Int64)] -> Bool (!= (listGet a li) (listGet b li))) (range 0 (listLength a)))

fn lineNo li: Int64 -> String
  (stringFromInt64 (+ li 1))

; (:m :ref PARINFER-WRITE :do "an inferred text is taken only when it changes something, every item balances, a second pass over it agrees with its closers, and every changed line lies in an item the edit touched; otherwise the reason names the line")
fn judge orig: (List String) out: (List String) segs: (List Int64) broken: (List Int64) allowed: (List Int64) -> String
  (let [(changed (changedLines orig out))
        (left (pairSecond (segsOf out)))
        (again (filter (fn [(e IndentEdit)] -> Bool (inSegs? segs broken e.line)) (allEdits out)))
        (outside (filter (fn [(li Int64)] -> Bool (and (not (listEmpty? allowed)) (not (inSegs? segs allowed li)))) changed))]
    (cond
      ((listEmpty? changed) "indentation implies no closer change")
      ((not (listEmpty? left)) "closers inferred from indentation still leave an item unbalanced")
      ((not (listEmpty? again)) (str "indentation disagrees with the inferred closers at line " (lineNo (optionOr (listHead (map (fn [(e IndentEdit)] -> Int64 e.line) again)) 0)) "; indent that line under the form it belongs to"))
      ((not (listEmpty? outside)) (str "indentation implies closer edits at line " (lineNo (optionOr (listHead outside) 0)) ", outside the items the edit touched"))
      (else "")))

fn prefixLen a: Bytes b: Bytes i: Int64 n: Int64 -> Int64
  (if (and (< i n) (= (bytesGet a i) (bytesGet b i))) (prefixLen a b (+ i 1) n) i)

fn suffixLen a: Bytes b: Bytes la: Int64 lb: Int64 s: Int64 n: Int64 -> Int64
  (if (and (< s n) (= (bytesGet a (- la (+ s 1))) (bytesGet b (- lb (+ s 1))))) (suffixLen a b la lb (+ s 1) n) s)

fn backOverClosers a: Bytes p: Int64 -> Int64
  (if (and (> p 0) (closer? (bytesGet a (- p 1)))) (backOverClosers a (- p 1)) p)

fn fwdOverClosers a: Bytes la: Int64 s: Int64 -> Int64
  (if (and (> s 0) (closer? (bytesGet a (- la s)))) (fwdOverClosers a la (- s 1)) s)

fn escTok s: String -> String
  (str "\"" (stringReplace (stringReplace s "\\" "\\\\") "\"" "\\\"") "\"")

; (:m :ref PARINFER-WRITE :do "a changed line is shown as its closer run before and after, (:line 5 :was \")))\" :now \"))\"), widened over the closers around the bytes that differ")
fn rowAsn li: Int64 was: String now: String -> String
  (let [(a (stringToBytes was))
        (b (stringToBytes now))
        (la (bytesLength a))
        (lb (bytesLength b))
        (p0 (prefixLen a b 0 (min la lb)))
        (s0 (suffixLen a b la lb 0 (- (min la lb) p0)))
        (p (backOverClosers a p0))
        (s (fwdOverClosers a la s0))]
    (str "(:line " (lineNo li) " :was " (escTok (optionOr (stringSlice was p (- la s)) "")) " :now " (escTok (optionOr (stringSlice now p (- lb s)) "")) ")"))

fn repairedOf orig: (List String) out: (List String) -> Inferred
  (Inferred :status "repaired" :text (stringJoin out "\n")
            :rows (map (fn [(li Int64)] -> String (rowAsn li (optionOr (listGet orig li) "") (optionOr (listGet out li) ""))) (changedLines orig out))
            :message "")

fn rejected text: String msg: String -> Inferred
  (Inferred :status "rejected" :text text :rows (list) :message msg)

; (:m :ref PARINFER-WRITE :do "lo and hi are the 0-based lines an edit replaced, -1 for a whole-file write; only items whose delimiters do not balance change: each code line's paren trail is dropped and every closer inferred from the next line's indentation, a line at column x closing the frames opened at column x or right of it; when that is refused the minimal closer edits of guide are tried")
fn infer text: String lo: Int64 hi: Int64 -> Inferred
  (inferIn text lo hi true)

; (:m :ref PARINFER-WRITE :do "code is true for ASL: a trail closer of an opener on its own line stays, so a match arm ((some c) over a body indented past it holds; ASN data aligns list elements one column in, so there every trail closer is inferred again")
fn inferIn text: String lo: Int64 hi: Int64 code: Bool -> Inferred
  (let [(lines (stringSplit text "\n"))
        (sb (segsOf lines))
        (segs (pairFirst sb))
        (broken (pairSecond sb))
        (allowed (if (< lo 0) (list) (map (fn [(l Int64)] -> Int64 (segOf segs l)) (range lo (+ (max lo hi) 1)))))
        (tab (firstTabLine lines segs broken))]
    (cond
      ((listEmpty? broken) (Inferred :status "none" :text text :rows (list) :message ""))
      ((>= tab 0) (rejected text (str "line " (lineNo tab) " indents with a tab inside an unbalanced item, so its column is ambiguous")))
      (else
        (let [(b (fixLines (stripBroken lines 0 segs broken false code (list)) segs broken))
              (jb (judge lines b segs broken allowed))]
          (if (stringEmpty? jb)
            (repairedOf lines b)
            (let [(a (fixLines lines segs broken))
                  (ja (judge lines a segs broken allowed))]
              (if (stringEmpty? ja) (repairedOf lines a) (rejected text jb))))))))

; (:m :ref PARINFER-WRITE :do "row-per-line ASN carries no nesting in its indentation, and joint edits there balance only together (EDIT-JOINT-BALANCE); ASN takes closers from indentation only when an unbalanced item spans more than one line")
fn multiLineBroken? text: String -> Bool
  (let [(lines (stringSplit text "\n"))
        (sb (segsOf lines))]
    (listAny? (fn [(seg Int64)] -> Bool (> (listLength (segLines (pairFirst sb) lines seg)) 1)) (pairSecond sb)))

fn rowsAsn rows: (List String) -> String
  (str "(" (stringJoin rows " ") ")")

fn segLines segs: (List Int64) lines: (List String) seg: Int64 -> (List Int64)
  (filter (fn [(li Int64)] -> Bool (and (= (segOf segs li) seg) (not (stringEmpty? (stringTrim (optionOr (listGet lines li) "")))))) (range 0 (listLength lines)))

fn delimDelta lines: (List String) los: (List Int64) -> Int64
  (pairFirst (fold (fn [(acc (Pair Int64 Bool)) (li Int64)] -> (Pair Int64 Bool)
                     (let [(b (stringToBytes (optionOr (listGet lines li) "")))
                           (lx (lexLoop b (bytesLength b) 0 (pairSecond acc) (if (pairSecond acc) 0 -1) 0 (list)))]
                       (pair (+ (pairFirst acc) (fold (fn [(d Int64) (p (Pair Int64 Int64))] -> Int64 (if (opener? (pairSecond p)) (+ d 1) (- d 1))) 0 lx.delims)) lx.inStr)))
                   (pair 0 false) los))

; (:m :ref UNBALANCED-NAMES-FN :do "the words naming an item, with the closers and quotes a one-line ASN row sticks to them dropped")
fn itemNames ln: String -> (List String)
  (filter (fn [(w String)] -> Bool (not (stringEmpty? w)))
          (map (fn [(w String)] -> String (stringReplace (stringReplace (stringReplace (stringReplace w ")" "") "]" "") "}" "") "\"" "")) (itemWords ln)))

; (:m :ref UNBALANCED-NAMES-FN :do "an unbalanced text names its first unbalanced top-level item, (:item (:kind \"fn\" :name \"f\" :lines (3 9)) :closerDelta 1), where closerDelta is how many closers its end lacks (negative: how many are extra), and how many items do not balance; empty when every item balances")
fn itemDiag text: String -> String
  (let [(lines (stringSplit text "\n"))
        (sb (segsOf lines))
        (segs (pairFirst sb))
        (broken (listReverse (pairSecond sb)))]
    (match (listHead broken)
      ((none) "")
      ((some seg)
       (let [(los (segLines segs lines seg))
             (first (optionOr (listHead los) 0))
             (last (optionOr (listHead (listReverse los)) first))
             (ws (if (>= seg 0) (itemNames (optionOr (listGet lines first) "")) (list)))]
         (str " :item (:kind " (escTok (optionOr (listGet ws 0) "")) " :name " (escTok (optionOr (listGet ws 1) "")) " :lines (" (lineNo first) " " (lineNo last) "))"
              " :closerDelta " (stringFromInt64 (delimDelta lines los))
              (if (> (listLength broken) 1) (str " :unbalancedItems " (stringFromInt64 (listLength broken))) ""))))))
