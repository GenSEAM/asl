(module asl-gates/metaAudit
  :x [MetaSpec Violation FileScan Ctx Audit parseForms loadSpec loadCtx! loadCtxMem! loadCtxStore! storeLedgerFiles! precheckStore! withoutKind fileLang scanText! scanFile! auditPaths! auditPathsAt! tally receipt baselineText parseBaseline parseViolationBaseline applyViolationBaseline precheck! refNoRow! repairBlankAfterMeta repairPaths! seedViolationBaseline syncViolationBaseline violationCounts seedCaseReceipts main]
  :i [(asl-parser/reader :a rd) (asl-parser/lexer :a lx) (asl-parser/ast :a ast)])

(schema MetaSpec
  (:f keys (List String))
  (:f tags (List String))
  (:f effects (List String))
  (:f whyWords Int64)
  (:f pragmas (List String)))

(schema Ctx
  (:f root String)
  (:f spec MetaSpec)
  (:f rules String)
  (:f principles String)
  (:f decisions String)
  (:f decisionFiles (List String))
  (:f tests (List String))
  (:f tracked (List String))
  (:f rowIds (Map String Bool) :default (mapEmpty)))

(schema Violation
  (:f file String)
  (:f line Int64)
  (:f kind String)
  (:f ev String))

(schema Pending
  (:f line Int64)
  (:f gate String))

(schema Scan
  (:f plain Int64)
  (:f metas Int64)
  (:f violations (List Violation))
  (:f pending (Option Pending))
  (:f quote String)
  (:f docstring Bool))

(schema FileScan
  (:f path String)
  (:f plain Int64)
  (:f metas Int64)
  (:f violations (List Violation)))

(schema Audit
  (:f files (List FileScan))
  (:f violations (List Violation))
  (:f plain Int64)
  (:f baselinePlain Int64)
  (:f lowerable Int64))

fn esc text: String -> String
  (stringReplace (stringReplace (stringReplace text "\\" "\\\\") "\"" "\\\"") "\n" "\\n")

fn tailOf xs: (List String) -> (List String)
  (optionOr (listTail xs) (list))

fn parseForms src: String -> (Result (List rd/SExpr) String)
  (match (ast/readForms (lx/tokenize src))
    ((err e) (err e.msg))
    ((ok pfs) (ok (map (fn [(pf ast/PosForm)] -> rd/SExpr pf.expr) pfs))))

fn atomText s: rd/SExpr -> String
  (match s ((rd/sexprAtom v) v) (_ ""))

fn itemsOf s: rd/SExpr -> (List rd/SExpr)
  (match s ((rd/sexprList xs) xs) ((rd/sexprVect xs) xs) (_ (list)))

fn isSeq s: rd/SExpr -> Bool
  (match s ((rd/sexprAtom _) false) (_ true))

fn unquote v: String -> String
  (if (and (stringStartsWith? v "\"") (and (stringEndsWith? v "\"") (>= (stringLength v) 2)))
    (optionOr (stringSlice v 1 (- (stringLength v) 1)) v)
    v)

fn stripColon v: String -> String
  (if (stringStartsWith? v ":") (optionOr (stringSlice v 1 (stringLength v)) v) v)

fn kvGet items: (List rd/SExpr) key: String -> (Option rd/SExpr)
  (match (listHead items)
    ((none) (none))
    ((some it)
      (let [(rest (optionOr (listTail items) (list)))]
        (if (= (atomText it) key)
          (listHead rest)
          (kvGet rest key)))))

fn atomsOf s: rd/SExpr -> (List String)
  (map (fn [(x rd/SExpr)] -> String (stripColon (unquote (atomText x)))) (itemsOf s))

fn keyIds forms: (List rd/SExpr) -> (List String)
  (map (fn [(k rd/SExpr)] -> String (stripColon (atomText (optionOr (listGet (itemsOf k) 1) (rd/makeAtom ""))))) forms)

fn loadSpec text: String -> (Result MetaSpec String)
  (match (parseForms text)
    ((err e) (err (str "meta.asn does not read: " e)))
    ((ok forms)
      (match (listHead forms)
        ((none) (err "meta.asn is empty"))
        ((some top)
          (let [(items (itemsOf top))]
            (if (!= (atomText (optionOr (listHead items) (rd/makeAtom ""))) ":meta")
              (err "meta.asn is not a (:meta ...) form")
              (let [(keys (keyIds (itemsOf (optionOr (kvGet items ":keys") (rd/makeList (list))))))
                    (tags (atomsOf (optionOr (kvGet items ":tags") (rd/makeList (list)))))
                    (effects (atomsOf (optionOr (kvGet items ":effects") (rd/makeList (list)))))
                    (why (optionOr (stringToInt64 (atomText (optionOr (kvGet items ":whyWords") (rd/makeAtom "")))) 0))
                    (pragmas (atomsOf (optionOr (kvGet items ":pragmas") (rd/makeList (list)))))]
                (cond
                  ((listEmpty? keys) (err "meta.asn has no :keys"))
                  ((listEmpty? tags) (err "meta.asn has no :tags"))
                  ((listEmpty? effects) (err "meta.asn has no :effects"))
                  ((<= why 0) (err "meta.asn has no positive :whyWords"))
                  (else (ok (MetaSpec :keys keys :tags tags :effects effects :whyWords why :pragmas pragmas)))))))))))

fn readOr! path: String fallback: String -> String
  (match (fileReadString path) ((ok s) s) ((err _) fallback))

fn joinPath dir: String name: String -> String
  (if (or (stringEmpty? dir) (= dir ".")) name (str dir "/" name))

fn walkEntries! dir: String names: (List String) depth: Int64 acc: (List String) -> (List String)
  (match (listHead names)
    ((none) acc)
    ((some n) (walkEntries! dir (tailOf names) depth (walkEntry! (joinPath dir n) n depth acc))))

fn walkEntry! path: String name: String depth: Int64 acc: (List String) -> (List String)
  (if (or (stringStartsWith? name ".") (= name "node_modules"))
    acc
    (match (fileStat path)
      ((err _) acc)
      ((ok st)
        (cond
          (st.isDir (walkDir! path (+ depth 1) acc))
          (st.isFile (cons path acc))
          (else acc)))))

