(module asl-lint/perfMain
  :x [argError readHot! expand! groupRows hotRank shareOf main skipDir? aslFilesUnder! parseArgs Opts sortRows filterRows render pageOf readRows! writeRows! ruleOfRow lineOfRow contextOf! nextCommand]
  :i [(asl/packages/asl-lint/src/perf :a pl) (asl/packages/asl-lint/src/loud :a ld)])

; (:m :ref PERF-LINT :do "asl lint --perf [--top N] [--page K] [--rule R] [--path P] [--min-severity S] [--out F] [--from F] [PATHS]: scans, sorts by severity then hits per fn, saves every row to F (default .asl/cache/perfLint.asn) and prints one page plus a (:perfLint :shown ...) footer; default PATHS are asl/packages asl/tools tools minus tests, fixtures, out and dot dirs; exit 0 unless --strict and a hit exists")
(schema Opts
  (:f kind String)
  (:f group String)
  (:f hotFile String)
  (:f hot (List String))
  (:f top Int64)
  (:f page Int64)
  (:f rule String)
  (:f pathPart String)
  (:f minSev Int64)
  (:f out String)
  (:f from String)
  (:f tests Bool)
  (:f strict Bool)
  (:f paths (List String))
  (:f context Int64 :default 0))

fn skipDir? opts: Opts name: String -> Bool
  (or (stringStartsWith? name ".") (or (= name "out") (or (= name "fixtures") (and (= name "tests") (not opts.tests)))))

; (:m :ref PERF-REPORT-FIX :do "every IO failure of the lint front end is an error row naming the path: a missing PATH, an unreadable file or directory, a missing --from or --hot file and a failed save stop the run instead of printing an empty or partial table")
fn ioFail path: String e: String -> String
  (str "(:lint :status :failed :error ERR_IO :message " (pl/quoted (str path ": " e)) ")")

fn ! filesUnder! opts: Opts dir: String names: (List String) acc: (List String) -> (Result (List String) String)
  (match (listHead names)
    ((none) (ok acc))
    ((some name)
      (let [(rest (listDrop names 1)) (path (str dir "/" name))]
        (match (fileStat path)
          ((err e) (err (ioFail path e)))
          ((ok st) (cond
            ((and st.isDir (skipDir? opts name)) (filesUnder! opts dir rest acc))
            (st.isDir (match (aslFilesUnder! opts path)
                        ((err e) (err e))
                        ((ok sub) (filesUnder! opts dir rest (listAppend acc sub)))))
            ((and (stringEndsWith? name ".asl") (not (stringStartsWith? name "."))) (filesUnder! opts dir rest (cons path acc)))
            (else (filesUnder! opts dir rest acc))))))))

fn ! aslFilesUnder! opts: Opts dir: String -> (Result (List String) String)
  (match (dirList dir)
    ((err e) (err (ioFail dir e)))
    ((ok names) (match (filesUnder! opts dir (listSort names) (list))
                  ((err e) (err e))
                  ((ok found) (ok (listReverse found))))))

fn ! expand! opts: Opts path: String -> (Result (List String) String)
  (match (fileStat path)
    ((err e) (err (ioFail path e)))
    ((ok st) (if st.isDir (aslFilesUnder! opts path) (ok (list path)))))

fn intArg text: String -> Int64
  (optionOr (stringToInt64 text) 0)

fn sevArg text: String -> Int64
  (cond ((= text "quadratic") 3) ((= text "linearWaste") 2) ((= text "minor") 1) ((= text "high") 3) ((= text "medium") 2) ((= text "low") 1) (else (intArg text)))

fn flagValue more: (List String) -> String
  (optionOr (listHead more) "")

fn parseArgs args: (List String) o: Opts -> Opts
  (match (listHead args)
    ((none) o)
    ((some a)
      (let [(more (optionOr (listTail args) (list)))
            (rest (listDrop more 1))
            (v (flagValue more))]
        (cond
          ((= a "--group") (parseArgs rest (with o :group v)))
          ((= a "--hot") (parseArgs rest (with o :hotFile v)))
          ((= a "--top") (parseArgs rest (with o :top (intArg v))))
          ((= a "--page") (parseArgs rest (with o :page (intArg v))))
          ((= a "--rule") (parseArgs rest (with o :rule v)))
          ((= a "--path") (parseArgs rest (with o :pathPart v)))
          ((= a "--min-severity") (parseArgs rest (with o :minSev (sevArg v))))
          ((= a "--out") (parseArgs rest (with o :out v)))
          ((= a "--from") (parseArgs rest (with o :from v)))
          ((= a "--context") (parseArgs rest (with o :context (intArg v))))
          ((= a "--tests") (parseArgs more (with o :tests true)))
          ((= a "--strict") (parseArgs more (with o :strict true)))
          ((stringStartsWith? a "-") (parseArgs more o))
          (else (parseArgs more (with o :paths (listAppend o.paths (list a)))))))))

