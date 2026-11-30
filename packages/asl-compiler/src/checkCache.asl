(module asl-compiler/checkCache :x [Verdict ClosureMemo closureMemo! closureMemoIn! closureMemoWith! closureMemoCore! toolchainId! cacheDir! verdictKey! verdictKeyWith! keyText rootPairs! portable localize encodeVerdict decodeVerdict lookup! store! replay! capOf defaultCap sweepWith!] :i [(asl-checker/resolve :a r)])

(schema Verdict (:f exitCode Int64) (:f body String))

fn magic -> String
  "aslCheckVerdict 1"

fn ! cacheDir! -> String
  (let [(configured (optionOr (envGet "ASL_CHECK_CACHE") ""))]
    (if (stringEmpty? configured) (str (optionOr (envGet "HOME") ".") "/.asl/cache/check") configured))

fn ! shaOf! memo: (Map String String) path: String -> (Option (Pair String (Map String String)))
  (match (mapGet memo path)
    ((some d) (some (pair d memo)))
    ((none) (match (fileReadBytes path)
      ((err _) (none))
      ((ok bytes) (let [(d (bytesSha256 bytes))] (some (pair d (mapSet memo path d))))))))

fn dirParts path: String -> (List String)
  (let [(parts (stringSplit path "/"))]
    (listTake parts (- (listLength parts) 1)))

fn commonLen a: (List String) b: (List String) -> Int64
  (match (listHead a)
    ((none) 0)
    ((some x) (match (listHead b)
      ((none) 0)
      ((some y) (if (= x y) (+ 1 (commonLen (optionOr (listTail a) (list)) (optionOr (listTail b) (list)))) 0)))))

; (:m :ref CHECK-VERDICT-RELPATH :do "a closure path is keyed relative to the directory of the file that roots the closure, so the same content in another tree root keys the same; the entry itself is the token <entry>")
fn relTo baseParts: (List String) entryReal: String path: String -> String
  (if (= path entryReal)
    "<entry>"
    (let [(parts (stringSplit path "/"))
          (n (commonLen baseParts parts))
          (ups (- (listLength baseParts) n))]
      (stringJoin (listAppend (map (fn [(i Int64)] -> String "..") (range 0 ups)) (listDrop parts n)) "/")))

fn ! hashLines! base: String entryReal: String paths: (List String) memo: (Map String String) acc: (List String) -> (Option (Pair String (Map String String)))
  (match (listHead paths)
    ((none) (some (pair (stringJoin (listSort acc) "") memo)))
    ((some p) (match (shaOf! memo p)
      ((none) (none))
      ((some got) (hashLines! base entryReal (optionOr (listTail paths) (list)) (pairSecond got) (cons (str (relTo (dirParts base) entryReal p) "=" (pairFirst got) "\n") acc))))))

(schema ClosureMemo (:f state String) (:f paths (Option (List String))) (:f digest String))

(schema MemoRec (:f root String) (:f token String) (:f shas (List String)) (:f paths (List String)))

(schema TokAcc (:f lines (List String)) (:f newest Int64))

fn memoVersion -> String
  "aslClosureMemo 1"

fn racyNs -> Int64
  2000000000

fn ! toolchainId! -> (Option String)
  (let [(name (optionOr (listLast (stringSplit (optionOr (envGet "ASL_NATIVE_CLI_DIR") "") "/")) ""))]
    (if (and (stringStartsWith? name "cli-") (= (stringLength name) 68)) (some name) (none)))

fn ! cfgLine! path: String -> (Option String)
  (if (not (fileExists? path)) (some "")
    (match (shaOf! (mapEmpty) path)
      ((none) (none))
      ((some g) (some (str "cfg " path " " (pairFirst g) "\n")))))

fn ! cfgDir! dir: String -> (Option String)
  (match (cfgLine! (str dir "/.asl.config.asn"))
    ((none) (none))
    ((some a) (match (cfgLine! (str dir "/manifest.asn"))
      ((none) (none))
      ((some b) (some (str a b))))))

