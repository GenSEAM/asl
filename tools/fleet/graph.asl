(module asl-tools/fleet/graph
  :x [main mentionSuites docRow? ledgerRow? Entry Graph graphOf uniqStrings pruneGraphs! keepGraphs headerOf headerFields literalsOf entryOf rowText rowOf parseTree treeEntries! loadGraph! loadGraphIn! graphFile! latestFile! classTagFor testSuffix excludedSegments suiteExports classTag classRev driverOwnedPrefixes graphFor! resolve resolveFrom guessNames namedBy mentionedBy affected selectSuites selectImpact reachSuites selectSymbols selectTrain selectTrainB selectSymbolsB grainOf okMemoOf symbolOnly? changedSyms ownTests closureFiles closureIds closureUnion importClosure closureDigest cacheRoot! gitRun! gitOut! allSuites testPath?]
  :i [(asl-tools/fleet/run :a fr)])

; (:m :ref TRAIN-GRAPH :do "the import graph asl train selects suites from: one row per tracked file keyed by its git blob, so a head shares every unchanged row with the graph of the head before it; the reverse index is rebuilt in memory from rows (maps, no list scans), and the rows are cached per tree id")

(schema Entry
  (:f path String)
  (:f blob String)
  (:f module String)
  (:f imports (List String))
  (:f literals (List String))
  (:f suite Bool))

(schema Graph
  (:f tree String)
  (:f entries (Map String Entry))
  (:f declared (Map String (List String)))
  (:f reverse (Map String (List String)))
  (:f literal (Map String (List String)))
  (:f byBase (Map String (List String)))
  (:f near (Map String (List String)))
  (:f paths (List String))
  (:f ids (Map String Int64))
  (:f names (Map Int64 String))
  (:f lines (Map Int64 String))
  (:f edges (Map Int64 (List Int64)))
  (:f parsed Int64)
  (:f reused Int64))

fn sep -> String
  "\u001f"

fn ! cacheRoot! -> String
  (optionOr (envGet "ASL_TRAIN_CACHE") (str (optionOr (envGet "HOME") ".") "/.asl/run/train"))

; (:m :ref TRAIN-MERGE-EMPTY-CONFLICT :do "one git child with its own time limit in seconds; the Done keeps exit and verdict, so a caller tells a kill by the limit (verdict timeout, exit 124) from a git failure")
fn ! gitRun! dir: String args: (List String) limitS: Int64 -> fr/Done
  (fr/runOneLimited (fr/job (listAppend (list "git" "-c" "core.quotepath=off" "-C" dir) args) dir (fr/childEnv (list))) (fr/limits limitS 0))

fn ! gitOut! dir: String args: (List String) -> (Result String String)
  (let [(d (gitRun! dir args 300))]
    (if (= d.exit 0) (ok d.out)
      (err (str "git " (stringJoin args " ") " in " dir ": exit " d.exit ": " (stringTrim d.out)))))

; (:m :do "scanning: byte offsets, strings and ; comments skipped so a paren inside either never counts")

fn stringEnd b: Bytes n: Int64 i: Int64 -> Int64
  (cond
    ((>= i n) n)
    ((= (bytesGet b i) 92) (stringEnd b n (+ i 2)))
    ((= (bytesGet b i) 34) i)
    (else (stringEnd b n (+ i 1))))

fn lineEnd b: Bytes n: Int64 i: Int64 -> Int64
  (cond
    ((>= i n) n)
    ((= (bytesGet b i) 10) i)
    (else (lineEnd b n (+ i 1))))

fn formEnd b: Bytes n: Int64 i: Int64 depth: Int64 -> Int64
  (if (>= i n) n
    (let [(c (bytesGet b i))]
      (cond
        ((= c 34) (formEnd b n (+ (stringEnd b n (+ i 1)) 1) depth))
        ((= c 59) (formEnd b n (lineEnd b n i) depth))
        ((or (= c 40) (= c 91)) (formEnd b n (+ i 1) (+ depth 1)))
        ((or (= c 41) (= c 93)) (if (<= depth 1) (+ i 1) (formEnd b n (+ i 1) (- depth 1))))
        (else (formEnd b n (+ i 1) depth)))))

; (:m :do "the first top-level form that is (module ...): comments, strings and other forms before it are skipped whole")
fn moduleStart source: String b: Bytes n: Int64 i: Int64 -> Int64
  (if (>= i n) -1
    (let [(c (bytesGet b i))]
      (cond
        ((= c 59) (moduleStart source b n (lineEnd b n i)))
        ((= c 34) (moduleStart source b n (+ (stringEnd b n (+ i 1)) 1)))
        ((or (= c 40) (= c 91))
          (if (= (optionOr (stringSlice source i (+ i 8)) "") "(module ") i (moduleStart source b n (formEnd b n i 0))))
        (else (moduleStart source b n (+ i 1))))))

fn headerOf source: String -> String
  (let [(b (stringToBytes source))
        (n (bytesLength b))
        (start (moduleStart source b n 0))]
    (if (< start 0) "" (optionOr (stringSlice source start (formEnd b n start 0)) "")))

fn delimiter? c: Int64 -> Bool
  (or (= c 32) (or (= c 9) (or (= c 10) (or (= c 13) (or (= c 40) (or (= c 41) (or (= c 91) (or (= c 93) (or (= c 34) (= c 59))))))))))

fn atomEnd b: Bytes n: Int64 i: Int64 -> Int64
  (if (or (>= i n) (delimiter? (bytesGet b i))) i (atomEnd b n (+ i 1)))

fn tokens text: String b: Bytes n: Int64 i: Int64 acc: (List String) -> (List String)
  (if (>= i n) (listReverse acc)
    (let [(c (bytesGet b i))]
      (cond
        ((or (= c 32) (or (= c 9) (or (= c 10) (= c 13)))) (tokens text b n (+ i 1) acc))
        ((= c 59) (tokens text b n (lineEnd b n i) acc))
        ((or (= c 40) (= c 91)) (tokens text b n (+ i 1) (cons "(" acc)))
        ((or (= c 41) (= c 93)) (tokens text b n (+ i 1) (cons ")" acc)))
        ((= c 34) (tokens text b n (+ (stringEnd b n (+ i 1)) 1) (cons "\"" acc)))
        (else (let [(j (atomEnd b n i))]
                (tokens text b n j (cons (optionOr (stringSlice text i j) "") acc)))))))

fn atom? t: String -> Bool
  (and (!= t "(") (and (!= t ")") (!= t "\"")))

fn skipForm toks: (List String) depth: Int64 -> (List String)
  (if (<= depth 0) toks
    (match (listHead toks)
      ((none) (list))
      ((some t) (let [(rest (optionOr (listTail toks) (list)))]
                  (cond ((= t "(") (skipForm rest (+ depth 1)))
                        ((= t ")") (skipForm rest (- depth 1)))
                        (else (skipForm rest depth)))))))

fn items toks: (List String) acc: (List String) -> (Pair (List String) (List String))
  (match (listHead toks)
    ((none) (pair (listReverse acc) (list)))
    ((some t) (let [(rest (optionOr (listTail toks) (list)))]
                (cond
                  ((= t ")") (pair (listReverse acc) rest))
                  ((= t "(") (let [(name (optionOr (listHead rest) ""))]
                               (items (skipForm rest 1) (if (atom? name) (cons name acc) acc))))
                  ((atom? t) (items rest (cons t acc)))
                  (else (items rest acc))))))

; (:m :do "walks the module form's top level: (module NAME ... :x [..] :i [..] ...); returns (name exports imports)")
fn fieldsLoop toks: (List String) xs: (List String) is: (List String) -> (Pair (List String) (List String))
  (match (listHead toks)
    ((none) (pair xs is))
    ((some t) (let [(rest (optionOr (listTail toks) (list)))
                    (opens (= (optionOr (listHead rest) "") "("))]
                (cond
                  ((= t ")") (pair xs is))
                  ((and opens (= t ":x")) (let [(got (items (optionOr (listTail rest) (list)) (list)))]
                                            (fieldsLoop (pairSecond got) (listAppend xs (pairFirst got)) is)))
                  ((and opens (= t ":i")) (let [(got (items (optionOr (listTail rest) (list)) (list)))]
                                            (fieldsLoop (pairSecond got) xs (listAppend is (pairFirst got)))))
                  ((= t "(") (fieldsLoop (skipForm rest 1) xs is))
                  (else (fieldsLoop rest xs is))))))

fn headerFields header: String -> (Pair String (Pair (List String) (List String)))
  (let [(b (stringToBytes header))
        (toks (tokens header b (bytesLength b) 0 (list)))
        (name (optionOr (listGet toks 2) ""))
        (fields (fieldsLoop (optionOr (listTail (optionOr (listTail (optionOr (listTail toks) (list))) (list))) (list)) (list) (list)))]
    (if (and (= (optionOr (listGet toks 0) "") "(") (and (= (optionOr (listGet toks 1) "") "module") (atom? name)))
      (pair name fields)
      (pair "" (pair (list) (list)))))