fn ! loudHitsOf! path: String -> (Result (List String) String)
  (match (fileReadString path)
    ((err e) (err (ioFail path e)))
    ((ok text) (ok (map (fn [(h pl/PerfHit)] -> String (ld/loudRow path text h)) (ld/lintLoud text)))))

fn ! hitsOf! path: String -> (Result (List String) String)
  (match (fileReadString path)
    ((err e) (err (ioFail path e)))
    ((ok text) (ok (map (fn [(h pl/PerfHit)] -> String (pl/hitRow path text h)) (pl/lintSource text)))))

fn fieldStr row: String key: String -> String
  (match (listGet (stringSplit row (str key "\"")) 1)
    ((some rest) (optionOr (listHead (stringSplit rest "\"")) ""))
    ((none) ""))

fn ruleOfRow row: String -> String
  (optionOr (listHead (stringSplit (optionOr (listGet (stringSplit row ":rule ") 1) "") " ")) "")

fn pathOfRow row: String -> String
  (optionOr (listHead (stringSplit (fieldStr row ":at ") ":")) "")

fn lineOfRow row: String -> Int64
  (optionOr (stringToInt64 (optionOr (listGet (stringSplit (fieldStr row ":at ") ":") 1) "")) 0)

; (:m :ref LINT-CONTEXT :do "a hit row printed with --context N carries the N source lines above and below its site, numbered, read from the row's own path; a footer row, an unreadable path or N 0 yields no context")
fn ! contextOf! n: Int64 row: String -> (List String)
  (if (<= n 0)
    (list)
    (let [(path (pathOfRow row)) (ln (lineOfRow row))]
      (if (or (stringEmpty? path) (<= ln 0))
        (list)
        (match (fileReadString path)
          ((err _) (list))
          ((ok text)
            (let [(lines (stringSplit text "\n"))
                  (from (max 1 (- ln n)))
                  (to (min (listLength lines) (+ ln n)))]
              (map (fn [(i Int64)] -> String
                     (str "  " (stringFromInt64 i) "| " (optionOr (listGet lines (- i 1)) "")))
                   (range from (+ to 1)))))))))

fn fnKey row: String -> String
  (str (pathOfRow row) "|" (fieldStr row ":fn "))

fn sevOfRow row: String -> Int64
  (if (stringStartsWith? row "(:loudLint") (ld/loudSeverityOf (ruleOfRow row)) (pl/severityOf (ruleOfRow row)))

fn countOf rows: (List String) rule: String -> Int64
  (listLength (filter (fn [(r String)] -> Bool (= (ruleOfRow r) rule)) rows))

; (:m :ref PERF-LINT :do "order of a run: severity first (quadratic, linearWaste, minor), then fns with more hits, then source order; stable so two runs of one tree page the same")
fn sortRows rows: (List String) -> (List String)
  (let [(counts (fold (fn [(m (Map String Int64)) (r String)] -> (Map String Int64) (mapSet m (fnKey r) (+ 1 (optionOr (mapGet m (fnKey r)) 0)))) (mapEmpty) rows))
        (keyed (map (fn [(p (Pair Int64 String))] -> (Pair Int64 String)
                      (pair (+ (* (- 3 (sevOfRow (pairSecond p))) 1000000000000) (+ (* (- 1000000 (optionOr (mapGet counts (fnKey (pairSecond p))) 0)) 1000000) (pairFirst p))) (pairSecond p)))
                    (enumerate rows)))]
    (map pairSecond (listSortBy (fn [(p (Pair Int64 String))] -> Int64 (pairFirst p)) keyed)))

; (:m :ref PERF-LINT :do "exact filters: rule equals when given, path is a substring of the file part of :at, severity at least minSev; an empty or zero filter passes everything")
fn filterRows rows: (List String) rule: String pathPart: String minSev: Int64 -> (List String)
  (filter (fn [(r String)] -> Bool
            (and (or (stringEmpty? rule) (= (ruleOfRow r) rule))
                 (and (or (stringEmpty? pathPart) (stringContains? (pathOfRow r) pathPart))
                      (>= (sevOfRow r) minSev))))
          rows)

