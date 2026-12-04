(module asl-cli/cacheGc
  :x [GcPlan GcArgs Store StoreRun parseArgs sizeValue ageValue originFile recordOrigin! deadOrigin? gcEntries! planGc applyGc! applyGcWith! receipt cacheCmd! storesUnder! storeEntries! leasedEntries! keyedEntries! flatEntries! hostsEntries! objectEntries! rowLine pageText fieldOf]
  :i [(asl/packages/asl-cli/src/system :a sys) (asl/packages/asl-cli/src/nativeCli :a ncli) (asl-tools/nativeTest :a nt) (asl/packages/asl-cli/src/nativeBuild :a nb)])

; (:m :ref DS-NATIVECACHEGC :do "asl cache gc bounds a native test cache: an outsidePkg mirror whose recorded source root is gone goes first, then every unleased entry older than --older-than, then the oldest unleased entries until the store fits --cap; an entry a live run leases (a slot lock, a module claim lock) or that changed within the store's :native :storeMinAge (a concurrent stager) is never removed, and each entry is re-stamped right before it is removed; one receipt names what was freed and what stayed")
; (:m :ref STORE-GC-ALL :do "asl cache gc --all sweeps every shared store under ~/.asl/run by its own layout: leased (nativeCli, asl1/rt: leases/NAME@PID of live pids, live head targets, the newest 4 per kind, a tmp.PID of a live unleased builder freezes the store), keyed (asl1: head-KEY pins KEY and KEY-tracing, a live build.lock pins, newest 2), flat (hosts parts, asl1/seed: newest 2 stay), hosts (flat parts plus poisoned dirs; a live build.lockd freezes it), objects (nativeCli/obj: KEY.o and KEY.meta by last hit, frozen while another build is in flight) and nativeTest; dead tmp dirs and dangling heads go first, then the oldest unpinned entries over the per-store cap, never one younger than :storeMinAge; --dry-run is read only")
(schema GcArgs (:f dir String) (:f capBytes Int64) (:f capGiven Bool) (:f olderNs Int64) (:f dryRun Bool) (:f everyStore Bool) (:f run String) (:f layout String) (:f store String) (:f top Int64) (:f page Int64) (:f minPct Int64) (:f out String) (:f view String) (:f error String))

(schema GcPlan (:f drop (List ncli/StoreEntry)) (:f keep (List ncli/StoreEntry)) (:f deadOrigin Int64) (:f pinned Int64))

(schema Store (:f name String) (:f dir String) (:f layout String) (:f cap Int64))

(schema StoreRun (:f code Int64) (:f receipt String) (:f rows (List String)))

fn noLimit -> Int64
  4611686018427387904

; (:m :ref DS-NATIVECACHEGC :do "a size is digits with an optional K, M or G suffix (powers of 1024); an age is digits with s, m, h or d; anything else is none")
fn unitOf s: String -> (Pair String String)
  (let [(n (stringLength s))]
    (if (= n 0) (pair "" "") (pair (optionOr (stringSlice s 0 (- n 1)) "") (optionOr (stringSlice s (- n 1) n) ""))))

fn scaled digits: String mult: Int64 -> (Option Int64)
  (match (stringToInt64 digits)
    ((some v) (if (< v 0) (none) (some (* v mult))))
    ((none) (none)))

fn sizeValue s: String -> (Option Int64)
  (let [(u (unitOf (stringTrim s))) (head (pairFirst u)) (last (pairSecond u))]
    (cond
      ((= last "K") (scaled head 1024))
      ((= last "M") (scaled head 1048576))
      ((= last "G") (scaled head 1073741824))
      (else (scaled (stringTrim s) 1))))

fn ageValue s: String -> (Option Int64)
  (let [(u (unitOf (stringTrim s))) (head (pairFirst u)) (last (pairSecond u))]
    (cond
      ((= last "s") (scaled head 1000000000))
      ((= last "m") (scaled head 60000000000))
      ((= last "h") (scaled head 3600000000000))
      ((= last "d") (scaled head 86400000000000))
      (else (none))))

fn argErr a: GcArgs msg: String -> GcArgs
  (with a :error msg)

; (:m :ref DS-NATIVECACHEGC :do "a release name is one path component: not empty, not . or .., no slash, so --release cannot reach outside ~/.asl/releases")
fn releaseName? v: String -> Bool
  (and (not (stringEmpty? v)) (and (not (stringContains? v "/")) (not (or (= v ".") (= v "..")))))

fn layoutName? v: String -> Bool
  (listContains? (list "nativeTest" "leased" "keyed" "flat" "hosts" "objects") v)

fn posInt v: String min: Int64 -> (Option Int64)
  (match (stringToInt64 (stringTrim v))
    ((some n) (if (< n min) (none) (some n)))
    ((none) (none)))

