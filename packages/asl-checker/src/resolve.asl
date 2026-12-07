(module asl-checker/resolve :x [hdrFile! ensureIndexKeyed! loadModuleDepsAliased! importPairs ensureIndex! withOverride packagePure! IdxMod installedModule FunSummary SchemaSummary EnumSummary CaseSummary FieldSummary ModuleSummary emptyModuleSummary bodyPosAt placeDiags cleanNumSign collectSummary checkTypeTree dottedTypeTree listToSet firstCharStr firstExprEmpty firstExprUnit firstExprVect firstHeadIdent firstVectItems isLiteralAtom? listAppendOne loadModuleDeps! loadModuleDepsIx! loadModuleDepsFrom! loadModuleClosure! parentDirOf resolveImport! emptyModIndex ModIndex Resolution ResStatus ModuleClosure mapValuesList modEnum modFun modImport matchFamily ctorPatternAtom? unreachableArmDiags bareCaseOwners preludeShadows? preludeUnionForTag modSchema builtinSchemaFieldTypes builtinRecordNames builtinFieldNameList resolveDepTarget resolveDepIn depCandidates depIndexOf depScanOf DepIndex resolveModule resolveModuleIn safeTail secondExprEmpty sexprToList sliceFrom withImports unexportedCaseModule letrecDiags isEffectfulBuiltin? refineEffects] :i [(types :a ty) (ast :a a) (reader :a rd)])

(schema FunSummary (:f name String) (:f params (List (Pair String String))) (:f ret String) (:f typevars (List String)) (:f hasDoc Bool) (:f effect Bool) (:f calls (List String)) (:f witness String))

(schema FieldSummary (:f name String) (:f type String) (:f hasDefault Bool))

(schema SchemaSummary (:f name String) (:f typevars (List String)) (:f fields (List FieldSummary)))

(schema CaseSummary (:f name String) (:f params (List (Pair String String))))

(schema EnumSummary (:f name String) (:f typevars (List String)) (:f cases (List CaseSummary)))

(schema ModuleSummary (:f name String) (:f path String) (:f hasHeader Bool) (:f hasDoc Bool) (:f exports (List String)) (:f exportedTypes (List String)) (:f imports (Map String String)) (:f funs (Map String FunSummary)) (:f schemas (Map String SchemaSummary)) (:f enums (Map String EnumSummary)) (:f caseOwner (Map String String)) (:f exportedCases (Map String String)) (:f exportedFields (Map String Bool)))

fn emptyModuleSummary -> ModuleSummary
  (ModuleSummary :name "" :path "" :hasHeader false :hasDoc false :exports (list) :exportedTypes (list) :imports (mapEmpty) :funs (mapEmpty) :schemas (mapEmpty) :enums (mapEmpty) :caseOwner (mapEmpty) :exportedCases (mapEmpty) :exportedFields (mapEmpty))

fn firstCharStr s: String -> String
  (optionOr (stringSlice s 0 1) "")

fn sliceFrom s: String start: Int64 -> String
  (optionOr (stringSlice s start (stringLength s)) s)

fn isPascalName? s: String -> Bool
  (if (stringEmpty? s) false (stringContains? "ABCDEFGHIJKLMNOPQRSTUVWXYZ" (firstCharStr s)))

fn isQualifiedName? s: String -> Bool
  (and (not (= s "/")) (and (not (stringStartsWith? s "/")) (stringContains? s "/")))

fn makeDiag code: String msg: String path: String -> ty/Diagnostic
  (ty/Diagnostic :code code :message msg :msg msg :line 1 :col 1 :path path)

fn collectFieldsStep fields: (List a/AstField) -> (List FieldSummary)
  (map (fn [(f a/AstField)] -> FieldSummary (FieldSummary :name f.name :type f.type :hasDefault (some? f.default))) fields)

fn collectFields fields: (List a/AstField) -> (List FieldSummary)
  (collectFieldsStep fields)

fn collectParamsStep params: (List a/Param) -> (List (Pair String String))
  (map (fn [(p a/Param)] -> (Pair String String) (pair p.name p.type)) params)

fn collectCaseParams params: (List a/Param) -> (List (Pair String String))
  (collectParamsStep params)

fn collectCasesStep cases: (List a/EnumCase) -> (List CaseSummary)
  (map (fn [(c a/EnumCase)] -> CaseSummary (CaseSummary :name c.name :params (collectCaseParams c.fields))) cases)

fn collectCases cases: (List a/EnumCase) -> (List CaseSummary)
  (collectCasesStep cases)

fn collectFunParams params: (List a/Param) -> (List (Pair String String))
  (collectParamsStep params)

fn schemaTvars declared: (List String) fields: (List FieldSummary) -> (List String)
  (if (listEmpty? declared) (ty/collectTvars (map (fn [(f FieldSummary)] -> String f.type) fields) "") declared)

fn caseParamTypes cases: (List CaseSummary) -> (List String)
  (fold (fn [(acc (List String)) (c CaseSummary)] -> (List String) (listAppend acc (map pairSecond c.params))) (list) cases)

fn enumTvars declared: (List String) cases: (List CaseSummary) -> (List String)
  (if (listEmpty? declared) (ty/collectTvars (caseParamTypes cases) "") declared)

fn collectSummary forms: (List a/TopForm) path: String -> ModuleSummary
  (let [(modHeader (fold (fn [(acc (Option a/ModuleNode)) (form a/TopForm)] -> (Option a/ModuleNode) (match form ((a/topModule m) (some m)) (_ acc))) (none) forms)) (hasHdr (match modHeader ((some _) true) ((none) false))) (hdrDoc (match modHeader ((some m) (not (stringEmpty? m.docstring))) ((none) false))) (modName (match modHeader ((some m) (let [(p m.path)] (if (stringEmpty? p) path p))) ((none) path))) (rawExports (match modHeader ((some m) m.exported) ((none) (list)))) (exports (filter (fn [(e String)] -> Bool (not (isPascalName? e))) rawExports)) (exportedTypes (filter (fn [(e String)] -> Bool (isPascalName? e)) rawExports)) (importsList (match modHeader ((some m) m.imports) ((none) (list)))) (importsMap (fold (fn [(acc (Map String String)) (p (Pair String String))] -> (Map String String) (mapSet acc (pairSecond p) (pairFirst p))) (mapEmpty) importsList)) (funsMap (fold (fn [(acc (Map String FunSummary)) (form a/TopForm)] -> (Map String FunSummary) (match form ((a/topDefun d) (let [(fparams (collectFunParams d.params)) (pTypes (map pairSecond fparams)) (tvars (if (listEmpty? d.typeVars) (ty/collectTvars pTypes d.retType) d.typeVars)) (refs (bodyRefAtoms d.body)) (marked (markedFn? d)) (directHit (firstEffectfulBuiltin refs))] (mapSet acc d.name (FunSummary :name d.name :params fparams :ret d.retType :typevars tvars :hasDoc (not (stringEmpty? d.docstring)) :effect (or marked (not (stringEmpty? directHit))) :calls refs :witness (if marked "" directHit))))) (_ acc))) (mapEmpty) forms)) (schemasMap (fold (fn [(acc (Map String SchemaSummary)) (form a/TopForm)] -> (Map String SchemaSummary) (match form ((a/topSchema s) (let [(sfields (collectFields s.fields))] (mapSet acc s.name (SchemaSummary :name s.name :typevars (schemaTvars s.typeVars sfields) :fields sfields)))) (_ acc))) (mapEmpty) forms)) (enumsMap (fold (fn [(acc (Map String EnumSummary)) (form a/TopForm)] -> (Map String EnumSummary) (match form ((a/topEnum e) (let [(ecases (collectCases e.cases))] (mapSet acc e.name (EnumSummary :name e.name :typevars (enumTvars e.typeVars ecases) :cases ecases)))) (_ acc))) (mapEmpty) forms)) (caseOwnerMap (fold (fn [(acc (Map String String)) (form a/TopForm)] -> (Map String String) (match form ((a/topEnum e) (fold (fn [(cacc (Map String String)) (c a/EnumCase)] -> (Map String String) (mapSet cacc c.name e.name)) acc e.cases)) (_ acc))) (mapEmpty) forms)) (expCases (fold (fn [(acc (Map String String)) (tname String)] -> (Map String String) (match (mapGet enumsMap tname) ((some esum) (fold (fn [(cacc (Map String String)) (c CaseSummary)] -> (Map String String) (mapSet cacc c.name tname)) acc esum.cases)) ((none) acc))) (mapEmpty) exportedTypes)) (expFields (addStringsToSet (fold (fn [(acc (Map String Bool)) (tname String)] -> (Map String Bool) (match (mapGet schemasMap tname) ((some ssum) (addFieldsToSet acc ssum.fields)) ((none) acc))) (mapEmpty) exportedTypes) (collectCurlyKeysInForms forms)))] (ModuleSummary :name modName :path path :hasHeader hasHdr :hasDoc hdrDoc :exports exports :exportedTypes exportedTypes :imports importsMap :funs funsMap :schemas schemasMap :enums enumsMap :caseOwner caseOwnerMap :exportedCases expCases :exportedFields expFields))

fn addFieldsToSet facc: (Map String Bool) fields: (List FieldSummary) -> (Map String Bool)
  (fold (fn [(acc (Map String Bool)) (f FieldSummary)] -> (Map String Bool) (mapSet acc f.name true)) facc fields)

fn safeTail l: (List T) -> (List T)
  (if (listEmpty? l) (list) (match (listTail l) ((some r) r) ((none) (list))))

fn firstExprEmpty l: (List rd/SExpr) -> rd/SExpr
  (match (listHead l) ((some h) h) ((none) (rd/makeAtom "")))

fn firstExprUnit l: (List rd/SExpr) -> rd/SExpr
  (match (listHead l) ((some h) h) ((none) (rd/makeAtom "()")))

fn firstExprVect l: (List rd/SExpr) -> rd/SExpr
  (match (listHead l) ((some b) b) ((none) (rd/makeVect (list))))

fn sexprToList e: rd/SExpr -> (List rd/SExpr)
  (rd/sexprToList e)

fn isListAtom? e: rd/SExpr -> Bool
  (match e ((rd/sexprAtom v) (= v "list")) (_ false))

fn bindingItems e: rd/SExpr -> (List rd/SExpr)
  (let [(items (sexprToList e))] (match e ((rd/sexprList _) (if (isListAtom? (firstExprEmpty items)) (safeTail items) items)) (_ items)))

fn firstVectItems l: (List rd/SExpr) -> (List rd/SExpr)
  (bindingItems (firstExprVect l))

fn secondExprEmpty l: (List rd/SExpr) -> rd/SExpr
  (match (listGet l 1) ((some v) v) ((none) (rd/makeAtom "")))

fn listAppendOne xs: (List T) x: T -> (List T)
  (listAppend xs (list x))

fn modSchema m: ModuleSummary name: String -> (Option SchemaSummary)
  (mapGet m.schemas name)

; (:m :ref NATIVE-CHECK-DISAGREE :do "single source of truth for every host-returned record's field (name, type) pairs; collectAllFieldNames (resolve-phase existence check) and check.asl#checkerSchema (type-phase field lookup) both derive from this instead of keeping their own, independently drifting literal lists")
fn builtinSchemaFieldTypes name: String -> (Option (List (Pair String String)))
  (cond
    ((= name "FileStat") (some (list (pair "isFile" "Bool") (pair "isDir" "Bool") (pair "size" "Int64") (pair "mtime" "Int64") (pair "mode" "Int64") (pair "mtimeNs" "Int64"))))
    ((= name "LinkStat") (some (list (pair "isFile" "Bool") (pair "isDir" "Bool") (pair "isSymlink" "Bool") (pair "size" "Int64") (pair "mtime" "Int64") (pair "mode" "Int64") (pair "mtimeNs" "Int64"))))
    ((= name "SpawnedProc") (some (list (pair "pid" "Int64") (pair "stdin" "Int64") (pair "stdout" "Int64") (pair "stderr" "Int64"))))
    ((= name "ProcessOutput") (some (list (pair "exitCode" "Int64") (pair "stdout" "String") (pair "stderr" "String"))))
    ((= name "Rusage") (some (list (pair "selfMaxRssKb" "Int64") (pair "selfUserUs" "Int64") (pair "selfSysUs" "Int64") (pair "childrenMaxRssKb" "Int64") (pair "childrenUserUs" "Int64") (pair "childrenSysUs" "Int64"))))
    ((= name "PlatformInfo") (some (list (pair "os" "String") (pair "release" "String") (pair "machine" "String"))))
    (else (none)))

fn builtinRecordNames -> (List String)
  (list "FileStat" "LinkStat" "SpawnedProc" "ProcessOutput" "Rusage" "PlatformInfo")

fn builtinFieldNameList -> (List String)
  (fold (fn [(acc (List String)) (name String)] -> (List String) (listAppend acc (map pairFirst (optionOr (builtinSchemaFieldTypes name) (list))))) (list) (builtinRecordNames))

fn modEnum m: ModuleSummary name: String -> (Option EnumSummary)
  (mapGet m.enums name)

fn modImport m: ModuleSummary alias: String -> (Option String)
  (mapGet m.imports alias)

fn modFun m: ModuleSummary name: String -> (Option FunSummary)
  (mapGet m.funs name)

(enum ResStatus (:c resOk [] "Exactly one candidate module") (:c resAmbiguous [] "Several candidate modules") (:c resMissing [] "No candidate module"))

(schema IdxMod (:f name String) (:f path String))

(schema IdxPkg (:f name String) (:f base String) (:f dir String) (:f deps (List String)))

; (:m :ref TEST-MUTATE :do "overrides maps the real path of one module to the real path of a stand-in for this load only (asl mutate builds a test against a mutant copy); resolveImport! answers the stand-in wherever the module resolves, so the stand-in path, never the original one, enters every cache key downstream")
(schema ModIndex (:f root String) (:f mods (List IdxMod)) (:f pkgs (List IdxPkg)) (:f skipped Int64) (:f skippedAt String) (:f workspaces (Map String String)) (:f importers (Map String ImporterCtx)) (:f overrides (Map String String)) (:f hdrOld (Map String String) :default (mapEmpty)) (:f hdrSeen (Map String String) :default (mapEmpty)) (:f hdrMisses Int64 :default 0))

(schema Cand (:f path String) (:f name String))

(schema Resolution (:f status ResStatus) (:f path String) (:f note String) (:f index ModIndex))

(schema AsnItem (:f kind String) (:f text String) (:f kids (List AsnItem)))

(schema LoadCtx (:f nearest String) (:f outer String) (:f pkg String))

(schema ImporterCtx (:f ctx LoadCtx) (:f outer String))

(schema ModuleClosure (:f deps (Map String ModuleSummary)) (:f paths (List String)) (:f unresolved (List String)) (:f errors (List String)) (:f errorDiags (List ty/Diagnostic)) (:f index ModIndex))

(schema ModHeader (:f name String) (:f hasDoc Bool) (:f exports (List String)) (:f imports (List (Pair String String))))

(schema ImportPass (:f imports (Map String String)) (:f targets (List String)) (:f unresolved (List String)) (:f index ModIndex))

fn emptyModIndex -> ModIndex
  (ModIndex :root "" :mods (list) :pkgs (list) :skipped 0 :skippedAt "" :workspaces (mapEmpty) :importers (mapEmpty) :overrides (mapEmpty))

fn byteAt s: String i: Int64 -> String
  (if (< i 0) "" (optionOr (stringSlice s i (+ i 1)) ""))

fn isSpaceByte? c: String -> Bool
  (and (not (stringEmpty? c)) (stringContains? " \t\n\r" c))

fn isNameStop? c: String -> Bool
  (or (stringEmpty? c) (stringContains? " \t\r\n()[]{}\";" c))

fn lastSlashAt s: String i: Int64 -> Int64
  (if (< i 0) -1 (if (= (byteAt s i) "/") i (lastSlashAt s (- i 1))))

fn parentDirOf p: String -> String
  (let [(k (lastSlashAt p (- (stringLength p) 1)))]
    (cond ((= k 0) "/") ((> k 0) (optionOr (stringSlice p 0 k) p)) (else ".")))

fn lastSegOf s: String -> String
  (let [(k (lastSlashAt s (- (stringLength s) 1)))] (if (< k 0) s (sliceFrom s (+ k 1))))

fn isUnder? path: String dir: String -> Bool
  (stringStartsWith? path (str dir "/"))

fn ! realPath! p: String -> (Option String)
  (match (realPath p) ((ok r) (some r)) ((err _) (none)))

fn ! withinRoot! cand: String root: String -> (Option String)
  (match (realPath! cand)
    ((none) (none))
    ((some real) (match (realPath! root)
      ((none) (none))
      ((some rr) (if (or (isUnder? real rr) (= rr "/")) (some real) (none))))))

fn skipSpaces s: String i: Int64 -> Int64
  (if (isSpaceByte? (byteAt s i)) (skipSpaces s (+ i 1)) i)

fn skipLine s: String i: Int64 -> Int64
  (let [(c (byteAt s i))] (if (or (stringEmpty? c) (= c "\n")) i (skipLine s (+ i 1))))

fn skipLeading s: String i: Int64 -> Int64
  (let [(j (skipSpaces s i))] (if (= (byteAt s j) ";") (skipLeading s (skipLine s j)) j))

fn nameEnd s: String i: Int64 -> Int64
  (if (isNameStop? (byteAt s i)) i (nameEnd s (+ i 1)))

fn headerNameIn s: String -> (Option String)
  (let [(j (skipLeading s 0)) (k (skipSpaces s (+ j 1))) (m (skipSpaces s (+ k 6))) (e (nameEnd s m))]
    (if (and (= (byteAt s j) "(") (and (= (optionOr (stringSlice s k (+ k 6)) "") "module") (isSpaceByte? (byteAt s (+ k 6)))))
      (if (or (= e m) (or (>= (- e m) 512) (>= e (stringLength s)))) (none) (stringSlice s m e))
      (none)))

fn ! headerName! path: String -> (Option String)
  (match (fileReadString path)
    ((err _) (none))
    ((ok src) (headerNameIn (optionOr (stringSlice src 0 (min (stringLength src) 4095)) src))))

fn strScan s: String i: Int64 start: Int64 pieces: (List String) -> (Pair (List String) Int64)
  (let [(c (byteAt s i)) (piece (optionOr (stringSlice s start i) ""))]
    (cond
      ((stringEmpty? c) (pair pieces -1))
      ((= c "\"") (pair (cons piece pieces) (+ i 1)))
      ((= c "\\") (let [(e (byteAt s (+ i 1))) (dec (cond ((= e "n") "\n") ((= e "t") "\t") (else e)))] (strScan s (+ i 2) (+ i 2) (cons dec (cons piece pieces)))))
      (else (strScan s (+ i 1) start pieces))))

fn atomEnd s: String i: Int64 -> Int64
  (let [(c (byteAt s i))] (if (or (isNameStop? c) (= c ",")) i (atomEnd s (+ i 1))))

fn atomKind t: String -> String
  (let [(c (byteAt t 0)) (d (if (= c "-") (byteAt t 1) c))]
    (cond ((= c ":") "kw") ((and (not (stringEmpty? d)) (stringContains? "0123456789" d)) "num") (else "sym")))

fn closerOf open: String -> String
  (cond ((= open "(") ")") ((= open "[") "]") (else "}"))

fn compoundKind open: String -> String
  (cond ((= open "(") "list") ((= open "[") "vect") (else "map"))

fn parseItem s: String i: Int64 -> (Option (Pair AsnItem Int64))
  (let [(j (skipLeading s i)) (c (byteAt s j))]
    (cond
      ((or (stringEmpty? c) (stringContains? ")]}" c)) (none))
      ((stringContains? "([{" c) (match (parseSeq s (+ j 1) (closerOf c) (list))
        ((none) (none))
        ((some r) (some (pair (AsnItem :kind (compoundKind c) :text "" :kids (pairFirst r)) (pairSecond r))))))
      ((= c "\"") (let [(r (strScan s (+ j 1) (+ j 1) (list)))] (if (< (pairSecond r) 0) (none) (some (pair (AsnItem :kind "str" :text (stringJoin (listReverse (pairFirst r)) "") :kids (list)) (pairSecond r))))))
      (else (let [(e (atomEnd s j)) (t (optionOr (stringSlice s j e) "")) (kind (atomKind t))]
        (some (pair (AsnItem :kind kind :text (if (= kind "kw") (sliceFrom t 1) t) :kids (list)) e))))))

fn parseSeq s: String i: Int64 close: String acc: (List AsnItem) -> (Option (Pair (List AsnItem) Int64))
  (let [(j (skipLeading s i)) (c (byteAt s j))]
    (cond
      ((= c close) (some (pair (listReverse acc) (+ j 1))))
      ((or (stringEmpty? c) (stringContains? ")]}" c)) (none))
      (else (match (parseItem s j) ((none) (none)) ((some r) (parseSeq s (pairSecond r) close (cons (pairFirst r) acc)))))))

fn itemAt items: (List AsnItem) i: Int64 -> AsnItem
  (optionOr (listGet items i) (AsnItem :kind "" :text "" :kids (list)))

fn workspaceStep kids: (List AsnItem) i: Int64 -> String
  (if (>= (+ i 1) (listLength kids)) ""
    (let [(k (itemAt kids i)) (v (itemAt kids (+ i 1)))]
      (if (and (= k.kind "kw") (and (= k.text "workspace") (= v.kind "str"))) v.text (workspaceStep kids (+ i 1)))))

