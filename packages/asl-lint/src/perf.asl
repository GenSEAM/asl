(module asl-lint/perf
  :x [items textOf symOf strLit? headOf argAt listsOf listsIn slice markedAbove PerfHit FnDef quoted severityOf severityName ruleNames lintSource hitRow lineColOf fnDefs]
  :i [(asl-syntax/asl/paren :a paren) (asl-syntax/core/tree :a tr)])

; (:m :ref PERF-LINT :do "static detector of known slow patterns over the lossless paren tree of asl-syntax: each rule returns PerfHit rows (rule, byte offset, enclosing fn, why, fix); a loop is a self-recursive fn or the lambda handed to fold/map/filter/each; accumulators are found by data flow into the self call, never by name")
(schema PerfHit
  (:f supp Bool :default false)
  (:f rule String)
  (:f offset Int64)
  (:f fnName String)
  (:f why String)
  (:f fix String))

(schema FnDef
  (:f start Int64)
  (:f name String)
  (:f params (List String))
  (:f body (List tr/TreeElement)))

(schema Bind
  (:f name String)
  (:f start Int64)
  (:f end Int64))

(schema Lam
  (:f fold Bool)
  (:f node tr/Node)
  (:f params (List (Pair String String))))

fn ruleNames -> (List String)
  (list "strAccInLoop" "listAppendInLoop" "listGetInLoop" "repeatedFileRead" "mapRebuildInLoop" "stringSplitInLoop")

; (:m :ref PERF-LINT :do "estimated cost class of a rule: 3 quadratic (the loop re-copies a growing value), 2 linearWaste (invariant work repeated per iteration), 1 minor")
fn severityOf rule: String -> Int64
  (cond
    ((listContains? (list "strAccInLoop" "listAppendInLoop" "listGetInLoop") rule) 3)
    ((listContains? (list "stringSplitInLoop" "mapRebuildInLoop") rule) 2)
    (else 1))

fn severityName n: Int64 -> String
  (cond ((>= n 3) "quadratic") ((= n 2) "linearWaste") (else "minor"))

fn slice text: String a: Int64 b: Int64 -> String
  (optionOr (stringSlice text a b) "")

fn delimKind? k: String -> Bool
  (listContains? (list "lparen" "rparen" "lbracket" "rbracket" "lbrace" "rbrace") k)

fn item? e: tr/TreeElement -> Bool
  (match e
    ((tr/elemToken t) (not (or (tr/isTrivia t) (delimKind? t.kind))))
    ((tr/elemNode _) true))

fn items n: tr/Node -> (List tr/TreeElement)
  (filter item? n.children)

fn textOf text: String e: tr/TreeElement -> String
  (slice text (tr/elementStart e) (tr/elementEnd e))

fn symOf text: String e: tr/TreeElement -> String
  (match e
    ((tr/elemToken t) (if (= t.kind "symbol") (slice text t.start t.end) ""))
    ((tr/elemNode _) ""))

fn strLit? e: tr/TreeElement -> Bool
  (match e
    ((tr/elemToken t) (= t.kind "string"))
    ((tr/elemNode _) false))

fn lineStart? text: String e: tr/TreeElement -> Bool
  (let [(s (tr/elementStart e))]
    (or (= s 0) (= (slice text (- s 1) s) "\n")))

fn headOf text: String n: tr/Node -> String
  (match (listHead (items n))
    ((none) "")
    ((some e) (symOf text e)))

fn argAt n: tr/Node i: Int64 -> (Option tr/TreeElement)
  (listGet (items n) (+ i 1))

fn collect e: tr/TreeElement acc: (List tr/Node) -> (List tr/Node)
  (match e
    ((tr/elemToken _) acc)
    ((tr/elemNode n) (fold (fn [(a (List tr/Node)) (c tr/TreeElement)] -> (List tr/Node) (collect c a))
                           (if (= n.kind "list") (cons n acc) acc)
                           n.children)))

fn listsOf es: (List tr/TreeElement) -> (List tr/Node)
  (listReverse (fold (fn [(acc (List tr/Node)) (e tr/TreeElement)] -> (List tr/Node) (collect e acc)) (list) es))