fn parseFrom args: (List String) a: GcArgs -> GcArgs
  (match (listHead args)
    ((none) a)
    ((some flag)
      (let [(value (optionOr (listGet args 1) ""))
            (rest2 (listDrop args 2))]
        (cond
          ((= flag "--dry-run") (parseFrom (listDrop args 1) (with a :dryRun true)))
          ((= flag "--all") (parseFrom (listDrop args 1) (with a :everyStore true)))
          ((= flag "--dir") (if (stringEmpty? value) (argErr a "--dir needs a directory") (parseFrom rest2 (with a :dir value))))
          ((= flag "--run") (if (stringEmpty? value) (argErr a "--run needs a directory") (parseFrom rest2 (with a :run value))))
          ((= flag "--out") (if (stringEmpty? value) (argErr a "--out needs a file") (parseFrom rest2 (with a :out value))))
          ((= flag "--view") (if (stringEmpty? value) (argErr a "--view needs a saved report file") (parseFrom rest2 (with a :view value))))
          ((= flag "--store") (if (stringEmpty? value) (argErr a "--store needs a store name") (parseFrom rest2 (with a :store value))))
          ((= flag "--layout") (if (layoutName? value) (parseFrom rest2 (with a :layout value)) (argErr a (str "--layout takes nativeTest, leased, keyed, flat, hosts or objects, got " value))))
          ((= flag "--top") (match (posInt value 1) ((some v) (parseFrom rest2 (with a :top v))) ((none) (argErr a (str "--top takes a page size of 1 or more, got " value)))))
          ((= flag "--page") (match (posInt value 1) ((some v) (parseFrom rest2 (with a :page v))) ((none) (argErr a (str "--page takes a page number of 1 or more, got " value)))))
          ((= flag "--min-pct") (match (posInt value 0) ((some v) (parseFrom rest2 (with a :minPct v))) ((none) (argErr a (str "--min-pct takes a whole percent of the store, got " value)))))
          ((= flag "--release") (if (not (releaseName? value)) (argErr a (str "--release takes a version name without / or .., got " value)) (parseFrom rest2 (with a :dir (str (optionOr (envGet "HOME") "") "/.asl/releases/" value "/.asl/cache/nativeTest")))))
          ((= flag "--cap") (match (sizeValue value) ((some v) (parseFrom rest2 (with (with a :capBytes v) :capGiven true))) ((none) (argErr a (str "--cap takes a size like 2G, got " value)))))
          ((= flag "--older-than") (match (ageValue value) ((some v) (parseFrom rest2 (with a :olderNs v))) ((none) (argErr a (str "--older-than takes an age like 7d, got " value)))))
          (else (argErr a (str "unknown argument " flag)))))))

; (:m :ref DS-NATIVECACHEGC :do "with no --dir the tree's own .asl/cache/nativeTest is swept, never the shared ~/.asl/run/nativeTest store: that one is named explicitly with --dir or by --all; with no --cap the store's configured cap applies")
fn parseArgs root: String args: (List String) capDefault: Int64 -> GcArgs
  (parseFrom args (GcArgs :dir (str root "/.asl/cache/nativeTest") :capBytes capDefault :capGiven false :olderNs (noLimit) :dryRun false :everyStore false
                          :run (str (optionOr (envGet "HOME") "") "/.asl/run") :layout "nativeTest" :store "" :top 20 :page 1 :minPct 0
                          :out (str root "/.asl/cache/cacheGcReport.asn") :view "" :error ""))

fn originFile -> String
  ".origin"

; (:m :ref DS-NATIVECACHEGC :do "a staged outsidePkg mirror records the source root it was staged from, so gc can tell a retired worktree's mirror from a live one; its digest is the sha256 of that root")
fn ! recordOrigin! mirrorDir: String root: String -> Bool
  (let [(path (str mirrorDir "/" (originFile)))]
    (if (= (resultOr (fileReadString path) "") (str root "\n"))
      true
      (ok? (fileWrite path (str root "\n")))))

fn ! deadOrigin? mirrorDir: String -> Bool
  (match (fileReadString (str mirrorDir "/" (originFile)))
    ((err _) false)
    ((ok text) (let [(root (stringTrim text))]
                 (and (not (stringEmpty? root)) (not (sys/isDir? root))))))

fn ! liveLockIn? paths: (List String) -> Bool
  (listAny? (fn [(p String)] -> Bool (and (stringEndsWith? p ".lock") (nt/lockLive? p))) paths)

; (:m :ref DS-NATIVECACHEGC :do "a module object is claimed while a live KEY.o.lock sits beside it: moduleEntries! groups by the stem before the last dot, so KEY.o and KEY.o.lock fall in different groups and the lock must be looked up per path")
fn ! claimedIn? paths: (List String) -> Bool
  (listAny? (fn [(p String)] -> Bool (nt/lockLive? (str p ".lock"))) paths)

fn ! dirEntries! dir: String -> (List ncli/StoreEntry)
  (map (fn [(n String)] -> ncli/StoreEntry (ncli/storeEntry! (list (str dir "/" n)) false))
       (filter (fn [(n String)] -> Bool (not (stringStartsWith? n "."))) (resultOr (dirList dir) (list))))

