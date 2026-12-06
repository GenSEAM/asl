(module asl-index/row
  :x [Chunk Row rowVersion kindOfPath buildRow rowText rowParse ifaceText]
  :i [(asl-parser/ast :a ast) (asl-parser/reader :a rd) (asl-parser/asnValue :a av)])

; (:m :ref IDX-ROWS :do "one row per git blob and indexer id: what a closure walk, a suite key and a selection need from one file, parsed once by the compiler's own reader and never by a line chunker; a row is a function of (blob, indexer id), so every worktree and every agent shares it")
(schema Chunk (:f name String) (:f kind String) (:f digest String) (:f mentions (List String)))

(schema Row
  (:f blob String) (:f indexer String) (:f path String) (:f kind String) (:f module String)
  (:f imports (List String)) (:f literals (List String)) (:f exports (List String)) (:f iface String)
  (:f chunks (List Chunk)) (:f spawns (List String)) (:f scans Bool) (:f parse String))

fn rowVersion -> Int64
  1

fn kindOfPath path: String -> String
  (cond
    ((stringEndsWith? path ".asl") "asl")
    ((stringEndsWith? path ".asn") "asn")
    (else "other"))

fn uniqSorted xs: (List String) -> (List String)
  (listReverse
    (fold (fn [(acc (List String)) (x String)] -> (List String)
            (match (listHead acc)
              ((some h) (if (= h x) acc (cons x acc)))
              ((none) (cons x acc))))
          (list) (listSort xs)))

fn isStr? v: String -> Bool
  (stringStartsWith? v "\"")

fn unq v: String -> String
  (if (and (isStr? v) (>= (stringLength v) 2))
    (optionOr (stringSlice v 1 (- (stringLength v) 1)) v)
    v)

fn nodes s: rd/SExpr -> (List rd/SExpr)
  (match s
    ((rd/sexprAtom _) (list s))
    ((rd/sexprList items) (cons s (listFlatMap nodes items)))
    ((rd/sexprVect items) (cons s (listFlatMap nodes items))))

fn atomOf s: rd/SExpr -> String
  (match s ((rd/sexprAtom v) v) (_ ""))

fn callHead s: rd/SExpr -> String
  (match s
    ((rd/sexprList items) (match (listHead items) ((some h) (atomOf h)) ((none) "")))
    (_ ""))

fn numeric? v: String -> Bool
  (match (stringToInt64 v)
    ((some _) true)
    ((none) (match (stringToFloat64 v) ((some _) true) ((none) false))))

fn ident? v: String -> Bool
  (not (or (isStr? v) (or (stringStartsWith? v ":") (or (= v "->") (or (= v "!") (numeric? v))))))

fn mentionsOf form: rd/SExpr -> (List String)
  (uniqSorted (listFlatMap (fn [(n rd/SExpr)] -> (List String)
                             (match n
                               ((rd/sexprAtom v) (if (ident? v) (list v) (list)))
                               (_ (list))))
                           (nodes form)))

; (:m :ref IDX-ROWS :do "path-like is permissive on purpose: a string of 3 to 200 chars with no blank, backslash, newline, tab, bracket, brace, comma, quote, $ or ://, that has a slash, or a dot-extension that is neither leading nor last (lib.rs, Cargo.lock, httpServer.asl), or is a bare capitalised word (VERSION, Makefile); IDX-KEY resolves a literal only if that path exists in the tree, so false positives such as application/json or %s/%s drop out there and a miss here is the only costly error")
fn hasExt? s: String -> Bool
  (and (stringContains? s ".") (and (not (stringStartsWith? s ".")) (not (stringEndsWith? s "."))))

fn capitalWord? s: String -> Bool
  (listAny? (fn [(c String)] -> Bool (stringStartsWith? s c))
            (list "A" "B" "C" "D" "E" "F" "G" "H" "I" "J" "K" "L" "M" "N" "O" "P" "Q" "R" "S" "T" "U" "V" "W" "X" "Y" "Z"))