fn listsIn n: tr/Node -> (List tr/Node)
  (listsOf (list (tr/elemNode n)))

fn within? outerStart: Int64 outerEnd: Int64 n: tr/Node -> Bool
  (and (<= outerStart n.start) (<= n.end outerEnd))

fn sameNode? a: tr/Node b: tr/Node -> Bool
  (and (= a.start b.start) (= a.end b.end))

; (:m :ref PERF-LINT :do "fn definitions: a col-0 fn token starts one; the header runs to ->, params are the header symbols ending in a colon, the body is the items up to the next col-0 item")
fn splitArrow text: String xs: (List tr/TreeElement) acc: (List tr/TreeElement) -> (Option (Pair (List tr/TreeElement) (List tr/TreeElement)))
  (match (listHead xs)
    ((none) (none))
    ((some e) (cond
                ((lineStart? text e) (none))
                ((= (textOf text e) "->") (some (pair (listReverse acc) (listDrop xs 2))))
                (else (splitArrow text (listDrop xs 1) (cons e acc))))))

fn takeBody text: String xs: (List tr/TreeElement) acc: (List tr/TreeElement) -> (Pair (List tr/TreeElement) (List tr/TreeElement))
  (match (listHead xs)
    ((none) (pair (listReverse acc) (list)))
    ((some e) (if (lineStart? text e) (pair (listReverse acc) xs) (takeBody text (listDrop xs 1) (cons e acc)))))

fn headerName text: String hdr: (List tr/TreeElement) -> String
  (match (listHead hdr)
    ((none) "")
    ((some e) (let [(t (textOf text e))] (if (= t "!") (headerName text (listDrop hdr 1)) t))))

fn headerParams text: String hdr: (List tr/TreeElement) -> (List String)
  (filter (fn [(p String)] -> Bool (not (stringEmpty? p)))
          (map (fn [(e tr/TreeElement)] -> String
                 (let [(t (symOf text e))]
                   (if (and (stringEndsWith? t ":") (> (stringLength t) 1)) (slice text (tr/elementStart e) (- (tr/elementEnd e) 1)) "")))
               hdr))

fn defsFrom text: String xs: (List tr/TreeElement) acc: (List FnDef) -> (List FnDef)
  (match (listHead xs)
    ((none) (listReverse acc))
    ((some e)
      (let [(rest (listDrop xs 1))]
        (if (and (lineStart? text e) (= (textOf text e) "fn"))
          (match (splitArrow text rest (list))
            ((none) (defsFrom text rest acc))
            ((some p)
              (let [(b (takeBody text (pairSecond p) (list)))]
                (defsFrom text (pairSecond b) (cons (FnDef :start (tr/elementStart e) :name (headerName text (pairFirst p)) :params (headerParams text (pairFirst p)) :body (pairFirst b)) acc)))))
          (defsFrom text rest acc)))))

fn fnDefs text: String -> (List FnDef)
  (defsFrom text (filter item? (paren/parseString text).children) (list))

fn mkHit rule: String off: Int64 name: String why: String fix: String -> PerfHit
  (PerfHit :rule rule :offset off :fnName name :why why :fix fix)

fn indexOf xs: (List String) x: String -> Int64
  (fold (fn [(acc Int64) (p (Pair Int64 String))] -> Int64 (if (and (< acc 0) (= (pairSecond p) x)) (pairFirst p) acc)) -1 (enumerate xs))

fn lambdasOf text: String nodes: (List tr/Node) -> (List Lam)
  (let [(iters (list "fold" "map" "filter" "each" "forEach" "flatMap"))
        (heads (filter (fn [(n tr/Node)] -> Bool (listContains? iters (headOf text n))) nodes))]
    (fold (fn [(acc (List Lam)) (h tr/Node)] -> (List Lam)
            (fold (fn [(a (List Lam)) (e tr/TreeElement)] -> (List Lam)
                    (match e
                      ((tr/elemNode n) (match (lamOf text n (listContains? (list "fold" "foldl") (headOf text h))) ((some l) (listAppend a (list l))) ((none) a)))
                      ((tr/elemToken _) a)))
                  acc (items h)))
          (list) heads))