fn ! climb! dir: String seen: (Map String String) acc: String -> (Option (Pair String (Map String String)))
  (if (mapHas? seen dir) (some (pair acc seen))
    (match (cfgDir! dir)
      ((none) (none))
      ((some t) (let [(s (mapSet seen dir "x"))]
        (if (stringEmpty? dir) (some (pair (str acc t) s))
          (climb! (stringJoin (dirParts dir) "/") s (str acc t)))))))

fn ! climbAll! dirs: (List String) seen: (Map String String) acc: String -> (Option String)
  (match (listHead dirs)
    ((none) (some acc))
    ((some d) (match (climb! d seen acc)
      ((none) (none))
      ((some r) (climbAll! (optionOr (listTail dirs) (list)) (pairSecond r) (pairFirst r))))))

fn ! tokenEntry! dir: String name: String depth: Int64 acc: TokAcc -> (Option TokAcc)
  (let [(path (str dir "/" name))]
    (if (or (stringStartsWith? name ".") (= name "node_modules")) (some acc)
      (match (fileLstat path)
        ((err _) (none))
        ((ok st) (cond
          (st.isSymlink (some acc))
          (st.isDir (tokenDir! path (+ depth 1) acc))
          ((and st.isFile (and (> (stringLength name) 4) (stringEndsWith? name ".asl")))
            (some (TokAcc :lines (cons (str path " " (stringFromInt64 st.size) " " (stringFromInt64 st.mtimeNs)) acc.lines) :newest (max acc.newest st.mtimeNs))))
          ((and st.isFile (= name "manifest.asn"))
            (match (shaOf! (mapEmpty) path)
              ((none) (none))
              ((some g) (some (TokAcc :lines (cons (str path " manifest " (pairFirst g)) acc.lines) :newest acc.newest)))))
          (else (some acc)))))))

fn ! tokenEntries! dir: String names: (List String) depth: Int64 acc: TokAcc -> (Option TokAcc)
  (match (listHead names)
    ((none) (some acc))
    ((some n) (match (tokenEntry! dir n depth acc)
      ((none) (none))
      ((some a) (tokenEntries! dir (optionOr (listTail names) (list)) depth a)))))

fn ! tokenDir! dir: String depth: Int64 acc: TokAcc -> (Option TokAcc)
  (if (>= depth 64) (none)
    (match (dirList dir)
      ((err _) (none))
      ((ok names) (tokenEntries! dir (listSort names) depth acc))))

fn ! allUnder? root: String paths: (List String) -> Bool
  (listAll? (fn [(p String)] -> Bool
              (and (stringStartsWith? p (str root "/"))
                   (not (listAny? (fn [(s String)] -> Bool (stringStartsWith? s ".")) (stringSplit (optionOr (stringSlice p (+ (stringLength root) 1) (stringLength p)) "") "/")))))
            paths)

fn ! tokenFor! root: String paths: (List String) -> (Option (Pair String Int64))
  (if (or (stringEmpty? root) (not (allUnder? root paths))) (none)
    (match (tokenDir! root 0 (TokAcc :lines (list) :newest 0))
      ((none) (none))
      ((some acc) (match (climbAll! (map (fn [(p String)] -> String (stringJoin (dirParts p) "/")) paths) (mapEmpty) "")
        ((none) (none))
        ((some cfg) (some (pair (bytesSha256 (stringToBytes (str root "\n" (stringJoin paths "\n") "\n" (stringJoin (listReverse acc.lines) "\n") "\n" cfg))) acc.newest)))))))

fn memoKey real: String tool: String cfg: String -> String
  (bytesSha256 (stringToBytes (str (memoVersion) "\n" real "\n" tool "\n" cfg)))

fn memoLine paths: (List String) shas: (List String) -> (List String)
  (map (fn [(i Int64)] -> String (str "path " (optionOr (listGet shas i) "") " " (optionOr (listGet paths i) ""))) (range 0 (listLength paths)))