fn pathLike? s: String -> Bool
  (and (>= (stringLength s) 3)
    (and (<= (stringLength s) 300)
      (and (or (stringContains? s "/") (stringContains? s "."))
        (not (or (stringContains? s " ") (or (stringContains? s "\t") (or (stringContains? s "\n") (or (stringContains? s "\\") (stringContains? s (sep))))))))))

fn alnumByte? c: Int64 -> Bool
  (or (and (>= c 48) (<= c 57)) (or (and (>= c 65) (<= c 90)) (and (>= c 97) (<= c 122))))

fn headLen b: Bytes n: Int64 i: Int64 -> Int64
  (if (and (< i n) (alnumByte? (bytesGet b i))) (headLen b n (+ i 1)) i)

; (:m :ref AFFECTED-MISSES-SUBPROCESS :do "a string literal holding a (:name form, the shape a suite passes to ./bin/asl, yields the pseudo literal form:name; formReaders links asl/tools/name/ to the suites that spawn that form")
fn formLits lit: String -> (List String)
  (if (stringContains? lit "(:")
    (filter (fn [(s String)] -> Bool (!= s "form:"))
            (map (fn [(seg String)] -> String (let [(b (stringToBytes seg))] (str "form:" (optionOr (stringSlice seg 0 (headLen b (bytesLength b) 0)) ""))))
                 (listDrop (stringSplit lit "(:") 1)))
    (list))

; (:m :ref AFFECTED-MISSES-SUBPROCESS :do "a literal with spaces, a command line such as ./bin/asl run asl/tools/x.asl, yields each of its whitespace tokens that is a .asl path, so a suite naming the file inside a command depends on it like one naming it alone")
fn spacedPaths lit: String -> (List String)
  (if (stringContains? lit " ")
    (filter (fn [(t String)] -> Bool (and (stringEndsWith? t ".asl") (pathLike? t)))
            (map (fn [(t String)] -> String (stringReplace (stringReplace t "'" "") "\"" "")) (stringSplit lit " ")))
    (list))

fn litAdd lit: String acc: (List String) -> (List String)
  (listAppend (formLits lit) (listAppend (spacedPaths lit) (if (pathLike? lit) (cons lit acc) acc)))

fn litLoop text: String b: Bytes n: Int64 i: Int64 acc: (List String) -> (List String)
  (if (>= i n) acc
    (let [(c (bytesGet b i))]
      (cond
        ((= c 59) (litLoop text b n (lineEnd b n i) acc))
        ((= c 34) (let [(j (stringEnd b n (+ i 1)))
                        (lit (optionOr (stringSlice text (+ i 1) j) ""))]
                    (litLoop text b n (+ j 1) (litAdd lit acc))))
        (else (litLoop text b n (+ i 1) acc)))))

fn uniqStrings xs: (List String) -> (List String)
  (uniq xs)

fn uniq xs: (List String) -> (List String)
  (mapKeys (fold (fn [(m (Map String Bool)) (x String)] -> (Map String Bool) (mapSet m x true)) (mapEmpty) xs))

fn literalsOf source: String -> (List String)
  (let [(b (stringToBytes source))]
    (uniq (litLoop source b (bytesLength b) 0 (list))))

; (:m :ref TRAIN23 :do "cherry-picked from sh/HLLOWS 22b351910: deliberately-invalid negative fixtures under an /invalid/ segment (meant to be fed only through their own driver's grader-owned probes, never run standalone) were marked :suite true like any real Test.asl; same exclusion suiteRunner.asl's isExcludedSegment already applies")
; (:m :ref MAINFIX8 :do "driverOwnedPath?: generalizes the same gap to every file under a driver-owned fixture directory, not a per-file list: tests/acceptance/r1Host/runner/* are all expected-failure fixtures feeding run.asl's own U4.rejects/failureNamesSite probes (none meant to run standalone; verified no real suite lives there), tests/harnessBench/cases/* are benchmark fixtures with intended-wrong answers graded only by verifyCases.sh/.asl; scoped to these two subdirectories, not all of tests/acceptance/r1Host/, so the ~100 other r1Host suites stay selectable")
; (:m :ref MAINFIX12 :do "exported: loadGraph!'s per-blob row reuse (entryFor!) and its per-tree cache file both carry an unchanged file's cached Entry.suite forward verbatim, so a fixture whose content never changes keeps whatever :suite value an older graph.asl version computed for it even after testPath?/driverOwnedPath? changes here; train.asl can no longer trust gr/selectSuites/gr/allSuites alone and re-applies this same predicate to its own picked suites")
; (:m :ref GRAPH-CACHE-VERSION :do "the classification rule data in one place each: testPath? and entryOf read these lists and classTag digests the same lists, so editing a rule changes the cache tag with no bump")
fn testSuffix -> String
  "Test.asl"

fn excludedSegments -> (List String)
  (list "/fixtures/" "/invalid/")

fn suiteExports -> (List String)
  (list "runTests" "main")

fn testPath? path: String -> Bool
  (and (stringEndsWith? path (testSuffix)) (not (listAny? (fn [(s String)] -> Bool (stringContains? path s)) (excludedSegments))) (not (driverOwnedPath? path)))

; (:m :ref MAINRED7 :do "13 r1Host negative fixtures are exact-path driver-owned: each is rejected on purpose (ERR_LETREC, ERR_UNKNOWN_SYMBOL, ERR_ARITY, ERR_MATCH_NONEXHAUSTIVE, ERR_UNRESOLVED_IMPORT, ERR_DEPTH) and run only through tests/acceptance/r1Host/run.asl probes; exact paths, not directories, keep importOkTest, acyclicControlTest and the other real suites beside them selectable")
; (:m :ref MAINFIX12 :do "tests/conformance/agentLoopCutover/cutoverTest.asl refuses to run standalone itself (asserts ASL_SPAWN_LOG is set, which only its driver tests/conformance/agentLoopCutover/cutoverGate.asl sets before spawning it as a child) but still ends in Test.asl and exports runTests, so gr/entryOf marked it suite:true and train selected and ran it directly; cutoverGate.asl itself is not Test.asl-suffixed so it was never at risk of the same double-selection. An exact full path works the same as a directory prefix here since stringStartsWith? only matches this one file")
fn driverOwnedPath? path: String -> Bool
  (listAny? (fn [(prefix String)] -> Bool (stringStartsWith? path prefix))
            (driverOwnedPrefixes))

; (:m :ref GRAPH-CACHE-VERSION :do "the rule list driverOwnedPath? matches against, its own fn so classTag digests it")
fn driverOwnedPrefixes -> (List String)
  (list "tests/acceptance/r1Host/runner/" "tests/harnessBench/cases/"
                  "tests/conformance/agentLoopCutover/cutoverTest.asl"
                  "tests/acceptance/r1Host/check/letrecLaterTest.asl" "tests/acceptance/r1Host/check/letrecSelfTest.asl" "tests/acceptance/r1Host/check/letrecValueTest.asl"
                  "tests/acceptance/r1Host/check/unknownCallTest.asl" "tests/acceptance/r1Host/generated/depth/deepListTest.asl"
                  "tests/acceptance/r1Host/loader/r1proj/tests/cwdTrapTest.asl" "tests/acceptance/r1Host/loader/r1proj/tests/dotDotEscapeTest.asl"
                  "tests/acceptance/r1Host/loader/r1proj/tests/misspelledMemberTest.asl" "tests/acceptance/r1Host/loader/r1proj/tests/symlinkEscapeTest.asl"
                  "tests/acceptance/r1Host/loader/r1proj/tests/transitiveUnresolvedTest.asl"
                  "tests/acceptance/r1Host/sem/arityExtraTest.asl" "tests/acceptance/r1Host/sem/arityMissingTest.asl" "tests/acceptance/r1Host/sem/enumMissingTest.asl")

fn entryOf path: String blob: String source: String -> Entry
  (let [(f (headerFields (headerOf source)))
        (exports (pairFirst (pairSecond f)))]
    (Entry :path path :blob blob :module (pairFirst f) :imports (uniq (pairSecond (pairSecond f)))
           :literals (literalsOf source)
           :suite (and (testPath? path) (listAny? (fn [(x String)] -> Bool (listContains? exports x)) (suiteExports)))))

fn rowText e: Entry -> String
  (str e.path "\t" e.blob "\t" e.module "\t" (stringJoin e.imports (sep)) "\t" (stringJoin e.literals (sep)) "\t" (if e.suite "1" "0"))

fn splitSep s: String -> (List String)
  (if (stringEmpty? s) (list) (stringSplit s (sep)))

fn rowOf line: String -> (Option Entry)
  (let [(f (stringSplit line "\t"))]
    (if (!= (listLength f) 6) (none)
      (some (Entry :path (optionOr (listGet f 0) "") :blob (optionOr (listGet f 1) "") :module (optionOr (listGet f 2) "")
                   :imports (splitSep (optionOr (listGet f 3) "")) :literals (splitSep (optionOr (listGet f 4) ""))
                   :suite (= (optionOr (listGet f 5) "") "1")))))