; (:m :ref DS-NATIVECACHEGC :do "the entries of one store: build slots (leased by slot/lock), module objects grouped by key (leased by a live KEY.o.lock), staged outsidePkg mirrors and outside files, and eval sources")
fn ! gcEntries! dir: String -> (List ncli/StoreEntry)
  (let [(mods (map (fn [(e ncli/StoreEntry)] -> ncli/StoreEntry (with e :pinned (or e.pinned (or (liveLockIn? e.paths) (claimedIn? e.paths))))) (nt/moduleEntries! (str dir "/modules"))))]
    (listAppend (nt/slotEntries! dir)
      (listAppend mods
        (listAppend (dirEntries! (str dir "/outsidePkg"))
          (listAppend (dirEntries! (str dir "/outside")) (dirEntries! (str dir "/evals")))))))

fn ! underDir? e: ncli/StoreEntry dir: String -> Bool
  (listAny? (fn [(p String)] -> Bool (stringStartsWith? p (str dir "/"))) e.paths)

fn ! deadEntry? dir: String e: ncli/StoreEntry -> Bool
  (and (underDir? e (str dir "/outsidePkg")) (deadOrigin? (optionOr (listHead e.paths) "")))

fn entryName e: ncli/StoreEntry -> String
  (sys/baseName (optionOr (listHead e.paths) ""))

fn plainName n: String -> String
  (stringReplace n ".failed" "")

fn pinNames entries: (List ncli/StoreEntry) names: (List String) -> (List ncli/StoreEntry)
  (map (fn [(e ncli/StoreEntry)] -> ncli/StoreEntry (if (listContains? names (plainName (entryName e))) (with e :pinned true) e)) entries)

fn pinAll entries: (List ncli/StoreEntry) -> (List ncli/StoreEntry)
  (map (fn [(e ncli/StoreEntry)] -> ncli/StoreEntry (with e :pinned true)) entries)

fn plain entries: (List ncli/StoreEntry) -> (List (Pair ncli/StoreEntry Bool))
  (map (fn [(e ncli/StoreEntry)] -> (Pair ncli/StoreEntry Bool) (pair e false)) entries)

fn dead entries: (List ncli/StoreEntry) -> (List (Pair ncli/StoreEntry Bool))
  (map (fn [(e ncli/StoreEntry)] -> (Pair ncli/StoreEntry Bool) (pair e true)) entries)

; (:m :ref STORE-GC-ALL :do "the newest n entries of each kind (a name prefix) stay whatever the cap says: the most recent compiler, runtime or seed a build may be about to reuse; a .failed marker does not count")
fn newestNames entries: (List ncli/StoreEntry) prefixes: (List String) n: Int64 -> (List String)
  (fold (fn [(acc (List String)) (p String)] -> (List String)
          (listAppend acc (map entryName
            (listTake (listSortBy (fn [(e ncli/StoreEntry)] -> Int64 (- 0 e.stamp))
                        (filter (fn [(e ncli/StoreEntry)] -> Bool (and (stringStartsWith? (entryName e) p) (not (stringEndsWith? (entryName e) ".failed")))) entries))
                      n))))
        (list) prefixes)

fn storeName? name: String -> Bool
  (listAny? (fn [(p String)] -> Bool (stringStartsWith? name p)) (list "cli-" "asl1-" "seed-" "rt-"))

fn headFile? name: String -> Bool
  (and (stringStartsWith? name "head") (not (stringContains? name ".part.")))

; (:m :ref STORE-GC-ALL :do "a private build dir is tmp.PID, .tmp.PID or .rt.PID: its pid is the last dot component; one of a dead pid is garbage at every gc, one of a live pid is never touched")
fn tmpPid name: String -> Int64
  (if (or (stringStartsWith? name "tmp.") (or (stringStartsWith? name ".tmp.") (stringStartsWith? name ".rt.")))
    (optionOr (stringToInt64 (optionOr (listLast (stringSplit name ".")) "")) 0)
    0)

fn ! tmpDead? name: String -> Bool
  (let [(pid (tmpPid name))] (and (> pid 0) (not (ncli/alive? pid))))

fn leasePidOf name: String -> Int64
  (optionOr (stringToInt64 (optionOr (listLast (stringSplit name "@")) "")) 0)

fn leaseTargetOf name: String -> String
  (let [(parts (stringSplit name "@"))] (stringJoin (listTake parts (- (listLength parts) 1)) "@"))

; (:m :ref STORE-GC-ALL :do "the live leases of a leased store: leases/NAME@PID with a live pid pin NAME; gc only reads them, a dead lease file is dropped when gc really removes (never in a dry run)")
fn ! liveLeaseNames! dir: String -> (List String)
  (map leaseTargetOf (filter (fn [(n String)] -> Bool (ncli/alive? (leasePidOf n))) (resultOr (dirList (str dir "/leases")) (list))))

fn ! dropDeadLeases! dir: String -> Int64
  (listLength (filter (fn [(n String)] -> Bool (and (not (ncli/alive? (leasePidOf n))) (ok? (pathRemove (str dir "/leases/" n))))) (resultOr (dirList (str dir "/leases")) (list))))