fn ! memoShas! paths: (List String) -> (Option (List String))
  (fold (fn [(acc (Option (List String))) (p String)] -> (Option (List String))
          (match acc
            ((none) (none))
            ((some l) (match (shaOf! (mapEmpty) p) ((none) (none)) ((some g) (some (listAppend l (list (pairFirst g)))))))))
        (some (list)) paths)

fn digestOf paths: (List String) shas: (List String) -> String
  (bytesSha256 (stringToBytes (stringJoin (memoLine paths shas) "\n")))

fn ! memoWrite! file: String root: String token: String paths: (List String) -> Unit
  (match (memoShas! paths)
    ((none) ())
    ((some shas) (let [(text (str (memoVersion) "\nroot " root "\ntoken " token "\n" (stringJoin (memoLine paths shas) "\n") "\nend\n"))
                       (tmp (str file ".tmp." (stringFromInt64 (procSelf)) "x" (stringFromInt64 (nowNs))))]
      (if (listAny? (fn [(p String)] -> Bool (stringContains? p "\n")) paths) ()
        (match (dirCreate (stringJoin (dirParts file) "/"))
          ((err _) ())
          ((ok _) (match (fileWrite tmp text)
            ((err _) (dropTmp! tmp))
            ((ok _) (match (pathRename tmp file)
              ((err _) (dropTmp! tmp))
              ((ok _) ()))))))))))

fn ! memoParse! text: String -> (Option MemoRec)
  (let [(lines (stringSplit text "\n"))]
    (match (listHead lines)
      ((none) (none))
      ((some head) (if (not (= head (memoVersion))) (none)
        (let [(root (optionOr (listGet lines 1) "")) (token (optionOr (listGet lines 2) ""))
              (body (listDrop lines 3))]
          (if (and (stringStartsWith? root "root /") (and (stringStartsWith? token "token ") (= (optionOr (listLast (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) body)) "") "end")))
            (let [(rows (filter (fn [(l String)] -> Bool (stringStartsWith? l "path ")) body))
                  (pairs (map (fn [(l String)] -> (Pair String String)
                                (let [(rest (optionOr (stringSlice l 5 (stringLength l)) ""))
                                      (k (optionOr (stringIndexOf rest " ") 0))]
                                  (pair (optionOr (stringSlice rest 0 k) "") (optionOr (stringSlice rest (+ k 1) (stringLength rest)) ""))))
                              rows))]
              (if (listEmpty? pairs) (none)
                (some (MemoRec :root (optionOr (stringSlice root 5 (stringLength root)) "") :token (optionOr (stringSlice token 6 (stringLength token)) "") :shas (map (fn [(q (Pair String String))] -> String (pairFirst q)) pairs) :paths (map (fn [(q (Pair String String))] -> String (pairSecond q)) pairs)))))
            (none)))))))

fn ! memoHit! file: String -> (Option (Pair (List String) String))
  (match (fileReadString file)
    ((err _) (none))
    ((ok text) (match (memoParse! text)
      ((none) (none))
      ((some m) (let [(paths m.paths)]
        (match (tokenFor! m.root paths)
          ((none) (none))
          ((some t) (if (not (= (pairFirst t) m.token)) (none)
            (match (memoShas! paths)
              ((none) (none))
              ((some shas) (if (= shas m.shas) (some (pair paths (digestOf paths shas))) (none))))))))))))

fn ! closureFresh! real: String -> (Pair (Option (List String)) String)
  (let [(cl (r/loadModuleClosure! real false))]
    (if (and (listEmpty? cl.unresolved) (listEmpty? cl.errors))
      (pair (some (listSort (cons real cl.paths))) cl.index.root)
      (pair (none) "")))

