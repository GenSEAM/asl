(module asl-intel/cost
  :x [Sx sxAtom sxList CostHint readSx costHintsOfSource costHintsForFile! costTree! formatCostAsn formatCostSummary runCost!]
  :i [(asl-intel/text :a t)
      (asl-intel/host :a h)
      (asl-intel/deadcode :a dc)
      (asl-intel/tab :a tb)])

; (:m :ref INTEL-COST-OP :do "source-level cost lens: a text reader builds line-numbered s-expression trees, detectors flag anti-patterns without running code; hints are heuristics for review, not measurements")
(enum Sx
  (:c sxAtom [(text String) (line Int64)] "a token with its line")
  (:c sxList [(items (List Sx)) (line Int64)] "a paren or bracket group; a bracket group has the atom [ first"))

(schema CostHint (:f file String) (:f line Int64) (:f fnName String) (:f kind String) (:f fix String))

(schema Rd (:f i Int64) (:f line Int64) (:f items (List Sx)))

(schema Loop (:f params (List String)) (:f strParams (List String)) (:f listArg String))

(schema Cx (:f file String) (:f fnName String) (:f fparams (List String)) (:f recursive Bool) (:f loops (List Loop)))

fn delim? c: Int64 -> Bool
  (listContains? (list 40 41 91 93 34 59 32 10 9 13) c)

fn atomEnd b: Bytes n: Int64 i: Int64 -> Int64
  (if (and (< i n) (not (delim? (bytesGet b i)))) (atomEnd b n (+ i 1)) i)

fn stringEnd b: Bytes n: Int64 i: Int64 line: Int64 -> (Pair Int64 Int64)
  (cond
    ((>= i n) (pair i line))
    ((= (bytesGet b i) 92) (stringEnd b n (+ i 2) line))
    ((= (bytesGet b i) 34) (pair (+ i 1) line))
    ((= (bytesGet b i) 10) (stringEnd b n (+ i 1) (+ line 1)))
    (else (stringEnd b n (+ i 1) line)))

fn lineEnd b: Bytes n: Int64 i: Int64 -> Int64
  (if (and (< i n) (!= (bytesGet b i) 10)) (lineEnd b n (+ i 1)) i)

fn readItems s: String b: Bytes n: Int64 i: Int64 line: Int64 top: Bool acc: (List Sx) -> Rd
  (if (>= i n) (Rd :i i :line line :items (listReverse acc))
    (let [(c (bytesGet b i))]
      (cond
        ((= c 10) (readItems s b n (+ i 1) (+ line 1) top acc))
        ((or (= c 32) (or (= c 9) (= c 13))) (readItems s b n (+ i 1) line top acc))
        ((= c 59) (readItems s b n (lineEnd b n i) line top acc))
        ((= c 34)
          (let [(e (stringEnd b n (+ i 1) line))]
            (readItems s b n (pairFirst e) (pairSecond e) top (cons (sxAtom "\"\"" line) acc))))
        ((or (= c 40) (= c 91))
          (let [(r (readItems s b n (+ i 1) line false (if (= c 91) (list (sxAtom "[" line)) (list))))]
            (readItems s b n r.i r.line top (cons (sxList r.items line) acc))))
        ((or (= c 41) (= c 93))
          (if top (readItems s b n (+ i 1) line top acc)
            (Rd :i (+ i 1) :line line :items (listReverse acc))))
        (else
          (let [(e (atomEnd b n i))]
            (readItems s b n e line top (cons (sxAtom (t/sliceStr s i e) line) acc)))))))

fn readSx src: String -> (List Sx)
  (let [(r (readItems src (stringToBytes src) (bytesLength (stringToBytes src)) 0 1 true (list)))] r.items)

fn nth xs: (List Sx) i: Int64 -> Sx
  (optionOr (listGet xs i) (sxAtom "" 0))

fn atomText x: Sx -> String
  (match x ((sxAtom tx l) tx) ((sxList its l) ""))