fn pathLike? s: String -> Bool
  (and (>= (stringLength s) 3)
       (and (<= (stringLength s) 200)
            (and (not (listAny? (fn [(c String)] -> Bool (stringContains? s c)) (list " " "\\" "\n" "\t" "(" ")" "{" "}" "[" "]" "," "'" "$" "\"" "://")))
                 (or (stringContains? s "/") (or (hasExt? s) (capitalWord? s))))))

fn literalsOf forms: (List rd/SExpr) -> (List String)
  (uniqSorted (listFlatMap (fn [(n rd/SExpr)] -> (List String)
                             (match n
                               ((rd/sexprAtom v) (if (and (isStr? v) (pathLike? (unq v))) (list (unq v)) (list)))
                               (_ (list))))
                           (listFlatMap nodes forms)))

fn aslHead? w: String -> Bool
  (or (= w "asl") (or (= w "./bin/asl") (or (= w "bin/asl") (stringEndsWith? w "/asl"))))

fn verbAfter rest: (List rd/SExpr) -> (List String)
  (match (listHead rest)
    ((none) (list))
    ((some e)
     (match e
       ((rd/sexprAtom v)
        (if (isStr? v)
          (if (stringStartsWith? (unq v) "-") (verbAfter (optionOr (listTail rest) (list))) (list (unq v)))
          (list ":dynamic")))
       (_ (list ":dynamic")))))

fn argvVerbs items: (List rd/SExpr) -> (List String)
  (match (listHead items)
    ((some h) (if (and (isStr? (atomOf h)) (aslHead? (unq (atomOf h)))) (verbAfter (optionOr (listTail items) (list))) (list)))
    ((none) (list)))

fn verbToken t: String -> (List String)
  (cond
    ((stringStartsWith? t "'(") (let [(k (optionOr (stringSlice t 2 (stringLength t)) ""))] (if (stringStartsWith? k ":") (list k) (list))))
    ((or (stringEmpty? t) (or (stringStartsWith? t "-") (listAny? (fn [(c String)] -> Bool (stringContains? t c)) (list "/" "=" "\"" "." "$" "'" "(")))) (list))
    (else (list t)))

fn tokVerb toks: (List String) -> (List String)
  (match (listHead toks)
    ((none) (list))
    ((some t)
     (if (aslHead? t)
       (match (listGet toks 1) ((some nv) (verbToken nv)) ((none) (list)))
       (tokVerb (optionOr (listTail toks) (list))))))

; (:m :ref IDX-ROWS :do "a spawned verb is the word after asl in an argv list literal or in a command string; a computed verb reads :dynamic, so a suite that spawns a verb it cannot name is keyed by the whole CLI")
fn spawnsOfNode n: rd/SExpr -> (List String)
  (match n
    ((rd/sexprList items) (if (= (callHead n) "list") (argvVerbs (optionOr (listTail items) (list))) (list)))
    ((rd/sexprAtom v) (if (isStr? v) (tokVerb (stringSplit (unq v) " ")) (list)))
    (_ (list)))

fn scanHead? h: String -> Bool
  (or (= h "dirList") (or (= h "walkDir") (or (= h "gitRun") (= h "shellOut"))))

fn scansNode? n: rd/SExpr -> Bool
  (match n
    ((rd/sexprList _) (scanHead? (callHead n)))
    ((rd/sexprAtom v) (and (isStr? v) (stringContains? v "ls-files")))
    (_ false))

fn digestOf parts: (List String) -> String
  (bytesSha256 (stringToBytes (stringJoin parts "\n")))

fn declName items: (List rd/SExpr) -> String
  (match (listHead items)
    ((none) "")
    ((some h)
     (let [(w (atomOf h))]
       (if (or (= w "!") (or (= w "tailrec") (= w ":tailrec"))) (declName (optionOr (listTail items) (list))) w))))

fn chunkKindOf h: String -> String
  (cond
    ((or (= h "defun") (or (= h "df") (= h "fn"))) "fn")
    ((or (= h "defschema") (or (= h "dfs") (= h "schema"))) "schema")
    ((or (= h "defenum") (or (= h "dfe") (= h "enum"))) "enum")
    ((= h "module") "header")
    (else "other"))