fn ! closureMemoCore! dir: String tool: String real: String -> ClosureMemo
  (match (climb! (stringJoin (dirParts real) "/") (mapEmpty) "")
    ((none) (ClosureMemo :state "off" :paths (pairFirst (closureFresh! real)) :digest ""))
    ((some cfg) (let [(file (str dir "/closure/" (memoKey real tool (pairFirst cfg)) ".memo"))]
      (match (memoHit! file)
        ((some h) (ClosureMemo :state "hit" :paths (some (pairFirst h)) :digest (pairSecond h)))
        ((none) (let [(start (nowNs))
                      (fresh (closureFresh! real))]
          (match (pairFirst fresh)
            ((none) (ClosureMemo :state "miss" :paths (none) :digest ""))
            ((some paths) (let [(shas (memoShas! paths))
                                (digest (match shas ((some s) (digestOf paths s)) ((none) "")))]
              (do (match (tokenFor! (pairSecond fresh) paths)
                    ((none) ())
                    ((some t) (if (> (pairSecond t) (- start (racyNs))) () (memoWrite! file (pairSecond fresh) (pairFirst t) paths))))
                  (ClosureMemo :state "miss" :paths (some paths) :digest digest)))))))))))

fn sessionNs -> Int64
  3000000000

; (:m :ref RUN-COMPILE-CACHE :do "ASL has no process-global state, so the validated closure of one run is kept in a pid-named file under closure/session for 3 s: the second closureOf! of the same run (checker verdict key, link memo) skips the stat walk; an entry older than 3 s, or from another pid, is never read, and entries older than 60 s are swept on write")
fn ! sessionFile! dir: String real: String tool: String -> String
  (str dir "/closure/session/" (stringFromInt64 (procSelf)) "-" (bytesSha256 (stringToBytes (str real "\n" tool))) ".s")

fn ! sessionRead! file: String -> (Option (Pair String (List String)))
  (match (fileReadString file)
    ((err _) (none))
    ((ok text) (let [(lines (stringSplit text "\n"))
                     (at (optionOr (stringToInt64 (optionOr (listHead lines) "")) 0))
                     (digest (optionOr (listGet lines 1) ""))
                     (paths (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (listDrop lines 2)))]
      (if (and (> at 0) (and (< (- (nowNs) at) (sessionNs)) (and (not (stringEmpty? digest)) (not (listEmpty? paths))))) (some (pair digest paths)) (none)))))

fn ! sessionSweep! dir: String -> Unit
  (match (dirList dir)
    ((err _) ())
    ((ok names) (fold (fn [(u Unit) (n String)] -> Unit
                        (match (fileLstat (str dir "/" n))
                          ((ok st) (if (< (- (nowNs) st.mtimeNs) 60000000000) () (match (pathRemove (str dir "/" n)) ((ok _) ()) ((err _) ()))))
                          ((err _) ())))
                      () names)))

fn ! sessionWrite! dir: String file: String digest: String paths: (List String) -> Unit
  (if (or (stringEmpty? digest) (listAny? (fn [(p String)] -> Bool (stringContains? p "\n")) paths)) ()
    (match (dirCreate (str dir "/closure/session"))
      ((err _) ())
      ((ok _) (let [(tmp (str file ".tmp" (stringFromInt64 (nowNs))))]
        (do (sessionSweep! (str dir "/closure/session"))
            (match (fileWrite tmp (str (stringFromInt64 (nowNs)) "\n" digest "\n" (stringJoin paths "\n") "\n"))
              ((err _) (dropTmp! tmp))
              ((ok _) (match (pathRename tmp file) ((ok _) ()) ((err _) (dropTmp! tmp))))))))))

fn ! closureMemoSession! dir: String tool: String real: String file: String -> ClosureMemo
  (let [(m (closureMemoCore! dir tool real))]
    (do (match m.paths ((some ps) (if (= m.state "off") () (sessionWrite! dir file m.digest ps))) ((none) ()))
        m))

