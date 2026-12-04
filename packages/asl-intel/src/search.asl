(module asl-intel/search
  :x [analyzeImpact! extractOutline! querySymbols!]
  :i [(asl-intel/text :a t)
      (asl-intel/rx :a r)
      (asl-intel/pats :a p)
      (asl-intel/host :a h)
      (asl-intel/coupling :a c)
      (asl-syntax/asl/symbols :a as)])

fn walkAsl! ctx: h/Ctx dir: String -> (Result (List String) String)
  (match (h/findTree! ctx dir false (list "*.asl"))
    ((err e) (err e))
    ((ok tree) (ok (h/walkFiles! tree))))

fn esc s: String -> String
  (stringReplace (stringReplace (stringReplace s "\\" "\\\\") "\"" "\\\"") "\n" "\\n")

(schema Caller (:f file String) (:f hits Int64) (:f test Bool))

; (:m :ref TP-OUTLINE-IMPACT :do "receipt rows inline up to this many bytes; past it the rest is counted in :hidden and the whole table is written once to .asl/run/lists, so nothing is cut silently")
fn impactPageBytes -> Int64
  2048

fn callerRow c: Caller -> String
  (str "\"" (esc c.file) " " (t/intStr c.hits) "\"")

fn takeWithin rows: (List String) budget: Int64 acc: (List String) -> (List String)
  (match (listHead rows)
    ((none) (listReverse acc))
    ((some x) (let [(cost (+ (stringLength x) 1))]
                (if (> cost budget) (listReverse acc)
                  (takeWithin (optionOr (listTail rows) (list)) (- budget cost) (cons x acc))))))

fn tableText sym: String cs: (List Caller) -> String
  (str "(:list :op impact :symbol \"" (esc sym) "\" :total " (t/intStr (listLength cs)) ")\n"
       (stringJoin (map (fn [(x Caller)] -> String
                          (str "(:caller :file \"" (esc x.file) "\" :hits " (t/intStr x.hits) " :test " (if x.test "true" "false") ")\n"))
                        cs) ""))

fn ! writeTable! root: String sym: String cs: (List Caller) -> (Result String String)
  (let [(text (tableText sym cs))
        (key (optionOr (stringSlice (bytesSha256 (stringToBytes text)) 0 16) ""))
        (dir (t/joinPath root ".asl/run/lists"))
        (rel (str ".asl/run/lists/impact-" key ".asn"))]
    (match (dirCreate dir)
      ((err e) (err (str "impact table dir " dir ": " e)))
      ((ok _) (match (fileWrite (t/joinPath root rel) text)
                ((err e) (err (str "impact table " rel ": " e)))
                ((ok _) (ok rel))))))

fn scanCallers! ctx: h/Ctx root: String rex: r/Rex sym: String files: (List String) -> (List Caller)
  (listReverse
    (fold (fn [(acc (List Caller)) (f String)] -> (List Caller)
            (match (h/readText! f)
              ((err _) acc)
              ((ok code)
                (if (not (stringContains? code sym)) acc
                  (let [(b (stringToBytes code)) (n (listLength (r/rexFindAll rex b (bytesLength b))))]
                    (if (= n 0) acc
                      (let [(rel (t/relPath f root ctx.cwd))]
                        (cons (Caller :file rel :hits n :test (stringContains? (t/lowerAscii rel) "test")) acc))))))))
          (list) files))