fn ! workspaceOf! dir: String ix: ModIndex -> (Pair String ModIndex)
  (match (mapGet ix.workspaces dir)
    ((some w) (pair w ix))
    ((none) (let [(w (match (fileReadString (str dir "/.asl.config.asn"))
                      ((err _) "")
                      ((ok src) (match (parseItem src 0) ((some r) (let [(l (pairFirst r))] (if (= l.kind "list") (workspaceStep l.kids 1) ""))) ((none) "")))))]
      (pair w (with ix :workspaces (mapSet ix.workspaces dir w))))))

fn configRootStep kids: (List AsnItem) i: Int64 -> Bool
  (if (>= (+ i 1) (listLength kids)) false
    (let [(k (itemAt kids i)) (v (itemAt kids (+ i 1)))]
      (if (and (= k.kind "kw") (and (= k.text "root") (= v.kind "sym"))) (= v.text "true") (configRootStep kids (+ i 1)))))

; (:m :ref NATIVE-ROOT-ANCHOR-20261019 :do "scanUp! used to climb unconditionally to / to find :outer, the outermost .asl.config.asn; a build whose own root is a full checkout copy nested inside another one (asl/host/tests/runtimeSeedTest.asl's clone under the worktree's own .asl/cache) carries its own copy of the tracked root config, so the old climb escaped the clone and reached the enclosing worktree's config as :outer, giving resolveWorkspaceQualified!'s (ensureIndex! outer ix) a module index spanning both checkouts -- the same module declared at two paths, an inconsistent closure the type checker later reports as the imported alias's module being unresolvable. Marking exactly one .asl.config.asn per checkout as the designated root (:root true, read here) and stopping the climb there once reached -- rather than at the first config found, which would break the repo's genuine multi-level package nesting (asl-forms -> asl -> root) -- keeps every checkout's resolution inside its own tree: a nested clone's own copy of the root config stops it at the clone's root, never escaping into whatever encloses it.")
fn ! configDeclaresRoot! path: String -> Bool
  (match (fileReadString path)
    ((err _) false)
    ((ok src) (match (parseItem src 0)
      ((none) false)
      ((some r) (let [(l (pairFirst r))] (if (= l.kind "list") (configRootStep l.kids 0) false))))))

fn skipPath path: String ix: ModIndex -> ModIndex
  (with ix :skipped (+ ix.skipped 1) :skippedAt (if (= ix.skipped 0) path ix.skippedAt))

fn nameItemText it: AsnItem -> String
  (if (or (= it.kind "sym") (= it.kind "str")) it.text "")

fn manifestDeps kids: (List AsnItem) i: Int64 acc: (List String) -> (List String)
  (if (>= (+ i 1) (listLength kids)) acc
    (let [(k (itemAt kids i)) (v (itemAt kids (+ i 1)))]
      (if (and (= k.kind "kw") (and (= k.text "dependencies") (or (= v.kind "vect") (= v.kind "list"))))
        (manifestDeps kids (+ i 1) (filter (fn [(d String)] -> Bool (not (stringEmpty? d))) (map nameItemText v.kids)))
        (manifestDeps kids (+ i 1) acc))))

fn ! indexManifest! dir: String path: String ix: ModIndex -> ModIndex
  (match (fileReadString path)
    ((err _) (skipPath path ix))
    ((ok src) (if (>= (skipLeading src 0) (stringLength src)) ix
      (match (parseItem src 0)
        ((none) (skipPath path ix))
        ((some r) (let [(l (pairFirst r)) (kids l.kids) (head (itemAt kids 0))]
          (if (and (= l.kind "list") (and (>= (listLength kids) 2) (and (= head.kind "kw") (= head.text "package"))))
            (with ix :pkgs (cons (IdxPkg :name (nameItemText (itemAt kids 1)) :base (lastSegOf dir) :dir dir :deps (manifestDeps kids 2 (list))) ix.pkgs))
            ix)))))))

; (:m :ref WARM-BUILD-OVERHEAD :do "every process re-read all 13,851 .asl files of the workspace to learn their module names (14,449 open and 26,870 lstat per warm build, 2026-12-01, DYLD interposer): the header answer is kept per root in HOME/.asl/cache/modIndex under 'path size mtimeNs name' and trusted while the walk's own lstat still reports that size and mtimeNs; a changed or new file is re-read, a deleted one drops out at the next write, a file modified within 2 s of now is never stored, and a damaged line is a miss. A size and mtime that survive a content edit are not seen, the trust every mtime scan in the toolchain already places in a file")
fn ! hdrDir! -> String
  (str (optionOr (envGet "HOME") ".") "/.asl/cache/modIndex")

fn hdrRootId root: String -> String
  (optionOr (stringSlice (bytesSha256 (stringToBytes root)) 0 16) "x")

fn ! hdrFile! root: String readerKey: String -> String
  (str (hdrDir!) "/" (hdrRootId root) "." (optionOr (stringSlice (bytesSha256 (stringToBytes readerKey)) 0 16) "x"))

; (:m :ref WARM-BUILD-OVERHEAD :do "the cache file is named by root and reader key, the key being the launcher's cli-<sha256> build-input digest (empty keeps the cache off), so a rebuilt CLI (any change to how a header is read) never sees an older reader's answers; writing one file removes the same root's files of other keys, so rebuilds do not pile up megabytes")
fn ! readerKey! -> String
  (let [(id (optionOr (listLast (stringSplit (optionOr (envGet "ASL_NATIVE_CLI_DIR") "") "/")) ""))]
    (if (and (stringStartsWith? id "cli-") (= (stringLength id) 68)) id ""))

fn hdrLine l: String -> (Option (Pair String String))
  (match (stringIndexOf l "\t")
    ((none) (none))
    ((some i) (some (pair (optionOr (stringSlice l 0 i) "") (sliceFrom l (+ i 1))))))

fn ! loadHdrs! root: String readerKey: String -> (Map String String)
  (if (stringEmpty? readerKey) (mapEmpty) (mapFromPairs (fold (fn [(acc (List (Pair String String))) (l String)] -> (List (Pair String String)) (match (hdrLine l) ((some p) (cons p acc)) ((none) acc)))
                      (list)
                      (stringLines (resultOr (fileReadString (hdrFile! root readerKey)) "")))))

fn ! storeHdrs! root: String readerKey: String seen: (Map String String) -> Bool
  (if (stringEmpty? readerKey) true (let [(made (dirCreate (hdrDir!)))
        (file (hdrFile! root readerKey))
        (part (str file ".part." (stringFromInt64 (procSelf))))
        (text (stringJoin (map (fn [(p (Pair String String))] -> String (str (pairFirst p) "\t" (pairSecond p))) (mapPairs seen)) "\n"))]
    (match (fileWrite part (str text "\n"))
      ((err e) (do (eprintln (str "asl: cannot write " part ": " e)) false))
      ((ok _) (match (pathRename part file)
                ((err e) (do (eprintln (str "asl: cannot record " file ": " e)) (ok? (pathRemove part)) false))
                ((ok _) (dropOtherKeys! root file)))))))

fn ! dropOtherKeys! root: String keep: String -> Bool
  (let [(prefix (str (hdrRootId root) "."))]
    (do (map (fn [(n String)] -> Bool (if (and (stringStartsWith? n prefix) (not (stringContains? n ".part.")) (!= (str (hdrDir!) "/" n) keep)) (ok? (pathRemove (str (hdrDir!) "/" n))) true))
             (resultOr (dirList (hdrDir!)) (list)))
        true))

fn addMod path: String found: (Option String) ix: ModIndex -> ModIndex
  (match found
    ((none) ix)
    ((some n) (with ix :mods (cons (IdxMod :name n :path path) ix.mods))))

fn ! indexAsl! path: String st: LinkStat ix: ModIndex -> ModIndex
  (let [(key (str (stringFromInt64 st.size) " " (stringFromInt64 st.mtimeNs) " "))
        (old (optionOr (mapGet ix.hdrOld path) ""))]
    (if (and (not (stringEmpty? old)) (stringStartsWith? old key))
      (let [(name (sliceFrom old (stringLength key)))]
        (addMod path (if (= name "!") (none) (some name)) (with ix :hdrSeen (mapSet ix.hdrSeen path old))))
      (let [(r (headerName! path))
            (racy (>= st.mtimeNs (- (nowNs) 2000000000)))]
        (addMod path r (with ix :hdrMisses (+ ix.hdrMisses 1) :hdrSeen (if racy ix.hdrSeen (mapSet ix.hdrSeen path (str key (optionOr r "!")))))))))

; (:m :ref PERF-REALPATH-CACHE :do "the walk starts at a real root and descends only through entries that are no symlink, so an entry's path is real exactly when the entry itself is no symlink: one lstat replaces a realpath (a lookup per path component) and a stat")
fn ! walkEntry! dir: String name: String depth: Int64 ix: ModIndex -> ModIndex
  (let [(path (str dir "/" name))]
    (if (or (stringStartsWith? name ".") (= name "node_modules")) ix
      (match (fileLstat path)
        ((err _) ix)
        ((ok st) (cond
          (st.isSymlink ix)
          (st.isDir (walkDir! path (+ depth 1) ix))
          ((and st.isFile (and (> (stringLength name) 4) (stringEndsWith? name ".asl")))
            (indexAsl! path st ix))
          ((and st.isFile (= name "manifest.asn")) (indexManifest! dir path ix))
          (else ix))))))

fn ! walkEntries! dir: String names: (List String) depth: Int64 ix: ModIndex -> ModIndex
  (match (listHead names) ((none) ix) ((some n) (walkEntries! dir (safeTail names) depth (walkEntry! dir n depth ix))))

fn ! walkDir! dir: String depth: Int64 ix: ModIndex -> ModIndex
  (if (>= depth 64) (skipPath dir ix)
    (match (dirList dir) ((err _) (skipPath dir ix)) ((ok names) (walkEntries! dir names depth ix))))

fn ! ensureIndex! root: String ix: ModIndex -> ModIndex
  (ensureIndexKeyed! root (readerKey!) ix)

fn ! ensureIndexKeyed! root: String readerKey: String ix: ModIndex -> ModIndex
  (if (= ix.root root) ix
    (let [(old (loadHdrs! root readerKey))
          (built (walkDir! root 0 (with ix :root root :mods (list) :pkgs (list) :skipped 0 :skippedAt "" :hdrOld old :hdrSeen (mapEmpty) :hdrMisses 0)))
          (_stored (if (or (> built.hdrMisses 0) (!= (mapSize built.hdrSeen) (mapSize old))) (storeHdrs! root readerKey built.hdrSeen) true))]
      (ModIndex :root root :mods (listReverse built.mods) :pkgs (listReverse built.pkgs) :skipped built.skipped :skippedAt built.skippedAt :workspaces built.workspaces :importers built.importers :overrides ix.overrides)))

fn addCands c: (List Cand) more: (List Cand) -> (List Cand)
  (fold (fn [(acc (List Cand)) (x Cand)] -> (List Cand) (if (listAny? (fn [(y Cand)] -> Bool (= y.path x.path)) acc) acc (listAppendOne acc x))) c more)

fn declaredAt ix: ModIndex path: String -> String
  (match (listHead (filter (fn [(m IdxMod)] -> Bool (= m.path path)) ix.mods)) ((some m) m.name) ((none) "?"))

fn ! fileCand! ix: ModIndex dir: String mid: String p: String -> (List Cand)
  (let [(f (str dir "/" mid p ".asl"))]
    (if (not (fileExists? f)) (list)
      (match (withinRoot! f ix.root) ((none) (list)) ((some real) (list (Cand :path real :name (declaredAt ix real)))))))

fn modCands mods: (List IdxMod) -> (List Cand)
  (map (fn [(m IdxMod)] -> Cand (Cand :path m.path :name m.name)) mods)

fn byLastSeg ix: ModIndex dir: (Option String) seg: String -> (List Cand)
  (modCands (filter (fn [(m IdxMod)] -> Bool (and (match dir ((some d) (isUnder? m.path d)) ((none) true)) (= (lastSegOf m.name) seg))) ix.mods))

fn declaredNamed ix: ModIndex name: String -> (List Cand)
  (modCands (filter (fn [(m IdxMod)] -> Bool (= m.name name)) ix.mods))

fn pkgNamed? p: IdxPkg n: String -> Bool
  (or (and (not (stringEmpty? p.name)) (= p.name n)) (= p.base n))

fn settleStatus c: (List Cand) -> ResStatus
  (let [(n (listLength c))] (cond ((= n 1) (resOk)) ((= n 0) (resMissing)) (else (resAmbiguous))))

fn relToRoot ix: ModIndex path: String -> String
  (if (isUnder? path ix.root) (sliceFrom path (+ (stringLength ix.root) 1)) path)

fn describe ix: ModIndex c: (List Cand) status: ResStatus -> String
  (let [(n (listLength c))
        (prefix (match status ((resAmbiguous) " ambiguous: ") (_ (if (> n 0) " not declared; candidates: " " not declared"))))
        (ready (match status ((resAmbiguous) "") (_ (if (= n 1) (match (listHead c) ((some x) (str "; write " x.name ": add (" x.name " :a <alias|" (lastSegOf x.name) ">) to :i")) ((none) "")) ""))))
        (shown (stringJoin (map (fn [(x Cand)] -> String (str x.name " at " (relToRoot ix x.path))) (listTake c 8)) ", "))
        (more (if (> n 8) (str ", and " (stringFromInt64 (- n 8)) " more") ""))
        (gap (if (> ix.skipped 0) (str "; the index skipped " (stringFromInt64 ix.skipped) " unreadable path(s), first " ix.skippedAt) ""))]
    (str prefix shown more ready gap))

fn settled ix: ModIndex c: (List Cand) -> Resolution
  (let [(st (settleStatus c))]
    (Resolution :status st :path (match st ((resOk) (match (listHead c) ((some x) x.path) ((none) ""))) (_ "")) :note (match st ((resAmbiguous) (describe ix c st)) (_ "")) :index ix))

fn missingRes note: String ix: ModIndex -> Resolution
  (Resolution :status (resMissing) :path "" :note note :index ix)

fn isMissing? r: Resolution -> Bool
  (match r.status ((resMissing) true) (_ false))

fn badSegment? seg: String -> Bool
  (or (stringEmpty? seg) (or (= seg ".") (= seg "..")))

fn countUps p: String n: Int64 -> Int64
  (if (stringStartsWith? (sliceFrom p (* 3 n)) "../") (countUps p (+ n 1)) n)

fn upDirs dir: String n: Int64 -> String
  (if (<= n 0) dir (upDirs (parentDirOf dir) (- n 1)))

fn ! scanUp! dir: String ctx: LoadCtx -> LoadCtx
  (let [(cfgPath (str dir "/.asl.config.asn"))
        (hasCfg (fileExists? cfgPath))
        (isRoot (and hasCfg (configDeclaresRoot! cfgPath)))
        (next (LoadCtx :nearest (if (and hasCfg (stringEmpty? ctx.nearest)) dir ctx.nearest) :outer (if hasCfg dir ctx.outer) :pkg (if (and (stringEmpty? ctx.pkg) (fileExists? (str dir "/manifest.asn"))) dir ctx.pkg)))]
    (if (or isRoot (or (= dir "/") (= (parentDirOf dir) dir))) next (scanUp! (parentDirOf dir) next)))

fn ! okIfWithin! cand: String root: String ix: ModIndex -> (Option Resolution)
  (if (not (fileExists? cand)) (none)
    (match (withinRoot! cand root) ((none) (none)) ((some real) (some (Resolution :status (resOk) :path real :note "" :index ix)))))

fn ! resolveWorkspaceQualified! imp: String rest: String nearest: String outer: String ix: ModIndex -> Resolution
  (match (okIfWithin! (str nearest "/" rest ".asl") nearest ix)
    ((some r) r)
    ((none) (match (okIfWithin! (str nearest "/src/" rest ".asl") nearest ix)
      ((some r) r)
      ((none) (let [(ix2 (ensureIndex! outer ix))
                    (c (filter (fn [(x Cand)] -> Bool (isUnder? x.path nearest)) (declaredNamed ix2 imp)))
                    (st (settleStatus c))]
        (match st
          ((resOk) (settled ix2 c))
          ((resMissing) (let [(c2 (byLastSeg ix2 (some nearest) (lastSegOf imp)))]
            (if (stringEmpty? rest)
              (let [(st2 (settleStatus c2))]
                (match st2
                  ((resOk) (settled ix2 c2))
                  (_ (Resolution :status st2 :path "" :note (describe ix2 c2 st2) :index ix2))))
              (Resolution :status st :path "" :note (describe ix2 c2 st) :index ix2))))
          (_ (Resolution :status st :path "" :note (describe ix2 c st) :index ix2))))))))

fn ! pkgFileCands! ix: ModIndex pkgs: (List IdxPkg) p: String -> (List Cand)
  (fold (fn [(acc (List Cand)) (k IdxPkg)] -> (List Cand) (addCands acc (addCands (fileCand! ix k.dir "src/" p) (fileCand! ix k.dir "" p)))) (list) pkgs)

fn ! depCands! ix: ModIndex pkgDir: String p: String -> (List Cand)
  (let [(deps (fold (fn [(acc (List String)) (k IdxPkg)] -> (List String) (if (= k.dir pkgDir) (listAppend acc k.deps) acc)) (list) ix.pkgs))]
    (fold (fn [(acc (List Cand)) (dep String)] -> (List Cand)
            (fold (fn [(acc2 (List Cand)) (k IdxPkg)] -> (List Cand) (if (pkgNamed? k dep) (addCands acc2 (addCands (fileCand! ix k.dir "src/" p) (byLastSeg ix (some k.dir) p))) acc2)) acc ix.pkgs))
          (list) deps))

fn ! resolveDeclared! imp: String qualified: Bool pkg: String outer: String ix: ModIndex -> Resolution
  (let [(c0 (addCands (if qualified (list) (fileCand! ix outer "" imp)) (declaredNamed ix imp)))
        (local (filter (fn [(x Cand)] -> Bool (isUnder? x.path pkg)) (declaredNamed ix imp)))
        (c (if (and (> (listLength c0) 1) (= (listLength local) 1)) local c0))
        (r (settled ix c))]
    (if (isMissing? r) (missingRes (describe ix (byLastSeg ix (none) (lastSegOf imp)) (resMissing)) ix) r))

fn ! resolveIndexed! imp: String first: String rest: String qualified: Bool pkg: String outer: String ix0: ModIndex -> Resolution
  (let [(ix (ensureIndex! outer ix0))]
    (if qualified
      (let [(r (settled ix (pkgFileCands! ix (filter (fn [(k IdxPkg)] -> Bool (pkgNamed? k first)) ix.pkgs) rest)))]
        (if (isMissing? r) (resolveDeclared! imp qualified pkg outer ix) r))
      (let [(own (addCands (fileCand! ix pkg "src/" imp) (fileCand! ix pkg "" imp)))
            (r1 (settled ix (if (listEmpty? own) (byLastSeg ix (some pkg) imp) own)))]
        (if (not (isMissing? r1)) r1
          (let [(r2 (settled ix (depCands! ix pkg imp)))]
            (if (not (isMissing? r2)) r2 (resolveDeclared! imp qualified pkg outer ix)))))))

fn installedSegmentsOk? rest: String -> Bool
  (and (not (stringEmpty? rest))
       (and (not (stringStartsWith? rest "/"))
            (listAll? (fn [(s String)] -> Bool (and (not (stringEmpty? s)) (and (not (= s ".")) (not (= s ".."))))) (stringSplit rest "/"))))

fn installedNameOk? name: String -> Bool
  (and (not (stringEmpty? name))
       (listAll? (fn [(c String)] -> Bool (let [(n (charCode c))] (or (and (>= n 97) (<= n 122)) (or (and (>= n 48) (<= n 57)) (= n 45))))) (stringChars name)))

; (:m :ref PKG-CLIENT :do "read-only import fallback owned by the checker so asl1 never depends on asl-pack: NAME/REST resolves to ~/.asl/pkgs/NAME/current/src/REST.asl when that file exists and its real path stays under ~/.asl/pkgs; asl-pack writes that tree")
fn ! installedModule home: String imp: String -> (Option String)
  (match (stringIndexOf imp "/")
    ((none) (none))
    ((some k)
     (let [(name (optionOr (stringSlice imp 0 k) ""))
           (rest (optionOr (stringSlice imp (+ k 1) (stringLength imp)) ""))
           (cand (str home "/.asl/pkgs/" name "/current/src/" rest ".asl"))]
       (if (not (and (installedNameOk? name) (installedSegmentsOk? rest))) (none)
         (if (not (fileExists? cand)) (none)
           (match (realPath cand)
             ((err _) (none))
             ((ok real)
              (match (realPath (str home "/.asl/pkgs"))
                ((err _) (none))
                ((ok root) (if (stringStartsWith? real (str root "/")) (some real) (none)))))))))))

; (:m :ref PKG-CLIENT :do "a qualified import no workspace package satisfied falls back to ~/.asl/pkgs/NAME/current/src unless NAME is a workspace package (read-only; the installed reader above), so packages installed by asl pkg are importable")
fn ! installedFallback! r: Resolution imp: String -> Resolution
  (if (not (isMissing? r)) r
    (let [(first (optionOr (listHead (stringSplit imp "/")) ""))]
      (if (listAny? (fn [(k IdxPkg)] -> Bool (pkgNamed? k first)) r.index.pkgs) r
        (match (installedModule (resultOr (getHomeDir) "") imp)
          ((some p) (Resolution :status (resOk) :path p :note "" :index r.index))
          ((none) r)))))