; (:m :do "git ls-tree -r rows are MODE blob SHA TAB PATH; anything else (commit entries, warnings) is not a file row")
fn parseTree text: String -> (List (Pair String String))
  (fold (fn [(acc (List (Pair String String))) (line String)] -> (List (Pair String String))
          (let [(tab (stringSplit line "\t"))
                (meta (stringSplit (optionOr (listGet tab 0) "") " "))]
            (if (and (= (listLength tab) 2) (and (= (listLength meta) 3) (= (optionOr (listGet meta 1) "") "blob")))
              (cons (pair (optionOr (listGet tab 1) "") (optionOr (listGet meta 2) "")) acc)
              acc)))
        (list) (stringLines text))

fn ! treeEntries! repo: String rev: String -> (Result (Pair String (List (Pair String String))) String)
  (match (gitOut! repo (list "rev-parse" "--verify" (str rev "^{tree}")))
    ((err e) (err e))
    ((ok treeText)
      (match (gitOut! repo (list "ls-tree" "-r" "--full-tree" rev))
        ((err e) (err e))
        ((ok listing) (ok (pair (stringTrim treeText) (listReverse (parseTree listing))))))))

fn ! readRows! path: String -> (Map String Entry)
  (match (fileReadString path)
    ((err _) (mapEmpty))
    ((ok text) (fold (fn [(m (Map String Entry)) (line String)] -> (Map String Entry)
                       (match (rowOf line) ((none) m) ((some e) (mapSet m e.path e))))
                     (mapEmpty) (stringLines text))))

; (:m :ref GRAPH-CACHE-VERSION :do "classTag digests classRev with the rule lists testPath? and entryOf read (testSuffix excludedSegments suiteExports driverOwnedPrefixes), so editing a rule changes the tag by itself; a change to the logic of those fns is caught by graphCacheTest pinning a digest of their source against classRev, red until classRev and the pin are bumped together, so a changed rule names new cache files and an older graph.asl classification is never carried forward; 12 hex chars name the files")
fn classRev -> Int64
  2

fn classTag -> String
  (classTagFor (classRev) (testSuffix) (excludedSegments) (suiteExports) (driverOwnedPrefixes))

fn classTagFor rev: Int64 suffix: String excluded: (List String) exports: (List String) prefixes: (List String) -> String
  (optionOr (stringSlice (bytesSha256 (stringToBytes (stringJoin (listAppend (list (stringFromInt64 rev) suffix (stringJoin excluded ",") (stringJoin exports ",")) prefixes) "\n"))) 0 12) "")

fn ! graphFile! dir: String tag: String tree: String -> String
  (str dir "/graph-" tag "-" tree ".tsv")

fn ! latestFile! dir: String -> String
  (str dir "/latest")

; (:m :do "a graph file is about 3 MB per tree; after each write only the newest keepGraphs survive, by modification time, so the cache stays bounded")
fn keepGraphs -> Int64
  8

fn ! pruneGraphs! dir: String keep: Int64 -> Int64
  (match (dirList dir)
    ((err _) 0)
    ((ok names)
      (let [(graphs (filter (fn [(n String)] -> Bool (and (stringStartsWith? n "graph-") (stringEndsWith? n ".tsv"))) names))
            (aged (map (fn [(n String)] -> (Pair Int64 String)
                         (pair (match (fileStat (str dir "/" n)) ((ok st) (- 0 st.mtimeNs)) ((err _) 0)) n))
                       graphs))
            (old (listDrop (map pairSecond (listSortBy pairFirst aged)) keep))]
        (fold (fn [(k Int64) (n String)] -> Int64 (match (pathRemove (str dir "/" n)) ((ok _) (+ k 1)) ((err _) k))) 0 old))))

fn ! writeAtomic! path: String text: String -> Bool
  (let [(tmp (str path ".tmp." (procSelf)))]
    (match (fileWrite tmp text)
      ((err _) false)
      ((ok _) (match (pathRename tmp path) ((ok _) true) ((err _) (do (pathRemove tmp) false))))))

; (:m :do "source of one blob: the checked-out file when WORKTREE is a clean checkout of the rev being indexed, else git cat-file")
fn ! sourceOf! repo: String worktree: String path: String blob: String -> String
  (if (stringEmpty? worktree) (resultOr (gitOut! repo (list "cat-file" "blob" blob)) "")
    (match (fileReadString (str worktree "/" path))
      ((ok text) text)
      ((err _) (resultOr (gitOut! repo (list "cat-file" "blob" blob)) ""))))

fn ! entryFor! repo: String worktree: String prior: (Map String Entry) row: (Pair String String) -> (Pair Bool Entry)
  (let [(path (pairFirst row)) (blob (pairSecond row))]
    (match (mapGet prior path)
      ((some e) (if (= e.blob blob) (pair false e) (pair true (fresh! repo worktree path blob))))
      ((none) (pair true (fresh! repo worktree path blob)))))

fn ! fresh! repo: String worktree: String path: String blob: String -> Entry
  (if (stringEndsWith? path ".asl")
    (entryOf path blob (sourceOf! repo worktree path blob))
    (Entry :path path :blob blob :module "" :imports (list) :literals (list) :suite false))

fn push m: (Map String (List String)) k: String v: String -> (Map String (List String))
  (mapSet m k (cons v (optionOr (mapGet m k) (list))))

fn baseName p: String -> String
  (optionOr (listLast (stringSplit p "/")) p)

fn guessNames path: String -> (List String)
  (let [(stem (if (stringEndsWith? path ".asl") (optionOr (stringSlice path 0 (- (stringLength path) 4)) "") ""))
        (parts (stringSplit stem "/"))
        (pkg (if (and (>= (listLength parts) 4) (and (= (listGet parts 0) (some "asl")) (and (= (listGet parts 1) (some "packages")) (= (listGet parts 3) (some "src")))))
               (list (str (optionOr (listGet parts 2) "") "/" (stringJoin (listDrop parts 4) "/")))
               (list)))]
    (if (stringEmpty? stem) (list) (cons stem pkg)))

; (:m :do "an import name resolves to every file declaring that module, else to the path conventions, else stays a ?name key")
fn resolve g: Graph name: String -> (List String)
  (match (mapGet g.declared name)
    ((some paths) paths)
    ((none) (let [(parts (stringSplit name "/"))
                  (guesses (list (str name ".asl")
                                 (str "asl/packages/" (optionOr (listHead parts) "") "/src/" (stringJoin (listDrop parts 1) "/") ".asl")
                                 (str "asl/" name ".asl")))
                  (present (filter (fn [(p String)] -> Bool (mapHas? g.entries p)) guesses))]
              (if (listEmpty? present) (list (str "?" name)) present))))

; (:m :ref MODULE-TEST-SELECT :do "a bare import inside asl/packages/P/, (server :a srv) in an asl-gateway test, names P's own src/server.asl; resolve alone found no module of that name and left a ?server key, so 852 such edges (311 suites) were missing from every closure and reverse walk; the package file is added to whatever resolve finds, and replaces the ?name")
fn packageSrc path: String -> String
  (let [(parts (stringSplit path "/"))]
    (if (and (>= (listLength parts) 3) (and (= (listGet parts 0) (some "asl")) (= (listGet parts 1) (some "packages"))))
      (str "asl/packages/" (optionOr (listGet parts 2) "") "/src/") ""))

fn resolveFrom g: Graph importer: String name: String -> (List String)
  (let [(base (resolve g name))
        (src (packageSrc importer))
        (local (str src name ".asl"))]
    (if (and (not (stringEmpty? src)) (mapHas? g.entries local))
      (uniq (cons local (filter (fn [(p String)] -> Bool (not (stringStartsWith? p "?"))) base)))
      base))