fn lamOf text: String n: tr/Node isFold: Bool -> (Option Lam)
  (if (and (= n.kind "list") (= (headOf text n) "fn"))
    (match (listGet (items n) 1)
      ((some e) (match e
                  ((tr/elemNode v) (if (= v.kind "vector") (some (Lam :fold isFold :node n :params (lamParams text v))) (none)))
                  ((tr/elemToken _) (none))))
      ((none) (none)))
    (none))

fn lamParams text: String v: tr/Node -> (List (Pair String String))
  (filter (fn [(p (Pair String String))] -> Bool (not (stringEmpty? (pairFirst p))))
          (map (fn [(e tr/TreeElement)] -> (Pair String String)
                 (match e
                   ((tr/elemNode pn) (let [(xs (items pn))]
                                       (pair (match (listHead xs) ((some a) (symOf text a)) ((none) ""))
                                             (match (listGet xs 1) ((some t) (textOf text t)) ((none) "")))))
                   ((tr/elemToken _) (pair "" ""))))
               (items v)))

fn bindOf text: String e: tr/TreeElement -> (List Bind)
  (match e
    ((tr/elemNode bn) (let [(xs (items bn))]
                        (match (listGet xs 1)
                          ((some val) (list (Bind :name (match (listHead xs) ((some h) (symOf text h)) ((none) "")) :start (tr/elementStart val) :end (tr/elementEnd val))))
                          ((none) (list)))))
    ((tr/elemToken _) (list)))

fn letBinds text: String n: tr/Node -> (List Bind)
  (if (= (headOf text n) "let")
    (match (listGet (items n) 1)
      ((some e) (match e
                  ((tr/elemNode v) (fold (fn [(a (List Bind)) (b tr/TreeElement)] -> (List Bind) (listAppend a (bindOf text b))) (list) (items v)))
                  ((tr/elemToken _) (list))))
      ((none) (list)))
    (list))

fn bindsOf text: String nodes: (List tr/Node) -> (List Bind)
  (fold (fn [(acc (List Bind)) (n tr/Node)] -> (List Bind) (listAppend acc (letBinds text n))) (list) nodes)

; (:m :ref PERF-LINT :do "does the self call argument at position i carry candidate n: it holds n, or is a symbol let-bound to an expression holding n")
fn carries? text: String binds: (List Bind) call: tr/Node i: Int64 n: tr/Node -> Bool
  (match (argAt call i)
    ((none) false)
    ((some a)
      (or (within? (tr/elementStart a) (tr/elementEnd a) n)
          (let [(s (symOf text a))]
            (and (not (stringEmpty? s))
                 (listAny? (fn [(b Bind)] -> Bool (and (= b.name s) (and (<= b.start n.start) (<= n.end b.end)))) binds))))))

fn symArgs text: String n: tr/Node -> (List String)
  (filter (fn [(s String)] -> Bool (not (stringEmpty? s))) (map (fn [(e tr/TreeElement)] -> String (symOf text e)) (listDrop (items n) 1)))

fn accHits text: String def: FnDef nodes: (List tr/Node) selfCalls: (List tr/Node) binds: (List Bind) heads: (List String) rule: String why: String fix: String -> (List PerfHit)
  (let [(cands (filter (fn [(n tr/Node)] -> Bool (listContains? heads (headOf text n))) nodes))
        (hit? (fn [(n tr/Node)] -> Bool
                (listAny? (fn [(p String)] -> Bool
                            (let [(i (indexOf def.params p))]
                              (and (>= i 0) (listAny? (fn [(c tr/Node)] -> Bool (carries? text binds c i n)) selfCalls))))
                          (symArgs text n))))]
    (map (fn [(n tr/Node)] -> PerfHit (mkHit rule n.start def.name why fix)) (filter hit? cands)))

fn sliceAccHit? text: String n: tr/Node heads: (List String) acc: String -> Bool
  (and (listContains? heads (headOf text n))
       (listAny? (fn [(c tr/Node)] -> Bool
                   (and (listContains? (list "stringSlice" "slice") (headOf text c))
                        (listContains? (symArgs text c) acc)))
                 (listsIn n)))