fn walkDir! dir: String depth: Int64 acc: (List String) -> (List String)
  (if (>= depth 32)
    acc
    (match (dirList dir) ((err _) acc) ((ok names) (walkEntries! dir names depth acc))))

fn packageTests! root: String -> (List String)
  (let [(pkgDir (joinPath root "asl/packages"))]
    (match (dirList pkgDir)
      ((err _) (list))
      ((ok names) (fold (fn [(acc (List String)) (n String)] -> (List String) (walkDir! (str pkgDir "/" n "/tests") 0 acc)) (list) names))))

fn listLines text: String -> (List String)
  (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (map (fn [(l String)] -> String (stringTrim l)) (splitLines (stringToBytes text) text)))

fn idTokenOf part: String -> String
  (let [(a (optionOr (listHead (stringSplit part "\n")) "")) (b (optionOr (listHead (stringSplit a ")")) "")) (c (optionOr (listHead (stringSplit b " ")) ""))]
    (stringReplace c "\"" ""))

fn ledgerIds text: String -> (List String)
  (filter (fn [(t String)] -> Bool (not (stringEmpty? t))) (map idTokenOf (optionOr (listTail (stringSplit text ":id ")) (list))))

fn memLedger? p: String -> Bool
  (and (stringStartsWith? p ".asl/mem/") (stringEndsWith? p ".asn"))

fn rowIdMapOf! root: String files: (List String) -> (Map String Bool)
  (fold (fn [(acc (Map String Bool)) (p String)] -> (Map String Bool)
          (if (memLedger? p)
            (fold (fn [(m (Map String Bool)) (id String)] -> (Map String Bool) (mapSet m id true)) acc (ledgerIds (readOr! (joinPath root p) "")))
            acc))
        (mapEmpty) files)

fn loadCtx! root: String spec: MetaSpec tracked: (List String) -> Ctx
  (loadCtxMem! root spec tracked tracked)

fn withoutKind a: Audit kind: String -> Audit
  (Audit :files a.files :violations (filter (fn [(v Violation)] -> Bool (not (= v.kind kind))) a.violations) :plain a.plain :baselinePlain a.baselinePlain :lowerable a.lowerable)

fn storeLedgerFiles! storeDir: String -> (List String)
  (filter (fn [(p String)] -> Bool (stringEndsWith? p ".asn")) (walkDir! storeDir 0 (list)))

fn storeIdMap! files: (List String) base: (Map String Bool) -> (Map String Bool)
  (fold (fn [(acc (Map String Bool)) (p String)] -> (Map String Bool)
          (fold (fn [(m (Map String Bool)) (id String)] -> (Map String Bool) (mapSet m id true)) acc (ledgerIds (readOr! p ""))))
        base files)

fn loadCtxMem! root: String spec: MetaSpec tracked: (List String) memFiles: (List String) -> Ctx
  (loadCtxStore! root spec tracked memFiles (list))

fn loadCtxStore! root: String spec: MetaSpec tracked: (List String) memFiles: (List String) storeFiles: (List String) -> Ctx
  (Ctx :root root :spec spec
       :rules (str (readOr! (joinPath root "asl/grammar/rules.asn") "")
                  "\n"
                  (readOr! (joinPath root ".asl/rules.asn") ""))
       :principles (readOr! (joinPath root ".asl/mem/principles.asn") "")
       :decisions (readOr! (joinPath root ".asl/mem/decisions/decisions.asn") "")
       :decisionFiles (match (dirList (joinPath root ".asl/mem/decisions")) ((ok ns) ns) ((err _) (list)))
       :tests (walkDir! (joinPath root "tests") 0 (packageTests! root))
       :tracked tracked
       :rowIds (storeIdMap! storeFiles (rowIdMapOf! root memFiles)))

fn isDigitCode c: Int64 -> Bool
  (and (>= c 48) (<= c 57))

fn allDigitsFrom bs: Bytes i: Int64 n: Int64 -> Bool
  (if (>= i n) true (if (isDigitCode (bytesGet bs i)) (allDigitsFrom bs (+ i 1) n) false))

fn isDecisionId v: String -> Bool
  (let [(bs (stringToBytes v))]
    (and (>= (bytesLength bs) 2) (and (= (bytesGet bs 0) 68) (allDigitsFrom bs 1 (bytesLength bs)))))

fn decisionFileMatches id: String name: String -> Bool
  (and (stringStartsWith? name id)
       (and (stringEndsWith? name ".asn")
            (let [(bs (stringToBytes name)) (k (stringLength id))]
              (not (isDigitCode (bytesGet bs k))))))

fn refResolves! ctx: Ctx v: String -> Bool
  (cond
    ((isDecisionId v)
      (or (listAny? (fn [(n String)] -> Bool (decisionFileMatches v n)) ctx.decisionFiles)
          (stringContains? ctx.decisions (str ":id \"" v "\""))))
    ((stringEndsWith? v ".asn")
      (if (listEmpty? ctx.tracked)
        (fileExists? (joinPath ctx.root v))
        (listContains? ctx.tracked v)))
    (else (or (stringContains? ctx.rules (str "(:rule :id " v " ")) (mapHas? ctx.rowIds v))))

fn lastSegment path: String -> String
  (optionOr (listLast (stringSplit path "/")) path)

fn baseName path: String -> String
  (let [(last (lastSegment path))
        (dot (optionOr (stringIndexOf last ".") -1))]
    (if (> dot 0) (optionOr (stringSlice last 0 dot) last) last))

fn gateFiles ctx: Ctx gate: String -> (List String)
  (filter (fn [(p String)] -> Bool (= (baseName p) gate)) ctx.tests)

fn countWords text: String -> Int64
  (listLength (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit (stringReplace (stringReplace text "\t" " ") "\n" " ") " ")))

fn violation path: String line: Int64 kind: String ev: String -> Violation
  (Violation :file path :line line :kind kind :ev ev)