; (:m :ref STORE-GC-ALL :do "a builder in flight that holds no lease yet (a live tmp.PID of another pid beside no lease of that pid) may hold any entry, so the whole store is pinned while it runs")
fn ! unleasedBuilder? dir: String names: (List String) -> Bool
  (let [(holders (map leasePidOf (resultOr (dirList (str dir "/leases")) (list))))]
    (listAny? (fn [(n String)] -> Bool (let [(pid (tmpPid n))] (and (> pid 1) (and (ncli/alive? pid) (and (!= pid (procSelf)) (not (listContains? holders pid))))))) names))

fn ! leasedEntries! dir: String -> (List (Pair ncli/StoreEntry Bool))
  (let [(names (resultOr (dirList dir) (list)))
        (leased (liveLeaseNames! dir))
        (heads (filter headFile? names))
        (liveHeads (filter (fn [(h String)] -> Bool (some? (ncli/headRoot! h))) heads))
        (named (map (fn [(h String)] -> String (sys/baseName (stringTrim (resultOr (fileReadString (str dir "/" h)) "")))) liveHeads))
        (deadHeads (filter (fn [(h String)] -> Bool (not (listContains? liveHeads h))) heads))
        (stored (map (fn [(n String)] -> ncli/StoreEntry (ncli/storeEntry! (list (str dir "/" n)) false)) (filter storeName? names)))
        (keepNames (listAppend leased (listAppend named (newestNames stored (list "cli-" "asl1-" "seed-" "rt-") 4))))
        (pinned (if (unleasedBuilder? dir names) (pinAll stored) (pinNames stored keepNames)))
        (deadTmp (filter tmpDead? names))]
    (listAppend (plain pinned)
      (listAppend (dead (map (fn [(h String)] -> ncli/StoreEntry (ncli/storeEntry! (list (str dir "/" h)) false)) deadHeads))
                  (dead (map (fn [(n String)] -> ncli/StoreEntry (ncli/storeEntry! (list (str dir "/" n)) false)) deadTmp)))))

fn keyName? n: String -> Bool
  (and (not (stringContains? n ".")) (or (= (stringLength n) 64) (and (= (stringLength n) 72) (stringEndsWith? n "-tracing"))))

fn ! buildLockLive? path: String -> Bool
  (match (fileReadString (str path "/build.lock"))
    ((err _) false)
    ((ok text) (ncli/alive? (optionOr (stringToInt64 (stringTrim (optionOr (listHead (stringLines text)) ""))) 0))))

; (:m :ref STORE-GC-ALL :do "the asl1 compiler store: KEY dirs and KEY-tracing dirs; head-HASH holds a KEY and pins KEY and KEY-tracing, a head whose KEY dir is gone is dangling and goes, a live KEY/build.lock pins, the newest 2 stay")
fn ! keyedEntries! dir: String -> (List (Pair ncli/StoreEntry Bool))
  (let [(names (resultOr (dirList dir) (list)))
        (heads (filter (fn [(n String)] -> Bool (stringStartsWith? n "head-")) names))
        (headKeys (map (fn [(h String)] -> String (stringTrim (resultOr (fileReadString (str dir "/" h)) ""))) heads))
        (pinKeys (fold (fn [(acc (List String)) (k String)] -> (List String) (cons k (cons (str k "-tracing") acc))) (list) headKeys))
        (dangling (filter (fn [(h String)] -> Bool (not (sys/isDir? (str dir "/" (stringTrim (resultOr (fileReadString (str dir "/" h)) "")))))) heads))
        (stored (map (fn [(n String)] -> ncli/StoreEntry (ncli/storeEntry! (list (str dir "/" n)) false)) (filter (fn [(n String)] -> Bool (and (keyName? n) (sys/isDir? (str dir "/" n)))) names)))
        (keepNames (listAppend pinKeys (newestNames stored (list "") 2)))
        (named (pinNames stored keepNames))
        (pinned (map (fn [(e ncli/StoreEntry)] -> ncli/StoreEntry (if (buildLockLive? (optionOr (listHead e.paths) "")) (with e :pinned true) e)) named))]
    (listAppend (plain pinned)
      (dead (map (fn [(h String)] -> ncli/StoreEntry (ncli/storeEntry! (list (str dir "/" h)) false)) dangling))))

; (:m :ref STORE-GC-ALL :do "a flat store (hosts nativeBuild, rt, seed; asl1/seed) is a directory of independent entries with no lease: the newest 2 stay, the rest are bounded by cap and age, and a tmp dir of a dead pid goes")
fn ! flatEntries! dir: String -> (List (Pair ncli/StoreEntry Bool))
  (let [(names (resultOr (dirList dir) (list)))
        (stored (map (fn [(n String)] -> ncli/StoreEntry (ncli/storeEntry! (list (str dir "/" n)) false))
                     (filter (fn [(n String)] -> Bool (and (not (stringStartsWith? n ".")) (and (not (stringStartsWith? n "tmp.")) (not (stringEmpty? n))))) names)))
        (pinned (pinNames stored (newestNames stored (list "") 2)))]
    (listAppend (plain pinned)
      (dead (map (fn [(n String)] -> ncli/StoreEntry (ncli/storeEntry! (list (str dir "/" n)) false)) (filter tmpDead? names)))))