fn ! closureMemoWith! dir: String tool: String real: String -> ClosureMemo
  (let [(file (sessionFile! dir real tool))]
    (match (sessionRead! file)
      ((none) (closureMemoSession! dir tool real file))
      ((some s) (match (memoShas! (pairSecond s))
        ((none) (closureMemoSession! dir tool real file))
        ((some shas) (if (= (digestOf (pairSecond s) shas) (pairFirst s))
                       (ClosureMemo :state "hit" :paths (some (pairSecond s)) :digest (pairFirst s))
                       (closureMemoSession! dir tool real file)))))))

fn ! closureMemoIn! dir: String real: String -> ClosureMemo
  (match (toolchainId!)
    ((none) (ClosureMemo :state "off" :paths (pairFirst (closureFresh! real)) :digest ""))
    ((some tool) (closureMemoWith! dir tool real)))

fn ! closureMemo! real: String -> ClosureMemo
  (closureMemoIn! (cacheDir!) real)

fn ! closureOf! real: String -> (Option (List String))
  (let [(m (closureMemo! real))] m.paths)

fn ! checkerSource! -> (Option String)
  (let [(p "./asl/packages/asl-compiler/src/asl1.asl")]
    (if (fileExists? p) (resultToOption (realPath p)) (none)))

fn keyText entryLabel: String deps: String checker: String -> String
  (str (magic) "\nentry " entryLabel "\ndeps\n" deps "checker\n" checker)

; (:m :ref CHECK-VERDICT-RELPATH :do "the key names the entry by its path under the nearest workspace config (basename when none), so two identical files at different paths in one tree get two verdicts and the same path in two trees shares one")
fn ! wsRootOf! parts: (List String) -> String
  (let [(dir (stringJoin parts "/"))]
    (if (listEmpty? parts) ""
      (if (fileExists? (str dir "/.asl.config.asn")) dir (wsRootOf! (listTake parts (- (listLength parts) 1))))))

fn ! entryLabel! entryReal: String -> String
  (let [(root (wsRootOf! (dirParts entryReal)))
        (prefix (str root "/"))]
    (if (and (not (stringEmpty? root)) (stringStartsWith? entryReal prefix))
      (optionOr (stringSlice entryReal (stringLength prefix) (stringLength entryReal)) entryReal)
      (optionOr (listLast (stringSplit entryReal "/")) entryReal)))

fn ! verdictKey! entry: String -> (Option String)
  (match (resultToOption (realPath entry))
    ((none) (none))
    ((some entryReal) (match (closureOf! entryReal)
      ((none) (none))
      ((some deps) (match (checkerSource!)
        ((none) (none))
        ((some checkerReal) (match (if (= checkerReal entryReal) (some deps) (closureOf! checkerReal))
          ((none) (none))
          ((some checkerDeps) (match (hashLines! entryReal entryReal deps (mapEmpty) (list))
            ((none) (none))
            ((some d) (match (hashLines! checkerReal entryReal checkerDeps (pairSecond d) (list))
              ((none) (none))
              ((some c) (some (bytesSha256 (stringToBytes (keyText (entryLabel! entryReal) (pairFirst d) (pairFirst c)))))))))))))))))

; (:m :ref SCRIPT-RUN-UNCHECKED :do "a caller whose checker is compiled into it keys by its own build id instead of rehashing the checker source closure, and an entry staged under a per-run name (asl -e, asl -) is keyed under a stable alias in place of its path; the deps lines still carry its content digest")
fn ! verdictKeyWith! entry: String alias: String checkerId: String -> (Option String)
  (match (resultToOption (realPath entry))
    ((none) (none))
    ((some entryReal) (match (closureOf! entryReal)
      ((none) (none))
      ((some deps) (match (hashLines! entryReal entryReal deps (mapEmpty) (list))
        ((none) (none))
        ((some d) (let [(text (keyText (if (stringEmpty? alias) "<entry>" alias) (pairFirst d) checkerId))]
                    (some (bytesSha256 (stringToBytes text))))))))))