(schema ChunkAcc (:f prevEnd Int64) (:f out (List Chunk)))

fn commentLines gap: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringStartsWith? l ";")) (map stringTrim (stringLines gap)))

fn chunkOf comments: (List String) form: rd/SExpr idx: Int64 -> Chunk
  (let [(items (rd/sexprToList form))
        (kind (chunkKindOf (callHead form)))
        (name (if (or (= kind "fn") (or (= kind "schema") (= kind "enum")))
                (declName (optionOr (listTail items) (list)))
                (if (= kind "header") "module" (str (callHead form) "#" (stringFromInt64 idx)))))]
    (Chunk :name name :kind kind
           :digest (digestOf (listAppend comments (list (rd/renderSexpr form))))
           :mentions (mentionsOf form)))

; (:m :ref IDX-ROWS :do "the only comment the language allows is a whole line of the form ; (:m ...); the lines between the previous form and this one belong to this chunk and are part of its digest, so editing a (:m) re-keys what reaches the function; the gap is cut at the reader's form offsets, so a ; line inside a string is part of the form and never a comment")
fn chunksOf src: String kids: (List ast/KidForm) -> (List Chunk)
  (let [(acc (fold (fn [(a ChunkAcc) (k ast/KidForm)] -> ChunkAcc
                     (ChunkAcc :prevEnd k.endOffset
                               :out (cons (chunkOf (commentLines (optionOr (stringSlice src a.prevEnd k.startOffset) "")) k.pf.expr (listLength a.out)) a.out)))
                   (ChunkAcc :prevEnd 0 :out (list)) kids))
        (tail (commentLines (optionOr (stringSlice src acc.prevEnd (stringLength src)) "")))
        (out (if (listEmpty? tail)
               acc.out
               (cons (Chunk :name "comments#end" :kind "comments" :digest (digestOf tail) :mentions (list)) acc.out)))]
    (listReverse out))

fn paramText p: ast/Param -> String
  (str p.name ": " p.type)

; (:m :ref IDX-ROWS :do "the one canonical interface text, shared with nativeTest interfaceDigest: exported fn signatures, schemas and enums, sorted; values maps an exported zero-parameter pure fn to the digest of its value (its body and the private chunks it reaches), and a fn absent from values adds nothing, so nativeTest passes an empty map and keeps its bytes")
fn dataFn? d: ast/DefunNode -> Bool
  (and (listEmpty? d.params) (and (not d.effect) (and (!= d.name "main") (!= d.name "runTests"))))

fn bodyDigest d: ast/DefunNode -> String
  (digestOf (map rd/renderSexpr d.body))

fn valueSuffix values: (Map String String) name: String -> String
  (match (mapGet values name) ((some v) (str " = " v)) ((none) ""))

fn ifaceItem exports: (List String) values: (Map String String) t: ast/TopForm -> (List String)
  (match t
    ((ast/topDefun d)
     (if (listContains? exports d.name)
       (list (str "fn " d.name (if d.effect " !" "") " [" (stringJoin (map paramText d.params) " ") "] -> " d.retType (valueSuffix values d.name)))
       (list)))
    ((ast/topSchema s)
     (if (listContains? exports s.name)
       (list (str "schema " s.name " " (stringJoin (map (fn [(f ast/AstField)] -> String (str "(:f " f.name " " f.type ")")) s.fields) " ")))
       (list)))
    ((ast/topEnum e)
     (if (listContains? exports e.name)
       (list (str "enum " e.name " " (stringJoin (map (fn [(c ast/EnumCase)] -> String (str "(" c.name " " (stringJoin (map paramText c.fields) " ") ")")) e.cases) " ")))
       (list)))
    (_ (list)))

fn moduleOf forms: (List ast/TopForm) -> (Option ast/ModuleNode)
  (fold (fn [(acc (Option ast/ModuleNode)) (t ast/TopForm)] -> (Option ast/ModuleNode)
          (match acc ((some _) acc) ((none) (match t ((ast/topModule m) (some m)) (_ (none))))))
        (none) forms)