; (:m :ref CASE-PKG-INSIDE-WS :do "the index walk skips dot directories, so a package under .asl/tmp (a scratch case, a vendored repo) was never indexed and its own qualified imports found nothing; an import whose first segment names the importer's own package (manifest :package name or directory name) now resolves against that package's root (src/REST.asl, then REST.asl) when the index found no single module")
fn ! manifestNameOf! dir: String -> String
  (match (fileReadString (str dir "/manifest.asn"))
    ((err _) "")
    ((ok src) (match (parseItem src 0)
      ((none) "")
      ((some r) (let [(l (pairFirst r)) (kids l.kids)]
        (if (and (= l.kind "list") (>= (listLength kids) 2)) (nameItemText (itemAt kids 1)) ""))))))

fn ! ownPackageFallback! r: Resolution first: String rest: String pkg: String -> Resolution
  (if (or (stringEmpty? pkg) (match r.status ((resOk) true) (_ false))) r
    (if (not (or (= (lastSegOf pkg) first) (= (manifestNameOf! pkg) first))) r
      (match (okIfWithin! (str pkg "/src/" rest ".asl") pkg r.index)
        ((some own) own)
        ((none) (match (okIfWithin! (str pkg "/" rest ".asl") pkg r.index) ((some own) own) ((none) r))))))

fn ! resolveNamed! imp: String nearest: String outer: String pkg: String ix0: ModIndex -> Resolution
  (let [(slash (stringIndexOf imp "/"))
        (qualified (some? slash))
        (first (match slash ((some k) (optionOr (stringSlice imp 0 k) imp)) ((none) imp)))
        (rest (match slash ((some k) (sliceFrom imp (+ k 1))) ((none) "")))
        (wsPair (workspaceOf! nearest ix0))
        (ws (pairFirst wsPair))
        (ix (pairSecond wsPair))]
    (cond
      ((and (not (stringEmpty? ws)) (= ws first)) (resolveWorkspaceQualified! imp rest nearest outer ix))
      (qualified (let [(direct (str outer "/" imp ".asl"))]
        (if (fileExists? direct)
          (match (withinRoot! direct outer) ((some real) (Resolution :status (resOk) :path real :note "" :index ix)) ((none) (missingRes " names a path that leaves the workspace root" ix)))
          (match (okIfWithin! (str outer "/" first "/src/" rest ".asl") outer ix)
            ((some r) r)
            ((none) (installedFallback! (ownPackageFallback! (resolveIndexed! imp first rest qualified pkg outer ix) first rest pkg) imp))))))
      (else (resolveIndexed! imp first rest qualified pkg outer ix))))

fn importPathMax -> Int64
  1024

fn importTooLong? imp: String -> Bool
  (>= (stringLength imp) (importPathMax))

; (:m :ref PERF-REALPATH-CACHE :do "every import of one importer directory climbs the same ancestors: the climb (a stat and a config read per level) and the two realpaths run once per directory and are kept in the index, as workspaceOf! keeps workspaces; an outer of \"\" stands for none")
fn ! importerCtx! importer: String ix: ModIndex -> (Pair ImporterCtx ModIndex)
  (let [(raw (parentDirOf importer))]
    (match (mapGet ix.importers raw)
      ((some c) (pair c ix))
      ((none) (let [(dir (optionOr (realPath! raw) raw))
                    (ctx (scanUp! dir (LoadCtx :nearest "" :outer "" :pkg "")))
                    (c (ImporterCtx :ctx ctx :outer (if (stringEmpty? ctx.nearest) "" (optionOr (realPath! ctx.outer) ""))))]
                (pair c (with ix :importers (mapSet ix.importers raw c)))))))

; (:m :ref TEST-MUTATE :do "a module that resolves to a path the index overrides resolves to its stand-in; only a found module is replaced, so an override never makes a missing import resolve")
fn ! resolveImport! importer: String imp: String ix0: ModIndex -> Resolution
  (let [(r (resolveImportPlain! importer imp ix0))]
    (match r.status
      ((resOk) (match (mapGet r.index.overrides r.path) ((some p) (with r :path p)) ((none) r)))
      (_ r)))

fn withOverride ix: ModIndex from: String to: String -> ModIndex
  (with ix :overrides (mapSet ix.overrides from to))

fn ! resolveImportPlain! importer: String imp: String ix0: ModIndex -> Resolution
  (let [(ups (countUps imp 0)) (q (sliceFrom imp (* 3 ups)))]
    (if (importTooLong? imp) (missingRes (str " is " (stringLength imp) " bytes, at or over the " (importPathMax) "-byte PATH_MAX") ix0)
    (if (listAny? badSegment? (stringSplit q "/")) (missingRes " has an empty, . or .. segment after its leading ../ run" ix0)
      (let [(found (importerCtx! importer ix0))
            (c (pairFirst found))
            (ix (pairSecond found))
            (ctx c.ctx)]
        (match (if (stringEmpty? c.outer) (none) (some c.outer))
          ((none) (missingRes " has no .asl.config.asn above its importer" ix))
          ((some outer) (let [(pkg (if (or (stringEmpty? ctx.pkg) (not (isUnder? ctx.pkg outer))) ctx.nearest ctx.pkg))]
            (if (> ups 0)
              (missingRes " is a relative import, which is retired: import the module by the name its header declares" ix)
              (resolveNamed! imp ctx.nearest outer pkg ix)))))))))

fn pathFix imp: String alias: String r: Resolution -> String
  (if (not (stringEndsWith? imp ".asl")) ""
    (let [(hits (filter (fn [(m IdxMod)] -> Bool (or (= (relToRoot r.index m.path) imp) (stringEndsWith? m.path (str "/" imp)))) r.index.mods))]
      (if (= (listLength hits) 1)
        (match (listHead hits) ((some m) (str "; write " m.name ": add (" m.name " :a " (if (stringEmpty? alias) (lastSegOf m.name) alias) ") to :i")) ((none) ""))
        "")))

fn fillAlias note: String alias: String -> String
  (match (stringIndexOf note "<alias|")
    ((none) note)
    ((some i) (let [(after (sliceFrom note (+ i 7)))
                    (j (optionOr (stringIndexOf after ">") 0))
                    (dflt (optionOr (stringSlice after 0 j) ""))]
      (str (optionOr (stringSlice note 0 i) "") (if (stringEmpty? alias) dflt alias) (sliceFrom after (+ j 1))))))

; (:m :ref ABSORB-CHECKER-MSGS :do "alias is the importer's own :a name, empty when only an import path is known: the ready import line then uses the last segment of the module name, the default alias, never a path segment and never a placeholder")
fn unresolvedLine importer: String imp: String alias: String r: Resolution -> String
  (str importer (if (importTooLong? imp) ": ERR_PATH_TOO_LONG " ": ERR_UNRESOLVED_IMPORT ") imp (fillAlias r.note alias) (pathFix imp alias r))

fn importAlias kids: (List AsnItem) q: Int64 alias: String -> String
  (if (>= (+ q 1) (listLength kids)) alias
    (let [(k (itemAt kids q)) (v (itemAt kids (+ q 1)))]
      (importAlias kids (+ q 1) (if (and (= k.kind "kw") (and (or (= k.text "a") (= k.text "as")) (= v.kind "sym"))) v.text alias))))

fn importEntry it: AsnItem -> (Option (Pair String String))
  (cond
    ((= it.kind "sym") (some (pair (lastSegOf it.text) it.text)))
    ((and (= it.kind "list") (= (itemAt it.kids 0).kind "sym"))
      (let [(p (itemAt it.kids 0).text)] (some (pair (importAlias it.kids 1 (lastSegOf p)) p))))
    (else (none)))

fn headerStep kids: (List AsnItem) i: Int64 h: ModHeader -> ModHeader
  (if (>= (+ i 1) (listLength kids)) h
    (let [(k (itemAt kids i)) (v (itemAt kids (+ i 1))) (isSeq (or (= v.kind "vect") (= v.kind "list")))]
      (cond
        ((!= k.kind "kw") (headerStep kids (+ i 1) h))
        ((and (= k.text "x") isSeq) (headerStep kids (+ i 2) (with h :exports (map (fn [(e AsnItem)] -> String e.text) (filter (fn [(e AsnItem)] -> Bool (= e.kind "sym")) v.kids)))))
        ((and (= k.text "i") isSeq) (headerStep kids (+ i 2) (with h :imports (listReverse (fold (fn [(acc (List (Pair String String))) (e AsnItem)] -> (List (Pair String String)) (match (importEntry e) ((some p) (cons p acc)) ((none) acc))) (list) v.kids)))))
        ((and (or (= k.text "d") (= k.text "doc")) (= v.kind "str")) (headerStep kids (+ i 2) (with h :hasDoc (not (stringEmpty? v.text)))))
        (else (headerStep kids (+ i 2) h)))))

fn headerScan src: String i: Int64 -> (Option ModHeader)
  (match (parseItem src i)
    ((none) (none))
    ((some r) (let [(it (pairFirst r)) (kids it.kids)]
      (if (and (= it.kind "list") (and (= (itemAt kids 0).kind "sym") (= (itemAt kids 0).text "module")))
        (some (headerStep kids 2 (ModHeader :name (if (= (itemAt kids 1).kind "sym") (itemAt kids 1).text "") :hasDoc false :exports (list) :imports (list))))
        (headerScan src (pairSecond r))))))

fn headerSummary h: ModHeader hasHeader: Bool path: String imports: (Map String String) -> ModuleSummary
  (ModuleSummary :name (if (stringEmpty? h.name) path h.name) :path path :hasHeader hasHeader :hasDoc h.hasDoc :exports (filter (fn [(e String)] -> Bool (not (isPascalName? e))) h.exports) :exportedTypes (filter (fn [(e String)] -> Bool (isPascalName? e)) h.exports) :imports imports :funs (mapEmpty) :schemas (mapEmpty) :enums (mapEmpty) :caseOwner (mapEmpty) :exportedCases (mapEmpty) :exportedFields (mapEmpty))

fn ! resolveImports! importer: String entries: (List (Pair String String)) pass: ImportPass -> ImportPass
  (match (listHead entries)
    ((none) pass)
    ((some e) (let [(alias (pairFirst e)) (imp (pairSecond e)) (r (if (= imp "sys") (Resolution :status (resOk) :path "sys" :note "" :index pass.index) (resolveImport! importer imp pass.index)))
                    (found (match r.status ((resOk) true) (_ false)))
                    (next (if found
                      (ImportPass :imports (mapSet pass.imports alias r.path) :targets (if (= r.path "sys") pass.targets (cons r.path pass.targets)) :unresolved pass.unresolved :index r.index)
                      (ImportPass :imports (mapSet pass.imports alias imp) :targets pass.targets :unresolved (cons (unresolvedLine importer imp alias r) pass.unresolved) :index r.index)))]
      (resolveImports! importer (safeTail entries) next))))

fn markedFn? d: a/DefunNode -> Bool
  (or d.effect (or (and (> (stringLength d.name) 1) (stringEndsWith? d.name "!")) (or (= d.name "main") (= d.name "runTests"))))

; (:m :ref EFFECT-INFER :do "InferWhatCanBeInferred: ! is optional; a function's effect is inferred from its own body rather than read off a missing mark. collectRefAtoms/bodyRefAtoms flatten every non-literal, non-keyword identifier a function body mentions (call heads and bare value references alike, since taking an effectful builtin as a value is exactly as effectful as calling it); firstEffectfulBuiltin seeds a direct hit against the host list. The cross-function and cross-module closure runs later, in refineEffects, once every module's FunSummary.calls is in hand.")
fn collectRefAtoms e: rd/SExpr acc: (List String) -> (List String)
  (match e
    ((rd/sexprAtom v) (if (or (isLiteralAtom? v) (stringStartsWith? v ":")) acc (cons v acc)))
    ((rd/sexprVect items) (fold (fn [(a (List String)) (it rd/SExpr)] -> (List String) (collectRefAtoms it a)) acc items))
    ((rd/sexprList items) (fold (fn [(a (List String)) (it rd/SExpr)] -> (List String) (collectRefAtoms it a)) acc items)))

fn bodyRefAtoms body: (List rd/SExpr) -> (List String)
  (mapKeys (listToSet (fold (fn [(acc (List String)) (e rd/SExpr)] -> (List String) (collectRefAtoms e acc)) (list) body)))

fn firstEffectfulBuiltin names: (List String) -> String
  (match (listHead names) ((none) "") ((some n) (if (isEffectfulBuiltin? n) n (firstEffectfulBuiltin (safeTail names)))))

; (:m :ref EFFECT-INFER :do "refineEffects: one fixpoint over the whole dependency closure plus the file under check, treated as a single call graph (this is what makes mutual recursion and a chain across two modules resolve correctly: a function's effect can depend on a callee discovered only in a later round, in this module or an imported one). effect only ever flips false->true, so comparing the total true-count before and after a round is a correct, cheap stability test; the round budget is the total function count across the closure, the worst case for a chain with no shortcuts.")
; (:m :ref CHECKER-EFFECT-FIXPOINT-SLOW :do "effectful names are tested once per distinct call name into a set; round one relaxes every fn, later rounds only the callers (reverse call edges) of fns that flipped in the previous round, so a fn is re-examined only when a callee changed; each round reads the previous round's snapshot, so effect flags and witnesses equal the old whole-closure rounds")
fn resolveCallEffect caller: ModuleSummary mods: (Map String ModuleSummary) effSet: (Map String Bool) name: String -> Bool
  (if (mapHas? effSet name) true
    (if (mapHas? caller.funs name) (match (mapGet caller.funs name) ((some f) f.effect) ((none) false))
      (if (isQualifiedName? name)
        (let [(qp (splitQual name)) (alias (pairFirst qp)) (member (pairSecond qp))]
          (match (mapGet caller.imports alias) ((some mpath) (match (mapGet mods mpath) ((some target) (match (mapGet target.funs member) ((some f) f.effect) ((none) false))) ((none) false))) ((none) false)))
        false)))

fn effectWitnessFor caller: ModuleSummary mods: (Map String ModuleSummary) effSet: (Map String Bool) name: String -> String
  (if (mapHas? effSet name) name
    (if (mapHas? caller.funs name) (match (mapGet caller.funs name) ((some f) (if (stringEmpty? f.witness) name f.witness)) ((none) name))
      (if (isQualifiedName? name)
        (let [(qp (splitQual name)) (alias (pairFirst qp)) (member (pairSecond qp))]
          (match (mapGet caller.imports alias) ((some mpath) (match (mapGet mods mpath) ((some target) (match (mapGet target.funs member) ((some f) (if (stringEmpty? f.witness) name f.witness)) ((none) name))) ((none) name))) ((none) name)))
        name)))

fn relaxFun caller: ModuleSummary mods: (Map String ModuleSummary) effSet: (Map String Bool) f: FunSummary -> FunSummary
  (if f.effect f
    (match (listHead (filter (fn [(n String)] -> Bool (resolveCallEffect caller mods effSet n)) f.calls))
      ((none) f)
      ((some n) (with f :effect true :witness (effectWitnessFor caller mods effSet n)))))

fn effectFnKey path: String name: String -> String
  (str path " :: " name)

fn effectCallTarget caller: ModuleSummary mods: (Map String ModuleSummary) name: String -> (Option (Pair String String))
  (if (mapHas? caller.funs name) (some (pair caller.path name))
    (if (isQualifiedName? name)
      (let [(qp (splitQual name)) (alias (pairFirst qp)) (member (pairSecond qp))]
        (match (mapGet caller.imports alias) ((some mpath) (match (mapGet mods mpath) ((some target) (if (mapHas? target.funs member) (some (pair mpath member)) (none))) ((none) (none)))) ((none) (none))))
      (none)))

fn effectBuiltinSet mods: (Map String ModuleSummary) -> (Map String Bool)
  (fold (fn [(acc (Map String Bool)) (m ModuleSummary)] -> (Map String Bool) (fold (fn [(a1 (Map String Bool)) (f FunSummary)] -> (Map String Bool) (fold (fn [(a2 (Map String Bool)) (n String)] -> (Map String Bool) (if (mapHas? a2 n) a2 (if (isEffectfulBuiltin? n) (mapSet a2 n true) a2))) a1 f.calls)) acc (mapValues m.funs))) (mapEmpty) (mapValues mods))

fn effectReverseEdges mods: (Map String ModuleSummary) -> (Map String (List (Pair String String)))
  (fold (fn [(acc (Map String (List (Pair String String)))) (m ModuleSummary)] -> (Map String (List (Pair String String))) (fold (fn [(a1 (Map String (List (Pair String String)))) (f FunSummary)] -> (Map String (List (Pair String String))) (if f.effect a1 (fold (fn [(a2 (Map String (List (Pair String String)))) (n String)] -> (Map String (List (Pair String String))) (match (effectCallTarget m mods n) ((some t) (let [(k (effectFnKey (pairFirst t) (pairSecond t)))] (mapSet a2 k (cons (pair m.path f.name) (optionOr (mapGet a2 k) (list)))))) ((none) a2))) a1 f.calls))) acc (mapValues m.funs))) (mapEmpty) (mapValues mods))

fn allEffectCandidates mods: (Map String ModuleSummary) -> (List (Pair String String))
  (fold (fn [(acc (List (Pair String String))) (m ModuleSummary)] -> (List (Pair String String)) (fold (fn [(a1 (List (Pair String String))) (f FunSummary)] -> (List (Pair String String)) (cons (pair m.path f.name) a1)) acc (mapValues m.funs))) (list) (mapValues mods))

fn withEffectFun m: ModuleSummary f: FunSummary -> ModuleSummary
  (with m :funs (mapSet m.funs f.name f))

fn relaxStep mods: (Map String ModuleSummary) effSet: (Map String Bool) acc: (Pair (Map String ModuleSummary) (List (Pair String String))) c: (Pair String String) -> (Pair (Map String ModuleSummary) (List (Pair String String)))
  (match (mapGet mods (pairFirst c))
    ((none) acc)
    ((some m) (match (mapGet m.funs (pairSecond c))
      ((none) acc)
      ((some f) (let [(nf (relaxFun m mods effSet f))]
        (if (and nf.effect (not f.effect))
          (let [(curMods (pairFirst acc)) (curM (optionOr (mapGet curMods (pairFirst c)) m))]
            (pair (mapSet curMods (pairFirst c) (withEffectFun curM nf)) (cons c (pairSecond acc))))
          acc))))))

fn relaxCandidates mods: (Map String ModuleSummary) cands: (List (Pair String String)) effSet: (Map String Bool) -> (Pair (Map String ModuleSummary) (List (Pair String String)))
  (fold (fn [(acc (Pair (Map String ModuleSummary) (List (Pair String String)))) (c (Pair String String))] -> (Pair (Map String ModuleSummary) (List (Pair String String))) (relaxStep mods effSet acc c)) (pair mods (list)) cands)

fn effectRounds mods: (Map String ModuleSummary) rev: (Map String (List (Pair String String))) effSet: (Map String Bool) cands: (List (Pair String String)) -> (Map String ModuleSummary)
  (let [(res (relaxCandidates mods cands effSet)) (flipped (pairSecond res))]
    (if (listEmpty? flipped) mods
      (let [(next (fold (fn [(acc (Map String (Pair String String))) (c (Pair String String))] -> (Map String (Pair String String)) (fold (fn [(a1 (Map String (Pair String String))) (cl (Pair String String))] -> (Map String (Pair String String)) (mapSet a1 (effectFnKey (pairFirst cl) (pairSecond cl)) cl)) acc (optionOr (mapGet rev (effectFnKey (pairFirst c) (pairSecond c))) (list)))) (mapEmpty) flipped))]
        (effectRounds (pairFirst res) rev effSet (mapValues next)))))

fn iterateEffects mods: (Map String ModuleSummary) -> (Map String ModuleSummary)
  (effectRounds mods (effectReverseEdges mods) (effectBuiltinSet mods) (allEffectCandidates mods))

fn refineEffects mod: ModuleSummary deps: DepIndex -> (Pair ModuleSummary DepIndex)
  (let [(allMods (mapSet deps.deps mod.path mod)) (stable (iterateEffects allMods))]
    (pair (optionOr (mapGet stable mod.path) mod) (depIndexOf stable)))

fn calleeWitnessOf headTok: String mod: ModuleSummary deps: DepIndex -> String
  (if (isEffectfulBuiltin? headTok) headTok (match (modFun mod headTok) ((some f) (if (stringEmpty? f.witness) headTok f.witness)) ((none) (if (isQualifiedName? headTok) (let [(qp (splitQual headTok)) (alias (pairFirst qp)) (member (pairSecond qp))] (match (modImport mod alias) ((some mpath) (match (resolveDepIn mpath deps) ((ok target) (match (modFun target member) ((some f) (if (stringEmpty? f.witness) member f.witness)) ((none) member))) ((err _) member))) ((none) headTok))) headTok))))

; (:m :ref EFFECT-INFER :do "opt-in purity (InferWhatCanBeInferred :practice): the nearest manifest.asn above a checked file's path, read with :pure true, is the only thing that turns an inferred effect back into an error; a synthetic in-memory test path (no file on disk) is never pure, so the fixture-based resolveTest/healTest probes keep working unchanged.")
fn manifestPureStep kids: (List AsnItem) i: Int64 -> Bool
  (if (>= (+ i 1) (listLength kids)) false
    (let [(k (itemAt kids i)) (v (itemAt kids (+ i 1)))]
      (if (and (= k.kind "kw") (and (= k.text "pure") (= v.kind "sym"))) (= v.text "true") (manifestPureStep kids (+ i 1)))))