; (:m :ref CHECK-VERDICT-RELPATH :do "a stored body names the writing tree by placeholder tokens for the entry directory and the working root, and a replay substitutes the asking tree, so a shared verdict never sends the reader to another tree; a path outside both roots stays absolute")
; (:m :ref CHECK-VERDICT-GIVEN-PATH :do "diagnostics print the entry as given (/var/...), not its real path (/private/var/...), so an absolute given directory that differs from the real one is a root of its own; otherwise the stored body keeps the old mktemp path and a replay prints it")
fn ! rootPairs! entry: String -> (List (Pair String String))
  (let [(entryDir (match (resultToOption (realPath entry)) ((some r) (stringJoin (dirParts r) "/")) ((none) "")))
        (givenDir (if (stringStartsWith? entry "/") (stringJoin (dirParts entry) "/") ""))
        (cwd (optionOr (resultToOption (realPath ".")) ""))
        (given (if (stringEmpty? givenDir) entryDir givenDir))
        (all (filter (fn [(q (Pair String String))] -> Bool (not (stringEmpty? (pairFirst q)))) (list (pair given "<root:entryGiven>/") (pair entryDir "<root:entry>/") (pair cwd "<root:cwd>/"))))]
    (listSortBy (fn [(q (Pair String String))] -> Int64 (- 0 (stringLength (pairFirst q)))) all))

fn portable v: Verdict roots: (List (Pair String String)) -> Verdict
  (Verdict :exitCode v.exitCode :body (fold (fn [(b String) (q (Pair String String))] -> String (stringReplace b (str (pairFirst q) "/") (pairSecond q))) v.body roots))

fn localize v: Verdict roots: (List (Pair String String)) -> Verdict
  (Verdict :exitCode v.exitCode :body (fold (fn [(b String) (q (Pair String String))] -> String (stringReplace b (pairSecond q) (str (pairFirst q) "/"))) v.body roots))

fn entryPath dir: String key: String -> String
  (str dir "/" key ".verdict")

fn encodeVerdict key: String v: Verdict -> String
  (str (magic) "\n" key "\n" (stringFromInt64 v.exitCode) "\n" (bytesSha256 (stringToBytes v.body)) "\n" v.body)

fn lineAt s: String from: Int64 -> (Option (Pair String Int64))
  (match (stringSlice s from (stringLength s))
    ((none) (none))
    ((some rest) (match (stringIndexOf rest "\n")
      ((none) (none))
      ((some i) (optionMap (fn [(l String)] -> (Pair String Int64) (pair l (+ from (+ i 1)))) (stringSlice s from (+ from i)))))))

fn decodeVerdict key: String text: String -> (Option Verdict)
  (match (lineAt text 0)
    ((none) (none))
    ((some l1) (match (lineAt text (pairSecond l1))
      ((none) (none))
      ((some l2) (match (lineAt text (pairSecond l2))
        ((none) (none))
        ((some l3) (match (lineAt text (pairSecond l3))
          ((none) (none))
          ((some l4) (match (stringSlice text (pairSecond l4) (stringLength text))
            ((none) (none))
            ((some body) (match (stringToInt64 (pairFirst l3))
              ((none) (none))
              ((some code) (if (and (= (pairFirst l1) (magic)) (and (= (pairFirst l2) key) (= (pairFirst l4) (bytesSha256 (stringToBytes body)))))
                             (some (Verdict :exitCode code :body body))
                             (none))))))))))))))

; (:m :ref CHECK-VERDICT-CAP :do "a hit stamps its entry, so the sweep drops the least recently used verdicts")
fn ! lookup! key: String -> (Option Verdict)
  (match (fileReadString (entryPath (cacheDir!) key))
    ((err _) (none))
    ((ok text) (match (decodeVerdict key text)
                 ((none) (none))
                 ((some v) (do (fileUtime (entryPath (cacheDir!) key) (nowNs)) (some v))))))

; (:m :ref CHECK-VERDICT-CAP :do "the verdict cache held 59090 files (2026-10-27); it is capped at the (:check :cacheCap N) row of ~/.asl/config.asn, 20000 entries when absent")
fn defaultCap -> Int64
  20000