fn graphOf tree: String entries: (Map String Entry) parsed: Int64 reused: Int64 -> Graph
  (let [(values (mapValues entries))
        (declared (fold (fn [(m (Map String (List String))) (e Entry)] -> (Map String (List String))
                          (if (stringEmpty? e.module) m (push m e.module e.path)))
                        (mapEmpty) values))
        (bare (Graph :tree tree :entries entries :declared declared :reverse (mapEmpty) :literal (mapEmpty) :byBase (mapEmpty) :near (mapEmpty) :paths (mapKeys entries) :ids (mapEmpty) :names (mapEmpty) :lines (mapEmpty) :edges (mapEmpty) :parsed parsed :reused reused))
        (imported (fold (fn [(m (Map String (List String))) (e Entry)] -> (Map String (List String))
                          (mapSet m e.path (fold (fn [(acc (List String)) (n String)] -> (List String) (listAppend acc (resolveFrom bare e.path n))) (list) e.imports)))
                        (mapEmpty) values))
        (reverse (fold (fn [(m (Map String (List String))) (e Entry)] -> (Map String (List String))
                         (fold (fn [(m3 (Map String (List String))) (target String)] -> (Map String (List String)) (push m3 target e.path))
                               m (optionOr (mapGet imported e.path) (list))))
                       (mapEmpty) values))
        (literal (fold (fn [(m (Map String (List String))) (e Entry)] -> (Map String (List String))
                         (fold (fn [(m2 (Map String (List String))) (l String)] -> (Map String (List String)) (push m2 l e.path)) m e.literals))
                       (mapEmpty) values))
        (byBase (fold (fn [(m (Map String (List String))) (l String)] -> (Map String (List String)) (push m (baseName l) l))
                      (mapEmpty) (mapKeys literal)))
        (near (fold (fn [(m (Map String (List String))) (p String)] -> (Map String (List String)) (fold (fn [(m2 (Map String (List String))) (d String)] -> (Map String (List String)) (push m2 d p)) m (dirPrefixes p))) (mapEmpty) bare.paths))
        (numbered (fold (fn [(acc (Pair (Map String Int64) Int64)) (p String)] -> (Pair (Map String Int64) Int64)
                          (pair (mapSet (pairFirst acc) p (pairSecond acc)) (+ (pairSecond acc) 1)))
                        (pair (mapEmpty) 0) bare.paths))
        (ids (pairFirst numbered))
        (names (fold (fn [(m (Map Int64 String)) (p String)] -> (Map Int64 String) (mapSet m (optionOr (mapGet ids p) 0) p)) (mapEmpty) bare.paths))
        (lines (fold (fn [(m (Map Int64 String)) (e Entry)] -> (Map Int64 String) (mapSet m (optionOr (mapGet ids e.path) 0) (str e.path " " e.blob))) (mapEmpty) values))
        (edges (fold (fn [(m (Map Int64 (List Int64))) (e Entry)] -> (Map Int64 (List Int64))
                       (let [(targets (listAppend (optionOr (mapGet imported e.path) (list))
                                                  (fold (fn [(acc (List String)) (l String)] -> (List String)
                                                          (cond ((mapHas? entries l) (cons l acc))
                                                                ((stringEndsWith? l "/") (listAppend acc (nearUnder near l)))
                                                                (else acc)))
                                                        (list) e.literals)))]
                         (mapSet m (optionOr (mapGet ids e.path) 0)
                                 (fold (fn [(acc (List Int64)) (t String)] -> (List Int64)
                                         (match (mapGet ids t) ((some i) (cons i acc)) ((none) acc)))
                                       (list) targets))))
                     (mapEmpty) values))]
    (Graph :tree tree :entries entries :declared declared :reverse reverse :literal literal :byBase byBase :near near :paths bare.paths :ids ids :names names :lines lines :edges edges :parsed parsed :reused reused))

; (:m :do "the graph of REV in REPO: rows cached per tree id; a new tree reuses every row whose blob the latest cached graph already parsed")
fn ! loadGraph! repo: String worktree: String rev: String -> (Result Graph String)
  (loadGraphIn! (cacheRoot!) (classTag) repo worktree rev)

fn ! loadGraphIn! dir: String tag: String repo: String worktree: String rev: String -> (Result Graph String)
  (match (treeEntries! repo rev)
    ((err e) (err e))
    ((ok listing)
      (let [(tree (pairFirst listing))
            (cached (graphFile! dir tag tree))]
        (if (fileExists? cached)
          (let [(rows (readRows! cached))] (ok (graphOf tree rows 0 (mapSize rows))))
          (let [(latest (let [(t (stringTrim (resultOr (fileReadString (latestFile! dir)) "")))] (if (stringStartsWith? t (str tag " ")) (stringTrim (optionOr (stringSlice t (+ 1 (stringLength tag)) (stringLength t)) "")) "")))
                (prior (if (stringEmpty? (stringTrim latest)) (mapEmpty) (readRows! (graphFile! dir tag (stringTrim latest)))))
                (built (fold (fn [(acc (Pair (Map String Entry) Int64)) (row (Pair String String))] -> (Pair (Map String Entry) Int64)
                               (let [(r (entryFor! repo worktree prior row))]
                                 (pair (mapSet (pairFirst acc) (pairSecond r).path (pairSecond r)) (if (pairFirst r) (+ (pairSecond acc) 1) (pairSecond acc)))))
                             (pair (mapEmpty) 0) (pairSecond listing)))
                (entries (pairFirst built))
                (text (str (stringJoin (map rowText (mapValues entries)) "\n") "\n"))
                (_ (fr/runOne (fr/job (list "mkdir" "-p" dir) "." (fr/childEnv (list)))))
                (saved (writeAtomic! cached text))
                (_ (if saved (writeAtomic! (latestFile! dir) (str tag " " tree)) false))
                (_ (pruneGraphs! dir (keepGraphs)))]
            (ok (graphOf tree entries (pairSecond built) (- (mapSize entries) (pairSecond built)))))))))

fn ! graphFor! repo: String worktree: String rev: String -> (Result Graph String)
  (loadGraph! repo worktree rev)

; (:m :do "a directory literal stands for the files at most nearDepth segments below it: (str \"tests/golden/\" name) reads tests/golden/x, (str \"asl/packages/\" pkg \"/doc.asn\") reads asl/packages/p/doc.asn; deeper files are reached through imports, so a bare asl/packages/ literal does not make its holder depend on every source below it")
fn nearDepth -> Int64
  2

fn dirPrefixes path: String -> (List String)
  (let [(parts (stringSplit path "/"))]
    (map (fn [(k Int64)] -> String (str (stringJoin (listTake parts k) "/") "/")) (range (max 1 (- (listLength parts) (nearDepth))) (listLength parts))))

; (:m :ref AFFECTED-MISSES-SUBPROCESS :do "the suites that spawn the form a changed asl/tools file serves: asl/tools/D/... is served by (:D ...) forms and asl/tools/D.asl by (:D ...) too; a suite naming the form in a string is conservatively taken to depend on the whole directory")
fn formReaders g: Graph path: String -> (List String)
  (let [(parts (stringSplit path "/"))
        (dir (optionOr (listGet parts 2) ""))
        (name (if (= (listLength parts) 3) (if (stringEndsWith? dir ".asl") (optionOr (stringSlice dir 0 (- (stringLength dir) 4)) "") "") dir))]
    (if (and (>= (listLength parts) 3) (and (= (listGet parts 0) (some "asl")) (and (= (listGet parts 1) (some "tools")) (not (stringEmpty? name)))))
      (optionOr (mapGet g.literal (str "form:" name)) (list))
      (list)))

; (:m :do "the files whose source names PATH itself: the exact path or a tail of it, or the form its asl/tools directory serves")
fn namedBy g: Graph path: String -> (List String)
  (let [(exact (optionOr (mapGet g.literal path) (list)))
        (tails (fold (fn [(acc (List String)) (l String)] -> (List String)
                       (if (and (!= l path) (and (stringContains? l "/") (stringEndsWith? path (str "/" l))))
                         (listAppend acc (optionOr (mapGet g.literal l) (list))) acc))
                     (list) (optionOr (mapGet g.byBase (baseName path)) (list))))]
    (uniq (listAppend (formReaders g path) (listAppend exact tails))))

; (:m :do "the files whose source names PATH as a string: the exact path, a directory holding it, or a tail of it")
fn mentionedBy g: Graph path: String -> (List String)
  (let [(dirs (fold (fn [(acc (List String)) (d String)] -> (List String)
                      (listAppend acc (listAppend (optionOr (mapGet g.literal d) (list))
                                                  (optionOr (mapGet g.literal (optionOr (stringSlice d 0 (- (stringLength d) 1)) "")) (list)))))
                    (list) (dirPrefixes path)))]
    (uniq (listAppend (namedBy g path) dirs)))

fn walk g: Graph frontier: (List String) seen: (Map String Bool) -> (Map String Bool)
  (match (listHead frontier)
    ((none) seen)
    ((some p) (let [(rest (optionOr (listTail frontier) (list)))]
                (if (mapHas? seen p) (walk g rest seen)
                  (walk g (listAppend (optionOr (mapGet g.reverse p) (list)) rest) (mapSet seen p true))))))

; (:m :do "every file reached backwards from CHANGED: the file itself (or the ?names a deleted file was imported by), its importers, transitively, and the readers of its path")
fn affected g: Graph changed: (List String) -> (Map String Bool)
  (let [(seeds (fold (fn [(acc (List String)) (p String)] -> (List String)
                       (listAppend acc (listAppend (cons p (map (fn [(n String)] -> String (str "?" n)) (guessNames p))) (mentionedBy g p))))
                     (list) changed))]
    (walk g seeds (mapEmpty)))

fn allSuites g: Graph -> (List String)
  (map (fn [(e Entry)] -> String e.path) (filter (fn [(e Entry)] -> Bool e.suite) (mapValues g.entries)))

fn global? path: String -> Bool
  (= path "asl/prelude/prelude.asl")