fn analyzeImpact! ctx: h/Ctx sym: String -> (Result String String)
  (let [(root ctx.home) (rex (p/patWordLit! sym))]
    (match (walkAsl! ctx (t/joinPath (t/joinPath root "asl") "packages"))
      ((err e) (err e))
      ((ok files)
        (let [(all (scanCallers! ctx root rex sym files))
              (direct (filter (fn [(x Caller)] -> Bool (not x.test)) all))
              (tests (filter (fn [(x Caller)] -> Bool x.test) all))
              (dRows (map callerRow direct))
              (tRows (map callerRow tests))
              (dShown (takeWithin dRows (impactPageBytes) (list)))
              (left (- (impactPageBytes) (fold (fn [(a Int64) (s String)] -> Int64 (+ a (+ (stringLength s) 1))) 0 dShown)))
              (tShown (if (< (listLength dShown) (listLength dRows)) (list) (takeWithin tRows left (list))))
              (hidden (- (listLength all) (+ (listLength dShown) (listLength tShown))))
              (occ (fold (fn [(a Int64) (x Caller)] -> Int64 (+ a x.hits)) 0 all))
              (table (if (> hidden 0) (writeTable! root sym all) (ok "")))]
          (match table
            ((err e) (err e))
            ((ok rel)
              (ok (t/joinWith (list "(:impactReport" "  :status :ok"
                                    (str "  :symbol \"" (esc sym) "\"")
                                    (str "  :blastRadius " (t/intStr (+ (* (listLength direct) 10) (* (listLength tests) 2))))
                                    (str "  :occurrences " (t/intStr occ))
                                    (str "  :directCallersCount " (t/intStr (listLength direct)))
                                    (str "  :testCallersCount " (t/intStr (listLength tests)))
                                    "  :row \"file hits\""
                                    (str "  :directCallers [" (stringJoin dShown " ") "]")
                                    (str "  :testCallers [" (stringJoin tShown " ") "]")
                                    (if (= hidden 0) (str "  :shown " (t/intStr (listLength all)) " :hidden 0)")
                                      (str "  :shown " (t/intStr (- (listLength all) hidden)) " :hidden " (t/intStr hidden)
                                           " :hiddenShare " (t/intStr (/ (* hidden 100) (listLength all))) "%"
                                           " :file \"" (esc rel) "\" :next \"(:read :file \\\"" (esc rel) "\\\")\")")))
                              "\n"))))))))

fn globEscape s: String -> String
  (stringReplace (stringReplace (stringReplace (stringReplace s "\\" "\\\\") "*" "\\*") "?" "\\?") "[" "\\[")

fn walkFind! ctx: h/Ctx root: String fpath: String -> (Result (Option String) String)
  (if (or (stringEmpty? fpath) (stringContains? fpath "/")) (ok (none))
    (match (h/findTree! ctx root false (list (globEscape fpath)))
      ((err e) (err e))
      ((ok tree)
        (ok (listHead (filter (fn [(f String)] -> Bool (= (t/baseName f) fpath)) (h/walkFiles! tree)))))))

fn hspace? c: Int64 -> Bool
  (or (= c 32) (= c 9))

fn skipHs b: Bytes n: Int64 i: Int64 -> Int64
  (if (and (< i n) (hspace? (bytesGet b i))) (skipHs b n (+ i 1)) i)

; (:m :ref TP-OUTLINE-IMPACT :do "a no-break space (U+00A0, bytes C2 A0) ends a name like an ASCII space, so a header whose name is followed by one still names its symbol alone")
fn nbspAt? b: Bytes n: Int64 i: Int64 -> Bool
  (and (< (+ i 1) n) (and (= (bytesGet b i) 194) (= (bytesGet b (+ i 1)) 160)))

fn tokEnd b: Bytes n: Int64 i: Int64 -> Int64
  (if (>= i n) n
    (let [(c (bytesGet b i))]
      (if (or (hspace? c) (or (= c 10) (or (= c 13) (or (= c 40) (or (= c 41) (or (= c 91) (or (= c 93) (or (= c 34) (nbspAt? b n i)))))))))
        i
        (tokEnd b n (+ i 1)))))

; (:m :ref INTEL-GLUED-BANG-NAME :do "a header names its symbol after the head word: a lone ! token is the effect marker and is skipped, a glued !name keeps the bang")
fn headerName b: Bytes n: Int64 start: Int64 -> (Pair Int64 Int64)
  (let [(p0 (skipHs b n start))
        (p1 (if (and (< p0 n) (= (bytesGet b p0) 40)) (+ p0 1) p0))
        (p2 (skipHs b n (tokEnd b n p1)))
        (p3 (if (and (< (+ p2 1) n) (and (= (bytesGet b p2) 33) (hspace? (bytesGet b (+ p2 1))))) (skipHs b n (+ p2 1)) p2))]
    (pair p3 (tokEnd b n p3)))