fn hostParts -> (List String)
  (list "nativeBuild" "rt" "seed")

; (:m :ref STORE-GC-ALL :do "the host store: its parts are flat; a poisoned-DATE dir at the top is quarantine garbage; a live build.lockd (a cold-start build in flight) pins the whole store")
fn pinOne e: ncli/StoreEntry -> ncli/StoreEntry
  (with e :pinned true)

fn pinPair t: (Pair ncli/StoreEntry Bool) -> (Pair ncli/StoreEntry Bool)
  (pair (pinOne (pairFirst t)) (pairSecond t))

fn ! hostsEntries! dir: String -> (List (Pair ncli/StoreEntry Bool))
  (let [(parts (fold (fn [(acc (List (Pair ncli/StoreEntry Bool))) (p String)] -> (List (Pair ncli/StoreEntry Bool)) (listAppend acc (flatEntries! (str dir "/" p)))) (list) (hostParts)))
        (poisoned (filter (fn [(n String)] -> Bool (stringContains? n ".poisoned-")) (resultOr (dirList dir) (list))))
        (all (listAppend parts (dead (map (fn [(n String)] -> ncli/StoreEntry (ncli/storeEntry! (list (str dir "/" n)) false)) poisoned))))]
    (if (listAny? (fn [(n String)] -> Bool (stringStartsWith? n "build.lockd")) (resultOr (dirList dir) (list)))
      (map pinPair all)
      all))

fn objKeyOf n: String -> String
  (cond
    ((stringEndsWith? n ".meta") (optionOr (stringSlice n 0 (- (stringLength n) 5)) ""))
    ((stringEndsWith? n ".o") (optionOr (stringSlice n 0 (- (stringLength n) 2)) ""))
    (else ""))

; (:m :ref STORE-GC-ALL :do "the object store nativeCli/obj: KEY.o with KEY.meta is one entry, last use the newer of the two; a KEY.o.tmp.PID of a dead pid goes; while another build holds a lease or a live tmp dir of the parent store nothing but dead tmp files may go, as sweepObjects! rules")
fn ! objectEntries! dir: String -> (List (Pair ncli/StoreEntry Bool))
  (let [(names (resultOr (dirList dir) (list)))
        (parent (sys/parentOf dir))
        (parentNames (resultOr (dirList parent) (list)))
        (busy (or (listAny? (fn [(n String)] -> Bool (let [(pid (leasePidOf n))] (and (!= pid (procSelf)) (ncli/alive? pid)))) (resultOr (dirList (str parent "/leases")) (list)))
                  (listAny? (fn [(n String)] -> Bool (let [(pid (tmpPid n))] (and (> pid 1) (and (!= pid (procSelf)) (ncli/alive? pid))))) parentNames)))
        (keys (map objKeyOf (filter (fn [(n String)] -> Bool (or (stringEndsWith? n ".meta") (and (stringEndsWith? n ".o") (not (fileExists? (str dir "/" (objKeyOf n) ".meta")))))) names)))
        (entries (map (fn [(k String)] -> ncli/StoreEntry (ncli/storeEntry! (filter (fn [(p String)] -> Bool (fileExists? p)) (list (str dir "/" k ".o") (str dir "/" k ".meta"))) busy)) keys))
        (deadTmp (filter (fn [(n String)] -> Bool (and (stringContains? n ".tmp.") (not (ncli/alive? (optionOr (stringToInt64 (optionOr (listLast (stringSplit n ".tmp.")) "")) 0))))) names))]
    (listAppend (plain entries)
      (dead (map (fn [(n String)] -> ncli/StoreEntry (ncli/storeEntry! (list (str dir "/" n)) false)) deadTmp))))

fn ! storeEntries! layout: String dir: String -> (List (Pair ncli/StoreEntry Bool))
  (cond
    ((= layout "leased") (leasedEntries! dir))
    ((= layout "keyed") (keyedEntries! dir))
    ((= layout "flat") (flatEntries! dir))
    ((= layout "hosts") (hostsEntries! dir))
    ((= layout "objects") (objectEntries! dir))
    (else (map (fn [(e ncli/StoreEntry)] -> (Pair ncli/StoreEntry Bool) (pair e (deadEntry? dir e))) (gcEntries! dir))))