; (:m :do "suites reached from CHANGED; the prelude every module imports implicitly reaches all of them")
fn selectSuites g: Graph changed: (List String) -> (List String)
  (if (listAny? global? changed) (listSort (allSuites g))
    (let [(hit (affected g changed))]
      (listSort (filter (fn [(p String)] -> Bool (mapHas? hit p)) (allSuites g)))))

; (:m :ref TRAIN-WALL :do "where a changed file's own suites live: its package root for asl/packages/P/..., else the tests/ directory beside the directory that holds it (asl/tools/svdImport.asl and asl/tools/tests/x.svd both give asl/tools/tests/); empty for a file under no directory or under a top-level tests/")
fn ownTests path: String -> String
  (let [(parts (stringSplit path "/"))
        (dirs (listTake parts (- (listLength parts) 1)))
        (cut (optionOr (listFind (fn [(i Int64)] -> Bool (= (listGet dirs i) (some "tests"))) (range 0 (listLength dirs))) (listLength dirs)))]
    (if (and (>= (listLength parts) 3) (and (= (listGet parts 0) (some "asl")) (= (listGet parts 1) (some "packages"))))
      (str "asl/packages/" (optionOr (listGet parts 2) "") "/")
      (if (= cut 0) "" (str (stringJoin (listTake dirs cut) "/") "/tests/"))))

; (:m :ref TRAIN-WALL :do "the merge-train selection: the changed files' own suites (ownTests) plus every suite whose import closure reaches a changed file or a file that names a changed path exactly; a directory literal does not count, since a source holding \"asl/\" or \"asl/tools/\" (gate.asl, native.asl) made a 3-file asl/tools change select 85 suites and run 3209 s; selectSuites keeps those readers for the full run")
; (:m :ref GRAPH-SELECT-OVERREACH :do "the suites a string mention of PATH reaches, at depth one: a suite that names the path (or spawns its form) itself, and the suites that directly import a non-suite module that names it. A mention is not an import, so the mentioning module's own importers are not followed transitively: a module that merely names a path (an error text, a spawned command) would otherwise pull in every suite that reaches it through asl-cli or asl-tools; the train's full selection every fullEvery-th merge is the backstop for a mention reached in two or more hops")
fn mentionSuites g: Graph path: String -> (List String)
  (let [(suites (allSuites g))
        (direct (ledgerRow? path))]
    (uniq (fold (fn [(acc (List String)) (r String)] -> (List String)
                  (cond
                    ((listContains? suites r) (listAppend acc (list r)))
                    (direct acc)
                    (else (listAppend acc (filter (fn [(i String)] -> Bool (listContains? suites i)) (optionOr (mapGet g.reverse r) (list)))))))
                (list) (namedBy g path))))

; (:m :ref TRAIN-NEVER-LANDS :do "a row ledger under .asl/mem/ (grades.asn, knownRed.asn, ...) is data a module reads or writes in whatever repo it is handed, a unit worktree or a test fixture, never code a suite's verdict runs through: its mention reaches only the suites that name the file themselves, not the suites importing a module that names it. On node2 every unit branch carries the conductor's own grade row, and that one row selected 30 suites (every conductor importer, trialDriverTest and pipeE2eTest among them), so a 2-file asl-intel unit trained 30 to 60 min and was killed by the train limit or the next conductor restart; the full selection every fullEvery-th train still follows the mention transitively")
fn ledgerRow? path: String -> Bool
  (and (stringStartsWith? path ".asl/mem/") (stringEndsWith? path ".asn"))

; (:m :ref GRAPH-SELECT-OVERREACH :do "a doc ledger row file, asl/doc/*.asn or a doc.asn: it carries no code, so a change to it needs no symbol analysis and keeps the symbol grain of the rest of the change; its readers are the suites that name the file plus docLedgerTest, which reads asl/doc through dirList rather than naming a file, so selectImpact and selectSymbols add docLedgerTest explicitly (addDocLedger) whenever a changed path is a doc row")
fn docRow? path: String -> Bool
  (and (stringEndsWith? path ".asn")
       (or (= path "doc.asn") (or (stringEndsWith? path "/doc.asn") (stringStartsWith? path "asl/doc/"))))

fn docLedgerTest -> String
  "asl/packages/asl-gates/tests/docLedgerTest.asl"

; (:m :ref GRAPH-SELECT-OVERREACH :do "docLedgerTest is not reachable through the graph for a doc row: it reads asl/doc with dirList and so names no row file; add it explicitly when a changed path is a doc row and the suite is in the graph")
fn addDocLedger g: Graph changed: (List String) sel: (List String) -> (List String)
  (if (and (listAny? docRow? changed) (listContains? (allSuites g) (docLedgerTest)))
    (listSort (uniq (listAppend sel (list (docLedgerTest)))))
    sel)

fn selectImpact g: Graph changed: (List String) -> (List String)
  (if (listAny? global? changed) (listSort (allSuites g))
    (let [(seeds (fold (fn [(acc (List String)) (p String)] -> (List String)
                         (listAppend acc (cons p (map (fn [(n String)] -> String (str "?" n)) (guessNames p)))))
                       (list) changed))
          (hit (walk g seeds (mapEmpty)))
          (mentioned (fold (fn [(acc (List String)) (p String)] -> (List String) (listAppend acc (mentionSuites g p))) (list) changed))
          (roots (filter (fn [(r String)] -> Bool (not (stringEmpty? r))) (uniq (map ownTests changed))))]
      (addDocLedger g changed (listSort (filter (fn [(p String)] -> Bool (or (mapHas? hit p) (or (listContains? mentioned p) (listAny? (fn [(r String)] -> Bool (stringStartsWith? p r)) roots)))) (allSuites g))))))

; (:m :ref TRAIN-NOFIT-502 :do "the suites a hunk reaches: selectImpact without its ownTests roots, so a suite runs only when its import closure or a direct mention holds a changed file; on node2 2026-11-26 one asl-agent file and three asl/tools files selected every suite of asl-agent, asl/tools/tests and tools/tests by directory, 548 of them for 16 changed files")
fn reachSuites g: Graph changed: (List String) -> (List String)
  (if (listAny? global? changed) (listSort (allSuites g))
    (let [(seeds (fold (fn [(acc (List String)) (p String)] -> (List String)
                         (listAppend acc (cons p (map (fn [(n String)] -> String (str "?" n)) (guessNames p)))))
                       (list) changed))
          (hit (walk g seeds (mapEmpty)))
          (mentioned (fold (fn [(m (Map String Bool)) (p String)] -> (Map String Bool) (fold (fn [(m2 (Map String Bool)) (s String)] -> (Map String Bool) (mapSet m2 s true)) m (mentionSuites g p))) (mapEmpty) changed))]
      (addDocLedger g changed (listSort (filter (fn [(p String)] -> Bool (or (mapHas? hit p) (mapHas? mentioned p))) (allSuites g))))))

fn nearUnder near: (Map String (List String)) dir: String -> (List String)
  (let [(d (if (stringEndsWith? dir "/") dir (str dir "/")))]
    (optionOr (mapGet near d) (list)))

fn underDir g: Graph dir: String -> (List String)
  (nearUnder g.near dir)

; (:m :ref GRAPH-CLOSURE-MEMO :do "graphOf resolves every entry's imports and path literals once into integer edges (ids follow sorted path order); a closure is one walk over those edges marking a byte per file, so closing 1497 suites no longer re-resolves each edge per suite, and reading the marks in id order gives the sorted order mapKeys gave")
fn markIds edges: (Map Int64 (List Int64)) seen: Bytes stack: (List Int64) found: (List Int64) -> (List Int64)
  (match (listHead stack)
    ((none) found)
    ((some i) (let [(rest (optionOr (listTail stack) (list)))]
                (if (= (bytesGet seen i) 1) (markIds edges seen rest found)
                  (do (bytesSet seen i 1)
                      (markIds edges seen (fold (fn [(acc (List Int64)) (j Int64)] -> (List Int64) (if (= (bytesGet seen j) 1) acc (cons j acc)))
                                                rest (optionOr (mapGet edges i) (list)))
                               (cons i found)))))))

; (:m :ref GRAPH-CLOSURE-MEMO :do "the union of the closures of SUITES as one sorted list; folding closureFiles lists with listAppend copied the growing accumulator once per suite, 50 s of 1497 closures (1.2M entries) in suiteSalts!")
fn closureUnion g: Graph suites: (List String) -> (List String)
  (map (fn [(i Int64)] -> String (optionOr (mapGet g.names i) ""))
       (listSort (markIds g.edges (bytesAlloc (listLength g.paths))
                          (fold (fn [(acc (List Int64)) (p String)] -> (List Int64) (match (mapGet g.ids p) ((some i) (cons i acc)) ((none) acc)))
                                (list) (cons "asl/prelude/prelude.asl" suites))
                          (list))))