fn pageCount total: Int64 top: Int64 -> Int64
  (max 1 (/ (+ total (- top 1)) top))

fn pageOf rows: (List String) top: Int64 page: Int64 -> (List String)
  (listTake (listDrop rows (* (- page 1) top)) top)

fn nextCommand o: Opts file: String -> String
  (str "asl lint --" o.kind " --from " file " --page " (stringFromInt64 (+ o.page 1))
       (if (stringEmpty? o.rule) "" (str " --rule " o.rule))
       (if (stringEmpty? o.pathPart) "" (str " --path " o.pathPart))
       (if (> o.minSev 0) (str " --min-severity " (if (= o.kind "loud") (stringFromInt64 o.minSev) (pl/severityName o.minSev))) "")
       (if (= o.group "site") " --group site" "")
       (if (stringEmpty? o.hotFile) "" (str " --hot " o.hotFile))
       (if (> o.context 0) (str " --context " (stringFromInt64 o.context)) "")
       (if (= o.top 20) "" (str " --top " (stringFromInt64 o.top))))

fn suppressed? row: String -> Bool
  (stringContains? row " :supp true")

fn uniqueAppend xs: (List String) x: String -> (List String)
  (if (listContains? xs x) xs (listAppend xs (list x)))

; (:m :ref PERF-LINT :do "one row per fn from the sorted site rows: first site as :at, :sites the exact count, :rules the distinct rules in order, :sev the highest; groups keep the order of their first site, so severity then per-fn count still rule")
fn groupRows rows: (List String) -> (List String)
  (let [(keys (fold (fn [(acc (List String)) (r String)] -> (List String) (uniqueAppend acc (fnKey r))) (list) rows))]
    (map (fn [(k String)] -> String
           (let [(mine (filter (fn [(r String)] -> Bool (= (fnKey r) k)) rows))
                 (first (optionOr (listHead mine) ""))
                 (rules (fold (fn [(acc (List String)) (r String)] -> (List String) (uniqueAppend acc (ruleOfRow r))) (list) mine))
                 (sev (fold (fn [(m Int64) (r String)] -> Int64 (max m (sevOfRow r))) 0 mine))]
             (str (optionOr (listHead (stringSplit first " ")) "(:perfLint") " :fn " (pl/quoted (fieldStr first ":fn ")) " :at " (pl/quoted (fieldStr first ":at ")) " :sites " (stringFromInt64 (listLength mine)) " :rules (" (stringJoin rules " ") ") :sev " (if (stringStartsWith? first "(:loudLint") (ld/loudSeverityName sev) (pl/severityName sev)))))
         keys))

; (:m :ref PERF-LINT :do "profile share of a row in hundredths of a percent: :pct or :share, floats read exactly to two places, 1 when the row carries neither")
fn rawField row: String key: String -> String
  (match (listGet (stringSplit row (str key " ")) 1)
    ((some rest) (optionOr (listHead (stringSplit (optionOr (listHead (stringSplit rest ")")) rest) " ")) ""))
    ((none) ""))

fn shareOf row: String -> Int64
  (let [(raw (let [(p (rawField row ":pct"))] (if (stringEmpty? p) (rawField row ":share") p)))]
    (match (stringToFloat64 raw)
      ((some f) (optionOr (float64ToInt64 (+ (* f 100.0) 0.5)) 1))
      ((none) 1)))

fn sevFromName name: String -> Int64
  (cond ((or (= name "quadratic") (= name "high")) 3) ((or (= name "linearWaste") (= name "medium")) 2) (else 1))

fn hotMatch? profFn: String name: String -> Bool
  (or (= profFn name) (or (stringEndsWith? profFn (str "." name)) (or (stringEndsWith? profFn (str "/" name)) (stringEndsWith? profFn (str ":" name)))))

fn hotShare hot: (List String) name: String -> Int64
  (fold (fn [(s Int64) (r String)] -> Int64 (if (hotMatch? (fieldStr r ":fn ") name) (+ s (shareOf r)) s)) 0 hot)

; (:m :ref PERF-LINT :do "fns ranked by profile share times severity; a fn absent from the profile is cold: dropped from the page and counted in :cold")
fn hotRank groups: (List String) hot: (List String) -> (List String)
  (let [(scored (map (fn [(g String)] -> (Pair Int64 String)
                       (let [(share (hotShare hot (fieldStr g ":fn ")))]
                         (pair (* share (sevFromName (rawField g ":sev"))) g)))
                     groups))
        (live (filter (fn [(p (Pair Int64 String))] -> Bool (> (pairFirst p) 0)) scored))]
    (map (fn [(p (Pair Int64 String))] -> String (stringReplace (pairSecond p) " :sev " (str " :hot " (stringFromInt64 (hotShare hot (fieldStr (pairSecond p) ":fn "))) " :sev ")))
         (listSortBy (fn [(p (Pair Int64 String))] -> Int64 (- 0 (pairFirst p))) live)))