fn isAtomOrDotChain? e: rd/SExpr -> Bool
  (match e ((rd/sexprAtom _) true) (_ (isDotChain? e)))

fn isDotChain? e: rd/SExpr -> Bool
  (match e
    ((rd/sexprList items)
      (and (= (listLength items) 2)
           (match (optionOr (listHead items) (rd/makeAtom ""))
             ((rd/sexprAtom h) (and (stringStartsWith? h ".-") (isAtomOrDotChain? (optionOr (listGet items 1) (rd/makeAtom "")))))
             (_ false))))
    (_ false))

fn checkValue! ctx: Ctx path: String line: Int64 key: String val: rd/SExpr -> (List Violation)
  (let [(spec ctx.spec) (text (atomText val))]
    (cond
      ((= key "ref")
        (let [(refText (if (isSeq val) (rd/renderSexpr val) text))]
          (cond
            ((and (isSeq val) (not (isDotChain? val))) (list (violation path line "refNotAtom" refText)))
            ((refResolves! ctx refText) (list))
            (else (list (violation path line "refUnresolved" refText))))))
      ((= key "gate")
        (if (or (isSeq val) (stringStartsWith? text "\""))
          (list (violation path line "gateNotAtom" (rd/renderSexpr val)))
          (list)))
      ((= key "tags")
        (if (not (isSeq val))
          (list (violation path line "tagsNotList" text))
          (let [(words (map (fn [(x rd/SExpr)] -> String (atomText x)) (itemsOf val)))]
            (if (listEmpty? words)
              (list (violation path line "tagsEmpty" "()"))
              (map (fn [(w String)] -> Violation (violation path line "tagUnknown" w))
                   (filter (fn [(w String)] -> Bool (not (listContains? spec.tags w))) words))))))
      ((= key "effect")
        (if (and (not (isSeq val)) (listContains? spec.effects text))
          (list)
          (list (violation path line "effectUnknown" (rd/renderSexpr val)))))
      ((= key "adopted")
        (if (and (not (isSeq val)) (stringContains? ctx.principles (str ":id \"" text "\"")))
          (list)
          (list (violation path line "adoptedUnknown" (rd/renderSexpr val)))))
      ((= key "why")
        (cond
          ((or (isSeq val) (not (stringStartsWith? text "\""))) (list (violation path line "whyNotString" (rd/renderSexpr val))))
          ((= (countWords (unquote text)) 0) (list (violation path line "whyEmpty" text)))
          ((> (countWords (unquote text)) spec.whyWords) (list (violation path line "whyTooLong" text)))
          (else (list))))
      ((or (= key "do") (= key "note"))
        (cond
          ((or (isSeq val) (not (stringStartsWith? text "\""))) (list (violation path line "doNotString" (rd/renderSexpr val))))
          ((= (countWords (unquote text)) 0) (list (violation path line "doEmpty" text)))
          (else (list))))
      (else (list (violation path line "keyUnchecked" key)))))

fn checkPairs! ctx: Ctx path: String line: Int64 items: (List rd/SExpr) seen: (List String) acc: (List Violation) gate: String -> (Pair (List Violation) String)
  (match (listHead items)
    ((none) (pair acc gate))
    ((some k)
      (let [(rest (optionOr (listTail items) (list)))
            (kt (atomText k))
            (key (stripColon kt))]
        (cond
          ((not (stringStartsWith? kt ":"))
            (pair (cons (violation path line "keyExpected" (rd/renderSexpr k)) acc) gate))
          ((not (listContains? ctx.spec.keys key))
            (checkPairs! ctx path line (optionOr (listTail rest) (list)) seen (cons (violation path line "keyUnknown" kt) acc) gate))
          ((listContains? seen key)
            (checkPairs! ctx path line (optionOr (listTail rest) (list)) seen (cons (violation path line "keyRepeated" kt) acc) gate))
          (else
            (match (listHead rest)
              ((none) (pair (cons (violation path line "valueMissing" kt) acc) gate))
              ((some v)
                (checkPairs! ctx path line (optionOr (listTail rest) (list)) (cons key seen)
                  (listAppend (listReverse (checkValue! ctx path line key v)) acc)
                  (if (= key "gate") (atomText v) gate)))))))))

fn checkMeta! ctx: Ctx path: String line: Int64 body: String -> (Pair (List Violation) String)
  (match (parseForms body)
    ((err e) (pair (list (violation path line "formUnreadable" body)) ""))
    ((ok forms)
      (if (!= (listLength forms) 1)
        (pair (list (violation path line "formNotOne" body)) "")
        (let [(items (itemsOf (optionOr (listHead forms) (rd/makeAtom ""))))]
          (cond
            ((!= (atomText (optionOr (listHead items) (rd/makeAtom ""))) ":m")
              (pair (list (violation path line "formNotMeta" body)) ""))
            ((= (listLength items) 1)
              (pair (list (violation path line "formEmpty" body)) ""))
            (else
              (let [(r (checkPairs! ctx path line (tailOf2 items) (list) (list) ""))]
                (pair (listReverse (pairFirst r)) (pairSecond r)))))))))

fn tailOf2 xs: (List rd/SExpr) -> (List rd/SExpr)
  (optionOr (listTail xs) (list))

fn isIdentCode c: Int64 -> Bool
  (or (isDigitCode c) (or (and (>= c 65) (<= c 90)) (or (and (>= c 97) (<= c 122)) (or (= c 95) (or (= c 45) (or (= c 63) (= c 33)))))))

fn identEnd bs: Bytes i: Int64 n: Int64 -> Int64
  (if (and (< i n) (isIdentCode (bytesGet bs i))) (identEnd bs (+ i 1) n) i)

fn leadingIdent text: String -> String
  (let [(bs (stringToBytes text)) (e (identEnd bs 0 (bytesLength bs)))]
    (optionOr (stringSlice text 0 e) ""))

fn afterPrefix text: String prefix: String -> String
  (stringTrim (optionOr (stringSlice text (stringLength prefix) (stringLength text)) ""))