fn closureIds g: Graph suite: String -> (List Int64)
  (listSort (markIds g.edges (bytesAlloc (listLength g.paths))
                     (fold (fn [(acc (List Int64)) (p String)] -> (List Int64) (match (mapGet g.ids p) ((some i) (cons i acc)) ((none) acc)))
                           (list) (list suite "asl/prelude/prelude.asl"))
                     (list)))

; (:m :do "the files a suite's verdict depends on: its import closure, the files and directories it names, and the prelude")
fn closureFiles g: Graph suite: String -> (List String)
  (map (fn [(i Int64)] -> String (optionOr (mapGet g.names i) "")) (closureIds g suite))

fn importsForward g: Graph frontier: (List String) seen: (Map String Bool) -> (Map String Bool)
  (match (listHead frontier)
    ((none) seen)
    ((some p) (let [(rest (optionOr (listTail frontier) (list)))]
                (if (or (mapHas? seen p) (not (mapHas? g.entries p))) (importsForward g rest seen)
                  (let [(e (optionOr (mapGet g.entries p) (Entry :path p :blob "" :module "" :imports (list) :literals (list) :suite false)))]
                    (importsForward g (listAppend (fold (fn [(acc (List String)) (n String)] -> (List String) (listAppend acc (resolveFrom g p n))) (list) e.imports) rest) (mapSet seen p true)))))))

; (:m :ref MODULE-TEST-SELECT :do "the files a binary built from ENTRY is compiled from: imports only, no path literals; native.asl's firstPartyFiles! prefix filters asl/packages/ and asl/tools/ made closureFiles of the CLI entry 5445 of 8316 tracked files, its import closure is 206")
fn importClosure g: Graph entry: String -> (List String)
  (mapKeys (importsForward g (list entry) (mapEmpty)))

; (:m :ref N2-TRAIN-RED-VANISH :do "the digest names the suite itself: suites that reach each other through imports and path literals have one and the same closure file set (28 of the 49 suites a grades.asn change selects on 2026-11-14, pipeE2eTest, conductorWireTest, intelParityTest and tickReadsTest among them), so a digest of the file set alone gave them one verdict key and the last one recorded, a green one, replaced the red of the others")
fn closureDigest g: Graph suite: String salt: String -> String
  (bytesSha256 (stringToBytes (str salt "\n" suite "\n" (stringJoin (map (fn [(i Int64)] -> String (optionOr (mapGet g.lines i) "")) (closureIds g suite)) "\n"))))

; (:m :ref AFFECTED-FILE-GRAIN :do "a top-level chunk of a source file: a col-0 line plus its indented continuation lines, comment lines dropped; kind fn for a fn header, other for the module header, schema, enum and anything else; toks are the names the chunk mentions, split at brackets, quotes and slashes so gd/name yields name")
(schema Chunk
  (:f kind String)
  (:f name String)
  (:f text String)
  (:f toks (List String)))

fn tokensOf text: String -> (List String)
  (filter (fn [(t String)] -> Bool (not (stringEmpty? t)))
          (stringSplit (fold (fn [(s String) (d String)] -> String (stringReplace s d " ")) text (list "(" ")" "[" "]" "\"" "/" "\n" "\t" "{" "}")) " "))

fn indented? line: String -> Bool
  (or (stringStartsWith? line " ") (stringStartsWith? line "\t"))

fn rtrim s: String -> String
  (if (and (> (stringLength s) 0) (or (stringEndsWith? s " ") (stringEndsWith? s "\t")))
    (rtrim (optionOr (stringSlice s 0 (- (stringLength s) 1)) ""))
    s)

fn chunkOf lines: (List String) -> Chunk
  (let [(first (optionOr (listHead lines) ""))
        (ft (tokensOf first))
        (isFn (stringStartsWith? first "fn "))
        (rest (optionOr (listTail ft) (list)))
        (named (if (= (optionOr (listHead rest) "") "!") (optionOr (listTail rest) (list)) rest))]
    (Chunk :kind (if isFn "fn" "other") :name (if isFn (optionOr (listHead named) "") "") :text (stringJoin lines "\n") :toks (tokensOf (stringJoin lines "\n"))))

; (:m :ref AFFECTED-FILE-GRAIN :do "true when a line ends inside a string literal: the line is scanned from its start state, a quote toggles, a backslash skips the next byte, and a ; outside a string ends the scan; the chunker keeps every line that starts inside a string, blank or col-0 ; lines included, so editing a fixture string changes its fn")
fn strScan b: Bytes n: Int64 i: Int64 inStr: Bool -> Bool
  (if (>= i n) inStr
    (let [(c (bytesGet b i))]
      (if inStr
        (cond ((= c 92) (strScan b n (+ i 2) true))
              ((= c 34) (strScan b n (+ i 1) false))
              (else (strScan b n (+ i 1) true)))
        (cond ((= c 59) false)
              ((= c 34) (strScan b n (+ i 1) true))
              (else (strScan b n (+ i 1) false))))))

fn scanLine l: String inStr: Bool -> Bool
  (let [(b (stringToBytes l))]
    (strScan b (bytesLength b) 0 inStr))

fn chunksOf source: String -> (List Chunk)
  (let [(groups (pairFirst (fold (fn [(st (Pair (List (List String)) Bool)) (l String)] -> (Pair (List (List String)) Bool)
                                   (let [(acc (pairFirst st))]
                                     (if (pairSecond st)
                                       (pair (cons (listAppend (optionOr (listHead acc) (list)) (list l)) (optionOr (listTail acc) (list))) (scanLine l true))
                                       (let [(t (rtrim l))]
                                         (if (or (stringEmpty? (stringTrim t)) (stringStartsWith? t ";")) st
                                           (pair (if (and (indented? t) (not (listEmpty? acc)))
                                                   (cons (listAppend (optionOr (listHead acc) (list)) (list t)) (optionOr (listTail acc) (list)))
                                                   (cons (list t) acc))
                                                 (scanLine t false)))))))
                                 (pair (list) false) (stringLines source))))]
    (map chunkOf (listReverse groups)))

; (:m :ref AFFECTED-FILE-GRAIN :do "the (:m ...) meta comment lines of a source, sorted: a change there is not a fn change but the docs and catalogue tests of the package read these lines")
fn metaLines source: String -> (List String)
  (listSort (filter (fn [(l String)] -> Bool (stringStartsWith? l "; (:m")) (map rtrim (stringLines source))))

fn metaChanged old: String new: String -> Bool
  (!= (metaLines old) (metaLines new))

fn moduleChunk? c: Chunk -> Bool
  (and (= c.kind "other") (stringStartsWith? c.text "(module"))

; (:m :ref AFFECTED-FILE-GRAIN :do "the fns whose text differs between two versions of a file, or none when anything else differs (module header, imports, exports, schema, enum or any non-fn chunk), which sends the file back to file grain; comment lines never count")
fn subseq? small: (List String) big: (List String) -> Bool
  (match (listHead small)
    ((none) true)
    ((some s) (match (listHead big)
                ((none) false)
                ((some b) (if (= s b) (subseq? (optionOr (listTail small) (list)) (optionOr (listTail big) (list))) (subseq? small (optionOr (listTail big) (list))))))))

fn headerToks cs: (List Chunk) -> (List String)
  (match (listFind moduleChunk? cs) ((some c) c.toks) ((none) (list "\u0000none")))

fn headerText cs: (List Chunk) -> String
  (match (listFind moduleChunk? cs) ((some c) c.text) ((none) ""))

fn impItems toks: (List String) cur: (List String) depth: Int64 acc: (List String) -> (List String)
  (match (listHead toks)
    ((none) acc)
    ((some t)
     (let [(rest (optionOr (listTail toks) (list)))]
       (cond
         ((= t "(") (if (= depth 0) (impItems rest (list) 1 acc) (impItems rest (listAppend cur (list t)) (+ depth 1) acc)))
         ((= t ")") (cond ((= depth 0) acc)
                          ((= depth 1) (impItems rest (list) 0 (listAppend acc (list (stringJoin cur " ")))))
                          (else (impItems rest (listAppend cur (list t)) (- depth 1) acc))))
         (else (if (= depth 0) (impItems rest cur depth (listAppend acc (list t))) (impItems rest (listAppend cur (list t)) depth acc)))))))

; (:m :ref AFFECTED-FILE-GRAIN :do "a header import list is compared as whole items, (module :a alias) kept verbatim, so retargeting (other/x :a o) to (other/x/v2 :a o) is not additive even though its tokens still contain the old ones as a subsequence")
fn dropTo toks: (List String) marker: String -> (List String)
  (match (listHead toks)
    ((none) toks)
    ((some t) (if (= t marker) toks (dropTo (optionOr (listTail toks) (list)) marker))))

fn importItems header: String -> (List String)
  (let [(b (stringToBytes header))
        (toks (tokens header b (bytesLength b) 0 (list)))
        (after (listDrop (dropTo toks ":i") 2))]
    (impItems after (list) 0 (list)))