fn capOf configText: String -> Int64
  (match (stringIndexOf configText "(:check :cacheCap ")
    ((none) (defaultCap))
    ((some i) (let [(rest (optionOr (stringSlice configText (+ i 18) (stringLength configText)) ""))
                    (digits (stringTrim (optionOr (listHead (stringSplit (stringReplace rest ")" " ") " ")) "")))]
                (match (stringToInt64 digits)
                  ((some n) (if (> n 0) n (defaultCap)))
                  ((none) (defaultCap))))))

fn ! capFor! -> Int64
  (capOf (resultOr (fileReadString (str (optionOr (envGet "HOME") ".") "/.asl/config.asn")) ""))

; (:m :ref CHECK-VERDICT-CAP :do "one sweep at a time under sweep.lock: when more than cap verdicts are stored the oldest by mtime go until cap remain; returns the count removed, 0 when the lock is held")
fn ! sweepOne! dir: String cap: Int64 -> Int64
  (let [(lock (str dir "/sweep.lock"))]
    (match (fileCreateExclusive lock (stringFromInt64 (procSelf)))
      ((err _) 0)
      ((ok _)
       (let [(names (filter (fn [(n String)] -> Bool (stringEndsWith? n ".verdict")) (resultOr (dirList dir) (list))))
             (excess (- (listLength names) cap))
             (removed (if (<= excess 0)
                        0
                        (let [(stamped (map (fn [(n String)] -> (Pair String Int64) (pair n (match (fileStat (str dir "/" n)) ((ok st) st.mtimeNs) ((err _) 0)))) names))
                              (oldest (listTake (listSortBy (fn [(p (Pair String Int64))] -> Int64 (pairSecond p)) stamped) excess))]
                          (listLength (filter (fn [(p (Pair String Int64))] -> Bool (ok? (pathRemove (str dir "/" (pairFirst p))))) oldest)))))
             (_ (pathRemove lock))]
         removed))))

; (:m :ref TRAIN-SUITE-FRONTEND-SHARE :do "the per-module body stamps of asl-checker/checkCached live in DIR/modules and are swept under the same cap and oldest-first policy as the top level")
fn ! sweepWith! dir: String cap: Int64 -> Int64
  (+ (sweepOne! dir cap) (sweepOne! (str dir "/modules") cap))

; (:m :ref CHECK-VERDICT-CAP :do "a sweep lists every entry, so a store sweeps at most once a minute per cache, marked by the swept file")
fn ! sweepSoon! dir: String -> Int64
  (let [(mark (str dir "/swept"))
        (last (match (fileStat mark) ((ok st) st.mtimeNs) ((err _) 0)))]
    (if (< (- (nowNs) last) 60000000000)
      0
      (do (fileWrite mark "") (sweepWith! dir (capFor!)))))

fn ! dropTmp! tmp: String -> Unit
  (if (fileExists? tmp) (match (pathRemove tmp) ((ok _) ()) ((err _) ())) ())

fn ! store! key: String v: Verdict -> (Result Unit String)
  (let [(dir (cacheDir!))
        (tmp (str (entryPath dir key) ".tmp." (stringFromInt64 (procSelf)) "x" (stringFromInt64 (nowNs))))]
    (match (dirCreate dir)
      ((err e) (err (str "cannot create " dir ": " e)))
      ((ok _) (match (fileWrite tmp (encodeVerdict key v))
        ((err _) (do (dropTmp! tmp) (err (str "cannot write " tmp))))
        ((ok _) (match (pathRename tmp (entryPath dir key))
          ((err e) (do (dropTmp! tmp) (err (str "cannot rename " tmp ": " e))))
          ((ok _) (do (sweepSoon! dir) (ok ())))))))))

fn ! replay! v: Verdict -> (Result Int64 String)
  (do (if (stringEmpty? v.body) ()
        (do (eprintln (optionOr (stringSlice v.body 0 (- (stringLength v.body) (if (stringEndsWith? v.body "\n") 1 0))) v.body)) ()))
      (ok v.exitCode))