fn firstPrefix text: String prefixes: (List String) -> (Option String)
  (match (listHead prefixes)
    ((none) (none))
    ((some p) (if (stringStartsWith? text p) (some p) (firstPrefix text (tailOf prefixes)))))

fn assignedName text: String -> String
  (let [(name (leadingIdent text))
        (rest (stringTrim (optionOr (stringSlice text (stringLength name) (stringLength text)) "")))]
    (cond
      ((stringEmpty? name) "")
      ((and (stringStartsWith? rest "=") (not (stringStartsWith? rest "=="))) name)
      ((stringStartsWith? rest ":") name)
      (else "")))

fn definedSymbol lang: String text: String -> String
  (cond
    ((= lang "python")
      (match (firstPrefix text (list "async def " "def " "class "))
        ((some p) (leadingIdent (afterPrefix text p)))
        ((none) (assignedName text))))
    ((= lang "shell")
      (let [(t (match (firstPrefix text (list "function " "readonly " "export " "local " "declare "))
                 ((some p) (afterPrefix text p))
                 ((none) text)))
            (name (leadingIdent t))
            (rest (optionOr (stringSlice t (stringLength name) (stringLength t)) ""))]
        (cond
          ((stringEmpty? name) "")
          ((stringStartsWith? text "function ") name)
          ((stringStartsWith? rest "=") name)
          ((stringStartsWith? (stringTrim rest) "()") name)
          (else ""))))
    ((= lang "asl")
      (match (firstPrefix text (list "fn ! " "fn " "(fn " "(schema " "(enum " "(module " "(def " "schema " "enum " "(:f " "(:c "))
        ((some p) (leadingIdent (afterPrefix text p)))
        ((none) "")))
    (else ""))

fn fileLang path: String firstLine: String -> String
  (cond
    ((stringEndsWith? path ".py") "python")
    ((or (stringEndsWith? path ".sh") (stringEndsWith? path ".bash")) "shell")
    ((stringEndsWith? path ".asl") "asl")
    ((not (stringStartsWith? firstLine "#!")) "")
    ((stringContains? firstLine "python") "python")
    ((or (stringContains? firstLine "sh") (stringContains? firstLine "zsh")) "shell")
    (else ""))

fn marker lang: String -> String
  (if (= lang "asl") ";" "#")

fn stripMarker text: String m: String -> String
  (if (stringStartsWith? text m)
    (stripMarker (optionOr (stringSlice text (stringLength m) (stringLength text)) "") m)
    (stringTrim text))

fn isPragma spec: MetaSpec body: String -> Bool
  (listAny? (fn [(p String)] -> Bool (stringContains? body p)) spec.pragmas)

fn isMetaBody body: String -> Bool
  (or (= body "(:m)") (or (stringStartsWith? body "(:m ") (stringStartsWith? body "(:m\t")))

fn countOf text: String needle: String -> Int64
  (- (listLength (stringSplit text needle)) 1)

fn gateViolations! ctx: Ctx path: String p: Pending symbol: String -> (List Violation)
  (if (stringEmpty? p.gate)
    (list)
    (let [(files (gateFiles ctx p.gate))]
      (cond
        ((listEmpty? files) (list (violation path p.line "gateMissing" p.gate)))
        ((listAny? (fn [(f String)] -> Bool (stringContains? (readOr! f "") symbol)) files) (list))
        (else (list (violation path p.line "gateSilent" (str p.gate " " symbol)))))))

fn withViolations st: Scan vs: (List Violation) -> Scan
  (with st :violations (listAppend (listReverse vs) st.violations))

fn setPending st: Scan p: (Option Pending) -> Scan
  (with st :pending p)

fn addPlain st: Scan -> Scan
  (with st :plain (+ st.plain 1))

fn setQuote st: Scan q: String doc: Bool -> Scan
  (with st :quote q :docstring doc)

fn openQuote text: String -> String
  (let [(d (countOf text "\"\"\"")) (s (countOf text "'''"))]
    (cond
      ((= (mod d 2) 1) "\"\"\"")
      ((= (mod s 2) 1) "'''")
      (else "")))

fn resolvePending! ctx: Ctx path: String lang: String st: Scan text: String -> Scan
  (match st.pending
    ((none) st)
    ((some p)
      (cond
        ((and (= lang "python") (stringStartsWith? text "@")) st)
        (else
          (let [(symbol (definedSymbol lang text))
                (cleared (setPending st (none)))]
            (if (stringEmpty? symbol)
              (withViolations cleared (list (violation path p.line "definitionMissing" text)))
              (withViolations cleared (gateViolations! ctx path p symbol))))))))

fn scanComment! ctx: Ctx path: String lang: String lineNo: Int64 st: Scan text: String -> Scan
  (let [(body (stripMarker text (marker lang)))]
    (cond
      ((and (= lineNo 1) (stringStartsWith? text "#!")) st)
      ((isMetaBody body)
        (let [(r (checkMeta! ctx path lineNo body))
              (st1 (withViolations st (pairFirst r)))
              (counted (Scan :plain st1.plain :metas (+ st1.metas 1) :violations st1.violations
                             :pending st1.pending :quote st1.quote :docstring st1.docstring))]
          (setPending counted (some (Pending :line lineNo :gate (if (stringEmpty? (pairSecond r)) (match st.pending ((some p) p.gate) ((none) "")) (pairSecond r)))))))
      ((isPragma ctx.spec body) st)
      (else (addPlain st))))