fn lineOf x: Sx -> Int64
  (match x ((sxAtom tx l) l) ((sxList its l) l))

fn itemsOf x: Sx -> (List Sx)
  (match x ((sxAtom tx l) (list)) ((sxList its l) its))

fn headOf x: Sx -> String
  (match x ((sxAtom tx l) "") ((sxList its l) (atomText (nth its 0))))

fn argsOf x: Sx -> (List Sx)
  (optionOr (listTail (itemsOf x)) (list))

fn collect x: Sx acc: (List Sx) -> (List Sx)
  (match x
    ((sxAtom tx l) acc)
    ((sxList its l) (fold (fn [(a (List Sx)) (k Sx)] -> (List Sx) (collect k a)) (cons x acc) its)))

fn lambda? x: Sx -> Bool
  (= (headOf x) "fn")

fn lambdaParams x: Sx -> (List Sx)
  (filter (fn [(p Sx)] -> Bool (not (= (atomText p) "["))) (itemsOf (nth (itemsOf x) 1)))

fn paramName p: Sx -> String
  (atomText (nth (itemsOf p) 0))

fn paramType p: Sx -> String
  (atomText (nth (itemsOf p) 1))

fn lambdaBody x: Sx -> (List Sx)
  (optionOr (listTail (optionOr (listTail (itemsOf x)) (list))) (list))

fn loopHead? h: String -> Bool
  (listContains? (list "fold" "map" "filter" "listAny?" "listAll?" "listFind" "flatMap") h)

fn loopListArg h: String args: (List Sx) -> String
  (atomText (nth args (if (= h "fold") 2 1)))

fn mapOp? h: String -> Bool
  (listContains? (list "mapGet" "mapSet" "mapHas?" "mapDelete" "mapRemove") h)

fn splitOp? h: String -> Bool
  (listContains? (list "stringSplit" "stringLines") h)

fn hint cx: Cx line: Int64 kind: String fix: String -> CostHint
  (CostHint :file cx.file :line line :fnName cx.fnName :kind kind :fix fix)

fn addHint acc: (List CostHint) h: CostHint -> (List CostHint)
  (if (listAny? (fn [(o CostHint)] -> Bool (and (= o.line h.line) (and (= o.kind h.kind) (= o.file h.file)))) acc) acc (cons h acc))

fn fixQuad -> String
  "cons onto the accumulator and listReverse once after the fold, or build the list with map/filter; listAppend copies the whole accumulator every step"
fn fixStrKey -> String
  "intern the key once (asl-intel/tab internStr!) and index by Int64, or hoist the lookup out of the loop; a String key is hashed and compared on every iteration"
fn fixResplit -> String
  "split once before the loop or fold and reuse the parts; the same value is split on every iteration"
fn fixDup -> String
  "bind the split result in a let and reuse it; this value is split more than once in the function"
fn fixIndex -> String
  "walk the list with the fold or map element instead of listGet by index; listGet on a linked list is O(n) per call, O(n^2) over the loop"
fn fixLen -> String
  "compute listLength once before the loop or pass the remaining list, not its length; listLength is O(n) per evaluation"

fn mentionsAcc? accName: String x: Sx -> Bool
  (let [(tx (atomText x))]
    (and (not (stringEmpty? accName))
         (or (= tx accName) (stringStartsWith? tx (str accName ".")))))

fn quadHints cx: Cx accName: String body: (List Sx) acc: (List CostHint) -> (List CostHint)
  (let [(nodes (fold (fn [(a (List Sx)) (b Sx)] -> (List Sx) (collect b a)) (list) body))]
    (fold (fn [(a (List CostHint)) (nd Sx)] -> (List CostHint)
            (if (and (= (headOf nd) "listAppend") (mentionsAcc? accName (nth (argsOf nd) 0)))
              (addHint a (hint cx (lineOf nd) "quadAppend" (fixQuad)))
              a))
          acc nodes))