fn importsKept? oc: (List Chunk) nc: (List Chunk) -> Bool
  (let [(newItems (setOf (importItems (headerText nc))))]
    (listAll? (fn [(i String)] -> Bool (mapHas? newItems i)) (importItems (headerText oc))))

fn changedSyms old: String new: String -> (Option (List String))
  (let [(oc (chunksOf old))
        (nc (chunksOf new))
        (others (fn [(cs (List Chunk))] -> (List String) (listSort (map (fn [(c Chunk)] -> String c.text) (filter (fn [(c Chunk)] -> Bool (and (!= c.kind "fn") (not (moduleChunk? c)))) cs)))))
        (fnMap (fn [(cs (List Chunk))] -> (Map String String) (fold (fn [(m (Map String String)) (c Chunk)] -> (Map String String) (if (= c.kind "fn") (mapSet m c.name c.text) m)) (mapEmpty) cs)))
        (om (fnMap oc))
        (nm (fnMap nc))
        (names (uniq (listAppend (mapKeys om) (mapKeys nm))))]
    (if (or (!= (others oc) (others nc)) (or (not (subseq? (headerToks oc) (headerToks nc))) (not (importsKept? oc nc)))) (none)
      (some (filter (fn [(n String)] -> Bool (!= (mapGet om n) (mapGet nm n))) names))))

; (:m :ref AFFECTED-FILE-GRAIN :do "the fn names of a file that a change to the names in EXT can reach: a fn mentioning one of them (a gd/name call mentions name), then fns mentioning those, to a fixpoint; a mention in a non-fn chunk other than the module header, a schema or enum say, taints every fn of the file")
fn taintIn chunks: (List Chunk) ext: (Map String Bool) bar: (Map String Bool) -> (Map String Bool)
  (let [(fns (filter (fn [(c Chunk)] -> Bool (= c.kind "fn")) chunks))
        (mentions (fn [(c Chunk) (set (Map String Bool))] -> Bool (listAny? (fn [(t String)] -> Bool (mapHas? set t)) c.toks)))
        (blanket (listAny? (fn [(c Chunk)] -> Bool (and (= c.kind "other") (and (not (moduleChunk? c)) (mentions c ext)))) chunks))]
    (if blanket (fold (fn [(m (Map String Bool)) (c Chunk)] -> (Map String Bool) (mapSet m c.name true)) (mapEmpty) fns)
      (taintLoop fns mentions ext bar (mapEmpty))))

fn taintLoop fns: (List Chunk) mentions: (fn [Chunk (Map String Bool)] -> Bool) ext: (Map String Bool) bar: (Map String Bool) got: (Map String Bool) -> (Map String Bool)
  (let [(all (fold (fn [(m (Map String Bool)) (k String)] -> (Map String Bool) (mapSet m k true)) got (mapKeys ext)))
        (next (fold (fn [(m (Map String Bool)) (c Chunk)] -> (Map String Bool) (if (and (mentions c all) (not (mapHas? bar c.name))) (mapSet m c.name true) m)) got fns))]
    (if (= (listLength (mapKeys next)) (listLength (mapKeys got))) got (taintLoop fns mentions ext bar next)))

fn setOf names: (List String) -> (Map String Bool)
  (fold (fn [(m (Map String Bool)) (n String)] -> (Map String Bool) (mapSet m n true)) (mapEmpty) names)

fn addAll a: (Map String Bool) b: (Map String Bool) -> (Map String Bool)
  (fold (fn [(m (Map String Bool)) (k String)] -> (Map String Bool) (mapSet m k true)) a (mapKeys b))

fn covers? big: (Map String Bool) small: (Map String Bool) -> Bool
  (listAll? (fn [(k String)] -> Bool (mapHas? big k)) (mapKeys small))

; (:m :ref AFFECTED-FILE-GRAIN :do "symbol reach: from a file whose fns NAMES changed, each importer is reached only if one of its fns mentions a tainted name, and then carries its own tainted fn names on; an importer whose source cannot be read is reached and carries the names it was given")
fn reachStep g: Graph read: (fn [String] -> (Option String)) bar: (Map String Bool) names: (Map String Bool) state: (Pair (Map String (Map String Bool)) (List (Pair String (Map String Bool)))) importer: String -> (Pair (Map String (Map String Bool)) (List (Pair String (Map String Bool))))
  (let [(reached (pairFirst state))
        (queue (pairSecond state))
        (prev (optionOr (mapGet reached importer) (mapEmpty)))
        (got (match (read importer)
               ((none) names)
               ((some src) (taintIn (chunksOf src) names bar))))]
    (if (or (listEmpty? (mapKeys got)) (covers? prev got)) state
      (pair (mapSet reached importer (addAll prev got)) (listAppend queue (list (pair importer got))))))

fn reachSymbols g: Graph read: (fn [String] -> (Option String)) bar: (Map String Bool) queue: (List (Pair String (Map String Bool))) reached: (Map String (Map String Bool)) -> (Map String (Map String Bool))
  (match (listHead queue)
    ((none) reached)
    ((some item)
     (let [(rest (optionOr (listTail queue) (list)))
           (step (fold (fn [(st (Pair (Map String (Map String Bool)) (List (Pair String (Map String Bool))))) (imp String)] -> (Pair (Map String (Map String Bool)) (List (Pair String (Map String Bool)))) (reachStep g read bar (pairSecond item) st imp))
                       (pair reached rest) (optionOr (mapGet g.reverse (pairFirst item)) (list))))]
       (reachSymbols g read bar (pairSecond step) (pairFirst step)))))

; (:m :ref MERGE-TRAIN-THROUGHPUT :do "a row ledger under .asl/mem/ carries no code, like a doc row: it keeps the symbol grain of the rest of the change and reaches only the suites that name it (mentionSuites), so the conductor grade row every node2 unit branch carries no longer sends a fn-body change to file grain; AGY-MODEL-IDS-55 (a cliDispatch.asl fn body, one new suite, one grades.asn row) selected 287 suites at file grain and 203 at symbol grain")
fn symbolMap g: Graph oldRead: (fn [String] -> (Option String)) newRead: (fn [String] -> (Option String)) ok: (fn [String] -> Bool) p: String -> (Pair String (Option (Pair (List String) String)))
  (pair p (if (or (docRow? p) (ledgerRow? p)) (some (pair (list) ""))
           (if (and (stringEndsWith? p ".asl") (not (global? p)))
            (match (if (match (mapGet g.entries p) ((some e) e.suite) ((none) false)) (some "") (oldRead p))
              ((none) (none))
              ((some old) (match (newRead p)
                            ((none) (none))
                            ((some new) (if (match (mapGet g.entries p) ((some e) e.suite) ((none) false)) (some (pair (list) new)) (match (changedSyms old new) ((none) (none)) ((some syms) (if (ok p) (some (pair syms new)) (none)))))))))
            (none))))

; (:m :ref AFFECTED-FILE-GRAIN :do "the merge-train selection at symbol grain: a changed .asl file whose only differences are fn bodies and signatures selects the suites that mention one of those fns, directly or through the fns of files between; the suites naming its path in a string (including subprocess forms) stay at file grain; any other change (module header, imports, exports, schema, enum, a file that cannot be read or a non-.asl path) takes the selectImpact route, own-package suites included")
fn selectSymbols g: Graph changed: (List String) oldRead: (fn [String] -> (Option String)) newRead: (fn [String] -> (Option String)) ok: (fn [String] -> Bool) -> (List String)
  (selectSymbolsB g changed oldRead newRead ok (mapEmpty))