fn ifaceText forms: (List ast/TopForm) values: (Map String String) -> String
  (let [(m (moduleOf forms))
        (modName (match m ((some x) x.path) ((none) "")))
        (exports (match m ((some x) x.exported) ((none) (list))))
        (items (listSort (listFlatMap (fn [(t ast/TopForm)] -> (List String) (ifaceItem exports values t)) forms)))]
    (str "(interface " modName "\n  " (stringJoin items "\n  ") "\n)"))

; (:m :ref IDX-ROWS :do "names of the private chunks (fn, schema, enum) reached from todo through in-module mentions, transitively; an exported name stops the walk, since its own interface is already in the digest")
fn reachPrivate chunks: (List Chunk) exports: (List String) seen: (List String) todo: (List String) -> (List String)
  (match (listHead todo)
    ((none) seen)
    ((some n)
     (let [(rest (optionOr (listTail todo) (list)))]
       (if (or (listContains? seen n) (listContains? exports n))
         (reachPrivate chunks exports seen rest)
         (match (listFind (fn [(c Chunk)] -> Bool (and (= c.name n) (or (= c.kind "fn") (or (= c.kind "schema") (= c.kind "enum"))))) chunks)
           ((none) (reachPrivate chunks exports seen rest))
           ((some c) (reachPrivate chunks exports (cons n seen) (listAppend rest c.mentions))))))))

fn chunkNamed chunks: (List Chunk) name: String -> (Option Chunk)
  (listFind (fn [(c Chunk)] -> Bool (and (= c.name name) (= c.kind "fn"))) chunks)

; (:m :ref IDX-ROWS :do "a data fn is a value contract: its interface carries its body digest and the chunk digests of every private fn, schema or enum its body reaches, so a change of a private helper's value re-keys what imports the value")
fn valueDigest d: ast/DefunNode exports: (List String) chunks: (List Chunk) -> String
  (let [(own (match (chunkNamed chunks d.name) ((some c) c.mentions) ((none) (list))))
        (reached (listSort (reachPrivate chunks exports (list) own)))
        (digests (map (fn [(n String)] -> String (match (listFind (fn [(c Chunk)] -> Bool (= c.name n)) chunks) ((some c) (str n ":" c.digest)) ((none) n))) reached))]
    (digestOf (cons (bodyDigest d) digests)))

fn valuesOf forms: (List ast/TopForm) chunks: (List Chunk) -> (Map String String)
  (let [(exports (match (moduleOf forms) ((some x) x.exported) ((none) (list))))]
    (fold (fn [(acc (Map String String)) (t ast/TopForm)] -> (Map String String)
            (match t
              ((ast/topDefun d) (if (and (listContains? exports d.name) (dataFn? d)) (mapSet acc d.name (valueDigest d exports chunks)) acc))
              (_ acc)))
          (mapEmpty) forms))

fn ifaceOf forms: (List ast/TopForm) chunks: (List Chunk) -> String
  (bytesSha256 (stringToBytes (ifaceText forms (valuesOf forms chunks))))

fn wholeFile indexer: String blob: String path: String kind: String src: String parse: String iface: String -> Row
  (Row :blob blob :indexer indexer :path path :kind kind :module "" :imports (list) :literals (list) :exports (list)
       :iface iface
       :chunks (list (Chunk :name "" :kind "file" :digest (bytesSha256 (stringToBytes src)) :mentions (list)))
       :spawns (list) :scans false :parse parse)

fn parsedRow indexer: String blob: String path: String src: String forms: (List ast/TopForm) kids: (List ast/KidForm) -> Row
  (let [(m (moduleOf forms))
        (decls (filter (fn [(k rd/SExpr)] -> Bool (!= (callHead k) "module")) (map (fn [(k ast/KidForm)] -> rd/SExpr k.pf.expr) kids)))
        (all (listFlatMap nodes decls))
        (chunks (chunksOf src kids))]
    (Row :blob blob :indexer indexer :path path :kind "asl"
         :module (match m ((some x) x.path) ((none) ""))
         :imports (uniqSorted (match m ((some x) (map (fn [(p (Pair String String))] -> String (pairFirst p)) x.imports)) ((none) (list))))
         :literals (literalsOf decls)
         :exports (uniqSorted (match m ((some x) x.exported) ((none) (list))))
         :iface (ifaceOf forms chunks)
         :chunks chunks
         :spawns (uniqSorted (listFlatMap spawnsOfNode all))
         :scans (listAny? scansNode? all)
         :parse "ok"))