fn indexHints cx: Cx listArg: String body: (List Sx) acc: (List CostHint) -> (List CostHint)
  (if (stringEmpty? listArg) acc
    (let [(nodes (fold (fn [(a (List Sx)) (b Sx)] -> (List Sx) (collect b a)) (list) body))]
      (fold (fn [(a (List CostHint)) (nd Sx)] -> (List CostHint)
              (if (and (= (headOf nd) "listGet") (= (atomText (nth (argsOf nd) 0)) listArg))
                (addHint a (hint cx (lineOf nd) "indexLoop" (fixIndex)))
                a))
            acc nodes)))

fn inLoopParams? cx: Cx name: String -> Bool
  (listAny? (fn [(lp Loop)] -> Bool (listContains? lp.params name)) cx.loops)

fn strParam? cx: Cx name: String -> Bool
  (listAny? (fn [(lp Loop)] -> Bool (listContains? lp.strParams name)) cx.loops)

fn lenInTest? cx: Cx test: Sx -> Bool
  (listAny? (fn [(nd Sx)] -> Bool (and (= (headOf nd) "listLength") (let [(a (atomText (nth (argsOf nd) 0)))] (listContains? cx.fparams a))))
            (collect test (list)))

fn nodeHints cx: Cx nd: Sx acc: (List CostHint) -> (List CostHint)
  (let [(h (headOf nd)) (args (argsOf nd)) (line (lineOf nd))]
    (cond
      ((and (mapOp? h) (not (listEmpty? cx.loops)))
        (let [(key (nth args 1))]
          (if (or (= (headOf key) "str") (strParam? cx (atomText key)))
            (addHint acc (hint cx line "strKeyMap" (fixStrKey)))
            acc)))
      ((and (splitOp? h) (not (listEmpty? cx.loops)))
        (let [(a (atomText (nth args 0)))]
          (if (and (listContains? cx.fparams a) (not (inLoopParams? cx a)))
            (addHint acc (hint cx line "resplit" (fixResplit)))
            acc)))
      ((and (= h "listLength") (not (listEmpty? cx.loops)))
        (let [(a (atomText (nth args 0)))]
          (if (and (listContains? cx.fparams a) (not (inLoopParams? cx a)))
            (addHint acc (hint cx line "lenLoop" (fixLen)))
            acc)))
      ((and (= h "if") cx.recursive)
        (if (lenInTest? cx (nth args 0)) (addHint acc (hint cx line "lenLoop" (fixLen))) acc))
      ((and (= h "cond") cx.recursive)
        (fold (fn [(a (List CostHint)) (cl Sx)] -> (List CostHint)
                (if (lenInTest? cx (nth (itemsOf cl) 0)) (addHint a (hint cx (lineOf cl) "lenLoop" (fixLen))) a))
              acc args))
      (else acc)))

fn loopOf lam: Sx listArg: String -> Loop
  (let [(ps (lambdaParams lam))]
    (Loop :params (map paramName ps)
          :strParams (map paramName (filter (fn [(p Sx)] -> Bool (= (paramType p) "String")) ps))
          :listArg listArg))

fn walk nd: Sx cx: Cx acc: (List CostHint) -> (List CostHint)
  (match nd
    ((sxAtom tx l) acc)
    ((sxList its l)
      (let [(h (headOf nd)) (args (argsOf nd)) (a1 (nodeHints cx nd acc))]
        (if (and (loopHead? h) (lambda? (nth args 0)))
          (let [(lam (nth args 0))
                (listArg (loopListArg h args))
                (cx2 (with cx :loops (cons (loopOf lam listArg) cx.loops)))
                (a2 (if (= h "fold")
                      (quadHints cx (paramName (nth (lambdaParams lam) 0)) (lambdaBody lam) a1)
                      a1))
                (a3 (indexHints cx listArg (lambdaBody lam) a2))]
            (fold (fn [(a (List CostHint)) (k Sx)] -> (List CostHint) (walk k cx2 a))
                  (fold (fn [(a (List CostHint)) (k Sx)] -> (List CostHint) (walk k cx a)) a3 (optionOr (listTail args) (list)))
                  (lambdaBody lam)))
          (fold (fn [(a (List CostHint)) (k Sx)] -> (List CostHint) (walk k cx a)) a1 its)))))