; (:m :ref ADMIT-SYMBOL-BARRIER :do "selectSymbols with BAR, the names of dispatcher fns that taint does not climb into: a changed leaf fn reaches the suites that name it or a fn between it and a barrier, not every suite that drives the dispatcher; a changed barrier fn itself still reaches its mentioners; a non-empty barrier is the admit grain, where a (:m ...) line change of a file outside asl/packages no longer selects every suite of its tests dir, only the suites that name its path, and a suite that spawns the CLI is a root only for a file the CLI imports")
fn selectSymbolsB g: Graph changed: (List String) oldRead: (fn [String] -> (Option String)) newRead: (fn [String] -> (Option String)) ok: (fn [String] -> Bool) bar: (Map String Bool) -> (List String)
  (if (listAny? global? changed) (listSort (allSuites g))
    (let [(mapped (map (fn [(p String)] -> (Pair String (Option (Pair (List String) String))) (symbolMap g oldRead newRead ok p)) changed))
          (fine (filter (fn [(m (Pair String (Option (Pair (List String) String))))] -> Bool (some? (pairSecond m))) mapped))
          (coarse (map pairFirst (filter (fn [(m (Pair String (Option (Pair (List String) String))))] -> Bool (none? (pairSecond m))) mapped)))
          (seeds (listAppend
                   (fold (fn [(acc (List String)) (p String)] -> (List String) (listAppend acc (cons p (map (fn [(n String)] -> String (str "?" n)) (guessNames p))))) (list) coarse)
                   (filter (fn [(p String)] -> Bool (listContains? (allSuites g) p)) (map pairFirst fine))))
          (hit (walk g seeds (mapEmpty)))
          (mentioned (fold (fn [(acc (List String)) (p String)] -> (List String) (listAppend acc (mentionSuites g p))) (list) (listAppend coarse (map pairFirst fine))))
          (roots (filter (fn [(r String)] -> Bool (not (stringEmpty? r))) (uniq (listAppend (map ownTests coarse) (map ownTests (filter (fn [(p String)] -> Bool (and (not (listContains? (allSuites g) p)) (and (or (= (mapSize bar) 0) (stringStartsWith? p "asl/packages/")) (metaChanged (optionOr (oldRead p) "") (optionOr (newRead p) ""))))) (map pairFirst fine)))))))
          (starts (fold (fn [(acc (Map String (Map String Bool))) (m (Pair String (Option (Pair (List String) String))))] -> (Map String (Map String Bool))
                          (match (pairSecond m)
                            ((none) acc)
                            ((some info) (let [(syms (setOf (pairFirst info)))
                                               (names (addAll syms (taintIn (chunksOf (pairSecond info)) syms bar)))]
                                           (if (listEmpty? (pairFirst info)) acc (mapSet acc (pairFirst m) names))))))
                        (mapEmpty) fine))
          (reached (reachSymbols g newRead bar (map (fn [(k String)] -> (Pair String (Map String Bool)) (pair k (optionOr (mapGet starts k) (mapEmpty)))) (mapKeys starts)) starts))
          (fineChanged (map pairFirst fine))
          (cliSet (if (= (mapSize bar) 0) (list) (importClosure g "asl/packages/asl-cli/src/native.asl")))
          (fineSpawn (if (= (mapSize bar) 0) fine (filter (fn [(m (Pair String (Option (Pair (List String) String))))] -> Bool (listContains? cliSet (pairFirst m))) fine)))
          (fineRoots (filter (fn [(r String)] -> Bool (not (stringEmpty? r))) (uniq (map ownTests (map pairFirst (filter (fn [(m (Pair String (Option (Pair (List String) String))))] -> Bool (match (pairSecond m) ((some info) (not (listEmpty? (pairFirst info)))) ((none) false))) fineSpawn))))))
          (spawns? (fn [(s String)] -> Bool (match (mapGet g.entries s) ((some e) (listAny? (fn [(l String)] -> Bool (or (stringStartsWith? l "form:") (stringContains? l "bin/asl"))) e.literals)) ((none) false))))]
      (addDocLedger g changed (listSort (filter (fn [(p String)] -> Bool (or (mapHas? hit p) (or (listContains? mentioned p) (or (mapHas? reached p) (or (listContains? fineChanged p) (or (listAny? (fn [(r String)] -> Bool (stringStartsWith? p r)) roots) (and (spawns? p) (listAny? (fn [(r String)] -> Bool (stringStartsWith? p r)) fineRoots)))))))) (allSuites g))))))

; (:m :ref SELECT-RECEIPT :do "the check result of every changed non-suite .asl file that maps to symbols, run once: selection and the receipt both look it up, so an admit runs one check per file; a file that is not in the map counts as checked")
fn okMemoOf g: Graph oldRead: (fn [String] -> (Option String)) newRead: (fn [String] -> (Option String)) run: (fn [String] -> Bool) changed: (List String) -> (Map String Bool)
  (fold (fn [(m (Map String Bool)) (p String)] -> (Map String Bool) (mapSet m p (run p)))
        (mapEmpty)
        (filter (fn [(p String)] -> Bool (and (stringEndsWith? p ".asl") (and (not (listContains? (allSuites g) p)) (= (pairFirst (grainOf g oldRead newRead (fn [(q String)] -> Bool true) p)) "symbol")))) changed))

; (:m :ref SELECT-RECEIPT :do "the grain one changed file selects at: symbol with the count of changed fns, or file with the reason it fell back")
fn grainOf g: Graph oldRead: (fn [String] -> (Option String)) newRead: (fn [String] -> (Option String)) ok: (fn [String] -> Bool) p: String -> (Pair String String)
  (match (pairSecond (symbolMap g oldRead newRead ok p))
    ((some info) (pair "symbol" (str "fns " (listLength (pairFirst info)))))
    ((none) (pair "file" (cond ((global? p) "global file") ((not (stringEndsWith? p ".asl")) "not an asl file") (else "header, import or type hunk, or the check failed")))))

fn symbolOnly? g: Graph changed: (List String) oldRead: (fn [String] -> (Option String)) newRead: (fn [String] -> (Option String)) ok: (fn [String] -> Bool) -> Bool
  (and (not (listAny? global? changed))
       (listAll? (fn [(p String)] -> Bool (some? (pairSecond (symbolMap g oldRead newRead ok p)))) changed))

; (:m :ref AFFECTED-FILE-GRAIN :do "what the merge train selects: symbol grain when every changed file is a .asl whose difference is confined to fn bodies, signatures, additive header edits or a suite (selectSymbols), else file grain with the package suites (selectImpact)")
fn selectTrain g: Graph changed: (List String) oldRead: (fn [String] -> (Option String)) newRead: (fn [String] -> (Option String)) ok: (fn [String] -> Bool) -> (List String)
  (selectTrainB g changed oldRead newRead ok (mapEmpty))

; (:m :ref ADMIT-SYMBOL-BARRIER :do "selectTrain with barrier names (selectSymbolsB): the admit tier passes the conductor dispatchers, the merge train passes none and keeps full reach")
fn selectTrainB g: Graph changed: (List String) oldRead: (fn [String] -> (Option String)) newRead: (fn [String] -> (Option String)) ok: (fn [String] -> Bool) bar: (Map String Bool) -> (List String)
  (if (symbolOnly? g changed oldRead newRead (fn [(p String)] -> Bool true))
    (let [(memo (fold (fn [(m (Map String Bool)) (p String)] -> (Map String Bool) (mapSet m p (ok p)))
                      (mapEmpty)
                      (filter (fn [(p String)] -> Bool (and (not (listContains? (allSuites g) p)) (and (stringEndsWith? p ".asl") (some? (pairSecond (symbolMap g oldRead newRead (fn [(q String)] -> Bool true) p)))))) changed)))
          (once (fn [(p String)] -> Bool (optionOr (mapGet memo p) true)))]
      (if (symbolOnly? g changed oldRead newRead once) (selectSymbolsB g changed oldRead newRead once bar) (selectImpact g changed)))
    (selectImpact g changed))

; (:m :ref MERGE-NEIGHBOURS-PAR :do "asl run tools/fleet/graph.asl select BASE REPO [--cache DIR] [--check CMD]: the suites selectTrain picks for the change REPO's HEAD makes on BASE (git diff BASE...HEAD), one path per line on stdout; CMD plus a file path is the check that gates symbol grain (default ./bin/asl check). A failure prints the reason on stderr and exits 1, so a caller falls back to its own selector")
fn optionOf args: (List String) key: String dflt: String -> String
  (match (listFind (fn [(i Int64)] -> Bool (= (listGet args i) (some key))) (range 0 (listLength args)))
    ((some i) (optionOr (listGet args (+ i 1)) dflt))
    ((none) dflt))

fn ! selectCli base: String repo: String cache: String check: String -> (Result (List String) String)
  (match (if (stringEmpty? cache) (graphFor! repo repo "HEAD") (loadGraphIn! cache (classTag) repo repo "HEAD"))
    ((err e) (err e))
    ((ok g)
      (match (gitOut! repo (list "diff" "--name-only" "--no-renames" (str base "...HEAD")))
        ((err e) (err e))
        ((ok d)
          (let [(changed (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (map stringTrim (stringLines d))))
                (at (fn [(rev String) (p String)] -> (Option String) (match (gitOut! repo (list "show" (str rev ":" p))) ((ok t) (some t)) ((err _) (none)))))
                (okFn (fn [(p String)] -> Bool (= (fr/runOneLimited (fr/job (list "sh" "-c" (str check " " repo "/" p)) repo (fr/childEnv (list))) (fr/limits 300 64)).exit 0)))]
            (ok (selectTrain g changed (fn [(p String)] -> (Option String) (at base p)) (fn [(p String)] -> (Option String) (at "HEAD" p)) okFn)))))))

fn ! main args: (List String) -> (Result Int64 String)
  (if (and (>= (listLength args) 3) (= (listGet args 0) (some "select")))
    (match (selectCli (optionOr (listGet args 1) "") (optionOr (listGet args 2) ".") (optionOf args "--cache" "") (optionOf args "--check" "./bin/asl check"))
      ((ok suites) (do (map (fn [(l String)] -> Bool (do (println l) true)) suites) (ok 0)))
      ((err e) (do (eprintln (str "graph select: " e)) (ok 1))))
    (do (eprintln "usage: graph.asl select BASE REPO [--cache DIR] [--check CMD]") (ok 2)))