fn oneLine s: String -> String
  (stringReplace (stringReplace (stringReplace s "\n" " ") "\r" " ") "\t" " ")

; (:m :ref IDX-ROWS :do "an .asl blob that does not parse fails closed to file grain: its interface is its blob and it is one whole-file chunk, so any edit re-keys everything that reaches it")
fn buildRow indexer: String blob: String path: String src: String -> Row
  (let [(kind (kindOfPath path))
        (shebanged (ast/shebangless src))]
    (if (!= kind "asl")
      (wholeFile indexer blob path kind src "ok" (bytesSha256 (stringToBytes src)))
      (match (ast/parse src)
        ((err e) (wholeFile indexer blob path kind src (oneLine (str "err " e.line ":" e.col " " e.msg)) blob))
        ((ok forms)
         (match (ast/kidFormsFor shebanged)
           ((err e) (wholeFile indexer blob path kind src (oneLine (str "err " e.line ":" e.col " " e.msg)) blob))
           ((ok kids) (parsedRow indexer blob path shebanged forms kids)))))))

fn q s: String -> String
  (str "\"" (stringReplace (stringReplace (oneLine s) "\\" "\\\\") "\"" "\\\"") "\"")

fn qs xs: (List String) -> String
  (str "(" (stringJoin (map q xs) " ") ")")

fn chunkText c: Chunk -> String
  (str "(:c " (q c.name) " " (q c.kind) " " (q c.digest) " " (qs c.mentions) ")")

fn bodyText r: Row -> String
  (str "(row :v " (stringFromInt64 (rowVersion)) " :blob " (q r.blob) " :indexer " (q r.indexer) " :path " (q r.path) " :kind " (q r.kind)
       " :module " (q r.module) " :imports " (qs r.imports) " :literals " (qs r.literals) " :exports " (qs r.exports)
       " :iface " (q r.iface) " :chunks (" (stringJoin (map chunkText r.chunks) " ") ") :spawns " (qs r.spawns)
       " :scans " (if r.scans "true" "false") " :parse " (q r.parse) ")")

; (:m :ref IDX-ROWS :do "a row file is its body line and a (:sum) line over that body, so a truncated or hand-edited row is detected on read instead of read as another row")
fn rowText r: Row -> String
  (let [(body (bodyText r))]
    (str body "\n(:sum " (q (bytesSha256 (stringToBytes body))) ")\n"))

fn textOf v: (Option av/AsnValue) -> (Option String)
  (match v ((some x) (av/asnText x)) ((none) (none)))

fn listOfKey row: av/AsnValue key: String -> (Option (List av/AsnValue))
  (match (av/asnGet row key)
    ((some (av/asnList items)) (some items))
    (_ (none)))

fn strItems items: (List av/AsnValue) -> (Option (List String))
  (fold (fn [(acc (Option (List String))) (x av/AsnValue)] -> (Option (List String))
          (match acc
            ((none) (none))
            ((some xs) (match (av/asnText x) ((some t) (some (listAppend xs (list t)))) ((none) (none))))))
        (some (list)) items)

fn strListOf row: av/AsnValue key: String -> (Option (List String))
  (match (listOfKey row key) ((some items) (strItems items)) ((none) (none)))

fn chunkFrom v: av/AsnValue -> (Option Chunk)
  (match v
    ((av/asnList items)
     (match (strItems (optionOr (listSlice items 1 4) (list)))
       ((some three)
        (match (listGet items 4)
          ((some (av/asnList ms))
           (match (strItems ms)
             ((some mentions)
              (if (= (listLength three) 3)
                (some (Chunk :name (optionOr (listGet three 0) "") :kind (optionOr (listGet three 1) "") :digest (optionOr (listGet three 2) "") :mentions mentions))
                (none)))
             ((none) (none))))
          (_ (none))))
       ((none) (none))))
    (_ (none)))