; (:m :ref TP-OUTLINE-IMPACT :do "a signature ends at the first newline or closing bracket at its own depth, so it is balanced by construction; a header still open at the symbol's end is reported unbalanced rather than cut")
fn sigEnd b: Bytes lim: Int64 i: Int64 depth: Int64 inStr: Bool escp: Bool -> (Pair Int64 Bool)
  (if (>= i lim) (pair lim (and (= depth 0) (not inStr)))
    (let [(c (bytesGet b i))]
      (cond
        (inStr (cond (escp (sigEnd b lim (+ i 1) depth true false))
                     ((= c 92) (sigEnd b lim (+ i 1) depth true true))
                     ((= c 34) (sigEnd b lim (+ i 1) depth false false))
                     (else (sigEnd b lim (+ i 1) depth true false))))
        ((= c 34) (sigEnd b lim (+ i 1) depth true false))
        ((or (= c 40) (= c 91)) (sigEnd b lim (+ i 1) (+ depth 1) false false))
        ((or (= c 41) (= c 93)) (if (= depth 0) (pair i true) (sigEnd b lim (+ i 1) (- depth 1) false false)))
        ((and (= c 10) (= depth 0)) (pair i true))
        (else (sigEnd b lim (+ i 1) depth false false)))))

fn squash s: String -> String
  (stringJoin (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit (stringReplace (stringReplace (stringReplace s "\r" " ") "\n" " ") "\t" " ") " ")) " ")

(schema Row (:f name String) (:f kind String) (:f start Int64) (:f end Int64) (:f exported Bool) (:f sig String) (:f balanced Bool))

fn symRow code: String b: Bytes n: Int64 exports: (List String) s: as/AslSymbol -> Row
  (let [(nm (headerName b n s.start))
        (name (optionOr (stringSlice code (pairFirst nm) (pairSecond nm)) s.name))
        (se (sigEnd b (min n s.end) (pairSecond nm) 0 false false))
        (sig (squash (optionOr (stringSlice code (pairSecond nm) (pairFirst se)) "")))]
    (Row :name (if (stringEmpty? name) s.name name) :kind s.kind :start s.startLine :end s.endLine
         :exported (listContains? exports name) :sig sig :balanced (pairSecond se)))

fn compactRow r: Row -> String
  (str "\"" (esc r.name) " " (t/intStr r.start) "-" (t/intStr r.end) " " (esc r.kind) (if r.exported " :x" "") "\"")

fn sigRow r: Row -> String
  (str "(:item :name \"" (esc r.name) "\" :kind \"" (esc r.kind) "\" :start " (t/intStr r.start) " :end " (t/intStr r.end)
       " :exported " (if r.exported "true" "false")
       (if r.balanced (str " :signature \"" (esc r.sig) "\"") " :signature :unbalanced") ")")