fn dupHints cx: Cx body: (List Sx) acc: (List CostHint) -> (List CostHint)
  (let [(nodes (listReverse (fold (fn [(a (List Sx)) (b Sx)] -> (List Sx) (collect b a)) (list) body)))
        (splits (filter (fn [(nd Sx)] -> Bool (and (splitOp? (headOf nd)) (listContains? cx.fparams (atomText (nth (argsOf nd) 0))))) nodes))]
    (fold (fn [(a (List CostHint)) (nd Sx)] -> (List CostHint)
            (let [(key (str (headOf nd) " " (atomText (nth (argsOf nd) 0))))
                  (earlier (filter (fn [(o Sx)] -> Bool (and (< (lineOf o) (lineOf nd)) (= (str (headOf o) " " (atomText (nth (argsOf o) 0))) key))) splits))]
              (if (listEmpty? earlier) a (addHint a (hint cx (lineOf nd) "resplit" (fixDup))))))
          acc splits))

fn mentionsFn? name: String body: (List Sx) -> Bool
  (listAny? (fn [(b Sx)] -> Bool (listAny? (fn [(nd Sx)] -> Bool (= (headOf nd) name)) (collect b (list)))) body)

(schema FnRec (:f name String) (:f params (List String)) (:f body (List Sx)))

(schema Top (:f cur FnRec) (:f phase Int64) (:f done (List FnRec)))

fn emptyFn -> FnRec
  (FnRec :name "" :params (list) :body (list))

fn flushFn top: Top -> Top
  (if (stringEmpty? top.cur.name) top
    (with top :done (cons (with top.cur :body (listReverse top.cur.body)) top.done) :cur (emptyFn)))

fn topStep top: Top item: Sx -> Top
  (let [(tx (atomText item))]
    (cond
      ((= tx "fn") (with (flushFn top) :phase 1))
      ((= top.phase 1)
        (cond ((= tx "!") top)
              (else (with top :cur (with top.cur :name tx :params (list)) :phase 2))))
      ((= top.phase 2)
        (cond ((= tx "->") (with top :phase 0))
              ((stringEndsWith? tx ":") (with top :cur (with top.cur :params (cons (t/sliceStr tx 0 (- (stringLength tx) 1)) top.cur.params))))
              (else top)))
      (else
        (if (and (not (stringEmpty? top.cur.name)) (not (stringEmpty? (headOf item))))
          (with top :cur (with top.cur :body (cons item top.cur.body)))
          top))))

fn fnHints file: String f: FnRec acc: (List CostHint) -> (List CostHint)
  (let [(cx (Cx :file file :fnName f.name :fparams f.params :recursive (mentionsFn? f.name f.body) :loops (list)))
        (walked (fold (fn [(a (List CostHint)) (k Sx)] -> (List CostHint) (walk k cx a)) acc f.body))]
    (dupHints cx f.body walked))

fn costHintsOfSource file: String src: String -> (List CostHint)
  (let [(top (flushFn (fold topStep (Top :cur (emptyFn) :phase 0 :done (list)) (readSx src))))
        (hints (fold (fn [(a (List CostHint)) (f FnRec)] -> (List CostHint) (fnHints file f a)) (list) (listReverse top.done)))]
    (listReverse hints))

fn ! costHintsForFile! path: String shown: String -> (List CostHint)
  (match (h/readText! path)
    ((err _) (list))
    ((ok src) (costHintsOfSource shown src)))