fn ! manifestIsPure! path: String -> Bool
  (match (fileReadString path)
    ((err _) false)
    ((ok src) (match (parseItem src 0)
      ((none) false)
      ((some r) (let [(l (pairFirst r))] (if (= l.kind "list") (manifestPureStep l.kids 0) false))))))

fn ! nearestManifestDir! dir: String -> String
  (if (fileExists? (str dir "/manifest.asn")) dir
    (if (or (= dir "/") (= (parentDirOf dir) dir)) "" (nearestManifestDir! (parentDirOf dir))))

fn ! packagePure! path: String -> Bool
  (if (not (stringContains? path "/")) false
    (let [(pkgDir (nearestManifestDir! (parentDirOf path)))]
      (if (stringEmpty? pkgDir) false (manifestIsPure! (str pkgDir "/manifest.asn")))))

fn withImports s: ModuleSummary imports: (Map String String) -> ModuleSummary
  (with s :imports imports)

fn depMatches? m: ModuleSummary mpath: String pathSuffix: String nameSuffix: String -> Bool
  (or (= m.name mpath)
      (or (= m.path mpath)
          (or (and (stringContains? m.path pathSuffix) (stringEndsWith? m.path pathSuffix))
              (and (stringContains? m.name nameSuffix) (stringEndsWith? m.name nameSuffix)))))

(schema DepIndex (:f deps (Map String ModuleSummary)) (:f byKey (Map String (List ModuleSummary))) (:f indexed Bool))

fn slashSuffixes parts: (List String) acc: (List String) -> (List String)
  (match (listTail parts)
    ((none) acc)
    ((some rest) (if (listEmpty? rest) acc (slashSuffixes rest (cons (stringJoin rest "/") acc)))))

fn depKeys m: ModuleSummary -> (List String)
  (let [(n (stringLength m.path))
        (pathTails (if (stringEndsWith? m.path ".asl") (slashSuffixes (stringSplit (optionOr (stringSlice m.path 0 (- n 4)) "") "/") (list)) (list)))]
    (cons m.name (cons m.path (slashSuffixes (stringSplit m.name "/") pathTails))))

fn depIndexOf deps: (Map String ModuleSummary) -> DepIndex
  (DepIndex :deps deps :indexed true
    :byKey (fold (fn [(acc (Map String (List ModuleSummary))) (m ModuleSummary)] -> (Map String (List ModuleSummary))
                   (fold (fn [(a (Map String (List ModuleSummary))) (k String)] -> (Map String (List ModuleSummary)) (mapSet a k (cons m (optionOr (mapGet a k) (list)))))
                         acc (mapKeys (listToSet (depKeys m)))))
                 (mapEmpty) (listReverse (mapValues deps))))

fn depScanOf deps: (Map String ModuleSummary) -> DepIndex
  (DepIndex :deps deps :byKey (mapEmpty) :indexed false)

fn deduplicateSummaries mods: (List ModuleSummary) -> (List ModuleSummary)
  (let [(folded (fold (fn [(acc (Pair (List ModuleSummary) (Map String Bool))) (m ModuleSummary)] -> (Pair (List ModuleSummary) (Map String Bool))
                        (let [(p m.path) (seen (pairSecond acc))]
                          (if (mapHas? seen p) acc (pair (cons m (pairFirst acc)) (mapSet seen p true)))))
                      (pair (list) (mapEmpty)) mods))]
    (pairFirst folded))

fn resolveDepTarget mpath: String deps: (Map String ModuleSummary) -> (Result ModuleSummary String)
  (if (stringEmpty? mpath) (err "ERR_NOT_FOUND: empty module path")
    (let [(pathSuffix (str "/" mpath ".asl")) (nameSuffix (str "/" mpath))]
      (pickDepTarget mpath (deduplicateSummaries (filter (fn [(m ModuleSummary)] -> Bool (depMatches? m mpath pathSuffix nameSuffix)) (mapValues deps))) deps)))

fn pickDepTarget mpath: String allMatches: (List ModuleSummary) deps: (Map String ModuleSummary) -> (Result ModuleSummary String)
  (let [(matchCount (listLength allMatches)) (keyed (mapGet deps mpath))]
    (cond
      ((some? keyed) (ok (optionOr keyed (emptyModuleSummary))))
      ((= matchCount 1) (ok (optionOr (listHead allMatches) (emptyModuleSummary))))
      ((> matchCount 1)
       (let [(names (stringJoin (map (fn [(m ModuleSummary)] -> String (if (!= m.name "") m.name m.path)) allMatches) ", "))]
         (err (str "ERR_AMBIGUOUS_MODULE: ambiguous match for " mpath ": " names))))
      (else (err (str "ERR_NOT_FOUND: no module matches " mpath)))))

fn depCandidates mpath: String ix: DepIndex -> (List ModuleSummary)
  (if ix.indexed (optionOr (mapGet ix.byKey mpath) (list)) (mapValues ix.deps))

fn resolveDepIn mpath: String ix: DepIndex -> (Result ModuleSummary String)
  (if (not ix.indexed) (resolveDepTarget mpath ix.deps)
    (if (stringEmpty? mpath) (err "ERR_NOT_FOUND: empty module path")
      (pickDepTarget mpath (deduplicateSummaries (depCandidates mpath ix)) ix.deps)))

fn closureFailed cl: ModuleClosure line: String -> ModuleClosure
  (with cl :unresolved (listAppendOne cl.unresolved line))

; (:m :ref DIAG-TEXT-ROUNDTRIP :do "an error row of a closure is the printed line and, at the same index of errorDiags, the Diagnostic it was built from (code, message, place), so a consumer reads the place from the value and never parses the printed text")
fn closureError cl: ModuleClosure code: String path: String line: Int64 col: Int64 msg: String -> ModuleClosure
  (with cl :errors (listAppendOne cl.errors (str path ":" (stringFromInt64 line) ":" (stringFromInt64 col) ": " code " " msg))
           :errorDiags (listAppendOne cl.errorDiags (ty/Diagnostic :code code :message msg :msg msg :line line :col col :path path)))

fn closureIoError cl: ModuleClosure path: String msg: String -> ModuleClosure
  (with cl :errors (listAppendOne cl.errors (str path ": ERR_IO " msg))
           :errorDiags (listAppendOne cl.errorDiags (ty/Diagnostic :code "ERR_IO" :message msg :msg msg :line 0 :col 0 :path path)))

fn ! loadModule! real: String src: String rest: (List String) parseBodies: Bool cl: ModuleClosure -> ModuleClosure
  (let [(hOpt (headerScan src 0))
        (h (optionOr hOpt (ModHeader :name "" :hasDoc false :exports (list) :imports (list))))
        (pass (resolveImports! real h.imports (ImportPass :imports (mapEmpty) :targets (list) :unresolved (list) :index cl.index)))
        (headerOnly (headerSummary h (some? hOpt) real pass.imports))
        (built (if parseBodies
                 (match (a/parseForChecker src)
                   ((ok forms) (pair (withImports (collectSummary forms real) pass.imports) cl))
                   ((err pe) (pair headerOnly (closureError cl "ERR_PARSE" real pe.line pe.col pe.msg))))
                 (pair headerOnly cl)))
        (c2 (pairSecond built))]
    (loadQueue! (listAppend rest (listReverse pass.targets)) parseBodies
      (ModuleClosure :deps (mapSet cl.deps real (pairFirst built)) :paths (cons real cl.paths) :unresolved (listAppend cl.unresolved (listReverse pass.unresolved)) :errors c2.errors :errorDiags c2.errorDiags :index pass.index)))

fn ! loadQueue! queue: (List String) parseBodies: Bool cl: ModuleClosure -> ModuleClosure
  (match (listHead queue)
    ((none) cl)
    ((some real) (let [(rest (safeTail queue))]
      (if (mapHas? cl.deps real) (loadQueue! rest parseBodies cl)
        (match (fileReadString real)
          ((err e) (loadQueue! rest parseBodies (closureIoError cl real e)))
          ((ok src) (loadModule! real src rest parseBodies cl)))))))

fn ! resolveTop! importers: (List String) imp: String ix: ModIndex first: (Option Resolution) -> Resolution
  (match (listHead importers)
    ((none) (optionOr first (missingRes " has no importer directory to resolve against" ix)))
    ((some importer) (let [(r (resolveImport! importer imp ix))]
      (if (isMissing? r) (resolveTop! (safeTail importers) imp r.index (some (optionOr first r))) r))))

fn ! loadTop! importers: (List String) entries: (List (Pair String String)) parseBodies: Bool cl: ModuleClosure keys: (List (Pair String String)) -> ModuleClosure
  (match (listHead entries)
    ((none) (let [(loaded (loadQueue! (map pairSecond keys) parseBodies cl))]
      (ModuleClosure :deps (fold (fn [(acc (Map String ModuleSummary)) (k (Pair String String))] -> (Map String ModuleSummary) (match (mapGet acc (pairSecond k)) ((some s) (mapSet acc (pairFirst k) s)) ((none) acc))) loaded.deps keys) :paths (listReverse loaded.paths) :unresolved loaded.unresolved :errors loaded.errors :errorDiags loaded.errorDiags :index loaded.index)))
    ((some e) (let [(imp (pairSecond e))
                    (r (if (= imp "sys") (Resolution :status (resOk) :path "sys" :note "" :index cl.index) (resolveTop! importers imp cl.index (none))))
                    (cl2 (ModuleClosure :deps cl.deps :paths cl.paths :unresolved cl.unresolved :errors cl.errors :errorDiags cl.errorDiags :index r.index))
                    (found (match r.status ((resOk) true) (_ false)))]
      (if found
        (loadTop! importers (safeTail entries) parseBodies cl2 (if (= imp "sys") keys (listAppendOne keys (pair imp r.path))))
        (loadTop! importers (safeTail entries) parseBodies (closureFailed cl2 (unresolvedLine (optionOr (listHead importers) "") imp (pairFirst e) r)) keys)))))

fn ! loadModuleClosure! entry: String parseBodies: Bool -> ModuleClosure
  (let [(empty (ModuleClosure :deps (mapEmpty) :paths (list) :unresolved (list) :errors (list) :errorDiags (list) :index (emptyModIndex)))]
    (match (realPath! entry)
      ((none) (closureIoError empty entry "cannot open file"))
      ((some real) (match (fileReadString real)
        ((err e) (closureIoError empty real e))
        ((ok src) (loadTop! (list real) (match (headerScan src 0) ((some h) h.imports) ((none) (list))) parseBodies empty (list)))))))

fn ! printLines! lines: (List String) -> Unit
  (match (listHead lines) ((none) ()) ((some l) (do (eprintln l) (printLines! (safeTail lines)))))

fn ! loadModuleDeps! roots: (List String) imports: (List String) -> (Result (Map String ModuleSummary) String)
  (pairFirst (loadModuleDepsIx! roots imports (emptyModIndex)))

; (:m :ref PERF-REALPATH-CACHE :do "the module index the dependency load built (one walk of the tree under the outer config: a list, an lstat per entry and a header read per module) is handed back, so a later load in the same compile, the link, resolves against it instead of walking the tree again")
fn ! loadModuleDepsIx! roots: (List String) imports: (List String) ix: ModIndex -> (Pair (Result (Map String ModuleSummary) String) ModIndex)
  (let [(importers (fold (fn [(acc (List String)) (r String)] -> (List String) (match (realPath! r) ((some d) (listAppendOne acc (str d "/_"))) ((none) acc))) (list) roots))
        (cl (loadTop! importers (map (fn [(p String)] -> (Pair String String) (pair "" p)) imports) true (ModuleClosure :deps (mapEmpty) :paths (list) :unresolved (list) :errors (list) :errorDiags (list) :index ix) (list)))]
    (do (printLines! cl.unresolved)
        (printLines! cl.errors)
        (pair (cond ((not (listEmpty? cl.unresolved)) (err "notFound"))
                    ((not (listEmpty? cl.errors)) (err "other"))
                    (else (ok cl.deps)))
              cl.index)))

fn importPairs imports: (Map String String) -> (List (Pair String String))
  (map (fn [(k String)] -> (Pair String String) (pair k (optionOr (mapGet imports k) ""))) (mapKeys imports))

fn ! loadModuleDepsFrom! roots: (List String) imports: (List String) seedDeps: (Map String ModuleSummary) seedIndex: ModIndex -> ModuleClosure
  (loadModuleDepsAliased! roots (map (fn [(p String)] -> (Pair String String) (pair "" p)) imports) seedDeps seedIndex)

; (:m :ref ABSORB-CHECKER-MSGS :do "loadModuleDepsFrom! with the importer's (alias path) pairs, so an unresolved import names the alias the importer wrote")
fn ! loadModuleDepsAliased! roots: (List String) imports: (List (Pair String String)) seedDeps: (Map String ModuleSummary) seedIndex: ModIndex -> ModuleClosure
  (let [(importers (fold (fn [(acc (List String)) (r String)] -> (List String) (match (realPath! r) ((some d) (listAppendOne acc (str d "/_"))) ((none) acc))) (list) roots))]
    (loadTop! importers imports true (ModuleClosure :deps seedDeps :paths (list) :unresolved (list) :errors (list) :errorDiags (list) :index seedIndex) (list)))

fn mapKeysSet m: (Map String ModuleSummary) -> (Map String Bool)
  (fold (fn [(acc (Map String Bool)) (k String)] -> (Map String Bool) (mapSet acc k true)) (mapEmpty) (mapKeys m))

fn mapValuesList m: (Map String String) -> (List String)
  (mapValues m)

fn isNullaryBuiltinType? resolved: String -> Bool
  (or (ty/isNumericType? resolved) (listContains? (list "String" "Bool" "Unit" "IoError" "N" "Bytes" "ProcessOutput" "SpawnedProc" "PlatformInfo" "Rusage" "FileStat" "F64Array" "I8Array" "I64Array" "ParquetHandle" "Handle" "Any" "LinkStat" "Keyword" ":inferredUnit") resolved))

fn isKnownBuiltinType? name: String -> Bool
  (let [(resolved (ty/resolveTypeAlias name))] (or (isNullaryBuiltinType? resolved) (or (or (= resolved "List") (or (= resolved "Option") (= resolved "Result"))) (or (= resolved "Map") (or (= resolved "HashMap") (or (= resolved "Pair") (or (= resolved "PreludeTree") (or (= resolved "PreludeMap") (= resolved "Buf")))))))))

fn builtinTypeArity name: String -> (Option Int64)
  (let [(resolved (ty/resolveTypeAlias name))] (cond ((= resolved "List") (some 1)) ((= resolved "Option") (some 1)) ((= resolved "Result") (some 2)) ((= resolved "Map") (some 2)) ((= resolved "HashMap") (some 2)) ((= resolved "Pair") (some 2)) ((= resolved "PreludeTree") (some 2)) ((= resolved "PreludeMap") (some 2)) ((= resolved "Buf") (some 1)) ((isNullaryBuiltinType? resolved) (some 0)) (else (none))))

fn checkTypeTrees ts: (List ty/Type) bound: (Map String Bool) mod: ModuleSummary deps: DepIndex where: String path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (fold (fn [(a (List ty/Diagnostic)) (item ty/Type)] -> (List ty/Diagnostic) (checkTypeTreeIx item bound mod deps where path a)) acc ts)

fn importedTypeArity name: String mod: ModuleSummary deps: DepIndex -> (Option Int64)
  (fold
    (fn [(acc (Option Int64)) (mpath String)] -> (Option Int64)
      (match acc
        ((some _) acc)
        ((none)
         (match (resolveDepIn mpath deps)
           ((err _) (none))
           ((ok target)
            (if (or (listContains? target.exportedTypes name) (listContains? target.exports name))
              (match (modSchema target name)
                ((some schema) (some (listLength schema.typevars)))
                ((none)
                 (match (modEnum target name)
                   ((some enum) (some (listLength enum.typevars)))
                   ((none) (none)))))
              (none)))))))
    (none)
    (mapValues mod.imports))

fn dottedTypeDiag t: ty/Type where: String path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (match t
    ((ty/tyCon name _ _ _)
      (if (stringContains? name ".")
        (cons (makeDiag "ERR_TYPE_FIELD" (str "a dotted name in type position reads as field access (" name ") in " where ": write alias/Type for an imported type") path) acc)
        acc))
    (_ acc))

fn dottedTypeTree t: ty/Type where: String path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (match t
    ((ty/tyCon _ args _ _) (fold (fn [(a (List ty/Diagnostic)) (item ty/Type)] -> (List ty/Diagnostic) (dottedTypeTree item where path a)) (dottedTypeDiag t where path acc) args))
    ((ty/tyFun params ret) (dottedTypeTree ret where path (fold (fn [(a (List ty/Diagnostic)) (item ty/Type)] -> (List ty/Diagnostic) (dottedTypeTree item where path a)) acc params)))
    (_ acc))

fn checkTypeTreeIx t: ty/Type bound: (Map String Bool) mod: ModuleSummary deps: DepIndex where: String path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (checkTypeTreeAt t bound mod deps where path (dottedTypeDiag t where path acc))

fn checkTypeTreeAt t: ty/Type bound: (Map String Bool) mod: ModuleSummary deps: DepIndex where: String path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (match (chainedTypeTarget t mod deps)
    ((some p) (checkTypeTreeAt (pairFirst p) bound (pairSecond p) deps where path (checkTypeTrees (typeArgsOf t) bound mod deps where path acc)))
    ((none) (checkTypeTreeLocal t bound mod deps where path acc)))

fn typeArgsOf t: ty/Type -> (List ty/Type)
  (match t ((ty/tyCon _ args _ _) args) (_ (list)))

fn chainedTypeTarget t: ty/Type mod: ModuleSummary deps: DepIndex -> (Option (Pair ty/Type ModuleSummary))
  (match t
    ((ty/tyCon name args optMod optShown)
     (let [(parts (stringSplit (optionOr optShown "") "/"))]
       (if (< (listLength parts) 3) (none)
         (match (modImport mod (optionOr (listHead parts) ""))
           ((none) (none))
           ((some mpath)
            (match (resolveDepIn mpath deps)
              ((err _) (none))
              ((ok target)
               (let [(rest (safeTail parts))]
                 (some (pair (ty/tyCon (optionOr (listGet rest 1) name) (map (fn [(a ty/Type)] -> ty/Type (ty/tyVar 0 "any")) args) (listHead rest) (some (stringJoin rest "/"))) target))))))))))
    (_ (none)))

fn checkTypeTreeLocal t: ty/Type bound: (Map String Bool) mod: ModuleSummary deps: DepIndex where: String path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (match t
    ((ty/tyCon name args optMod optShown)
     (match optMod
       ((some _) (checkTypeTreeRaw t bound mod deps where path acc))
       ((none)
        (match (importedTypeArity name mod deps)
          ((none) (checkTypeTreeRaw t bound mod deps where path acc))
          ((some expected)
           (let [(checked (checkTypeTrees args bound mod deps where path acc))]
             (if (= expected (listLength args)) checked
               (cons (makeDiag "type-arity" (str name " in " where " takes " (stringFromInt64 expected) " type argument(s), given " (stringFromInt64 (listLength args))) path) checked))))))))
    (_ (checkTypeTreeRaw t bound mod deps where path acc)))

fn checkTypeTreeRaw t: ty/Type bound: (Map String Bool) mod: ModuleSummary deps: DepIndex where: String path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (match t ((ty/tyVar _ _) acc) ((ty/tyFun params ret) (let [(acc1 (checkTypeTrees params bound mod deps where path acc))] (checkTypeTreeIx ret bound mod deps where path acc1))) ((ty/tyCon name args optMod optShown) (let [(accArgs (checkTypeTrees args bound mod deps where path acc)) (givenArity (listLength args)) (expectedArity (match optMod ((some alias) (match (modImport mod alias) ((some mpath) (match (resolveDepIn mpath deps) ((ok target) (match (modSchema target name) ((some s) (some (listLength s.typevars))) ((none) (match (modEnum target name) ((some e) (some (listLength e.typevars))) ((none) (none)))))) ((err _) (none)))) ((none) (none)))) ((none) (if (mapHas? bound name) (some 0) (match (modSchema mod name) ((some s) (some (listLength s.typevars))) ((none) (match (modEnum mod name) ((some e) (some (listLength e.typevars))) ((none) (builtinTypeArity name))))))))) (accArity (match expectedArity ((some exp) (if (not (= exp givenArity)) (cons (makeDiag "type-arity" (str name " in " where " takes " (stringFromInt64 exp) " type argument(s), given " (stringFromInt64 givenArity)) path) accArgs) accArgs)) ((none) accArgs)))] (match optMod ((some alias) (match (modImport mod alias) ((none) (cons (makeDiag "rule-9" (str alias "/" name ": alias " alias " is not imported") path) accArity)) ((some mpath) (match (resolveDepIn mpath deps) ((err _) accArity) ((ok target) (if (not (listContains? target.exportedTypes name)) (cons (makeDiag "rule-9" (str "ERR_NOT_EXPORTED: " name " is not an exported type of " target.name) path) accArity) accArity)))))) ((none) (if (or (isKnownBuiltinType? name) (or (mapHas? bound name) (or (mapHas? mod.schemas name) (mapHas? mod.enums name)))) accArity (cons (makeDiag "rule-10" (str name " in " where " is neither a known type nor bound in { }") path) accArity)))))))