fn extractOutline! ctx: h/Ctx fpath: String withSig: Bool -> (Result String String)
  (let [(root (t/absPath (if (stringEmpty? ctx.aslRoot) ctx.home ctx.aslRoot) ctx.cwd))
        (direct (if (stringStartsWith? fpath "/") fpath (t/joinPath root fpath)))
        (found (if (fileExists? direct) (ok (some direct)) (walkFind! ctx root fpath)))]
    (match found
      ((err e) (err e))
      ((ok hit)
        (let [(resolved (optionOr hit direct))]
          (if (not (h/isFile? resolved))
            (ok (str "(:outline :status :error :message \"File not found: " (esc fpath) "\")"))
            (match (h/readText! resolved)
              ((err e) (err (str "cannot read " resolved ": " e)))
              ((ok code)
                (let [(b (stringToBytes code))
                      (n (bytesLength b))
                      (modId (optionOr (c/firstGroup (p/patModuleId!) code) (t/baseName resolved)))
                      (exports (match (c/firstGroup (p/patExports!) code) ((some g) (t/pySplit g)) ((none) (list))))
                      (rows (map (fn [(s as/AslSymbol)] -> Row (symRow code b n exports s)) (as/extractSymbols code)))
                      (unbalanced (listLength (filter (fn [(x Row)] -> Bool (not x.balanced)) rows)))]
                  (ok (t/joinWith (list "(:outline" "  :status :ok"
                                        (str "  :file \"" (esc (t/relPath resolved root ctx.cwd)) "\"")
                                        (str "  :module \"" (esc modId) "\"")
                                        (str "  :itemsCount " (t/intStr (listLength rows)))
                                        (if withSig
                                          (str "  :unbalancedSignatures " (t/intStr unbalanced) "\n  :items [\n    " (stringJoin (map sigRow rows) "\n    ") "])")
                                          (str "  :row \"name start-end kind :x=exported\" :more \"asl intel outline F --sig\"\n  :items [" (stringJoin (map compactRow rows) " ") "])")))
                                  "\n"))))))))))

fn fileMatches! ctx: h/Ctx root: String f: String qb: Bytes acc: (List String) -> (List String)
  (match (h/readText! f)
    ((err _) acc)
    ((ok code)
      (let [(b (stringToBytes code)) (n (bytesLength b)) (rel (t/relPath f root ctx.cwd))]
        (if (< (t/foldIndexOf b n qb (bytesLength qb) 0) 0) acc
          (lineMatches code b (t/splitLinesPy b n) qb (p/patQueryDecl!) rel acc)))))

fn lineMatches code: String b: Bytes lines: (List (Pair Int64 Int64)) qb: Bytes dRex: r/Rex rel: String acc: (List String) -> (List String)
  (match (listHead lines)
    ((none) acc)
    ((some ln)
      (let [(s (pairFirst ln)) (e (pairSecond ln)) (rest (optionOr (listTail lines) (list)))]
        (if (< (t/foldIndexOf b e qb (bytesLength qb) s) 0)
          (lineMatches code b rest qb dRex rel acc)
          (match (r/rexSearch dRex b e s)
            ((none) (lineMatches code b rest qb dRex rel acc))
            ((some caps)
              (let [(sym (t/bareName (optionOr (r/rexGroup code caps 1) "")))
                    (acc2 (cons (str "(:symbol \"" sym "\" :file \"" rel "\")") acc))]
                (if (>= (listLength acc2) 20) acc2 (lineMatches code b rest qb dRex rel acc2)))))))))

fn dirGroups files: (List String) -> (List (List String))
  (listReverse (map listReverse
    (fold (fn [(acc (List (List String))) (f String)] -> (List (List String))
            (match (listHead acc)
              ((some g) (if (= (t/dirName (optionOr (listHead g) "")) (t/dirName f)) (cons (cons f g) (optionOr (listTail acc) (list))) (cons (list f) acc)))
              ((none) (list (list f)))))
          (list) files)))

fn querySymbols! ctx: h/Ctx q: String -> (Result String String)
  (let [(root ctx.home) (qb (stringToBytes q))]
    (match (walkAsl! ctx (t/joinPath (t/joinPath root "asl") "packages"))
      ((err e) (err e))
      ((ok files)
        (let [(ms (listReverse (fold (fn [(acc (List String)) (g (List String))] -> (List String)
                                       (if (>= (listLength acc) 20) acc
                                         (fold (fn [(a2 (List String)) (f String)] -> (List String) (fileMatches! ctx root f qb a2)) acc g)))
                                     (list) (dirGroups files))))]
          (ok (t/joinWith (list "(:intelQuery" "  :status :ok"
                                (str "  :query \"" q "\"")
                                (str "  :matchesCount " (t/intStr (listLength ms)))
                                (str "  :matches [" (t/joinWith ms " ") "])"))
                          "\n"))))))