; (:m :ref DS-NATIVECACHEGC :do "the plan is pure over stamped entries: protected = leased or changed within minAgeNs (the store's :storeMinAge); dead-origin and older-than entries drop first, then the oldest of the rest until the kept bytes fit the cap")
fn planGc tagged: (List (Pair ncli/StoreEntry Bool)) now: Int64 capBytes: Int64 olderNs: Int64 minAgeNs: Int64 -> GcPlan
  (let [(entries (map pairFirst tagged))
        (protected? (fn [(e ncli/StoreEntry)] -> Bool (or e.pinned (< (- now e.stamp) minAgeNs))))
        (split (fold (fn [(acc (Pair (List ncli/StoreEntry) (List ncli/StoreEntry))) (t (Pair ncli/StoreEntry Bool))] -> (Pair (List ncli/StoreEntry) (List ncli/StoreEntry))
                       (let [(e (pairFirst t))]
                         (if (and (not (protected? e)) (or (pairSecond t) (> (- now e.stamp) olderNs)))
                           (pair (cons e (pairFirst acc)) (pairSecond acc))
                           (pair (pairFirst acc) (cons e (pairSecond acc))))))
                     (pair (list) (list)) tagged))
        (rest (listSortBy (fn [(e ncli/StoreEntry)] -> Int64 e.stamp) (pairSecond split)))
        (capped (fold (fn [(acc (Pair (Pair (List ncli/StoreEntry) (List ncli/StoreEntry)) Int64)) (e ncli/StoreEntry)] -> (Pair (Pair (List ncli/StoreEntry) (List ncli/StoreEntry)) Int64)
                        (let [(lists (pairFirst acc)) (total (pairSecond acc))]
                          (if (and (> total capBytes) (not (protected? e)))
                            (pair (pair (cons e (pairFirst lists)) (pairSecond lists)) (- total e.bytes))
                            (pair (pair (pairFirst lists) (cons e (pairSecond lists))) total))))
                      (pair (pair (pairFirst split) (list)) (ncli/storeBytes (pairSecond split))) rest))]
    (GcPlan :drop (pairFirst (pairFirst capped)) :keep (pairSecond (pairFirst capped))
            :deadOrigin (listLength (filter (fn [(t (Pair ncli/StoreEntry Bool))] -> Bool (and (pairSecond t) (not (protected? (pairFirst t))))) tagged))
            :pinned (listLength (filter protected? entries))))

; (:m :ref DS-NATIVECACHEGC :do "each planned entry is re-stamped right before removal, as sweepEntries! does: one changed within minAgeNs since the plan (a stager or a build reusing it) stays; pinnedNow! asks the store's lease or build lock again, so a lease taken after the scan keeps the entry")
fn ! applyGcWith! plan: GcPlan minAgeNs: Int64 pinnedNow!: (fn [ncli/StoreEntry] -> Bool) -> (Pair Int64 Int64)
  (fold (fn [(acc (Pair Int64 Int64)) (e ncli/StoreEntry)] -> (Pair Int64 Int64)
          (if (and (> (- (nowNs) (ncli/storeEntry! e.paths false).stamp) minAgeNs) (and (not (pinnedNow! e)) (ncli/dropEntry! e))) (pair (+ (pairFirst acc) 1) (+ (pairSecond acc) e.bytes)) acc))
        (pair 0 0) plan.drop)

fn ! applyGc! plan: GcPlan minAgeNs: Int64 -> (Pair Int64 Int64)
  (applyGcWith! plan minAgeNs (fn [(e ncli/StoreEntry)] -> Bool false))

fn receipt a: GcArgs plan: GcPlan removed: Int64 freed: Int64 -> String
  (let [(kept (ncli/storeBytes plan.keep))]
    (str "(:cacheGc :dir \"" a.dir "\" :dryRun " (if a.dryRun "true" "false")
         " :entries " (stringFromInt64 (+ (listLength plan.drop) (listLength plan.keep)))
         " :removed " (stringFromInt64 removed) " :freedBytes " (stringFromInt64 freed)
         " :keptBytes " (stringFromInt64 kept) " :capBytes " (stringFromInt64 a.capBytes)
         " :deadOrigin " (stringFromInt64 plan.deadOrigin) " :protected " (stringFromInt64 plan.pinned)
         (if (> kept a.capBytes) " :note \"over cap: the rest is leased or changed within :storeMinAge\"" "") ")"))


fn ! stillPinned! layout: String dir: String e: ncli/StoreEntry -> Bool
  (cond
    ((= layout "leased") (listContains? (liveLeaseNames! dir) (plainName (entryName e))))
    ((= layout "keyed") (buildLockLive? (optionOr (listHead e.paths) "")))
    (else false))

; (:m :ref STORE-GC-ALL :do "one row of the saved table per entry: store, name, bytes, share of the store in tenths of a percent, age in hours, and what gc did: drop, pinned (leased, a live head target, newest, a live lock), young (inside :storeMinAge) or keep")
fn rowLine store: String name: String bytes: Int64 pct: Int64 ageH: Int64 action: String -> String
  (str "(:row :store " store " :name " name " :bytes " (stringFromInt64 bytes) " :pct " (stringFromInt64 pct) " :ageH " (stringFromInt64 ageH) " :action " action ")")

fn pctOf bytes: Int64 total: Int64 -> Int64
  (/ (* bytes 1000) (max 1 total))