fn scanLine! ctx: Ctx path: String lang: String lineNo: Int64 st: Scan raw: String -> Scan
  (let [(text (stringTrim raw))]
    (cond
      ((not (stringEmpty? st.quote))
        (let [(closes (= (mod (countOf text st.quote) 2) 1))
              (st1 (if st.docstring (addPlain st) st))]
          (if closes (setQuote st1 "" false) st1)))
      ((stringEmpty? text)
        (match st.pending
          ((none) st)
          ((some p) (withViolations (setPending st (none)) (list (violation path p.line "definitionMissing" "blank line"))))))
      ((stringStartsWith? text (marker lang))
        (let [(st0 (match st.pending
                     ((none) st)
                     ((some p) (if (isMetaBody (stripMarker text (marker lang))) st (withViolations (setPending st (none)) (list (violation path p.line "definitionMissing" text)))))))]
          (scanComment! ctx path lang lineNo st0 text)))
      ((and (= lang "python") (or (stringStartsWith? text "\"\"\"") (stringStartsWith? text "'''")))
        (let [(st1 (addPlain (resolvePending! ctx path lang st text)))
              (q (openQuote text))]
          (if (stringEmpty? q) st1 (setQuote st1 q true))))
      (else
        (let [(st1 (resolvePending! ctx path lang st text))]
          (if (= lang "python")
            (let [(q (openQuote text))] (if (stringEmpty? q) st1 (setQuote st1 q false)))
            st1)))))

fn lineEnd bs: Bytes i: Int64 n: Int64 -> Int64
  (if (or (>= i n) (= (bytesGet bs i) 10)) i (lineEnd bs (+ i 1) n))

fn splitLoop bs: Bytes text: String i: Int64 n: Int64 acc: (List String) -> (List String)
  (if (>= i n)
    (listReverse acc)
    (let [(e (lineEnd bs i n))]
      (splitLoop bs text (+ e 1) n (cons (optionOr (stringSlice text i e) "") acc))))

fn splitLines bs: Bytes text: String -> (List String)
  (splitLoop bs text 0 (bytesLength bs) (list))

fn scanLines! ctx: Ctx path: String lang: String lines: (List String) lineNo: Int64 st: Scan -> Scan
  (match (listHead lines)
    ((none) st)
    ((some l) (scanLines! ctx path lang (tailOf lines) (+ lineNo 1) (scanLine! ctx path lang lineNo st l))))

fn scanText! ctx: Ctx path: String lang: String text: String -> FileScan
  (let [(st0 (Scan :plain 0 :metas 0 :violations (list) :pending (none) :quote "" :docstring false))
        (st (scanLines! ctx path lang (splitLines (stringToBytes text) text) 1 st0))
        (final (match st.pending
                 ((none) st)
                 ((some p) (withViolations (setPending st (none)) (list (violation path p.line "definitionMissing" "end of file"))))))]
    (FileScan :path path :plain final.plain :metas final.metas :violations (listReverse final.violations)))

fn firstLineOf text: String -> String
  (optionOr (stringSlice text 0 (optionOr (stringIndexOf (optionOr (stringSlice text 0 (min 256 (stringLength text))) "") "\n") (min 256 (stringLength text)))) "")

fn scanFile! ctx: Ctx path: String -> (Option (Result FileScan String))
  (scanFileAt! ctx "" path)

fn scanFileAt! ctx: Ctx base: String path: String -> (Option (Result FileScan String))
  (let [(extLang (fileLang path ""))
        (disk (if (stringEmpty? base) path (joinPath base path)))]
    (if (and (stringEmpty? extLang)
             (or (stringContains? (lastSegment path) ".")
                 (match (fileStat disk) ((ok st) (not st.isFile)) ((err _) true))))
      (none)
      (match (fileReadString disk)
        ((err _) (some (err path)))
        ((ok text)
          (let [(lang (if (stringEmpty? extLang) (fileLang path (firstLineOf text)) extLang))]
            (if (stringEmpty? lang) (none) (some (ok (scanText! ctx path lang text)))))))))

fn parseBaseline text: String -> (Result (List (Pair String Int64)) String)
  (match (parseForms text)
    ((err e) (err (str "baseline does not read: " e)))
    ((ok forms)
      (match (listHead forms)
        ((none) (ok (list)))
        ((some top)
          (ok (fold (fn [(acc (List (Pair String Int64))) (f rd/SExpr)] -> (List (Pair String Int64))
                      (let [(items (itemsOf f))]
                        (if (= (atomText (optionOr (listHead items) (rd/makeAtom ""))) ":file")
                          (cons (pair (unquote (atomText (optionOr (kvGet items ":path") (rd/makeAtom ""))))
                                      (optionOr (stringToInt64 (atomText (optionOr (kvGet items ":plain") (rd/makeAtom "")))) 0))
                                acc)
                          acc)))
                    (list) (itemsOf top)))))))

fn rowFor rows: (List (Pair String Int64)) path: String -> (Option Int64)
  (match (listHead rows)
    ((none) (none))
    ((some r) (if (= (pairFirst r) path) (some (pairSecond r)) (rowFor (optionOr (listTail rows) (list)) path))))

fn ratchet row: (Option Int64) fs: FileScan -> (List Violation)
  (let [(n fs.plain)]
    (match row
      ((none) (if (> n 0) (list (violation fs.path 0 "plainGrowth" (str (stringFromInt64 n) " over none"))) (list)))
      ((some b) (if (> n b) (list (violation fs.path 0 "plainGrowth" (str (stringFromInt64 n) " over " (stringFromInt64 b)))) (list)))))

fn auditPaths! ctx: Ctx rows: (List (Pair String Int64)) paths: (List String) -> Audit
  (auditPathsAt! ctx rows "" paths)

fn auditPathsAt! ctx: Ctx rows: (List (Pair String Int64)) base: String paths: (List String) -> Audit
  (let [(results (fold (fn [(acc (List (Result FileScan String))) (p String)] -> (List (Result FileScan String))
                         (match (scanFileAt! ctx base p) ((none) acc) ((some r) (cons r acc))))
                       (list) paths))
        (scans (fold (fn [(acc (List FileScan)) (r (Result FileScan String))] -> (List FileScan)
                       (match r ((ok s) (cons s acc)) ((err _) acc))) (list) results))
        (unreadable (fold (fn [(acc (List Violation)) (r (Result FileScan String))] -> (List Violation)
                            (match r ((err p) (cons (violation p 0 "unreadable" p) acc)) ((ok _) acc))) (list) results))]
    (tally rows scans unreadable))