fn chunksFrom row: av/AsnValue -> (Option (List Chunk))
  (match (listOfKey row "chunks")
    ((none) (none))
    ((some items)
     (fold (fn [(acc (Option (List Chunk))) (x av/AsnValue)] -> (Option (List Chunk))
             (match acc
               ((none) (none))
               ((some cs) (match (chunkFrom x) ((some c) (some (listAppend cs (list c)))) ((none) (none))))))
           (some (list)) items)))

fn scansOf row: av/AsnValue -> (Option Bool)
  (match (av/asnGet row "scans")
    ((some (av/asnSym s)) (if (= s "true") (some true) (if (= s "false") (some false) (none))))
    (_ (none)))

fn problemsOf row: av/AsnValue -> (List String)
  (listAppend
    (listAppend
      (filter (fn [(k String)] -> Bool (not (stringEmpty? k)))
              (map (fn [(k String)] -> String (match (textOf (av/asnGet row k)) ((some _) "") ((none) (str ":" k " is not text")))) (list "blob" "indexer" "path" "kind" "module" "iface" "parse")))
      (filter (fn [(k String)] -> Bool (not (stringEmpty? k)))
              (map (fn [(k String)] -> String (match (strListOf row k) ((some _) "") ((none) (str ":" k " is not a text list")))) (list "imports" "literals" "exports" "spawns"))))
    (listAppend
      (match (chunksFrom row) ((some _) (list)) ((none) (list ":chunks is malformed")))
      (match (scansOf row) ((some _) (list)) ((none) (list ":scans is not true or false")))))

fn t row: av/AsnValue key: String -> String
  (optionOr (textOf (av/asnGet row key)) "")

fn l row: av/AsnValue key: String -> (List String)
  (optionOr (strListOf row key) (list))

fn rowFrom row: av/AsnValue -> (Result Row String)
  (let [(bad (problemsOf row))]
    (if (not (listEmpty? bad))
      (err (stringJoin bad "; "))
      (ok (Row :blob (t row "blob") :indexer (t row "indexer") :path (t row "path") :kind (t row "kind") :module (t row "module")
               :imports (l row "imports") :literals (l row "literals") :exports (l row "exports") :iface (t row "iface")
               :chunks (optionOr (chunksFrom row) (list)) :spawns (l row "spawns")
               :scans (optionOr (scansOf row) false) :parse (t row "parse")))))

fn sumOf line: String -> (Result String String)
  (match (av/asnParse line)
    ((err e) (err (str "sum line: " e)))
    ((ok vs)
     (match (listHead vs)
       ((some (av/asnList items))
        (match (listGet items 1)
          ((some (av/asnStr h)) (ok h))
          (_ (err "sum line shape"))))
       (_ (err "sum line shape")))))

; (:m :ref IDX-ROWS :do "reading a row verifies its sum and its shape and answers an err that says why; the caller names the blob, so a corrupt row is a loud failure and never a miss")
fn rowParse text: String -> (Result Row String)
  (let [(lines (filter (fn [(x String)] -> Bool (not (stringEmpty? x))) (stringLines text)))]
    (match (listGet lines 0)
      ((none) (err "empty row file"))
      ((some body)
       (match (listGet lines 1)
         ((none) (err "no sum line"))
         ((some sumLine)
          (if (> (listLength lines) 2)
            (err "trailing lines")
            (match (sumOf sumLine)
              ((err e) (err e))
              ((ok want)
               (if (!= want (bytesSha256 (stringToBytes body)))
                 (err "sum mismatch")
                 (match (av/asnParse body)
                   ((err e) (err (str "body: " e)))
                   ((ok vs)
                    (match (listHead vs)
                      ((some v)
                       (match (av/asnGet v "v")
                         ((some (av/asnNum n)) (if (= n (rowVersion)) (rowFrom v) (err (str "row version " (stringFromInt64 n)))))
                         (_ (err "no :v"))))
                      ((none) (err "empty body"))))))))))))))