fn ! costFiles! ctx: h/Ctx target: String -> (Result (List String) String)
  (let [(abs (t/absPath target ctx.cwd))]
    (cond
      ((and (not (stringEmpty? target)) (h/isFile? abs)) (ok (list abs)))
      (else
        (match (dc/trackedAsl! ctx ctx.home)
          ((err e) (err e))
          ((ok fs)
            (let [(pre (if (stringEmpty? target) "" (if (stringEndsWith? target "/") target (str target "/"))))]
              (ok (map (fn [(f String)] -> String (t/joinPath ctx.home f))
                       (filter (fn [(f String)] -> Bool (or (stringEmpty? pre) (stringStartsWith? f pre))) fs)))))))))

fn ! costTree! ctx: h/Ctx target: String -> (Result (List CostHint) String)
  (match (costFiles! ctx target)
    ((err e) (err e))
    ((ok files)
      (ok (fold (fn [(a (List CostHint)) (p String)] -> (List CostHint)
                  (listAppend a (costHintsForFile! p (if (stringStartsWith? p (str ctx.home "/")) (t/sliceStr p (+ (stringLength ctx.home) 1) (stringLength p)) p))))
                (list) files))))

fn escAsn s: String -> String
  (stringReplace (stringReplace s "\\" "\\\\") "\"" "\\\"")

fn kinds -> (List String)
  (list "quadAppend" "strKeyMap" "resplit" "indexLoop" "lenLoop")

fn countKind rows: (List CostHint) k: String -> Int64
  (listLength (filter (fn [(r CostHint)] -> Bool (= r.kind k)) rows))

fn fileCounts rows: (List CostHint) -> (List (Pair String Int64))
  (let [(names (listSort (fold (fn [(a (List String)) (r CostHint)] -> (List String) (if (listContains? a r.file) a (cons r.file a))) (list) rows)))
        (counted (map (fn [(f String)] -> (Pair String Int64) (pair f (listLength (filter (fn [(r CostHint)] -> Bool (= r.file f)) rows)))) names))]
    (tb/sortWith (fn [(x (Pair String Int64)) (y (Pair String Int64))] -> Bool (> (pairSecond x) (pairSecond y))) counted))

fn formatCostAsn rows: (List CostHint) -> String
  (t/joinWith (list "(:costAudit" "  :status :ok"
                    (str "  :count " (t/intStr (listLength rows)))
                    (str "  :byKind (" (t/joinWith (map (fn [(k String)] -> String (str k " " (t/intStr (countKind rows k)))) (kinds)) " ") ")")
                    (if (listEmpty? rows) "  :rows []"
                      (str "  :rows [\n    "
                           (t/joinWith (map (fn [(r CostHint)] -> String (str "(:costHint :file \"" (escAsn r.file) "\" :line " (t/intStr r.line) " :fn " r.fnName " :kind " r.kind " :fix \"" (escAsn r.fix) "\")")) rows) "\n    ")
                           "\n  ]"))
                    ")")
              "\n")

fn formatCostSummary rows: (List CostHint) -> String
  (t/joinWith (listAppend
                (list "=== ASL COST HINTS ===" (str "hints: " (t/intStr (listLength rows))))
                (listAppend (map (fn [(k String)] -> String (str "  " k " " (t/intStr (countKind rows k)))) (kinds))
                  (cons "top files:" (map (fn [(p (Pair String Int64))] -> String (str "  " (t/intStr (pairSecond p)) " " (pairFirst p))) (t/takeN (fileCounts rows) 10)))))
              "\n")

fn ! runCost! ctx: h/Ctx fmt: String target: String -> h/Outcome
  (match (costTree! ctx target)
    ((err e) (h/outcome "" (str "Error: " e "\n") 1))
    ((ok rows) (h/outcome (str (if (= fmt "summary") (formatCostSummary rows) (formatCostAsn rows)) "\n") "" 0)))