fn checkPublicTypeTrees ts: (List ty/Type) bound: (Map String Bool) mod: ModuleSummary where: String path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (fold (fn [(a (List ty/Diagnostic)) (item ty/Type)] -> (List ty/Diagnostic) (checkPublicTypeTree item bound mod where path a)) acc ts)

fn checkPublicTypeTree t: ty/Type bound: (Map String Bool) mod: ModuleSummary where: String path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (match t ((ty/tyVar _ _) acc) ((ty/tyFun params ret) (let [(acc1 (checkPublicTypeTrees params bound mod where path acc))] (checkPublicTypeTree ret bound mod where path acc1))) ((ty/tyCon name args optMod optShown) (let [(accArgs (checkPublicTypeTrees args bound mod where path acc))] (match optMod ((some _) accArgs) ((none) (if (or (mapHas? bound name) (listContains? mod.exportedTypes name)) accArgs (if (or (mapHas? mod.schemas name) (mapHas? mod.enums name)) (cons (makeDiag "rule-13" (str name " in " where " is declared here and not exported") path) accArgs) accArgs)))))))

fn addStringsToSet acc: (Map String Bool) xs: (List String) -> (Map String Bool)
  (fold (fn [(m (Map String Bool)) (x String)] -> (Map String Bool) (mapSet m x true)) acc xs)

fn listToSet xs: (List String) -> (Map String Bool)
  (addStringsToSet (mapEmpty) xs)

; (:m :ref MATCH-PARITY :do "a case name belongs to one enum per module: caseOwner and the lowering's constructor table each hold one entry per name, so a second enum declaring it silently takes the name over inside the module, and an importer saw one owner in the checker and two declarations in the lowering (ERR_LOWER_UNKNOWN_CONSTRUCTOR at build); there is no spelling that selects one of them, so the declaration is the error")
fn duplicateCaseDiags mod: ModuleSummary path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (let [(enumNames (listSort (mapKeys mod.enums)))
        (owners (fold (fn [(m (Map String (List String))) (ename String)] -> (Map String (List String))
                        (fold (fn [(m2 (Map String (List String))) (c CaseSummary)] -> (Map String (List String))
                                (let [(seen (optionOr (mapGet m2 c.name) (list)))] (if (listContains? seen ename) m2 (mapSet m2 c.name (listAppend seen (list ename))))))
                              m (match (modEnum mod ename) ((some e) e.cases) ((none) (list)))))
                      (mapEmpty) enumNames))]
    (fold (fn [(ds (List ty/Diagnostic)) (cname String)] -> (List ty/Diagnostic)
            (let [(enums (optionOr (mapGet owners cname) (list)))]
              (if (> (listLength enums) 1)
                (cons (makeDiag "ERR_DUPLICATE_CASE" (str "case " cname " is declared by enums " (stringJoin enums " and ") " of this module; a case name belongs to one enum per module, rename it in all but one") path) ds)
                ds)))
          acc (listSort (mapKeys owners))))

fn checkModuleRules mod: ModuleSummary poses: (Map String (Pair Int64 Int64)) path: String -> (List ty/Diagnostic)
  (let [(d2 (fold (fn [(acc (List ty/Diagnostic)) (exp String)] -> (List ty/Diagnostic) (if (mapHas? mod.caseOwner exp) acc (match (modFun mod exp) ((some _) acc) ((none) (cons (makeDiag "rule-2" (str exp " is exported but not defined in this module") path) acc))))) (list) mod.exports)) (d3 (fold (fn [(acc (List ty/Diagnostic)) (tname String)] -> (List ty/Diagnostic) (if (and (not (mapHas? mod.schemas tname)) (not (mapHas? mod.enums tname))) (cons (makeDiag "rule-2" (str tname " is exported as a type but not defined as a schema or enum in this module") path) acc) acc)) d2 mod.exportedTypes))] (duplicateCaseDiags mod path d3))

fn checkCycleDfs cur: String stack: (List String) visited: (Map String Bool) deps: DepIndex modImports: (Map String String) path: String -> (Option (List String))
  (let [(targets (if (= cur (pairSecond (pair "" ""))) (mapValuesList modImports) (match (resolveDepIn cur deps) ((ok s) (mapValuesList s.imports)) ((err _) (list)))))] (checkCycleEdges targets stack visited deps modImports path))

fn depName deps: DepIndex key: String -> String
  (match (resolveDepIn key deps) ((ok s) (if (stringEmpty? s.name) key s.name)) ((err _) key))

fn closesAtRoot? stack: (List String) deps: DepIndex target: String -> Bool
  (let [(root (optionOr (listHead stack) ""))] (and (not (stringEmpty? root)) (= (depName deps target) root)))

fn checkCycleEdges edges: (List String) stack: (List String) visited: (Map String Bool) deps: DepIndex modImports: (Map String String) path: String -> (Option (List String))
  (match (listHead edges) ((none) (none)) ((some edgeTarget) (let [(rest (safeTail edges))] (if (or (= (optionOr (listHead stack) "") edgeTarget) (closesAtRoot? stack deps edgeTarget)) (some (listAppendOne stack edgeTarget)) (if (or (listContains? stack edgeTarget) (mapHas? visited edgeTarget)) (checkCycleEdges rest stack visited deps modImports path) (let [(subRes (checkCycleDfs edgeTarget (listAppendOne stack edgeTarget) (mapSet visited edgeTarget true) deps modImports path))] (match subRes ((some cyc) (some cyc)) ((none) (checkCycleEdges rest stack visited deps modImports path)))))))))

fn checkUnresolvedImportsStep mod: ModuleSummary deps: DepIndex path: String aliases: (List String) acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (match (listHead aliases) ((none) acc) ((some alias) (let [(rest (safeTail aliases)) (mpath (optionOr (modImport mod alias) ""))] (if (or (= mpath "") (= mpath "sys")) (checkUnresolvedImportsStep mod deps path rest acc) (match (resolveDepIn mpath deps) ((ok _) (checkUnresolvedImportsStep mod deps path rest acc)) ((err errMsg) (let [(code (if (stringStartsWith? errMsg "ERR_AMBIGUOUS_MODULE") "ERR_AMBIGUOUS_MODULE" "unresolved-import")) (msg (if (stringStartsWith? errMsg "ERR_AMBIGUOUS_MODULE") errMsg (str "no module " mpath " on the search path")))] (checkUnresolvedImportsStep mod deps path rest (cons (makeDiag code msg path) acc)))))))))

fn checkImportsAndCycles mod: ModuleSummary deps: DepIndex path: String -> (List ty/Diagnostic)
  (let [(aliases (mapKeys mod.imports)) (unres (checkUnresolvedImportsStep mod deps path aliases (list))) (cycleOpt (checkCycleDfs "" (list mod.name) (mapEmpty) deps mod.imports path))] (match cycleOpt ((some cyc) (cons (makeDiag "rule-11" (str "import cycle: " (stringJoin (map (fn [(k String)] -> String (depName deps k)) cyc) " -> ")) path) unres)) ((none) unres)))

fn checkExportClosure mod: ModuleSummary path: String -> (List ty/Diagnostic)
  (let [(fDiags (fold (fn [(acc (List ty/Diagnostic)) (fname String)] -> (List ty/Diagnostic) (match (modFun mod fname) ((some f) (let [(bset (listToSet f.typevars)) (pDiags (fold (fn [(pacc (List ty/Diagnostic)) (p (Pair String String))] -> (List ty/Diagnostic) (let [(pty (ty/parseTypeStr (pairSecond p) (list)))] (checkPublicTypeTree pty bset mod (str "exported function " fname) path pacc))) acc f.params)) (rty (ty/parseTypeStr f.ret (list)))] (checkPublicTypeTree rty bset mod (str "exported function " fname) path pDiags))) ((none) acc))) (list) mod.exports)) (sDiags (fold (fn [(acc (List ty/Diagnostic)) (sname String)] -> (List ty/Diagnostic) (match (modSchema mod sname) ((some s) (let [(bset (listToSet s.typevars))] (fold (fn [(facc (List ty/Diagnostic)) (f FieldSummary)] -> (List ty/Diagnostic) (let [(fty (ty/parseTypeStr f.type (list)))] (checkPublicTypeTree fty bset mod (str "exported field " sname "." f.name) path facc))) acc s.fields))) ((none) acc))) fDiags mod.exportedTypes)) (eDiags (fold (fn [(acc (List ty/Diagnostic)) (ename String)] -> (List ty/Diagnostic) (match (modEnum mod ename) ((some e) (let [(bset (listToSet e.typevars))] (fold (fn [(cacc (List ty/Diagnostic)) (c CaseSummary)] -> (List ty/Diagnostic) (fold (fn [(pacc (List ty/Diagnostic)) (p (Pair String String))] -> (List ty/Diagnostic) (let [(pty (ty/parseTypeStr (pairSecond p) (list)))] (checkPublicTypeTree pty bset mod (str "case " c.name " of exported " ename) path pacc))) cacc c.params)) acc e.cases))) ((none) acc))) sDiags mod.exportedTypes))] eDiags)

fn checkTypeAnnotations mod: ModuleSummary deps: DepIndex poses: (Map String (Pair Int64 Int64)) path: String -> (List ty/Diagnostic)
  (let [(dFuns (fold (fn [(acc (List ty/Diagnostic)) (f FunSummary)] -> (List ty/Diagnostic) (let [(bset (listToSet f.typevars)) (pDiags (fold (fn [(pacc (List ty/Diagnostic)) (p (Pair String String))] -> (List ty/Diagnostic) (let [(pty (ty/parseTypeStr (pairSecond p) (list)))] (checkTypeTreeIx pty bset mod deps (str "function " f.name) path pacc))) (list) f.params)) (rty (ty/parseTypeStr f.ret (list)))] (listAppend (placeDiags (checkTypeTreeIx rty bset mod deps (str "function " f.name) path pDiags) (optionOr (mapGet poses f.name) (pair 1 1))) acc))) (list) (mapValues mod.funs))) (dSchemas (fold (fn [(acc (List ty/Diagnostic)) (s SchemaSummary)] -> (List ty/Diagnostic) (let [(bset (listToSet s.typevars))] (fold (fn [(facc (List ty/Diagnostic)) (f FieldSummary)] -> (List ty/Diagnostic) (let [(fty (ty/parseTypeStr f.type (list)))] (checkTypeTreeIx fty bset mod deps (str "field " s.name "." f.name) path facc))) acc s.fields))) dFuns (mapValues mod.schemas))) (dEnums (fold (fn [(acc (List ty/Diagnostic)) (e EnumSummary)] -> (List ty/Diagnostic) (let [(bset (listToSet e.typevars))] (fold (fn [(cacc (List ty/Diagnostic)) (c CaseSummary)] -> (List ty/Diagnostic) (fold (fn [(pacc (List ty/Diagnostic)) (p (Pair String String))] -> (List ty/Diagnostic) (let [(pty (ty/parseTypeStr (pairSecond p) (list)))] (checkTypeTreeIx pty bset mod deps (str "case " c.name) path pacc))) cacc c.params)) acc e.cases))) dSchemas (mapValues mod.enums)))] dEnums)