fn tally rows: (List (Pair String Int64)) scans: (List FileScan) unreadable: (List Violation) -> Audit
  (let [(withRows (map (fn [(s FileScan)] -> (Pair FileScan (Option Int64)) (pair s (rowFor rows s.path))) scans))
        (formViolations (fold (fn [(acc (List Violation)) (s FileScan)] -> (List Violation) (listAppend (listReverse s.violations) acc)) (list) scans))
        (growth (fold (fn [(acc (List Violation)) (sr (Pair FileScan (Option Int64)))] -> (List Violation) (listAppend (ratchet (pairSecond sr) (pairFirst sr)) acc)) (list) withRows))
        (baseSum (fold (fn [(acc Int64) (sr (Pair FileScan (Option Int64)))] -> Int64 (+ acc (optionOr (pairSecond sr) 0))) 0 withRows))
        (lower (listLength (filter (fn [(sr (Pair FileScan (Option Int64)))] -> Bool (< (pairFirst sr).plain (optionOr (pairSecond sr) 0))) withRows)))]
    (Audit :files scans
           :violations (listAppend unreadable (listAppend (listReverse formViolations) (listReverse growth)))
           :plain (fold (fn [(acc Int64) (s FileScan)] -> Int64 (+ acc s.plain)) 0 scans)
           :baselinePlain baseSum
           :lowerable lower))

fn vKey path: String kind: String -> String
  (str path "|" kind)

fn vPathOf key: String -> String
  (let [(parts (stringSplit key "|"))]
    (stringJoin (listTake parts (- (listLength parts) 1)) "|"))

fn vKindOf key: String -> String
  (optionOr (listLast (stringSplit key "|")) "")

fn ratchetKind? kind: String -> Bool
  (or (= kind "plainGrowth") (= kind "unreadable"))

fn parseViolationBaseline text: String -> (Result (Map String Int64) String)
  (match (parseForms text)
    ((err e) (err (str "violation baseline does not read: " e)))
    ((ok forms)
      (match (listHead forms)
        ((none) (ok (mapEmpty)))
        ((some top)
          (ok (fold (fn [(acc (Map String Int64)) (f rd/SExpr)] -> (Map String Int64)
                      (let [(items (itemsOf f))]
                        (if (= (atomText (optionOr (listHead items) (rd/makeAtom ""))) ":v")
                          (mapSet acc (vKey (unquote (atomText (optionOr (kvGet items ":path") (rd/makeAtom ""))))
                                            (stripColon (atomText (optionOr (kvGet items ":kind") (rd/makeAtom "")))))
                                  (optionOr (stringToInt64 (atomText (optionOr (kvGet items ":n") (rd/makeAtom "")))) 0))
                          acc)))
                    (mapEmpty) (itemsOf top)))))))

fn violationCounts vs: (List Violation) -> (Map String Int64)
  (fold (fn [(acc (Map String Int64)) (v Violation)] -> (Map String Int64)
          (if (ratchetKind? v.kind) acc
            (mapSet acc (vKey v.file v.kind) (+ 1 (mapGetOr acc (vKey v.file v.kind) 0)))))
        (mapEmpty) vs)

fn applyViolationBaseline a: Audit vrows: (Map String Int64) -> Audit
  (let [(counts (violationCounts a.violations))]
    (with a :violations (filter (fn [(v Violation)] -> Bool
                                  (or (ratchetKind? v.kind)
                                      (> (mapGetOr counts (vKey v.file v.kind) 0) (mapGetOr vrows (vKey v.file v.kind) 0))))
                                a.violations)))

fn violationBaselineRows rows: (Map String Int64) -> String
  (stringJoin (map (fn [(k String)] -> String (str "\n  (:v :path \"" (esc (vPathOf k)) "\" :kind " (vKindOf k) " :n " (stringFromInt64 (mapGetOr rows k 0)) ")"))
                   (listSort (filter (fn [(k String)] -> Bool (> (mapGetOr rows k 0) 0)) (mapKeys rows)))) "")

fn violationBaselineText rows: (Map String Int64) -> String
  (str "(:metaViolationBaseline :v 1\n  :doc \"meta comment violations per file and kind, read by asl/packages/asl-gates/src/metaAudit.asl; a file and kind above its count or without a row fails; counts may only be lowered by audit meta --sync\""
       (violationBaselineRows rows) ")\n")

fn seedViolationBaseline a: Audit -> String
  (violationBaselineText (violationCounts a.violations))

fn syncViolationBaseline a: Audit vrows: (Map String Int64) -> String
  (let [(counts (violationCounts a.violations))]
    (violationBaselineText (fold (fn [(acc (Map String Int64)) (k String)] -> (Map String Int64)
                                   (mapSet acc k (min (mapGetOr vrows k 0) (mapGetOr counts k 0))))
                                 (mapEmpty) (mapKeys vrows))))

fn violationText v: Violation -> String
  (str "(:violation :file \"" (esc v.file) "\" :line " (stringFromInt64 v.line) " :kind :" v.kind " :ev \"" (esc v.ev) "\")")

fn receipt a: Audit -> String
  (let [(vs a.violations)
        (metas (fold (fn [(acc Int64) (s FileScan)] -> Int64 (+ acc s.metas)) 0 a.files))]
    (str "(:metaAudit :status :" (if (listEmpty? vs) "pass" "fail")
         " :files " (stringFromInt64 (listLength a.files))
         " :metaForms " (stringFromInt64 metas)
         " :plain " (stringFromInt64 a.plain)
         " :baselinePlain " (stringFromInt64 a.baselinePlain)
         " :lowerable " (stringFromInt64 a.lowerable)
         " :violations " (stringFromInt64 (listLength vs))
         (stringJoin (map (fn [(v Violation)] -> String (str " " (violationText v))) vs) "")
         ")"))

fn baselineText a: Audit date: String -> String
  (let [(rows (filter (fn [(s FileScan)] -> Bool (> s.plain 0)) a.files))]
    (str "(:metaBaseline :v 1 :date \"" (esc date) "\" :plain " (stringFromInt64 a.plain)
         "\n  :doc \"plain comment lines per file, read by asl/packages/asl-gates/src/metaAudit.asl; a file above its row or without a row fails; rows may only be lowered (asl/grammar/meta.asn)\""
         (stringJoin (map (fn [(s FileScan)] -> String (str "\n  (:file :path \"" (esc s.path) "\" :plain " (stringFromInt64 s.plain) ")")) rows) "")
         ")\n"))