fn rowsOf store: String plan: GcPlan now: Int64 minAgeNs: Int64 -> (List String)
  (let [(total (+ (ncli/storeBytes plan.drop) (ncli/storeBytes plan.keep)))
        (row (fn [(e ncli/StoreEntry) (action String)] -> String (rowLine store (entryName e) e.bytes (pctOf e.bytes total) (/ (- now e.stamp) 3600000000000) action)))]
    (listAppend (map (fn [(e ncli/StoreEntry)] -> String (row e "drop")) plan.drop)
                (map (fn [(e ncli/StoreEntry)] -> String (row e (cond (e.pinned "pinned") ((< (- now e.stamp) minAgeNs) "young") (else "keep")))) plan.keep)))

fn ! gcStore! a: GcArgs s: Store minAge: Int64 -> StoreRun
  (let [(sa (with (with a :dir s.dir) :capBytes s.cap))
        (lock (str s.dir "/sweep.lock"))]
    (cond
      ((not (sys/isDir? s.dir)) (StoreRun :code 0 :receipt (str "(:cacheGc :dir \"" s.dir "\" :entries 0 :removed 0 :freedBytes 0 :note \"no cache here\")") :rows (list)))
      ((and (not a.dryRun) (not (nt/takeLock! lock 1))) (StoreRun :code 1 :receipt (str "(:cacheGc :dir \"" s.dir "\" :status :busy :message \"another sweep holds sweep.lock\")") :rows (list)))
      (else
        (let [(floor (if (= s.layout "leased") (max minAge (ncli/sharedFloorNs)) minAge))
              (tagged (storeEntries! s.layout s.dir))
              (now (nowNs))
              (plan (planGc tagged now s.cap a.olderNs floor))
              (done (if a.dryRun (pair (listLength plan.drop) (ncli/storeBytes plan.drop)) (applyGcWith! plan floor (fn [(e ncli/StoreEntry)] -> Bool (stillPinned! s.layout s.dir e)))))
              (_ (if (and (not a.dryRun) (= s.layout "leased")) (dropDeadLeases! s.dir) 0))
              (_ (if a.dryRun (ok ()) (pathRemove lock)))]
          (StoreRun :code 0 :receipt (receipt sa plan (pairFirst done) (pairSecond done)) :rows (rowsOf s.name plan now floor))))))

fn ! configuredKey! root: String key: String -> (Option String)
  (match (nb/nativeKey (ncli/nearestConfigText! root) key)
    ((some v) (some v))
    ((none) (let [(home (optionOr (envGet "HOME") ""))]
              (if (stringEmpty? home) (none) (nb/nativeKey (resultOr (fileReadString (str home "/.asl/config.asn")) "") key)))))

fn capFor! root: String key: String fallback: Int64 -> Int64
  (match (configuredKey! root key)
    ((some w) (optionOr (nb/capValue w) fallback))
    ((none) fallback))

; (:m :ref STORE-GC-ALL :do "the shared stores under ~/.asl/run, each with its layout and byte cap: :native :cacheCapNativeCli (3G), :cacheCapHosts (2G), :cacheCapAsl1 (1G, each part of asl1 alone), nativeCli/obj and nativeTest take :native :storeCap (2G); --cap overrides all")
fn ! storesUnder! run: String root: String capGiven: Bool capBytes: Int64 -> (List Store)
  (let [(cli (if capGiven capBytes (capFor! root ":cacheCapNativeCli" 3221225472)))
        (hosts (if capGiven capBytes (capFor! root ":cacheCapHosts" 2147483648)))
        (a1 (if capGiven capBytes (capFor! root ":cacheCapAsl1" 1073741824)))
        (base (if capGiven capBytes (nb/storeCapFor! root)))]
    (list (Store :name "nativeCli" :dir (str run "/nativeCli") :layout "leased" :cap cli)
          (Store :name "nativeCliObj" :dir (str run "/nativeCli/obj") :layout "objects" :cap base)
          (Store :name "hosts" :dir (str run "/hosts") :layout "hosts" :cap hosts)
          (Store :name "asl1" :dir (str run "/asl1") :layout "keyed" :cap a1)
          (Store :name "asl1Seed" :dir (str run "/asl1/seed") :layout "flat" :cap a1)
          (Store :name "asl1Rt" :dir (str run "/asl1/rt") :layout "leased" :cap a1)
          (Store :name "nativeTest" :dir (str run "/nativeTest") :layout "nativeTest" :cap base)))

fn fieldOf line: String key: String -> String
  (match (listIndexOf (stringSplit line " ") key)
    ((some i) (stringTrim (stringReplace (optionOr (listGet (stringSplit line " ") (+ i 1)) "") "\"" "")))
    ((none) ""))

fn fieldInt line: String key: String -> Int64
  (optionOr (stringToInt64 (fieldOf line key)) 0)