fn lamAccHits text: String def: FnDef lam: Lam heads: (List String) rule: String why: String fix: String -> (List PerfHit)
  (match (listHead lam.params)
    ((none) (list))
    ((some p)
      (let [(acc (pairFirst p))]
        (map (fn [(n tr/Node)] -> PerfHit (mkHit rule n.start def.name why fix))
             (filter (fn [(n tr/Node)] -> Bool (or (and (listContains? heads (headOf text n)) (listContains? (symArgs text n) acc)) (sliceAccHit? text n heads acc)))
                     (listsIn lam.node))))))

; (:m :ref PERF-LINT :do "a param passed unchanged by every self call is loop invariant")
fn invariant? text: String selfCalls: (List tr/Node) i: Int64 name: String -> Bool
  (and (>= i 0)
       (listAll? (fn [(c tr/Node)] -> Bool (match (argAt c i) ((some a) (= (symOf text a) name)) ((none) false))) selfCalls))

fn changing? text: String selfCalls: (List tr/Node) i: Int64 name: String -> Bool
  (and (>= i 0)
       (listAny? (fn [(c tr/Node)] -> Bool (match (argAt c i) ((some a) (!= (symOf text a) name)) ((none) false))) selfCalls))

fn argSym text: String n: tr/Node i: Int64 -> String
  (match (argAt n i) ((some a) (symOf text a)) ((none) ""))

fn recursiveListHits text: String def: FnDef nodes: (List tr/Node) selfCalls: (List tr/Node) -> (List PerfHit)
  (let [(why "listGet or listLength on a list the loop never changes costs O(n) per iteration, so the loop is O(n^2)")
        (fix "walk the list once (fold, map, or tail recursion over the rest) instead of indexing, and read listLength once outside the loop")
        (gets (filter (fn [(n tr/Node)] -> Bool
                        (and (= (headOf text n) "listGet")
                             (let [(l (argSym text n 0)) (ix (argSym text n 1))
                                   (li (indexOf def.params l)) (ii (indexOf def.params ix))]
                               (and (!= li ii) (and (invariant? text selfCalls li l) (changing? text selfCalls ii ix))))))
                      nodes))
        (lens (filter (fn [(n tr/Node)] -> Bool
                        (and (= (headOf text n) "listLength")
                             (let [(l (argSym text n 0))] (invariant? text selfCalls (indexOf def.params l) l))))
                      nodes))]
    (map (fn [(n tr/Node)] -> PerfHit (mkHit "listGetInLoop" n.start def.name why fix)) (listAppend gets lens)))

fn lamListHits text: String def: FnDef lam: Lam -> (List PerfHit)
  (let [(why "listGet by the loop's index over a list captured from outside the loop is O(n) per iteration, so the loop is O(n^2)")
        (fix "iterate the list itself (fold or map over its elements) instead of the index")
        (names (map pairFirst lam.params))
        (ints (map pairFirst (filter (fn [(p (Pair String String))] -> Bool (stringContains? (pairSecond p) "Int64")) lam.params)))]
    (map (fn [(n tr/Node)] -> PerfHit (mkHit "listGetInLoop" n.start def.name why fix))
         (filter (fn [(n tr/Node)] -> Bool
                   (and (= (headOf text n) "listGet")
                        (and (listContains? ints (argSym text n 1))
                             (let [(l (argSym text n 0))] (and (not (stringEmpty? l)) (not (listContains? names l)))))))
                 (listsIn lam.node))))