fn hostEffectfulName? name: String -> Bool
  (or (= name "cpuCount") (or (= name "dirCreate") (or (= name "dirList") (or (= name "envGet") (or (= name "envList") (or (= name "eprintln") (or (= name "fdClose") (or (= name "fdNonBlocking") (or (= name "fdPoll") (or (= name "fdRead") (or (= name "fdWrite") (or (= name "fileAppend") (or (= name "fileChmod") (or (= name "fileCreateExclusive") (or (= name "fileFsync") (or (= name "fileLock") (or (= name "fileLockAt") (or (= name "fileLockWait") (or (= name "fileLstat") (or (= name "fileReadAt") (or (= name "fileReadBytes") (or (= name "fileReadlink") (or (= name "fileReadRange") (or (= name "fileReadString") (or (= name "fileStat") (or (= name "fileUtime") (or (= name "fileWrite") (or (= name "fileWriteAt") (or (= name "getHomeDir") (or (= name "localDate") (or (= name "monotonicNs") (or (= name "nowNs") (or (= name "parquetKvMetadata") (or (= name "parquetOpen") (or (= name "parquetReadF64") (or (= name "parquetReadI64") (or (= name "parquetReadI8") (or (= name "pathRemove") (or (= name "pathRename") (or (= name "pathSymlink") (or (= name "platformInfo") (or (= name "print") (or (= name "println") (or (= name "procAlive?") (or (= name "processRun") (or (= name "processSpawn") (or (= name "processWait") (or (= name "procExecv") (or (= name "procExePath") (or (= name "procKill") (or (= name "procPoll") (or (= name "procRusage") (or (= name "procSelf") (or (= name "procSpawnv") (or (= name "procWaitAny") (or (= name "procWaitPid") (or (= name "realPath") (or (= name "sleepMs") (or (= name "sockAccept") (or (= name "sockLocalPort") (or (= name "tcpConnect") (or (= name "tcpListen") (or (= name "unixConnect") (= name "unixListen"))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))

fn isEffectfulBuiltin? name: String -> Bool
  (or (= name "foreign") (or (hostEffectfulName? name) (effectfulValueBuiltin? name)))

fn effectfulValueBuiltin? name: String -> Bool
  (or (listContains? (list "tcpListen" "tcpConnect" "sockAccept" "sockLocalPort" "unixListen" "unixConnect" "unixSocketPair" "sockSendFd" "sockRecvFd") name) (or (or (= name "println") (or (= name "print") (= name "eprintln"))) (or (or (= name "fileWrite") (or (= name "file-append") (or (= name "fileAppend") (or (= name "fileLock") (= name "fileLockWait"))))) (or (= name "fileExists?") (or (= name "read-line") (or (= name "read-all") (or (= name "dirList") (or (= name "execCmd") (= name "fileStat")))))))))

; (:m :ref HLFIXB :do "partial is a lowering-stage special form (asl-ir/lower.asl nameArity treats it as arity -1, variadic, not a regular call) with no fixed-shape type: (partial f a1 .. an) fixes the first n params of f and returns a function over the rest, a shape builtinSig's fixed param-list/single-return format cannot express; recognized here as a special form like try/do/when so it is not flagged unbound, paired with check.asl's genericSig giving it a fresh any-kind metavariable result instead of a false signature")
fn isSpecialForm? name: String -> Bool
  (or (or (= name "let") (or (= name "with") (or (= name "if") (= name "cond")))) (or (or (= name "try") (or (= name "fn") (= name "match"))) (or (or (= name "module") (or (= name "defun") (= name "defschema"))) (or (= name "defenum") (or (= name "do") (or (= name "some") (or (= name "none") (or (= name "assert") (or (= name "refute") (or (= name "when") (or (= name "unless") (or (= name "partial") (or (= name "Buf") (or (= name "wrap") (= name "clamp")))))))))))))))

fn isPreludeTag? name: String -> Bool
  (or (or (= name "some") (or (= name "none") (= name "ok"))) (or (or (= name "err") (or (= name "list") (= name "cons"))) (or (= name "pair") (or (or (= name "notFound") (or (= name "permissionDenied") (= name "alreadyExists"))) (or (or (= name "invalidPath") (= name "interrupted")) (= name "other"))))))

fn cleanNumSign v: String -> String
  (if (and (or (stringStartsWith? v "+") (stringStartsWith? v "-")) (> (stringLength v) 1)) (sliceFrom v 1) v)

fn isLiteralAtom? v: String -> Bool
  (if (or (stringStartsWith? v "\"") (or (= v "true") (or (= v "false") (= v "()")))) true (let [(s (cleanNumSign v))] (if (stringEmpty? s) false (stringContains? "0123456789" (firstCharStr s)))))

fn keywordCallHeadDiag headTok: String path: String -> (Option ty/Diagnostic)
  (if (stringStartsWith? headTok ":") (some (makeDiag "kw-call" (str headTok " is a keyword literal, not callable; write (SchemaName " headTok " ...) for a record, or {" (sliceFrom headTok 1) " ...} in ASN data") path)) (none))

fn splitQual s: String -> (Pair String String)
  (let [(parts (stringSplit s "/"))] (pair (optionOr (listGet parts 0) "") (optionOr (listGet parts 1) "")))

fn enumFamily m: ModuleSummary ename: String -> (Option (Pair String (List String)))
  (match (modEnum m ename) ((some esum) (some (pair (str m.name "/" ename) (map (fn [(c CaseSummary)] -> String c.name) esum.cases)))) ((none) (none)))

fn findUnqualifiedCaseInDeps head: String mod: ModuleSummary deps: DepIndex -> (Option (Pair String (List String)))
  (fold (fn [(acc (Option (Pair String (List String)))) (mpath String)] -> (Option (Pair String (List String)))
          (match acc
            ((some _) acc)
            ((none)
             (match (resolveDepIn mpath deps)
               ((ok target)
                (match (mapGet target.exportedCases head)
                  ((some ename) (enumFamily target ename))
                  ((none) (none))))
               ((err _) (none))))))
        (none)
        (mapValues mod.imports))

; (:m :ref CHECKER-R1GAPS :do "findUnqualifiedCaseInDeps stops at the first dep that exports a bare case name, so two imported enums sharing a case name (sh/dot and mk/dot) silently resolve to whichever import the fold visits first, and the call-head arity lookup never even reaches that shared logic (it only consults mod.caseOwner, which holds this module's OWN enums, so an imported bare case falls through to any same-named builtin instead, as seen with dot vs the F64Array dot-product builtin even in the single-import, unambiguous case); findUnqualifiedCaseSites collects every dep module that exports the name, with no early exit, pairing each with its case's own arity (computed from that dep's own enum, not a guess), so the call site can tell a genuine single match (resolve to that arity) from an ambiguous one (report ERR_AMBIGUOUS_SYMBOL instead of guessing or mis-attributing the diagnostic to an unrelated builtin) from no match at all (fall through to the builtin table as before)")
fn findUnqualifiedCaseSites head: String mod: ModuleSummary deps: DepIndex -> (List (Pair String (Option Int64)))
  (fold (fn [(acc (List (Pair String (Option Int64)))) (mpath String)] -> (List (Pair String (Option Int64)))
          (match (resolveDepIn mpath deps)
            ((ok target)
             (match (mapGet target.exportedCases head)
               ((some ename) (listAppend acc (list (pair target.name (enumCaseArity target ename head)))))
               ((none) acc)))
            ((err _) acc)))
        (list)
        (mapValues mod.imports))

fn unionForTag head: String mod: ModuleSummary deps: DepIndex -> (Option (Pair String (List String)))
  (if (= head "pair") (some (pair "Pair" (list "pair"))) (unionForTagRaw head mod deps))

; (:m :ref CHECKER-R1GAPS :do "visibleHidesPrivateCtorTest: a bare case name can collide across two deps, one exporting it and one not (pub/Shade exports sealed, priv/Other also owns a private sealed) - the earlier fold reported ERR_NOT_EXPORTED off the first unexported owner it found, regardless of a sibling dep legitimately exporting the same bare name, which is wrong once this check started running on bare pattern atoms too (gap-4 wiring); a name any dep already exports resolves there and is never flagged against an unrelated private owner of the same name")
fn anyDepExportsCase? head: String mod: ModuleSummary deps: DepIndex -> Bool
  (listAny? (fn [(mpath String)] -> Bool
              (match (resolveDepIn mpath deps)
                ((ok target) (mapHas? target.exportedCases head))
                ((err _) false)))
            (mapValues mod.imports))

fn unexportedCaseModule head: String mod: ModuleSummary deps: DepIndex -> (Option String)
  (if (anyDepExportsCase? head mod deps) (none)
    (fold (fn [(acc (Option String)) (mpath String)] -> (Option String)
            (match acc
              ((some _) acc)
              ((none)
               (match (resolveDepIn mpath deps)
                 ((ok target) (if (and (mapHas? target.caseOwner head) (not (mapHas? target.exportedCases head))) (some target.name) (none)))
                 ((err _) (none))))))
          (none)
          (mapValues mod.imports)))

fn preludeUnionForTag head: String -> (Option (Pair String (List String)))
  (match (ty/preludeUnionCases head)
    ((none) (none))
    ((some uname)
     (cond ((= uname "Option") (some (pair "Option" (list "some" "none"))))
           ((= uname "Result") (some (pair "Result" (list "ok" "err"))))
           ((= uname "List") (some (pair "List" (list "list" "cons"))))
           ((= uname "IoError") (some (pair "IoError" (list "notFound" "permissionDenied" "alreadyExists" "invalidPath" "interrupted" "other"))))
           ((= uname "PreludeTree") (some (pair "PreludeTree" (list "preludeLeaf" "preludeNode"))))
           (else (none)))))

fn importedUnionForTag head: String mod: ModuleSummary deps: DepIndex -> (Option (Pair String (List String)))
  (if (not (isQualifiedName? head))
    (none)
    (let [(qp (splitQual head)) (alias (pairFirst qp)) (member (pairSecond qp))]
      (match (modImport mod alias)
        ((none) (none))
        ((some mpath)
         (match (resolveDepIn mpath deps)
           ((err _) (none))
           ((ok target)
            (match (mapGet target.exportedCases member)
              ((some ename) (enumFamily target ename))
              ((none) (match (mapGet target.caseOwner member)
                        ((some ename) (enumFamily target ename))
                        ((none) (none)))))))))))

fn unionForTagRaw head: String mod: ModuleSummary deps: DepIndex -> (Option (Pair String (List String)))
  (match (mapGet mod.caseOwner head)
    ((some ename) (enumFamily mod ename))
    ((none)
      (match (importedUnionForTag head mod deps)
        ((some found) (some found))
        ((none)
         (if (mapHas? mod.funs head)
           (none)
           (match (preludeUnionForTag head)
             ((some found) (some found))
             ((none) (findUnqualifiedCaseInDeps head mod deps))))))))

fn armFamily arm: rd/SExpr bare: Bool mod: ModuleSummary deps: DepIndex -> String
  (match arm
    ((rd/sexprList parts)
     (match (listHead parts)
       ((none) "")
       ((some pat) (match pat
                     ((rd/sexprAtom v) (if bare (match (unionForTag v mod deps) ((some u) (pairFirst u)) ((none) "")) ""))
                     ((rd/sexprList items) (if bare "" (match (listHead items) ((some h) (match (unionForTag (rd/sexprHead h) mod deps) ((some u) (pairFirst u)) ((none) ""))) ((none) ""))))
                     (_ "")))))
    (_ ""))

fn matchFamilyIx arms: (List rd/SExpr) mod: ModuleSummary deps: DepIndex -> String
  (let [(firstOf (fn [(bare Bool)] -> String (fold (fn [(acc String) (arm rd/SExpr)] -> String (if (= acc "") (armFamily arm bare mod deps) acc)) "" arms)))
        (applied (firstOf false))]
    (if (= applied "") (firstOf true) applied))

fn ctorPatternAtomIx? pat: rd/SExpr family: String mod: ModuleSummary deps: DepIndex -> Bool
  (match pat
    ((rd/sexprAtom v) (and (!= family "") (match (unionForTag v mod deps) ((some u) (= (pairFirst u) family)) ((none) false))))
    (_ false))

fn catchallPatternAtom? pat: rd/SExpr family: String mod: ModuleSummary deps: DepIndex -> Bool
  (match pat
    ((rd/sexprAtom v) (if (or (= v "_") (= v "else")) true (if (or (isLiteralAtom? v) (stringStartsWith? v ":")) false (if (some? (unexportedCaseModule v mod deps)) false (not (ctorPatternAtomIx? pat family mod deps))))))
    (_ false))

; (:m :ref CHECKER-R1GAPS :do "a bare match-arm pattern naming an unexported enum case (Secret.sealed, exported only via its module's own :x list, not this one) is neither a known union tag (ctorPatternAtomIx? false, since unionForTag only sees exported cases) nor a literal or wildcard, so extractPattern's atom branch silently treated it as a fresh variable binding and catchallPatternAtom? silently counted it as a catch-all, producing a spurious unreachable-arm diagnostic on any arm after it instead of ERR_NOT_EXPORTED on the arm itself; unexportedBareCasePatternIx finds the owning dep via the same unexportedCaseModule helper the qualified and list-pattern paths already use, so the match-handling fold can report the real diagnostic and record the name for exhaustiveness instead of treating it as a binding")
fn unexportedBareCasePatternIx pat: rd/SExpr mod: ModuleSummary deps: DepIndex -> (Option (Pair String String))
  (match pat
    ((rd/sexprAtom v) (if (or (or (= v "_") (isLiteralAtom? v)) (mapHas? mod.funs v)) (none) (match (unexportedCaseModule v mod deps) ((some mname) (some (pair v mname))) ((none) (none)))))
    (_ (none)))

fn armPatternOf arm: rd/SExpr -> rd/SExpr
  (match arm
    ((rd/sexprList armParts) (match (listHead armParts) ((some p) p) ((none) (rd/makeAtom "_"))))
    (_ (rd/makeAtom "_")))

fn elseKeywordPatternAtom? pat: rd/SExpr -> Bool
  (match pat
    ((rd/sexprAtom v) (= v ":else"))
    (_ false))

fn unreachableArmDiagsIx arms: (List rd/SExpr) family: String mod: ModuleSummary deps: DepIndex path: String seenCatchall: Bool -> (List ty/Diagnostic)
  (unreachableArmsAfter arms family mod deps path seenCatchall (list))

; (:m :ref MATCH-BY-SCRUTINEE :do "an arm is unreachable when an earlier arm matches every value it matches: the same constructor with, field by field, a name or _ or the same literal or a pattern that covers it, or the same constructor as an atom or as its zero-field list (red and (red)), and the message names that earlier arm; the lowering rejects such a repeat (ERR_LOWER_DUPLICATE_ARM) or never takes it, so the checker reports it first, nested fields included")
fn fieldCovers? q: rd/SExpr p: rd/SExpr -> Bool
  (match q
    ((rd/sexprAtom v) (if (or (= v "_") (not (or (isLiteralAtom? v) (stringStartsWith? v ":")))) true (match p ((rd/sexprAtom w) (= v w)) (_ false))))
    ((rd/sexprList _) (listCovers? q p))
    (_ false))

fn listCovers? q: rd/SExpr p: rd/SExpr -> Bool
  (match q
    ((rd/sexprList qs)
     (match p
       ((rd/sexprList ps) (and (= (listLength qs) (listLength ps))
                               (and (not (stringEmpty? (rd/sexprHead q))) (and (= (rd/sexprHead q) (rd/sexprHead p))
                                    (listAll? (fn [(f (Pair rd/SExpr rd/SExpr))] -> Bool (fieldCovers? (pairFirst f) (pairSecond f))) (zip (safeTail qs) (safeTail ps)))))))
       (_ false)))
    (_ false))

fn armCovers? q: rd/SExpr p: rd/SExpr family: String mod: ModuleSummary deps: DepIndex -> Bool
  (match q
    ((rd/sexprAtom v) (match p
                        ((rd/sexprAtom w) (and (= v w) (ctorPatternAtomIx? q family mod deps)))
                        ((rd/sexprList ps) (and (= (listLength ps) 1) (and (= (rd/sexprHead p) v) (ctorPatternAtomIx? q family mod deps))))
                        (_ false)))
    ((rd/sexprList qs) (match p
                         ((rd/sexprAtom w) (and (= (listLength qs) 1) (and (= (rd/sexprHead q) w) (ctorPatternAtomIx? p family mod deps))))
                         (_ (listCovers? q p))))
    (_ false))

fn unreachableArmsAfter arms: (List rd/SExpr) family: String mod: ModuleSummary deps: DepIndex path: String seenCatchall: Bool earlier: (List rd/SExpr) -> (List ty/Diagnostic)
  (match (listHead arms)
    ((none) (list))
    ((some arm)
     (let [(rest (safeTail arms))
           (pat (armPatternOf arm))
           (isCatchall (catchallPatternAtom? pat family mod deps))
           (covered (listFind (fn [(q rd/SExpr)] -> Bool (armCovers? q pat family mod deps)) earlier))
           (dUnreach (cond
                       (seenCatchall (list (makeDiag "unreachable-arm" "mt arm is unreachable: an earlier arm already binds everything" path)))
                       ((some? covered) (list (makeDiag "unreachable-arm" (str "mt arm " (rd/renderSexpr pat) " is unreachable: the earlier arm " (rd/renderSexpr (optionOr covered pat)) " already matches every value it matches") path)))
                       (else (list))))
           (d (if (elseKeywordPatternAtom? pat) (cons (makeDiag "else-keyword" "mt pattern :else is a keyword literal, not the catch-all; use else or _" path) dUnreach) dUnreach))]
       (listAppend d (unreachableArmsAfter rest family mod deps path (or seenCatchall isCatchall) (listAppend earlier (list pat)))))))

fn invalidArmHead pat: rd/SExpr mod: ModuleSummary path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (match pat
    ((rd/sexprAtom v) (if (or (mapHas? mod.funs v) (or (and (some? (ty/builtinSig v)) (not (or (isPreludeTag? v) (some? (ty/preludeUnionCases v))))) (listContains? (list "do" "begin" "if" "cond" "let" "match" "when" "unless" "fn" "lambda" "assert" "refute" "and" "or" "not") v))) (cons (makeDiag "ERR_INVALID_MT_ARM" "mt arm has an invalid pattern head" path) acc) acc))
    (_ acc))

; (:m :ref CHECK-LOWER-CONSTRUCTOR :do "the lowering resolves an applied pattern head only against this module's cases, the prelude cases some none ok err, an alias/case of an import, and a bare case that exactly one enum of the direct imports declares, exported or not; every other head is its ERR_LOWER_UNKNOWN_CONSTRUCTOR, so the checker reports the same heads first: a list pattern ([a b], (list a b), (cons h t)), which the checker types as a List union but the lowering has no form for, and a bare case that two imported modules declare, where the checker picked the first exporter; the pattern text after 'in a match pattern: ' is what check.asl reads back to place the diagnostic")
fn bareCaseOwners head: String mod: ModuleSummary deps: DepIndex -> (List (Pair String String))
  (fold (fn [(acc (List (Pair String String))) (alias String)] -> (List (Pair String String))
          (match (resolveDepIn (optionOr (mapGet mod.imports alias) "") deps)
            ((ok target) (if (and (mapHas? target.caseOwner head) (not (listAny? (fn [(p (Pair String String))] -> Bool (= (pairSecond p) target.name)) acc)))
                           (listAppend acc (list (pair alias target.name)))
                           acc))
            ((err _) acc)))
        (list)
        (listSort (mapKeys mod.imports)))

; (:m :ref MATCH-PARITY :do "one precedence for a bare name, the one type inference (lookupSymbolType) and the lowering already follow: a local binding, then this module's own functions and cases, then the prelude (builtins, generic aliases, the prelude cases), and only then a case that exactly one enum of the direct imports declares; an import never shadows the prelude, its case is written alias/case")
fn preludeShadows? head: String -> Bool
  (or (= head "pair") (or (some? (ty/preludeUnionCases head)) (or (ty/genericMulti? head) (some? (ty/builtinSig (ty/genericSigName head))))))

fn qualifiedSpellings head: String owners: (List (Pair String String)) -> String
  (stringJoin (map (fn [(p (Pair String String))] -> String (str (pairFirst p) "/" head)) owners) " or ")

fn unknownCtorDiag head: String pat: rd/SExpr why: String path: String -> ty/Diagnostic
  (makeDiag "ERR_UNKNOWN_CONSTRUCTOR" (str "unknown constructor '" head "' in a match pattern: " (rd/renderSexpr pat) " is " why) path)

fn listPatternWhy -> String
  "a list pattern, which the lowering has no form for; branch on listEmpty? or listLength of the matched list, or match (listHead ...) with some and none instead"

fn withUnknownCtorDiag pat: rd/SExpr mod: ModuleSummary deps: DepIndex path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (match pat
    ((rd/sexprVect _) (cons (unknownCtorDiag "list" pat (listPatternWhy) path) acc))
    ((rd/sexprList _)
     (let [(head (rd/sexprHead pat))]
       (cond
         ((or (stringEmpty? head) (or (isQualifiedName? head) (mapHas? mod.caseOwner head))) acc)
         ((or (= head "list") (= head "cons")) (cons (unknownCtorDiag head pat (listPatternWhy) path) acc))
         ((or (= head "pair") (some? (ty/preludeUnionCases head))) acc)
         (else (let [(owners (bareCaseOwners head mod deps))]
                 (cond
                   ((and (preludeShadows? head) (not (listEmpty? owners)))
                    (cons (unknownCtorDiag head pat (str "headed by a prelude builtin, which a case of an import (" (stringJoin (map pairSecond owners) ", ") ") never shadows, so the lowering has no constructor for it; qualify it: " (qualifiedSpellings head owners)) path) acc))
                   ((> (listLength owners) 1)
                    (cons (unknownCtorDiag head pat (str "declared by more than one import (" (stringJoin (map pairSecond owners) ", ") "), so the lowering resolves it to none of them; qualify it: " (qualifiedSpellings head owners)) path) acc))
                   (else acc)))))))
    (_ acc))

; (:m :ref MATCH-PARITY :do "a bare atom pattern is a constructor test only when it names a case of the matched enum; a name that more than one import declares is no constructor in the lowering (importedCtors drops it), which binds it as a catch-all, so (match s (spot 1) (dash 2)) answered 1 for dash; the checker picked the first exporter and called it a constructor test, so the atom is reported instead, with the same owners as the applied pattern; this module's own case, a prelude name and a name no import or only one import declares are left alone, and so is a name whose declaring enums are all other than the matched one, which binds the subject in both (CHECKER-foreignCtorPattern)")
fn bareCaseFamilies head: String mod: ModuleSummary deps: DepIndex -> (List String)
  (fold (fn [(acc (List String)) (alias String)] -> (List String)
          (match (resolveDepIn (optionOr (mapGet mod.imports alias) "") deps)
            ((ok target) (match (mapGet target.caseOwner head) ((some ename) (cons (str target.name "/" ename) acc)) ((none) acc)))
            ((err _) acc)))
        (list) (mapKeys mod.imports))

fn withAmbiguousAtomDiag pat: rd/SExpr family: String mod: ModuleSummary deps: DepIndex path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (match pat
    ((rd/sexprAtom v)
     (if (or (or (= v "_") (= v "else")) (or (isLiteralAtom? v) (or (stringStartsWith? v ":") (or (isQualifiedName? v) (or (mapHas? mod.caseOwner v) (or (mapHas? mod.funs v) (preludeShadows? v)))))))
       acc
       (let [(owners (bareCaseOwners v mod deps))]
         (if (and (> (listLength owners) 1) (listContains? (bareCaseFamilies v mod deps) family))
           (cons (unknownCtorDiag v pat (str "declared by more than one import (" (stringJoin (map pairSecond owners) ", ") "), so the lowering binds it as a name that matches every value; qualify it: " (qualifiedSpellings v owners)) path) acc)
           acc))))
    (_ acc))

fn extractPattern pat: rd/SExpr mod: ModuleSummary deps: DepIndex path: String accDiags: (List ty/Diagnostic) -> (Pair (Pair (List String) (Option String)) (List ty/Diagnostic))
  (match pat ((rd/sexprAtom v) (if (or (= v "_") (isLiteralAtom? v)) (pair (pair (list) (none)) accDiags) (pair (pair (list v) (none)) accDiags))) ((rd/sexprVect items) (let [(vRes (fold (fn [(acc (Pair (List String) (List ty/Diagnostic))) (sub rd/SExpr)] -> (Pair (List String) (List ty/Diagnostic)) (let [(subRes (extractPattern sub mod deps path (pairSecond acc)))] (pair (listAppend (pairFirst acc) (pairFirst (pairFirst subRes))) (pairSecond subRes)))) (pair (list) (withUnknownCtorDiag pat mod deps path accDiags)) items))] (pair (pair (pairFirst vRes) (none)) (pairSecond vRes)))) ((rd/sexprList items) (match (listHead items) ((none) (pair (pair (list) (none)) accDiags)) ((some h) (let [(headTok (rd/sexprHead h)) (subs (safeTail items)) (uInfo (unionForTag headTok mod deps))] (let [(dCheck (match uInfo ((some _) (withUnknownCtorDiag pat mod deps path accDiags)) ((none) (cons (if (mapHas? mod.funs headTok) (makeDiag "ERR_INVALID_MT_ARM" "mt arm has an invalid pattern head" path) (match (unexportedCaseModule headTok mod deps) ((some mname) (makeDiag "rule-9" (str "ERR_NOT_EXPORTED: " headTok " is not exported by " mname) path)) ((none) (makeDiag "rule-2" (str headTok " is not a case of any union") path)))) accDiags)))) (arityRes (fold (fn [(acc (Pair (List String) (List ty/Diagnostic))) (sub rd/SExpr)] -> (Pair (List String) (List ty/Diagnostic)) (let [(subRes (extractPattern sub mod deps path (pairSecond acc)))] (pair (listAppend (pairFirst acc) (pairFirst (pairFirst subRes))) (pairSecond subRes)))) (pair (list) dCheck) subs))] (pair (pair (pairFirst arityRes) (some headTok)) (pairSecond arityRes))))))))

; (:m :ref MATCH-BY-SCRUTINEE :do "arms still mix unions only where no enum is known for the scrutinee; a bare head that is a prelude case and also a case of an import enum then says which spelling selects the import case")
fn preludeArmHint heads: (List String) mod: ModuleSummary deps: DepIndex -> String
  (let [(named (filter (fn [(h String)] -> Bool (and (not (isQualifiedName? h)) (and (not (mapHas? mod.caseOwner h)) (some? (preludeUnionForTag h))))) (listSort (mapKeys (listToSet heads)))))]
    (stringJoin (listFlatMap (fn [(h String)] -> (List String)
                               (let [(owners (bareCaseOwners h mod deps))]
                                 (if (listEmpty? owners) (list)
                                   (list (str "; a bare " h " is the prelude " (pairFirst (optionOr (preludeUnionForTag h) (pair "" (list)))) " case, so for the case of the import qualify it: " (qualifiedSpellings h owners))))))
                             named)
                ""))

fn closedEnumFamily? family: String -> Bool
  (not (or (= family "Option") (or (= family "Result") (= family "List"))))

fn checkMatchExhaustiveness heads: (List String) mod: ModuleSummary deps: DepIndex path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (if (listEmpty? heads) acc (let [(firstHead (match (listHead heads) ((some h) h) ((none) ""))) (uFirst (unionForTag firstHead mod deps))] (match uFirst ((none) acc) ((some u1) (let [(u1Name (pairFirst u1)) (u1Cases (pairSecond u1)) (mixDiags (fold (fn [(a (List ty/Diagnostic)) (h String)] -> (List ty/Diagnostic) (match (unionForTag h mod deps) ((none) a) ((some uh) (if (not (= (pairFirst uh) u1Name)) (cons (makeDiag "rule-4" (str "arms mix unions: " u1Name ", " (pairFirst uh) (preludeArmHint heads mod deps)) path) a) a)))) (list) heads))] (if (not (listEmpty? mixDiags)) (listAppend mixDiags acc) (let [(bareHeads (map (fn [(h String)] -> String (if (stringContains? h "/") (let [(p (stringSplit h "/"))] (match (listGet p 1) ((some m) m) ((none) h))) h)) heads)) (missing (filter (fn [(c String)] -> Bool (not (listContains? bareHeads c))) u1Cases))] (if (and (not (listEmpty? missing)) (closedEnumFamily? u1Name)) (cons (makeDiag "rule-4" (str "match over enum " u1Name " misses variant(s): " (stringJoin missing " ")) path) acc) acc))))))))

; (:m :ref LL-SIZED-CHECK-2 :do "clamp has two shapes: the three-argument builtin and the two-argument integer conversion (clamp T x), which check.asl#convForm types")
fn hostOperatorArity? head: String given: Int64 -> Bool
  (cond ((or (= head "+") (= head "*")) (>= given 1)) ((= head "-") (= given 1)) ((= head "clamp") (= given 2)) (else false))

fn builtinVariadic? name: String -> Bool
  (match (ty/builtinSig (ty/genericSigName name))
    ((some bsig) (pairFirst (pairSecond bsig)))
    ((none) false))

fn fnHead? h: String mod: ModuleSummary deps: DepIndex -> Bool
  (if (isQualifiedName? h)
    (let [(qp (splitQual h))]
      (match (modImport mod (pairFirst qp))
        ((some mpath) (match (resolveDepIn mpath deps) ((ok target) (some? (modFun target (pairSecond qp)))) ((err _) false)))
        ((none) false)))
    (mapHas? mod.funs h))

; (:m :ref LL-SIZED-CHECK :do "a head that has a builtin signature is a call, not a record constructor: the sized conversions (U8 x) (I64 x) (F64 x) are PascalCase but build no record")
fn isCtorHead? h: String -> Bool
  (if (or (= h "Buf") (some? (ty/builtinSig h))) false (if (isPascalName? h) true (if (isQualifiedName? h) (isPascalName? (pairSecond (splitQual h))) false)))

fn findUnqualifiedSchemaInDeps head: String mod: ModuleSummary deps: DepIndex -> (Pair (Option SchemaSummary) (Option ty/Diagnostic))
  (fold (fn [(acc (Pair (Option SchemaSummary) (Option ty/Diagnostic))) (mpath String)] -> (Pair (Option SchemaSummary) (Option ty/Diagnostic))
          (match (pairFirst acc)
            ((some _) acc)
            ((none)
             (match (resolveDepIn mpath deps)
               ((ok target)
                (if (not (or (listContains? target.exportedTypes head) (listContains? target.exports head)))
                  acc
                  (match (modSchema target head)
                    ((some s) (pair (some s) (none)))
                    ((none) acc))))
               ((err _) acc)))))
        (pair (none) (none))
        (mapValues mod.imports))

fn extractCtorValExprs args: (List rd/SExpr) -> (List rd/SExpr)
  (match (listHead args) ((none) (list)) ((some _) (let [(valNode (secondExprEmpty args)) (rest (dropTwo args))] (cons valNode (extractCtorValExprs rest)))))

fn isBraceCloseTok? e: rd/SExpr -> Bool
  (match e ((rd/sexprAtom v) (= v "}")) (_ false))

fn stripTrailingBrace args: (List rd/SExpr) -> (List rd/SExpr)
  (if (listEmpty? args) args
    (let [(n (listLength args))]
      (if (isBraceCloseTok? (optionOr (listGet args (- n 1)) (rd/makeAtom ""))) (optionOr (listSlice args 0 (- n 1)) (list)) args)))

fn curlyMapValueExprs args: (List rd/SExpr) -> (List rd/SExpr)
  (extractCtorValExprs (stripTrailingBrace args))

fn exportedFn? target: ModuleSummary member: String -> Bool
  (or (listContains? target.exports member) (and (listContains? target.exportedTypes member) (some? (modFun target member))))

; (:m :ref ABSORB-CHECKER-MSGS :do "the closure holds a module under its path and under its name, so exporters are counted by distinct path; a module already imported here under another alias names that alias instead of a second import")
fn exporterNote alias: String member: String mod: ModuleSummary deps: DepIndex -> String
  (let [(hits (filter (fn [(m ModuleSummary)] -> Bool (and (not (= m.path mod.path)) (exportedFn? m member))) (mapValues deps.deps)))
        (paths (mapKeys (listToSet (map (fn [(m ModuleSummary)] -> String m.path) hits))))]
    (if (!= (listLength paths) 1) ""
      (match (listHead hits)
        ((none) "")
        ((some m)
          (match (listFind (fn [(k String)] -> Bool (match (resolveDepIn (optionOr (mapGet mod.imports k) "") deps) ((ok t) (= t.path m.path)) ((err _) false))) (mapKeys mod.imports))
            ((some other) (str "; " m.name " is already imported as " other ": call " other "/" member))
            ((none) (str "; only " m.name " exports " member ": add (" m.name " :a " alias ") to :i")))))))

fn checkQualifiedMember v: String alias: String member: String mod: ModuleSummary deps: DepIndex path: String -> (Option ty/Diagnostic)
  (match (modImport mod alias) ((none) (some (makeDiag "rule-9" (str v ": alias " alias " is not imported" (exporterNote alias member mod deps)) path))) ((some mpath) (match (resolveDepIn mpath deps) ((err _) (none)) ((ok target) (if (and (not (exportedFn? target member)) (not (mapHas? target.exportedCases member))) (some (makeDiag "rule-9" (str "ERR_NOT_EXPORTED: " member " is not exported by " target.name) path)) (none))))))

fn isReservedIdent? s: String -> Bool
  (or (stringStartsWith? s "agentslang-") (stringContains? s "/agentslang-"))

fn diagReservedPrefix name: String path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (cons (makeDiag "rule-7" (str name " uses the reserved agentslang- prefix") path) acc)

fn checkHeadExpr headExpr: rd/SExpr scope: (Map String Bool) effectOk: Bool mod: ModuleSummary deps: DepIndex fieldNames: (Map String Bool) path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (match headExpr ((rd/sexprAtom v) (if (isLiteralAtom? v) acc (if (stringStartsWith? v ":") acc (if (stringStartsWith? v ".-") acc (if (isReservedIdent? v) (diagReservedPrefix v path acc) (if (isQualifiedName? v) (let [(qp (splitQual v)) (alias (pairFirst qp)) (member (pairSecond qp))] (match (checkQualifiedMember v alias member mod deps path) ((some d) (cons d acc)) ((none) acc))) (if (or (mapHas? scope v) (or (mapHas? mod.funs v) (or (mapHas? mod.caseOwner v) (or (some? (findUnqualifiedCaseInDeps v mod deps)) (or (isPreludeTag? v) (or (isSpecialForm? v) (or (some? (ty/builtinSig v)) (ty/genericName? v)))))))) acc (cons (makeDiag "rule-2" (str v " is not defined") path) acc)))))))) (_ acc))

(schema ResolveWorkItem (:f expr rd/SExpr) (:f scope (Map String Bool)) (:f effectOk Bool))

(schema ResolveState (:f work (List ResolveWorkItem)) (:f diags (List ty/Diagnostic)))

fn firstHeadIdent l: (List rd/SExpr) -> String
  (rd/sexprHead (firstExprEmpty l))

fn addLetBinding bparts: (List rd/SExpr) pairAcc: (Pair (Map String Bool) (List ResolveWorkItem)) effectOk: Bool -> (Pair (Map String Bool) (List ResolveWorkItem))
  (let [(bname (firstHeadIdent bparts)) (bval (if (= (listLength bparts) 3) (optionOr (listGet bparts 2) (rd/makeAtom "()")) (secondExprEmpty bparts))) (curSc (pairFirst pairAcc)) (curItems (pairSecond pairAcc))] (pair (mapSet curSc bname true) (cons (ResolveWorkItem :expr bval :scope curSc :effectOk effectOk) curItems)))

fn addLetBindingItems bits: (List rd/SExpr) pairAcc: (Pair (Map String Bool) (List ResolveWorkItem)) effectOk: Bool path: String diags: (List ty/Diagnostic) -> (Pair (Pair (Map String Bool) (List ResolveWorkItem)) (List ty/Diagnostic))
  (let [(res (fold (fn [(st (Pair (Pair (Map String Bool) (List ResolveWorkItem)) (Option String))) (bit rd/SExpr)] -> (Pair (Pair (Map String Bool) (List ResolveWorkItem)) (Option String))
                     (match (pairSecond st)
                       ((some pending) (pair (addLetBinding (list (rd/makeAtom pending) bit) (pairFirst st) effectOk) (none)))
                       ((none) (match bit
                                 ((rd/sexprAtom name) (pair (pairFirst st) (some name)))
                                 ((rd/sexprList bparts) (pair (addLetBinding bparts (pairFirst st) effectOk) (none)))
                                 ((rd/sexprVect bparts) (pair (addLetBinding bparts (pairFirst st) effectOk) (none)))
                                 (_ st)))))
                   (pair pairAcc (none)) bits))
        (pairRes (pairFirst res))
        (finalDiags (match (pairSecond res)
                      ((some _) (cons (makeDiag "ERR_BAD_LET" "odd binding vector" path) diags))
                      ((none) diags)))]
    (pair pairRes finalDiags))

; (:m :ref CHECKER-R1GAPS :do "MM2/D153: let is not recursive, so a bound name is only visible in bindings after it, never inside its own value or an earlier sibling's; a local fn that calls itself, calls a later sibling, or closes over the let's own name as a value (even nested inside an ordinary call like (list (fn [] name))) hits that absent name and the resolve/type walks report it as plain ERR_UNKNOWN_SYMBOL, the same code an unrelated typo would get; letrecDiags is an independent scan that recognizes the letrec shape and reports ERR_LETREC at that reference instead. containsAtomRef? walks the whole value expression, not just a lambda's body, since the violation is just as real when the self-capturing closure is held as a plain value; letrecHitsForPairs scopes each binding's check to itself-and-later siblings only (not earlier ones, which really are already bound by the time this value runs), so (let [(a 1) (b (fn [] a))] ...) is correctly left alone; a match arm can rebind the very name being searched for ((match x ((some pty) (pair pty ...))) once had an outer let also naming a sibling pty, a real false positive this guards against), so containsAtomRef? skips a pattern position outright (patterns bind, they never reference) and skips an arm's body too once its own pattern rebinds the name")
fn patternBindsName? pat: rd/SExpr name: String -> Bool
  (match pat
    ((rd/sexprAtom v) (and (= v name) (not (= v "_"))))
    ((rd/sexprList items) (listAny? (fn [(x rd/SExpr)] -> Bool (patternBindsName? x name)) (safeTail items)))
    ((rd/sexprVect items) (listAny? (fn [(x rd/SExpr)] -> Bool (patternBindsName? x name)) items)))

fn containsAtomRefInArm? arm: rd/SExpr name: String -> Bool
  (let [(armItems (sexprToList arm))
        (pat (firstExprEmpty armItems))]
    (and (not (patternBindsName? pat name))
         (listAny? (fn [(b rd/SExpr)] -> Bool (containsAtomRef? b name)) (safeTail armItems))))

fn lambdaParamName p: rd/SExpr -> String
  (match p ((rd/sexprAtom nm) nm) (_ (firstHeadIdent (sexprToList p))))

fn lambdaParamNames items: (List rd/SExpr) -> (List String)
  (let [(tailArgs (safeTail items))
        (isBang (and (not (listEmpty? tailArgs)) (= (firstHeadIdent tailArgs) "!")))
        (remArgs (if isBang (safeTail tailArgs) tailArgs))]
    (map lambdaParamName (firstVectItems remArgs)))

; (:m :ref CHECKER-R1GAPS :do "a lambda's own parameter, or a nested let's own binding, can rebind the very name a letrec check is searching for ((fn [b] (= b 34)) once sat inside a let whose own later sibling was also named b, a real false positive this guards against); containsAtomRef? treats either shadowing form the same way the mt/match arm case above does: if the subtree rebinds the searched name, it is excluded outright rather than walked, since any occurrence inside refers to the shadowing binding, not the outer one this scan cares about")
fn containsAtomRef? e: rd/SExpr name: String -> Bool
  (match e
    ((rd/sexprAtom v) (= v name))
    ((rd/sexprVect items) (listAny? (fn [(x rd/SExpr)] -> Bool (containsAtomRef? x name)) items))
    ((rd/sexprList items)
      (let [(h (rd/sexprHead e))]
        (cond
          ((= h "match")
            (or (containsAtomRef? (secondExprEmpty items) name)
                (listAny? (fn [(arm rd/SExpr)] -> Bool (containsAtomRefInArm? arm name)) (safeTail (safeTail items)))))
          ((or (= h "fn") (= h "lambda"))
            (if (listContains? (lambdaParamNames items) name) false
              (listAny? (fn [(x rd/SExpr)] -> Bool (containsAtomRef? x name)) items)))
          ((= h "let")
            (let [(bitems (firstVectItems (safeTail items))) (pairs (allLetBindings bitems (list)))]
              (if (listContains? (map pairFirst pairs) name) false
                (listAny? (fn [(x rd/SExpr)] -> Bool (containsAtomRef? x name)) items))))
          (else (listAny? (fn [(x rd/SExpr)] -> Bool (containsAtomRef? x name)) items))))))

fn tailrec allLetBindings bitems: (List rd/SExpr) acc: (List (Pair String rd/SExpr)) -> (List (Pair String rd/SExpr))
  (match (listHead bitems)
    ((none) (listReverse acc))
    ((some firstB)
      (let [(flat? (match firstB ((rd/sexprAtom _) true) (_ false)))
            (rest (if flat? (safeTail (safeTail bitems)) (safeTail bitems)))
            (bparts (if flat? (list firstB (secondExprEmpty bitems)) (match firstB ((rd/sexprList bp) bp) ((rd/sexprVect bp) bp) (_ (list)))))
            (bname (if flat? (rd/sexprHead firstB) (firstHeadIdent bparts)))
            (bval (if (= (listLength bparts) 3) (optionOr (listGet bparts 2) (rd/makeAtom "()")) (secondExprEmpty bparts)))]
        (allLetBindings rest (cons (pair bname bval) acc)))))

fn letrecSelfRefName forwardNames: (List String) val: rd/SExpr -> (Option String)
  (listFind (fn [(n String)] -> Bool (containsAtomRef? val n)) forwardNames)

fn findLetsIn e: rd/SExpr acc: (List rd/SExpr) -> (List rd/SExpr)
  (match e
    ((rd/sexprList items)
      (let [(acc2 (if (= (rd/sexprHead e) "let") (listAppend acc (list e)) acc))]
        (fold (fn [(a (List rd/SExpr)) (x rd/SExpr)] -> (List rd/SExpr) (findLetsIn x a)) acc2 items)))
    ((rd/sexprVect items) (fold (fn [(a (List rd/SExpr)) (x rd/SExpr)] -> (List rd/SExpr) (findLetsIn x a)) acc items))
    ((rd/sexprAtom _) acc))

; (:m :ref CHECKER-R1GAPS :do "the needle for a letrec hit (the sibling name actually referenced) is ambiguous on its own: searching for it from the let's floor can land on that SAME name's own binding declaration (countDown's self-call needle 'countDown' first matches '(countDown (fn ...' itself, not the call inside its body); pairing each hit with the name of the binding whose value triggered it lets placeLetrecDiags first skip past that binding's own declared-name occurrence before searching for the needle, so a self-reference's second occurrence (the real call) is what gets reported, while a genuine forward reference (whose needle differs from the current binding's own name) is unaffected by the skip")
; (:m :ref CHECKER-R1GAPS :do "full-corpus sweep found two real letrec false positives this scan's first cut missed: (1) a let rebinds the same name more than once (argvTest's three sequential childCmd bindings, repair.asl's two ranked bindings, the shadowed test's (let [(x 10) (x (+ x 5))] x)) - a later binding's value referring to that name always means the nearest EARLIER same-named sibling, never itself or a still-later one, so bound tracks every name already walked past and forwardNames drops it regardless of how many times it recurs later; (2) the let-local's own name is also a module-level fn or enum case (command.asl's (let [(preludeEnv (preludeEnv))] ...), extract.asl's (let [(lineEnd (min 256 (lineEnd text 0)))] ...)) - that call is MM2/D153-valid regardless of the let, since it resolves outward exactly as it would if the let-local did not exist yet, so a name mod already defines at module scope is never treated as a forward letrec target; both exclusions only ever shrink forwardNames, so a genuine self/forward capture with no such name clash is unaffected")
fn tailrec letrecHitsForPairs pairs: (List (Pair String rd/SExpr)) bound: (List String) mod: ModuleSummary acc: (List (Pair String String)) -> (List (Pair String String))
  (match (listHead pairs)
    ((none) (listReverse acc))
    ((some p)
      (let [(forwardNames (filter (fn [(n String)] -> Bool (and (not (listContains? bound n)) (and (not (mapHas? mod.funs n)) (not (mapHas? mod.caseOwner n))))) (map pairFirst pairs)))
            (hit (letrecSelfRefName forwardNames (pairSecond p)))
            (acc2 (match hit ((some n) (cons (pair (pairFirst p) n) acc)) ((none) acc)))]
        (letrecHitsForPairs (safeTail pairs) (cons (pairFirst p) bound) mod acc2))))

fn letrecNamesInExpr e: rd/SExpr acc: (List (Pair String String)) mod: ModuleSummary -> (List (Pair String String))
  (fold (fn [(a (List (Pair String String))) (letE rd/SExpr)] -> (List (Pair String String))
          (let [(bitems (firstVectItems (safeTail (sexprToList letE))))
                (pairs (allLetBindings bitems (list)))]
            (listAppend a (letrecHitsForPairs pairs (list) mod (list)))))
        acc (findLetsIn e (list)))

fn tailrec placeLetrecDiags path: String src: String floorLine: Int64 floorCol: Int64 hits: (List (Pair String String)) acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (match (listHead hits)
    ((none) (listReverse acc))
    ((some h)
      (let [(bindingName (pairFirst h)) (matchedName (pairSecond h))
            (declPos (a/findTokenPos src floorLine floorCol bindingName))
            (afterDeclCol (+ (pairSecond declPos) (stringLength bindingName)))
            (pos (a/findTokenPos src (pairFirst declPos) afterDeclCol matchedName))
            (msg (str "ERR_LETREC: " matchedName " is referenced before its let binding completes (MM2 D153: let is not recursive)"))]
        (placeLetrecDiags path src (pairFirst pos) (+ (pairSecond pos) 1) (optionOr (listTail hits) (list)) (cons (ty/Diagnostic :code "ERR_LETREC" :message msg :msg msg :line (pairFirst pos) :col (pairSecond pos) :path path) acc)))))

fn letrecDiagsForDefun d: a/DefunNode path: String src: String mod: ModuleSummary -> (List ty/Diagnostic)
  (let [(hits (fold (fn [(acc (List (Pair String String))) (e rd/SExpr)] -> (List (Pair String String)) (letrecNamesInExpr e acc mod)) (list) d.body))
        (floor0 (bodyPosAt d 0))]
    (placeLetrecDiags path src (pairFirst floor0) (pairSecond floor0) hits (list)))

fn letrecDiags forms: (List a/TopForm) path: String src: String -> (List ty/Diagnostic)
  (let [(mod (collectSummary forms path))]
    (fold (fn [(acc (List ty/Diagnostic)) (f a/TopForm)] -> (List ty/Diagnostic) (match f ((a/topDefun d) (listAppend acc (letrecDiagsForDefun d path src mod))) (_ acc))) (list) forms))

fn enumCaseArity m: ModuleSummary ename: String member: String -> (Option Int64)
  (match (modEnum m ename) ((some esum) (let [(matching (filter (fn [(c CaseSummary)] -> Bool (= c.name member)) esum.cases))] (match (listHead matching) ((some mc) (some (listLength mc.params))) ((none) (none))))) ((none) (none)))

fn mapRitems exprs: (List rd/SExpr) scope: (Map String Bool) effectOk: Bool -> (List ResolveWorkItem)
  (map (fn [(e rd/SExpr)] -> ResolveWorkItem (ResolveWorkItem :expr e :scope scope :effectOk effectOk)) exprs)

fn dropTwo l: (List rd/SExpr) -> (List rd/SExpr)
  (safeTail (safeTail l))

fn rResolveTick st: ResolveState tickIdx: Int64 mod: ModuleSummary deps: DepIndex fieldNames: (Map String Bool) path: String -> ResolveState
  (match (listHead st.work) ((none) st) ((some item) (let [(rest (safeTail st.work)) (expr item.expr) (scope item.scope) (effectOk item.effectOk) (acc st.diags)] (match expr ((rd/sexprAtom v) (if (isLiteralAtom? v) (ResolveState :work rest :diags acc) (if (stringStartsWith? v ":") (ResolveState :work rest :diags acc) (if (isReservedIdent? v) (ResolveState :work rest :diags (diagReservedPrefix v path acc)) (if (isQualifiedName? v) (let [(qp (splitQual v)) (alias (pairFirst qp)) (member (pairSecond qp))] (match (checkQualifiedMember v alias member mod deps path) ((some d) (ResolveState :work rest :diags (cons d acc))) ((none) (ResolveState :work rest :diags acc)))) (if (mapHas? scope v) (ResolveState :work rest :diags acc) (if (mapHas? mod.funs v) (ResolveState :work rest :diags acc) (if (mapHas? mod.caseOwner v) (ResolveState :work rest :diags acc) (if (isPreludeTag? v) (ResolveState :work rest :diags acc) (if (isSpecialForm? v) (ResolveState :work rest :diags acc) (match (ty/builtinSig (ty/genericSigName v)) ((some bsig) (if (effectfulValueBuiltin? v) (if (not effectOk) (ResolveState :work rest :diags (cons (makeDiag "rule-12" (str "effectful builtin " v " taken as a value in a :pure package: move the call out of this package, or drop :pure from its manifest.asn") path) acc)) (ResolveState :work rest :diags acc)) (if (pairFirst (pairSecond bsig)) (ResolveState :work rest :diags (cons (makeDiag "builtin-reference" (str v " is a builtin, not a value; wrap it in an fn to pass it") path) acc)) (ResolveState :work rest :diags acc)))) ((none) (ResolveState :work rest :diags (cons (match (unexportedCaseModule v mod deps) ((some mname) (makeDiag "rule-9" (str "ERR_NOT_EXPORTED: " v " is not exported by " mname) path)) ((none) (if (ty/genericMulti? v) (makeDiag "builtin-reference" (str v " is a builtin, not a value; wrap it in an fn to pass it") path) (makeDiag "rule-2" (str v " is not defined") path)))) acc)))))))))))))) ((rd/sexprVect items) (ResolveState :work (listAppend (mapRitems items scope effectOk) rest) :diags acc)) ((rd/sexprList items) (match (listHead items) ((none) (ResolveState :work rest :diags acc)) ((some h) (let [(headTok (if (rd/isAtom? h) (rd/sexprHead h) "")) (tailArgs (safeTail items))] (cond ((and (= headTok "preludeScriptStep") (= (listLength tailArgs) 4)) (ResolveState :work rest :diags (listAppend (scriptStepResolve tailArgs scope effectOk mod deps fieldNames path) acc))) ((= headTok "let") (let [(bindItems (firstVectItems tailArgs)) (bodyExprs (safeTail tailArgs)) (bindRes (addLetBindingItems bindItems (pair scope (list)) effectOk path acc)) (bindingInfo (pairFirst bindRes)) (dLet (pairSecond bindRes)) (finalLetScope (pairFirst bindingInfo)) (letValItems (listReverse (pairSecond bindingInfo))) (letBodyItems (mapRitems bodyExprs finalLetScope effectOk))] (ResolveState :work (listAppend letValItems (listAppend letBodyItems rest)) :diags dLet))) ((= headTok "if") (ResolveState :work (listAppend (mapRitems tailArgs scope effectOk) rest) :diags acc)) ((= headTok "cond") (let [(condItems (fold (fn [(cacc (List ResolveWorkItem)) (clause rd/SExpr)] -> (List ResolveWorkItem) (match clause ((rd/sexprList cparts) (let [(chead (firstHeadIdent cparts))] (if (= chead "else") (listAppend cacc (mapRitems (safeTail cparts) scope effectOk)) (listAppend cacc (mapRitems cparts scope effectOk))))) (_ cacc))) (list) tailArgs))] (ResolveState :work (listAppend condItems rest) :diags acc))) ((= headTok "fn") (let [(isBang (and (not (listEmpty? tailArgs)) (= (firstHeadIdent tailArgs) "!"))) (remArgs (if isBang (safeTail tailArgs) tailArgs)) (afterParams (safeTail remArgs)) (bodyNodes (if (and (not (listEmpty? afterParams)) (= (firstHeadIdent afterParams) "->")) (dropTwo afterParams) afterParams)) (paramItems (firstVectItems remArgs)) (fnScope (fold (fn [(sc (Map String Bool)) (p rd/SExpr)] -> (Map String Bool) (match p ((rd/sexprAtom name) (mapSet sc name true)) ((rd/sexprList parts) (mapSet sc (firstHeadIdent parts) true)) ((rd/sexprVect parts) (mapSet sc (firstHeadIdent parts) true)))) scope paramItems)) (fnBodyItems (mapRitems bodyNodes fnScope (or isBang effectOk)))] (ResolveState :work (listAppend fnBodyItems rest) :diags acc))) ((= headTok "match") (let [(scrutinee (match (listHead tailArgs) ((some s) s) ((none) (rd/makeAtom "")))) (arms (safeTail tailArgs)) (scrutItem (ResolveWorkItem :expr scrutinee :scope scope :effectOk effectOk)) (family (matchFamilyIx arms mod deps)) (armsRes (fold (fn [(accArms (Pair (Pair (List String) Bool) (Pair (List ty/Diagnostic) (List ResolveWorkItem)))) (arm rd/SExpr)] -> (Pair (Pair (List String) Bool) (Pair (List ty/Diagnostic) (List ResolveWorkItem))) (match arm ((rd/sexprList armParts) (let [(pat (match (listHead armParts) ((some p) p) ((none) (rd/makeAtom "_")))) (armBodies (safeTail armParts)) (patRes (if (ctorPatternAtomIx? pat family mod deps) (pair (pair (list) (some (rd/sexprHead pat))) (withAmbiguousAtomDiag pat family mod deps path (pairFirst (pairSecond accArms)))) (match (unexportedBareCasePatternIx pat mod deps) ((some vm) (pair (pair (list) (some (pairFirst vm))) (cons (makeDiag "rule-9" (str "ERR_NOT_EXPORTED: " (pairFirst vm) " is not exported by " (pairSecond vm)) path) (pairFirst (pairSecond accArms))))) ((none) (extractPattern pat mod deps path (withAmbiguousAtomDiag pat family mod deps path (invalidArmHead pat mod path (pairFirst (pairSecond accArms))))))))) (boundNames (pairFirst (pairFirst patRes))) (optHead (pairSecond (pairFirst patRes))) (hasCatchall (or (pairSecond (pairFirst accArms)) (match optHead ((none) true) ((some _) false)))) (nextHeads (match optHead ((some hname) (cons hname (pairFirst (pairFirst accArms)))) ((none) (pairFirst (pairFirst accArms))))) (armScope (addStringsToSet scope boundNames)) (newArmItems (mapRitems armBodies armScope effectOk))] (pair (pair nextHeads hasCatchall) (pair (pairSecond patRes) (listAppend (pairSecond (pairSecond accArms)) newArmItems))))) (_ accArms))) (pair (pair (list) false) (pair acc (list scrutItem))) arms)) (dArms (listAppend (unreachableArmDiagsIx arms family mod deps path false) (if (pairSecond (pairFirst armsRes)) (pairFirst (pairSecond armsRes)) (checkMatchExhaustiveness (pairFirst (pairFirst armsRes)) mod deps path (pairFirst (pairSecond armsRes)))))) (allMatchItems (pairSecond (pairSecond armsRes)))] (ResolveState :work (listAppend allMatchItems rest) :diags dArms))) ((stringStartsWith? headTok ".-") (let [(fname (sliceFrom headTok 2)) (dFname (if (mapHas? fieldNames fname) acc (cons (makeDiag "rule-2" (str "no record in this module has a field " fname) path) acc))) (newItems (mapRitems tailArgs scope effectOk))] (ResolveState :work (listAppend newItems rest) :diags dFname))) ((= headTok "{") (let [(newItems (mapRitems (curlyMapValueExprs tailArgs) scope effectOk))] (ResolveState :work (listAppend newItems rest) :diags acc))) ((and (isCtorHead? headTok) (not (fnHead? headTok mod deps))) (let [(schemaInfo (if (isQualifiedName? headTok) (let [(qp (splitQual headTok)) (alias (pairFirst qp)) (member (pairSecond qp))] (match (modImport mod alias) ((some mpath) (match (resolveDepIn mpath deps) ((ok target) (if (not (or (listContains? target.exportedTypes member) (mapHas? target.schemas member))) (pair (none) (some (makeDiag "rule-9" (str member " is not an exported type of " target.name) path))) (match (modSchema target member) ((some s) (pair (some s) (none))) ((none) (if (mapHas? target.exportedCases member) (pair (none) (none)) (pair (none) (some (makeDiag "rule-2" (str member " is not a record type in " target.name) path)))))))) ((err _) (pair (none) (none))))) ((none) (pair (none) (some (makeDiag "rule-9" (str headTok ": alias " alias " is not imported") path)))))) (match (modSchema mod headTok) ((some s) (pair (some s) (none))) ((none) (let [(foundInDeps (findUnqualifiedSchemaInDeps headTok mod deps))] (match (pairFirst foundInDeps) ((some s) (pair (some s) (none))) ((none) (if (or (mapHas? mod.caseOwner headTok) (some? (findUnqualifiedCaseInDeps headTok mod deps))) (pair (none) (none)) (pair (none) (some (makeDiag "rule-2" (str headTok " is not a record type in this module") path))))))))))) (dCtor (match (pairSecond schemaInfo) ((some d) (cons d acc)) ((none) acc)))] (match (pairFirst schemaInfo) ((none) (let [(newItems (mapRitems tailArgs scope effectOk))] (ResolveState :work (listAppend newItems rest) :diags dCtor))) ((some schema) (let [(fieldMap (fold (fn [(fm (Map String FieldSummary)) (f FieldSummary)] -> (Map String FieldSummary) (mapSet fm f.name f)) (mapEmpty) schema.fields)) (fieldsRes (foldCtorArgs tailArgs fieldMap (mapEmpty) schema.name path dCtor)) (givenKeys (pairFirst fieldsRes)) (dFields (pairSecond fieldsRes)) (missing (filter (fn [(f FieldSummary)] -> Bool (and (not f.hasDefault) (not (mapHas? givenKeys f.name)))) schema.fields)) (dMissing (if (not (listEmpty? missing)) (cons (makeDiag "ctor" (str schema.name " is missing " (stringJoin (map (fn [(f FieldSummary)] -> String f.name) missing) ", ")) path) dFields) dFields)) (ctorValExprs (extractCtorValExprs tailArgs)) (newItems (map (fn [(e rd/SExpr)] -> ResolveWorkItem (ResolveWorkItem :expr e :scope scope :effectOk effectOk)) ctorValExprs))] (ResolveState :work (listAppend newItems rest) :diags dMissing)))))) (else (let [(isLiteralCallee (isLiteralAtom? headTok)) (dKwCall (match (keywordCallHeadDiag headTok path) ((some d) (cons d acc)) ((none) acc))) (dNotCallable (if isLiteralCallee (cons (makeDiag "not-callable" (str headTok " is a literal, not a function") path) dKwCall) dKwCall)) (calleeEffect (if (isEffectfulBuiltin? headTok) true (match (modFun mod headTok) ((some f) f.effect) ((none) (if (isQualifiedName? headTok) (let [(qp (splitQual headTok)) (alias (pairFirst qp)) (member (pairSecond qp))] (match (modImport mod alias) ((some mpath) (match (resolveDepIn mpath deps) ((ok target) (match (modFun target member) ((some f) f.effect) ((none) false))) ((err _) false))) ((none) false))) false))))) (hasEffectLambda (fold (fn [(ef Bool) (a rd/SExpr)] -> Bool (or ef (match a ((rd/sexprList aitems) (and (and (= (firstHeadIdent aitems) "fn") (not (listEmpty? (safeTail aitems)))) (= (rd/sexprHead (secondExprEmpty aitems)) "!"))) (_ false)))) false tailArgs)) (totalEffect (or calleeEffect hasEffectLambda)) (dEffect (if (and totalEffect (not effectOk)) (cons (makeDiag "rule-12" (str headTok " reaches effectful " (calleeWitnessOf headTok mod deps) " in a :pure package: move the call out of this package, or drop :pure from its manifest.asn") path) dNotCallable) dNotCallable)) (ambigMods (if (or (mapHas? scope headTok) (or (mapHas? mod.funs headTok) (or (mapHas? mod.caseOwner headTok) (or (isQualifiedName? headTok) (preludeShadows? headTok))))) (list) (findUnqualifiedCaseSites headTok mod deps))) (ambiguous? (> (listLength ambigMods) 1)) (dAmbig (if ambiguous? (cons (makeDiag "ERR_AMBIGUOUS_SYMBOL" (str "ERR_AMBIGUOUS_SYMBOL: constructor " headTok " is defined by both " (pairFirst (optionOr (listGet ambigMods 0) (pair "" (none)))) " and " (pairFirst (optionOr (listGet ambigMods 1) (pair "" (none))))) path) dEffect) dEffect)) (expectedArity (if ambiguous? (none) (if (= (listLength ambigMods) 1) (pairSecond (optionOr (listHead ambigMods) (pair "" (none)))) (if (mapHas? scope headTok) (none) (match (modFun mod headTok) ((some f) (some (listLength f.params))) ((none) (if (isQualifiedName? headTok) (let [(qp (splitQual headTok)) (alias (pairFirst qp)) (member (pairSecond qp))] (match (modImport mod alias) ((some mpath) (match (resolveDepIn mpath deps) ((ok target) (match (modFun target member) ((some f) (some (listLength f.params))) ((none) (match (mapGet target.exportedCases member) ((some ename) (enumCaseArity target ename member)) ((none) (none)))))) ((err _) (none)))) ((none) (none)))) (match (mapGet mod.caseOwner headTok) ((some ename) (enumCaseArity mod ename headTok)) ((none) (match (ty/builtinSig (ty/genericSigName headTok)) ((some bsig) (some (if (and (pairFirst (pairSecond bsig)) (= headTok "list")) 0 (listLength (pairFirst bsig))))) ((none) (none)))))))))))) (givenCount (listLength tailArgs)) (dArity (match expectedArity ((some exp) (if (and (if (builtinVariadic? headTok) (< givenCount exp) (not (= exp givenCount))) (not (and (not (mapHas? mod.funs headTok)) (hostOperatorArity? headTok givenCount)))) (cons (makeDiag "arity" (str headTok " takes " (stringFromInt64 exp) " argument(s), given " (stringFromInt64 givenCount)) path) dAmbig) dAmbig)) ((none) dAmbig))) (dHead (checkHeadExpr h scope effectOk mod deps fieldNames path dArity)) (newItems (mapRitems (if (rd/isAtom? h) tailArgs (cons h tailArgs)) scope effectOk))] (ResolveState :work (listAppend newItems rest) :diags dHead))))))))))))

; (:m :ref TOP-LEVEL-CODE :do "a script statement resolves in its own run so its diagnostics are pinned to its line and column")
fn scriptStepResolve args: (List rd/SExpr) scope: (Map String Bool) effectOk: Bool mod: ModuleSummary deps: DepIndex fieldNames: (Map String Bool) path: String -> (List ty/Diagnostic)
  (let [(line (optionOr (stringToInt64 (rd/sexprHead (optionOr (listGet args 1) (rd/makeAtom "1")))) 1))
        (col (optionOr (stringToInt64 (rd/sexprHead (optionOr (listGet args 2) (rd/makeAtom "1")))) 1))
        (e (optionOr (listGet args 3) (rd/makeAtom "()")))
        (run (rResolveRun (ResolveState :work (list (ResolveWorkItem :expr e :scope scope :effectOk effectOk)) :diags (list)) 64 mod deps fieldNames path))]
    (placeDiags run.diags (pair line (- 0 col))))

fn rResolveRun st: ResolveState budget: Int64 mod: ModuleSummary deps: DepIndex fieldNames: (Map String Bool) path: String -> ResolveState
  (let [(next (fold (fn [(s ResolveState) (idx Int64)] -> ResolveState (rResolveTick s idx mod deps fieldNames path)) st (range 0 budget)))] (if (listEmpty? next.work) next (rResolveRun next (* budget 2) mod deps fieldNames path)))

fn foldCtorArgs args: (List rd/SExpr) fieldMap: (Map String FieldSummary) given: (Map String Bool) sname: String path: String acc: (List ty/Diagnostic) -> (Pair (Map String Bool) (List ty/Diagnostic))
  (match (listHead args) ((none) (pair given acc)) ((some keyNode) (let [(valNode (secondExprEmpty args)) (rest (dropTwo args)) (rawKey (rd/sexprHead keyNode)) (kname (if (stringStartsWith? rawKey ":") (sliceFrom rawKey 1) rawKey))] (let [(dKey (if (not (mapHas? fieldMap kname)) (cons (makeDiag "ctor" (str sname " has no field " kname) path) acc) (if (mapHas? given kname) (cons (makeDiag "ctor" (str sname ": duplicate key " kname) path) acc) acc)))] (foldCtorArgs rest fieldMap (mapSet given kname true) sname path dKey)))))

fn isBraceOpenTok? e: rd/SExpr -> Bool
  (match e ((rd/sexprAtom v) (= v "{")) (_ false))

fn curlyKeyNamesFrom items: (List rd/SExpr) -> (List String)
  (match (listHead items) ((none) (list)) ((some keyNode) (let [(rest (safeTail items))] (if (listEmpty? rest) (list) (let [(rawKey (rd/sexprHead keyNode)) (kname (if (stringStartsWith? rawKey ":") (sliceFrom rawKey 1) rawKey))] (cons kname (curlyKeyNamesFrom (safeTail rest))))))))

fn collectCurlyKeysInExpr e: rd/SExpr acc: (List String) -> (List String)
  (match e
    ((rd/sexprAtom _) acc)
    ((rd/sexprVect items) (fold (fn [(a (List String)) (it rd/SExpr)] -> (List String) (collectCurlyKeysInExpr it a)) acc items))
    ((rd/sexprList items)
      (let [(withKeys (if (match (listHead items) ((some h) (isBraceOpenTok? h)) ((none) false)) (listAppend acc (curlyKeyNamesFrom (stripTrailingBrace (safeTail items)))) acc))]
        (fold (fn [(a (List String)) (it rd/SExpr)] -> (List String) (collectCurlyKeysInExpr it a)) withKeys items))))

fn collectCurlyKeysInForms forms: (List a/TopForm) -> (List String)
  (fold (fn [(acc (List String)) (form a/TopForm)] -> (List String) (match form ((a/topDefun d) (fold (fn [(a (List String)) (bodyE rd/SExpr)] -> (List String) (collectCurlyKeysInExpr bodyE a)) acc d.body)) (_ acc))) (list) forms)

fn collectAllFieldNames mod: ModuleSummary deps: DepIndex forms: (List a/TopForm) -> (Map String Bool)
  (let [(s1 (addStringsToSet (mapSet (mapSet (mapEmpty) "first" true) "second" true) (builtinFieldNameList))) (s2 (fold (fn [(acc (Map String Bool)) (s SchemaSummary)] -> (Map String Bool) (addFieldsToSet acc s.fields)) s1 (mapValues mod.schemas))) (s3 (fold (fn [(acc (Map String Bool)) (target ModuleSummary)] -> (Map String Bool) (let [(acc1 (addStringsToSet acc (mapKeys target.exportedFields)))] (fold (fn [(facc (Map String Bool)) (s SchemaSummary)] -> (Map String Bool) (addFieldsToSet facc s.fields)) acc1 (mapValues target.schemas)))) s2 (mapValues deps.deps))) (s4 (addStringsToSet s3 (collectCurlyKeysInForms forms)))] s4)

fn bodyPosAt d: a/DefunNode idx: Int64 -> (Pair Int64 Int64)
  (match (listGet d.bodyPos idx) ((some p) (pair p.line p.col)) ((none) (pair 1 1)))

; (:m :ref TOP-LEVEL-CODE :do "a diagnostic with a negative column was already pinned to its script statement and keeps that place")
fn placeDiags ds: (List ty/Diagnostic) pos: (Pair Int64 Int64) -> (List ty/Diagnostic)
  (map (fn [(d ty/Diagnostic)] -> ty/Diagnostic (if (< d.col 0) d (ty/Diagnostic :code d.code :message d.message :msg d.msg :line (pairFirst pos) :col (pairSecond pos) :path d.path))) ds)

fn resolveBodyDiagPos expr: rd/SExpr pos: (Pair Int64 Int64) ds: (List ty/Diagnostic) -> (Pair Int64 Int64)
  (let [(calleeDiag (listAny? (fn [(d ty/Diagnostic)] -> Bool (or (= d.code "rule-2") (= d.code "rule-12"))) ds))]
    (match expr ((rd/sexprList _) (if (and calleeDiag (> (pairSecond pos) 0)) (pair (pairFirst pos) (+ (pairSecond pos) 1)) pos)) (_ pos)))

fn checkDefunBody d: a/DefunNode mod: ModuleSummary deps: DepIndex fieldNames: (Map String Bool) path: String pureConstrained: Bool acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (let [(paramScope (fold (fn [(sc (Map String Bool)) (p a/Param)] -> (Map String Bool) (mapSet sc p.name true)) (mapEmpty) d.params))
        (entryEffectOk (or (markedFn? d) (not pureConstrained)))]
    (fold (fn [(a (List ty/Diagnostic)) (ie (Pair Int64 rd/SExpr))] -> (List ty/Diagnostic)
            (let [(i (pairFirst ie)) (bodyE (pairSecond ie))
                  (finalSt (rResolveRun (ResolveState :work (list (ResolveWorkItem :expr bodyE :scope paramScope :effectOk entryEffectOk)) :diags (list)) 64 mod deps fieldNames path))
                  (pos (resolveBodyDiagPos bodyE (bodyPosAt d i) finalSt.diags))]
              (listAppend (placeDiags finalSt.diags pos) a)))
          acc (zip (range 0 (listLength d.body)) d.body)))

fn defunPositions forms: (List a/TopForm) -> (Map String (Pair Int64 Int64))
  (fold (fn [(m (Map String (Pair Int64 Int64))) (form a/TopForm)] -> (Map String (Pair Int64 Int64)) (match form ((a/topDefun d) (mapSet m d.name (bodyPosAt d 0))) (_ m))) (mapEmpty) forms)

fn checkBodies forms: (List a/TopForm) mod: ModuleSummary deps: DepIndex path: String pureConstrained: Bool -> (List ty/Diagnostic)
  (let [(fieldNames (collectAllFieldNames mod deps forms))] (fold (fn [(acc (List ty/Diagnostic)) (form a/TopForm)] -> (List ty/Diagnostic) (match form ((a/topDefun d) (checkDefunBody d mod deps fieldNames path pureConstrained acc)) (_ acc))) (list) forms))

fn checkReservedName name: String path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (if (isReservedIdent? name) (diagReservedPrefix name path acc) acc)

fn checkNamedItems names: (List String) path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (fold (fn [(a (List ty/Diagnostic)) (n String)] -> (List ty/Diagnostic) (checkReservedName n path a)) acc names)

fn checkReservedNames forms: (List a/TopForm) path: String -> (List ty/Diagnostic)
  (fold (fn [(acc (List ty/Diagnostic)) (form a/TopForm)] -> (List ty/Diagnostic) (match form ((a/topDefun d) (checkNamedItems (map (fn [(p a/Param)] -> String p.name) d.params) path (checkReservedName d.name path acc))) ((a/topSchema s) (checkNamedItems (map (fn [(f a/AstField)] -> String f.name) s.fields) path (checkReservedName s.name path acc))) ((a/topEnum e) (fold (fn [(a (List ty/Diagnostic)) (c a/EnumCase)] -> (List ty/Diagnostic) (checkNamedItems (map (fn [(p a/Param)] -> String p.name) c.fields) path (checkReservedName c.name path a))) (checkReservedName e.name path acc) e.cases)) ((a/topModule m) (checkNamedItems m.exported path acc)) (_ acc))) (list) forms)

fn resolveModuleIn mod: ModuleSummary forms: (List a/TopForm) deps: DepIndex -> (List ty/Diagnostic)
  (if (not deps.indexed) (list (makeDiag "ERR_INTERNAL" "resolveModuleIn needs an indexed DepIndex (depIndexOf), got a scan" mod.path))
    (let [(refined (refineEffects mod deps)) (mod2 (pairFirst refined)) (deps2 (pairSecond refined)) (pureConstrained (packagePure! mod2.path)) (p mod2.path) (poses (defunPositions forms))]
      (listAppend (checkReservedNames forms p) (listAppend (checkModuleRules mod2 poses p) (listAppend (checkImportsAndCycles mod2 deps2 p) (listAppend (checkExportClosure mod2 p) (listAppend (checkTypeAnnotations mod2 deps2 poses p) (checkBodies forms mod2 deps2 p pureConstrained))))))))

fn resolveModule mod: ModuleSummary forms: (List a/TopForm) deps: (Map String ModuleSummary) -> (List ty/Diagnostic)
  (resolveModuleIn mod forms (depIndexOf deps))

fn checkTypeTree t: ty/Type bound: (Map String Bool) mod: ModuleSummary deps: (Map String ModuleSummary) where: String path: String acc: (List ty/Diagnostic) -> (List ty/Diagnostic)
  (checkTypeTreeIx t bound mod (depScanOf deps) where path acc)

fn matchFamily arms: (List rd/SExpr) mod: ModuleSummary deps: (Map String ModuleSummary) -> String
  (matchFamilyIx arms mod (depScanOf deps))

fn ctorPatternAtom? pat: rd/SExpr family: String mod: ModuleSummary deps: (Map String ModuleSummary) -> Bool
  (ctorPatternAtomIx? pat family mod (depScanOf deps))

fn unreachableArmDiags arms: (List rd/SExpr) family: String mod: ModuleSummary deps: (Map String ModuleSummary) path: String seenCatchall: Bool -> (List ty/Diagnostic)
  (unreachableArmDiagsIx arms family mod (depScanOf deps) path seenCatchall)