; (:m :ref PERF-LINT :do "one page plus its footer; sites are filtered, suppressed fns are counted and dropped, then rows group by fn unless --group site, then --hot ranks by profile share times severity and drops cold fns; total counts the listed units, sites the filtered site rows, hidden the rows the filters removed")
fn render rows: (List String) o: Opts file: String -> (List String)
  (let [(top (if (> o.top 0) o.top 20))
        (o2 (with (with o :top top) :page (if (> o.page 0) o.page 1)))
        (passed (filterRows rows o2.rule o2.pathPart o2.minSev))
        (kept (filter (fn [(r String)] -> Bool (not (suppressed? r))) passed))
        (supp (- (listLength passed) (listLength kept)))
        (hotOn (not (listEmpty? o2.hot)))
        (grouped (if (and (= o2.group "site") (not hotOn)) kept (groupRows kept)))
        (units (if hotOn (hotRank grouped o2.hot) grouped))
        (cold (if hotOn (- (listLength grouped) (listLength units)) 0))
        (total (listLength units))
        (pages (pageCount total top))
        (shown (pageOf units top o2.page))
        (by (stringJoin (map (fn [(rule String)] -> String (str "(" rule " " (stringFromInt64 (countOf kept rule)) ")")) (if (= o2.kind "loud") (ld/loudRuleNames) (pl/ruleNames))) " "))
        (nextPart (if (< o2.page pages) (str " :next " (pl/quoted (nextCommand o2 file))) ""))
        (footer (str "(:" o2.kind "Lint :shown " (stringFromInt64 (listLength shown)) " :total " (stringFromInt64 total) " :page " (stringFromInt64 o2.page) " :pages " (stringFromInt64 pages)
                     " :hidden " (stringFromInt64 (- (listLength rows) (listLength passed))) " :byRule (" by ") :suppressed " (stringFromInt64 supp) " :cold " (stringFromInt64 cold)
                     " :sites " (stringFromInt64 (listLength kept)) " :group " (if (or hotOn (!= o2.group "site")) "fn" "site") " :hiddenPct " (stringFromInt64 (if (> (listLength rows) 0) (/ (* 100 (- (listLength rows) (listLength passed))) (listLength rows)) 0)) nextPart ")"))]
    (listAppend shown (list footer)))

fn ! readHot! file: String -> (Result (List String) String)
  (if (stringEmpty? file)
    (ok (list))
    (match (fileReadString file)
      ((err e) (err (ioFail file e)))
      ((ok text) (ok (filter (fn [(l String)] -> Bool (or (stringStartsWith? l "(:allocSite") (stringStartsWith? l "(:cpuSite"))) (stringSplit text "\n"))))))

fn ! readRows! file: String -> (Result (List String) String)
  (match (fileReadString file)
    ((err e) (err (ioFail file e)))
    ((ok text) (ok (filter (fn [(l String)] -> Bool (or (stringStartsWith? l "(:perfLint :rule ") (stringStartsWith? l "(:loudLint :rule "))) (stringSplit text "\n")))))

fn ! writeRows! file: String rows: (List String) -> (Result Bool String)
  (match (fileWrite file (str (stringJoin rows "\n") "\n"))
    ((err e) (err (ioFail file e)))
    ((ok _) (ok true)))

fn ! expandAll! o: Opts roots: (List String) acc: (List String) -> (Result (List String) String)
  (match (listHead roots)
    ((none) (ok acc))
    ((some r) (match (expand! o r)
                ((err e) (err e))
                ((ok found) (expandAll! o (listDrop roots 1) (listAppend acc found))))))

fn ! scanFiles! o: Opts files: (List String) acc: (List String) -> (Result (List String) String)
  (match (listHead files)
    ((none) (ok acc))
    ((some f) (match (if (= o.kind "loud") (loudHitsOf! f) (hitsOf! f))
                ((err e) (err e))
                ((ok found) (scanFiles! o (listDrop files 1) (listAppend acc found))))))