(schema Args
  (:f root String)
  (:f meta String)
  (:f baseline String)
  (:f list String)
  (:f seed String)
  (:f paths (List String)))

fn parseArgs args: (List String) a: Args -> (Result Args String)
  (match (listHead args)
    ((none) (ok a))
    ((some x)
      (let [(rest (tailOf args)) (v (optionOr (listHead (tailOf args)) "")) (rest2 (tailOf (tailOf args)))]
        (cond
          ((and (stringStartsWith? x "--") (listEmpty? rest)) (err (str x " needs a value")))
          ((= x "--root") (parseArgs rest2 (with a :root v)))
          ((= x "--meta") (parseArgs rest2 (with a :meta v)))
          ((= x "--baseline") (parseArgs rest2 (with a :baseline v)))
          ((= x "--list") (parseArgs rest2 (with a :list v)))
          ((= x "--seed") (parseArgs rest2 (with a :seed v)))
          ((stringStartsWith? x "--") (err (str "unknown option " x)))
          (else (parseArgs rest (with a :paths (cons x a.paths))))))))

fn orDefault v: String d: String -> String
  (if (stringEmpty? v) d v)

fn fail! message: String code: Int64 -> (Result Int64 String)
  (do (println (str "(:metaAudit :status :error :ev \"" (esc message) "\")")) (ok code))

fn caseValue items: (List rd/SExpr) key: String -> String
  (unquote (atomText (optionOr (kvGet items key) (rd/makeAtom ""))))

fn seedCaseLine item: rd/SExpr -> String
  (let [(fields (itemsOf item))
        (id (caseValue fields ":id"))
        (expect (caseValue fields ":expect"))
        (token (caseValue fields ":token"))
        (also (caseValue fields ":also"))]
    (str "(:seed :id " id " :expect " expect
         (if (stringEmpty? token) "" (str " :token \"" token "\""))
         (if (stringEmpty? also) "" (str " :also \"" also "\""))
         ")"))

fn seedCaseItems items: (List rd/SExpr) acc: (List String) -> (List String)
  (match (listHead items)
    ((none) (listReverse acc))
    ((some item)
      (let [(isCase (= (atomText (optionOr (listHead (itemsOf item)) (rd/makeAtom ""))) ":case"))]
        (seedCaseItems (optionOr (listTail items) (list)) (if isCase (cons (seedCaseLine item) acc) acc)))))

fn seedCaseReceipts cases: String -> (Result String String)
  (match (parseForms cases)
    ((err e) (err (str "cases.asn does not read: " e)))
    ((ok forms)
      (match (listHead forms)
        ((none) (err "cases.asn is empty"))
        ((some top)
          (let [(rows (seedCaseItems (itemsOf top) (list)))]
            (if (listEmpty? rows)
              (err "cases.asn has no :case rows")
              (ok (fold (fn [(acc String) (row String)] -> String (str acc row "\n")) "" rows))))))))

fn ! main args: (List String) -> (Result Int64 String)
  (match (parseArgs args (Args :root "." :meta "" :baseline "" :list "" :seed "" :paths (list)))
    ((err e) (fail! (str e "; usage: metaAudit.asl [--root DIR] [--meta FILE] [--baseline FILE] [--list FILE] [--seed DATE] PATH...") 64))
    ((ok a)
      (let [(root a.root)
            (listed (if (stringEmpty? a.list) (ok (list)) (match (fileReadString a.list) ((ok t) (ok (listLines t))) ((err _) (err a.list)))))]
        (match listed
          ((err p) (fail! (str "cannot read list file " p) 2))
          ((ok tracked)
            (let [(paths (listAppend tracked (listReverse a.paths)))]
              (if (listEmpty? paths)
                (fail! "no paths; usage: metaAudit.asl [--root DIR] [--meta FILE] [--baseline FILE] [--list FILE] [--seed DATE] PATH..." 64)
                (match (fileReadString (orDefault a.meta (joinPath root "asl/grammar/meta.asn")))
                  ((err _) (fail! "cannot read meta.asn" 2))
                  ((ok metaText)
                    (match (loadSpec metaText)
                      ((err e) (fail! e 2))
                      ((ok spec)
                        (let [(ctx (loadCtx! root spec tracked))]
                          (if (not (stringEmpty? a.seed))
                            (do (print (baselineText (auditPaths! ctx (list) paths) a.seed)) (ok 0))
                            (match (fileReadString (orDefault a.baseline (joinPath root "scripts/audit/metaBaseline.asn")))
                              ((err _) (fail! "cannot read the baseline" 2))
                              ((ok baseText)
                                (match (parseBaseline baseText)
                                  ((err e) (fail! e 2))
                                  ((ok rows)
                                    (let [(audit (auditPaths! ctx rows paths))]
                                      (do (println (receipt audit))
                                          (ok (if (listEmpty? audit.violations) 0 1)))))))))))))))))))))

; (:m :ref WRITER-REF-PRECHECK :do "the ledger store a writer worktree can resolve (:m :ref) ids against: ROOT/.asl/mem/work when it is a directory, else the same path in the repository the worktree belongs to (ROOT/.git is then a file 'gitdir: REPO/.git/worktrees/NAME'); none when neither exists, and the precheck then drops refUnresolved as before, so an invented ref id fails at the write stage and not 10 to 60 minutes later at admit")
fn ! precheckStore! root: String -> (Option String)
  (let [(own (str root "/.asl/mem/work"))]
    (if (ok? (dirList own)) (some own)
      (match (fileReadString (str root "/.git"))
        ((err _) (none))
        ((ok g)
          (let [(line (stringTrim (optionOr (listHead (stringSplit g "\n")) "")))
                (gd0 (stringTrim (stringReplace line "gitdir:" "")))
                (gd (if (or (stringEmpty? gd0) (stringStartsWith? gd0 "/")) gd0 (str root "/" gd0)))
                (parts (stringSplit gd "/.git/worktrees/"))]
            (if (or (stringEmpty? gd0) (< (listLength parts) 2)) (none)
              (let [(common (str (optionOr (listHead parts) "") "/.asl/mem/work"))]
                (if (ok? (dirList common)) (some common) (none)))))))))