fn repeatedReadHits text: String def: FnDef nodes: (List tr/Node) -> (List PerfHit)
  (let [(reads (filter (fn [(n tr/Node)] -> Bool
                         (and (listContains? (list "fileRead" "fileReadString" "fileReadBytes") (headOf text n))
                              (match (argAt n 0) ((some a) (strLit? a)) ((none) false))))
                       nodes))
        (keyOf (fn [(n tr/Node)] -> String (match (argAt n 0) ((some a) (textOf text a)) ((none) ""))))
        (step (fn [(acc (Pair (List String) (List tr/Node))) (n tr/Node)] -> (Pair (List String) (List tr/Node))
                (let [(k (keyOf n))]
                  (if (listContains? (pairFirst acc) k)
                    (pair (pairFirst acc) (cons n (pairSecond acc)))
                    (pair (cons k (pairFirst acc)) (pairSecond acc))))))
        (dups (listReverse (pairSecond (fold step (pair (list) (list)) reads))))]
    (map (fn [(n tr/Node)] -> PerfHit (mkHit "repeatedFileRead" n.start def.name "the same literal path is read more than once in one fn, so the file is parsed again each time" "read it once into a let binding (or a cache) and reuse the value")) dups))

fn emptyListArg? text: String n: tr/Node -> Bool
  (match (argAt n 0)
    ((some a) (match a
                ((tr/elemNode m) (and (= (headOf text m) "list") (= (listLength (items m)) 1)))
                ((tr/elemToken _) false)))
    ((none) false))

fn mapHits text: String def: FnDef scope: (List tr/Node) -> (List PerfHit)
  (map (fn [(n tr/Node)] -> PerfHit (mkHit "mapRebuildInLoop" n.start def.name "a map built from a list inside a loop is rebuilt on every iteration" "build it once before the loop and pass it in, or update it with mapSet"))
       (filter (fn [(n tr/Node)] -> Bool (and (listContains? (list "mapFromList" "mapFromPairs") (headOf text n)) (not (emptyListArg? text n)))) scope))

fn splitHits text: String def: FnDef scope: (List tr/Node) invariantArg: (fn [tr/Node] -> Bool) -> (List PerfHit)
  (map (fn [(n tr/Node)] -> PerfHit (mkHit "stringSplitInLoop" n.start def.name "the same string is split again on every iteration" "split it once before the loop and pass the pieces in"))
       (filter (fn [(n tr/Node)] -> Bool
                 (and (= (headOf text n) "stringSplit")
                      (or (match (argAt n 0) ((some a) (strLit? a)) ((none) false)) (invariantArg n))))
               scope))

fn dedupe hits: (List PerfHit) -> (List PerfHit)
  (listReverse
    (pairSecond
      (fold (fn [(acc (Pair (List String) (List PerfHit))) (h PerfHit)] -> (Pair (List String) (List PerfHit))
              (let [(k (str h.rule ":" (stringFromInt64 h.offset)))]
                (if (listContains? (pairFirst acc) k) acc (pair (cons k (pairFirst acc)) (cons h (pairSecond acc))))))
            (pair (list) (list)) hits)))

fn lamLocalNames text: String lam: Lam nodes: (List tr/Node) -> (List String)
  (listAppend (map pairFirst lam.params) (map (fn [(b Bind)] -> String b.name) (bindsOf text nodes)))