fn ! scan! o: Opts -> (Result (List String) String)
  (let [(roots (if (listEmpty? o.paths) (filter (fn [(p String)] -> Bool (fileExists? p)) (list "asl/packages" "asl/tools" "tools")) o.paths))]
    (if (listEmpty? roots)
      (err "(:lint :status :failed :error ERR_NOPATH :message \"no default root (asl/packages asl/tools tools) exists here; pass PATHS\")")
      (match (expandAll! o roots (list))
        ((err e) (err e))
        ((ok files) (scanFiles! o files (list))))))

fn usageErr msg: String -> String
  (str "(:lint :status :failed :error ERR_USAGE :message " (pl/quoted msg) ")")

; (:m :ref PERF-REPORT-FIX :do "the flags, checked before any work: a flag needs its value, --top and --page are whole numbers of at least 1, --min-severity is a severity name or a number, --group is fn or site, and an unknown option is named; the empty string means the arguments are valid")
fn argError args: (List String) -> String
  (match (listHead args)
    ((none) "")
    ((some a)
      (let [(more (optionOr (listTail args) (list)))
            (v (optionOr (listHead more) ""))
            (rest (listDrop more 1))]
        (cond
          ((listContains? (list "--perf" "--loud" "--tests" "--strict") a) (argError more))
          ((listContains? (list "--top" "--page") a)
            (match (stringToInt64 v)
              ((some n) (if (>= n 1) (argError rest) (str a " needs a whole number of at least 1, got " v)))
              ((none) (str a " needs a whole number, got " (if (stringEmpty? v) "nothing" v)))))
          ((= a "--min-severity")
            (if (or (stringEmpty? v) (and (not (listContains? (list "quadratic" "linearWaste" "minor" "high" "medium" "low") v)) (not (some? (stringToInt64 v)))))
              (str a " needs a severity name or a number, got " (if (stringEmpty? v) "nothing" v))
              (argError rest)))
          ((= a "--group") (if (listContains? (list "fn" "site") v) (argError rest) (str a " needs fn or site, got " (if (stringEmpty? v) "nothing" v))))
          ((= a "--context")
            (match (stringToInt64 v)
              ((some n) (if (>= n 0) (argError rest) (str a " needs a whole number of at least 0, got " v)))
              ((none) (str a " needs a whole number, got " (if (stringEmpty? v) "nothing" v)))))
          ((listContains? (list "--hot" "--rule" "--path" "--out" "--from") a)
            (if (stringEmpty? v) (str a " needs a value") (argError rest)))
          ((stringStartsWith? a "-") (str "unknown option " a))
          (else (argError more))))))

fn ! loadRows! o: Opts file: String -> (Result (List String) String)
  (if (not (stringEmpty? o.from))
    (readRows! o.from)
    (match (scan! o)
      ((err e) (err e))
      ((ok found)
        (let [(rows (sortRows found))]
          (match (dirCreate ".asl/cache")
            ((err e) (err (ioFail ".asl/cache" e)))
            ((ok _) (match (writeRows! file rows)
                      ((err e) (err e))
                      ((ok _) (ok rows)))))))))

fn ! run! o: Opts -> (Result Int64 String)
  (let [(file (if (not (stringEmpty? o.from)) o.from (if (stringEmpty? o.out) (str ".asl/cache/" o.kind "Lint.asn") o.out)))]
    (match (loadRows! o file)
      ((err e) (err e))
      ((ok rows)
        (match (readHot! o.hotFile)
          ((err e) (err e))
          ((ok hot)
            (let [(_ (fold (fn [(n Int64) (r String)] -> Int64
                             (do (println r)
                                 (fold (fn [(m Int64) (c String)] -> Int64 (do (println c) (+ m 1))) n (contextOf! o.context r))
                                 (+ n 1)))
                           0 (render rows (with o :hot hot) file)))]
              (ok (if (and o.strict (> (listLength (filter (fn [(r String)] -> Bool (not (suppressed? r))) rows)) 0)) 1 0))))))))

fn ! main args: (List String) -> (Result Int64 String)
  (if (not (or (listContains? args "--perf") (listContains? args "--loud")))
    (err (usageErr "usage: asl lint --perf|--loud [--top N] [--page K] [--rule R] [--path P] [--min-severity S] [--out F] [--from F] [--context N] [--tests] [--strict] [PATHS]"))
    (let [(bad (argError args))]
      (if (not (stringEmpty? bad))
        (err (usageErr bad))
        (run! (parseArgs args (Opts :kind (if (listContains? args "--loud") "loud" "perf") :group "fn" :hotFile "" :hot (list) :top 20 :page 1 :rule "" :pathPart "" :minSev 0 :out "" :from "" :tests false :strict false :paths (list)))))))