; (:m :ref STORE-GC-ALL :do "listing rule: the table is saved whole to a file sorted by bytes; one page of --top rows (default 20) shows rows at or above --min-pct, and the footer states shown, total, page, pages, hidden, the hidden share of the bytes and the command that pages the saved file without a rerun")
fn pageText lines: (List String) file: String top: Int64 page: Int64 minPct: Int64 -> String
  (let [(rows (filter (fn [(l String)] -> Bool (>= (fieldInt l ":pct") (* minPct 10))) lines))
        (pages (max 1 (/ (+ (listLength rows) (- top 1)) top)))
        (slice (listTake (listDrop rows (* (- page 1) top)) top))
        (allBytes (listSum (map (fn [(l String)] -> Int64 (fieldInt l ":bytes")) lines)))
        (shownBytes (listSum (map (fn [(l String)] -> Int64 (fieldInt l ":bytes")) slice)))
        (next (if (< page pages) (str " :next \"asl cache gc --view " file " --page " (stringFromInt64 (+ page 1)) " --top " (stringFromInt64 top) " --min-pct " (stringFromInt64 minPct) "\"") ""))]
    (str (stringJoin slice "\n") (if (listEmpty? slice) "" "\n")
         "(:page :shown " (stringFromInt64 (listLength slice)) " :total " (stringFromInt64 (listLength lines)) " :page " (stringFromInt64 page) " :pages " (stringFromInt64 pages)
         " :hidden " (stringFromInt64 (- (listLength lines) (listLength slice))) " :hiddenPct " (stringFromInt64 (pctOf (- allBytes shownBytes) allBytes))
         " :file \"" file "\"" next ")"))

fn ! readRows! file: String -> (Result (List String) String)
  (match (fileReadString file)
    ((err e) (err (str "cannot read " file ": " e)))
    ((ok text) (ok (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:row ")) (stringLines text)))))

fn ! parentDirs! path: String -> Bool
  (let [(parent (sys/parentOf path))]
    (if (or (stringEmpty? parent) (sys/isDir? parent)) true
      (do (parentDirs! parent) (ok? (dirCreate parent)))))

fn ! saveRows! file: String lines: (List String) -> Bool
  (do (parentDirs! file) (ok? (fileWrite file (str (stringJoin lines "\n") "\n"))))

fn usageLine -> String
  "(:cache :status :failed :error ERR_USAGE :message \"asl cache gc [--dir D [--layout nativeTest|leased|keyed|flat|hosts|objects] | --release V | --all [--store NAME] [--run DIR]] [--cap SIZE] [--older-than AGE] [--dry-run] [--top N] [--page K] [--min-pct P] [--out FILE] | --view FILE [--page K] [--top N] [--min-pct P]\")"

; (:m :ref DS-NATIVECACHEGC :do "one gc at a time per store and never beside nativeTest's own sweep: both take DIR/sweep.lock; a held lock is a :busy receipt and exit 1; a dry run takes no lock and writes nothing but the report file")
fn ! cacheCmd! ctx: sys/Context args: (List String) -> Int64
  (if (!= (optionOr (listHead args) "") "gc")
    (do (sys/say! (usageLine)) 2)
    (let [(a (parseArgs ctx.root (listDrop args 1) (nb/storeCapFor! ctx.root)))]
      (cond
        ((not (stringEmpty? a.error)) (do (sys/say! (str "(:cache :status :failed :error ERR_USAGE :message \"" a.error "\")")) 2))
        ((not (stringEmpty? a.view))
          (match (readRows! a.view)
            ((err e) (do (sys/say! (str "(:cache :status :failed :error ERR_VIEW :message \"" e "\")")) 1))
            ((ok lines) (do (sys/say! (pageText lines a.view a.top a.page a.minPct)) 0))))
        (else
          (let [(minAge (nb/storeMinAgeNs! ctx.root))
                (stores (if a.everyStore
                          (filter (fn [(s Store)] -> Bool (or (stringEmpty? a.store) (= s.name a.store))) (storesUnder! a.run ctx.root a.capGiven a.capBytes))
                          (list (Store :name (sys/baseName a.dir) :dir a.dir :layout a.layout :cap a.capBytes))))
                (runs (map (fn [(s Store)] -> StoreRun (gcStore! a s minAge)) stores))
                (lines (listSortBy (fn [(l String)] -> Int64 (- 0 (fieldInt l ":bytes"))) (fold (fn [(acc (List String)) (r StoreRun)] -> (List String) (listAppend acc r.rows)) (list) runs)))
                (saved (saveRows! a.out lines))
                (code (fold (fn [(acc Int64) (r StoreRun)] -> Int64 (max acc r.code)) 0 runs))]
            (do (map (fn [(r StoreRun)] -> Bool (sys/say! r.receipt)) runs)
                (if (and a.everyStore (listEmpty? stores)) (sys/say! (str "(:cache :status :failed :error ERR_USAGE :message \"no store named " a.store "\")")) true)
                (if saved (sys/say! (pageText lines a.out a.top a.page a.minPct)) (sys/say! (str "(:cache :status :failed :error ERR_REPORT :message \"cannot write " a.out "\")")))
                (if (and a.everyStore (listEmpty? stores)) 2 (if saved code 1))))))))