fn fnHits text: String def: FnDef -> (List PerfHit)
  (let [(nodes (listsOf def.body))
        (selfCalls (filter (fn [(n tr/Node)] -> Bool (= (headOf text n) def.name)) nodes))
        (recursive (not (listEmpty? selfCalls)))
        (binds (bindsOf text nodes))
        (lams (lambdasOf text nodes))
        (strHeads (list "str" "stringConcat"))
        (appHeads (list "listAppend"))
        (strWhy "string accumulator rebuilt on every iteration copies the whole string each time, so the loop is O(n^2)")
        (strFix "collect the pieces in a list and stringJoin once at the end")
        (appWhy "listAppend of the accumulator copies the whole list each iteration, so the loop is O(n^2)")
        (appFix "cons onto the accumulator and listReverse once at the end, or use map/fold over the input")
        (recStr (if recursive (accHits text def nodes selfCalls binds strHeads "strAccInLoop" strWhy strFix) (list)))
        (recApp (if recursive (accHits text def nodes selfCalls binds appHeads "listAppendInLoop" appWhy appFix) (list)))
        (lamStr (fold (fn [(a (List PerfHit)) (l Lam)] -> (List PerfHit) (listAppend a (if l.fold (lamAccHits text def l strHeads "strAccInLoop" strWhy strFix) (list)))) (list) lams))
        (lamApp (fold (fn [(a (List PerfHit)) (l Lam)] -> (List PerfHit) (listAppend a (if l.fold (lamAccHits text def l appHeads "listAppendInLoop" appWhy appFix) (list)))) (list) lams))
        (recList (if recursive (recursiveListHits text def nodes selfCalls) (list)))
        (lamList (fold (fn [(a (List PerfHit)) (l Lam)] -> (List PerfHit) (listAppend a (lamListHits text def l))) (list) lams))
        (reads (repeatedReadHits text def nodes))
        (recMap (if recursive (mapHits text def nodes) (list)))
        (lamMap (fold (fn [(a (List PerfHit)) (l Lam)] -> (List PerfHit) (listAppend a (mapHits text def (listsIn l.node)))) (list) lams))
        (recSplit (if recursive
                    (splitHits text def nodes (fn [(n tr/Node)] -> Bool (let [(s (argSym text n 0))] (invariant? text selfCalls (indexOf def.params s) s))))
                    (list)))
        (lamSplit (fold (fn [(a (List PerfHit)) (l Lam)] -> (List PerfHit)
                          (let [(inner (listsIn l.node))
                                (local (lamLocalNames text l inner))]
                            (listAppend a (splitHits text def inner (fn [(n tr/Node)] -> Bool (let [(s (argSym text n 0))] (and (not (stringEmpty? s)) (not (listContains? local s)))))))))
                        (list) lams))]
    (dedupe (listAppend recStr (listAppend lamStr (listAppend recApp (listAppend lamApp (listAppend recList (listAppend lamList (listAppend reads (listAppend recMap (listAppend lamMap (listAppend recSplit lamSplit))))))))))))

; (:m :ref PERF-LINT :do "a fn whose comment lines directly above it hold (:m :perf bounded :do reason) has its hits marked supp, so a bounded loop is counted but not listed")
fn markedLines ls: (List String) marker: String -> Bool
  (match (listHead ls)
    ((none) false)
    ((some l) (cond
                ((stringContains? l marker) true)
                ((stringStartsWith? l ";") (markedLines (listDrop ls 1) marker))
                (else false))))

; (:m :ref PERF-LINT :do "true when the comment lines directly above byte offset start hold the marker text: the suppression of lint --perf (:m :perf bounded) and lint --loud (:m :loud ok)")
fn markedAbove text: String start: Int64 marker: String -> Bool
  (markedLines (listDrop (listReverse (stringSplit (slice text 0 start) "\n")) 1) marker)

fn boundedAbove text: String start: Int64 -> Bool
  (markedAbove text start "(:m :perf bounded :do ")

fn hitsOfDef text: String d: FnDef -> (List PerfHit)
  (let [(hits (fnHits text d))]
    (if (boundedAbove text d.start) (map (fn [(h PerfHit)] -> PerfHit (with h :supp true)) hits) hits))

fn lintSource text: String -> (List PerfHit)
  (fold (fn [(acc (List PerfHit)) (d FnDef)] -> (List PerfHit) (listAppend acc (hitsOfDef text d))) (list) (fnDefs text))

; (:m :ref PERF-LINT :do "1-based line and column of a byte offset")
fn lineColOf text: String off: Int64 -> (Pair Int64 Int64)
  (let [(before (slice text 0 off))
        (parts (stringSplit before "\n"))
        (last (optionOr (listLast parts) ""))]
    (pair (listLength parts) (+ (stringLength last) 1)))

fn quoted s: String -> String
  (str "\"" (stringReplace (stringReplace s "\\" "\\\\") "\"" "\\\"") "\"")

fn hitRow path: String text: String h: PerfHit -> String
  (let [(lc (lineColOf text h.offset))]
    (str "(:perfLint :rule " h.rule " :at " (quoted (str path ":" (stringFromInt64 (pairFirst lc)) ":" (stringFromInt64 (pairSecond lc)))) " :fn " (quoted h.fnName) " :why " (quoted h.why) " :fix " (quoted h.fix) " :sev " (severityName (severityOf h.rule)) (if h.supp " :supp true" "") ")"))