; (:m :ref META-REF-NO-ID-ROW :do "the audit context a write precheck resolves (:m :ref) ids against: the worktree's meta spec and the tracked .asl/mem ledgers plus the untracked store it can reach (precheckStore!); none when the worktree has no meta spec, so the precheck checks nothing there")
fn ! precheckCtx! root: String -> (Result (Option Ctx) String)
  (match (fileReadString (str root "/asl/grammar/meta.asn"))
    ((err _) (ok (none)))
    ((ok metaText)
      (match (loadSpec metaText)
        ((err e) (err e))
        ((ok spec)
          (let [(store (precheckStore! root))
                (storeFiles (match store ((some d) (storeLedgerFiles! d)) ((none) (list))))
                (memFiles (map (fn [(f String)] -> String (stringReplace f (str root "/") "")) (filter (fn [(f String)] -> Bool (memLedger? (stringReplace f (str root "/") ""))) (walkDir! (joinPath root ".asl/mem") 0 (list)))))]
            (ok (some (loadCtxStore! root spec (list) memFiles storeFiles))))))))

; (:m :ref META-PRECHECK-WRITE :do "the meta audit of one worktree's touched files for the write stage, with the repo baselines and without the ledger refs it cannot resolve there: Ok (the violations, empty when clean), Err when a baseline does not read; a worktree with no meta spec checks nothing")
fn ! precheck! root: String paths: (List String) -> (Result (List Violation) String)
  (match (precheckCtx! root)
    ((err e) (err e))
    ((ok (none)) (ok (list)))
    ((ok (some ctx))
      (let [(rowsR (match (fileReadString (str root "/scripts/audit/metaBaseline.asn")) ((ok t) (parseBaseline t)) ((err _) (ok (list)))))
            (vrowsR (match (fileReadString (str root "/scripts/audit/metaViolationBaseline.asn")) ((ok t) (parseViolationBaseline t)) ((err _) (ok (mapEmpty)))))]
        (match rowsR
          ((err e) (err e))
          ((ok rows)
            (match vrowsR
              ((err e) (err e))
              ((ok vrows)
                (let [(store (precheckStore! root))
                      (raw (auditPathsAt! ctx rows root paths))
                      (kept (match store ((some _) raw) ((none) (withoutKind raw "refUnresolved"))))]
                  (ok (listTake (applyViolationBaseline kept vrows).violations 50))))))))))

; (:m :ref META-REF-NO-ID-ROW :do "the ref ids of a unit's added (:m :ref ID) forms that resolve to no row anywhere: not a rule, decision, path or ledger row in the tracked .asl/mem ledgers or the untracked store the worktree can reach; the write precheck refuses the unit on these, so an invented ref id fails at write and not at admit. Empty when the worktree reaches no store, since a store-only row cannot then be told from a missing one")
fn ! refNoRow! root: String ids: (List String) -> (List String)
  (match (precheckStore! root)
    ((none) (list))
    ((some _)
      (match (precheckCtx! root)
        ((err _) (list))
        ((ok (none)) (list))
        ((ok (some ctx)) (filter (fn [(id String)] -> Bool (not (refResolves! ctx id))) ids)))))

(schema Repair
  (:f pending Bool)
  (:f lines (List String))
  (:f removed Int64))

; (:m :ref META-BLANK-AFTER-M :do "a blank line between a (:m) comment and its definition is a mechanical defect (three conductor units refused at admit for it on 2026-12-04): the blank lines directly after a meta comment line are deleted, a missing definition or a plain comment there is left to the audit; pair of the repaired text and the number of blank lines removed, the text after the last newline never touched")
fn repairBlankAfterMeta lang: String text: String -> (Pair String Int64)
  (let [(parts (stringSplit text "\n"))
        (last (optionOr (listLast parts) ""))
        (body (listTake parts (- (listLength parts) 1)))
        (m (marker lang))
        (step (fn [(acc Repair) (line String)] -> Repair
                (let [(t (stringTrim line))]
                  (cond
                    ((and (stringEmpty? t) acc.pending) (with acc :removed (+ acc.removed 1)))
                    ((stringStartsWith? t m) (Repair :pending (isMetaBody (stripMarker t m)) :lines (cons line acc.lines) :removed acc.removed))
                    (else (Repair :pending false :lines (cons line acc.lines) :removed acc.removed))))))
        (r (fold step (Repair :pending false :lines (list) :removed 0) body))]
    (pair (stringJoin (listReverse (cons last r.lines)) "\n") r.removed))

; (:m :ref META-BLANK-AFTER-M :do "repairBlankAfterMeta over the named files of one tree, written in place: nothing in a tree with no meta spec or in a file of no known language; pair of the blank lines removed and the changed paths with their original text so a refused commit can put them back")
fn ! repairPaths! root: String paths: (List String) -> (Pair Int64 (List (Pair String String)))
  (if (not (fileExists? (str root "/asl/grammar/meta.asn"))) (pair 0 (list))
    (fold (fn [(acc (Pair Int64 (List (Pair String String)))) (path String)] -> (Pair Int64 (List (Pair String String)))
            (match (fileReadString (joinPath root path))
              ((err _) acc)
              ((ok text)
                (let [(lang (fileLang path (firstLineOf text)))
                      (r (if (stringEmpty? lang) (pair text 0) (repairBlankAfterMeta lang text)))]
                  (if (= (pairSecond r) 0) acc
                    (match (fileWrite (joinPath root path) (pairFirst r))
                      ((err _) acc)
                      ((ok _) (pair (+ (pairFirst acc) (pairSecond r)) (listAppend (pairSecond acc) (list (pair path text)))))))))))
          (pair 0 (list)) paths))
