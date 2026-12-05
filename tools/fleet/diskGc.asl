(module asl-tools/fleet/diskGc
  :x [GcReceipt Cand gcStore! gcReceiptLine configWord configuredWord! depthEntries! nameOk? tombstoneOf evictOne! main]
  :i [(asl/packages/asl-cli/src/system :a sys) (asl-cli/nativeCli :a ncli) (asl/packages/asl-cli/src/nativeBuild :a nb)])

; (:m :ref NATIVETEST-CACHE-GC-NODE2 :do "node2 ran at 87-96 percent disk because the content-keyed test binaries (30-46 MB each) grew 7 GB an hour and the stopgap shell prune ranked entries by one directory's mtime; this keeps one store under a byte budget by evicting the entry whose newest mtime anywhere inside it is oldest, never one touched within the pin window (a cache hit leases its entry, nativeTest leaseHit!), and prints one receipt row")
(schema GcReceipt
  (:f store String)
  (:f budgetBytes Int64)
  (:f usedBytes Int64)
  (:f freedBytes Int64)
  (:f evicted Int64)
  (:f kept Int64)
  (:f failed Int64)
  (:f dryRun Bool))

(schema Cand (:f path String) (:f stamp Int64) (:f bytes Int64))

fn hex64? n: String -> Bool
  (and (= (stringLength n) 64)
       (stringEmpty? (fold (fn [(acc String) (c String)] -> String (stringReplace acc c ""))
                           n (list "0" "1" "2" "3" "4" "5" "6" "7" "8" "9" "a" "b" "c" "d" "e" "f"))))

; (:m :ref NATIVETEST-CACHE-GC-NODE2 :do "a store holds more than entries (leonServeWarm/store, ephemeral/run.PID.NS, holds/, sweeps.asn), so an entry is named by rule: hex64 is a 64-hex name at every level (nativeTest fp/KEY), cli is cli-<64 hex> (nativeCli); anything else is never listed, descended or removed")
fn nameOk? rule: String n: String -> Bool
  (cond
    ((= rule "hex64") (hex64? n))
    ((= rule "cli") (and (stringStartsWith? n "cli-") (hex64? (optionOr (stringSlice n 4 (stringLength n)) ""))))
    (else false))

fn ! depthEntries! root: String rule: String depth: Int64 -> (List String)
  (if (<= depth 0)
    (list root)
    (fold (fn [(acc (List String)) (n String)] -> (List String)
            (if (nameOk? rule n)
              (listAppend acc (filter (fn [(p String)] -> Bool (sys/isDir? p)) (depthEntries! (str root "/" n) rule (- depth 1))))
              acc))
          (list) (resultOr (dirList root) (list))))

fn ! candOf! path: String -> Cand
  (let [(e (ncli/storeEntry! (list path) false))]
    (Cand :path path :stamp e.stamp :bytes e.bytes))

fn tombstoneOf path: String pid: Int64 -> String
  (str path ".gc." (stringFromInt64 pid))

; (:m :ref NATIVETEST-CACHE-GC-NODE2 :do "eviction is rename, recheck, remove: the entry is renamed to a tombstone beside it (atomic, so a hit that looks it up from then on misses and rebuilds), its tree stamp is read again, and one touched within the pin window is renamed back and kept; only a stale tombstone is removed. An emptied key-level parent goes with its last entry, never the store root; a failure is counted and printed")
fn ! evictOne! root: String c: Cand pinNs: Int64 dry: Bool -> Int64
  (if dry
    (if (< (- (nowNs) (ncli/treeStamp! c.path)) pinNs) 0 1)
    (let [(tomb (tombstoneOf c.path (procSelf)))]
      (match (pathRename c.path tomb)
        ((err e) (do (eprintln (str "diskGc: cannot rename " c.path ": " e)) -1))
        ((ok _) (if (< (- (nowNs) (ncli/treeStamp! tomb)) pinNs)
                  (match (pathRename tomb c.path)
                    ((ok _) 0)
                    ((err e) (do (eprintln (str "diskGc: cannot restore " c.path ": " e)) -1)))
                  (match (pathRemove tomb)
                    ((ok _) (do (dropEmptyParent! root c.path) 1))
                    ((err e) (do (eprintln (str "diskGc: cannot remove " tomb ": " e)) -1))))))))

fn ! dropEmptyParent! root: String path: String -> Bool
  (let [(parts (stringSplit path "/"))
        (parent (stringJoin (listTake parts (- (listLength parts) 1)) "/"))]
    (if (and (and (not (stringEmpty? parent)) (!= parent root))
             (and (stringStartsWith? parent (str root "/"))
                  (match (dirList parent) ((ok ns) (listEmpty? ns)) ((err _) false))))
      (ok? (pathRemove parent))
      false))

fn ! gcStore! root: String entry: String depth: Int64 budgetBytes: Int64 pinNs: Int64 dry: Bool -> (Result GcReceipt String)
  (cond
    ((or (stringEmpty? root) (= root "/")) (err "diskGc: refusing an empty or root store"))
    ((not (sys/isDir? root)) (err (str "diskGc: store is not a directory: " root)))
    ((< budgetBytes 0) (err "diskGc: budget must not be negative"))
    ((< depth 1) (err "diskGc: depth must be at least 1"))
    ((not (or (= entry "hex64") (= entry "cli"))) (err "diskGc: entry rule must be hex64 or cli"))
    (else
      (let [(cands (listSortBy (fn [(c Cand)] -> Int64 c.stamp) (map candOf! (depthEntries! root entry depth))))
            (total (fold (fn [(a Int64) (c Cand)] -> Int64 (+ a c.bytes)) 0 cands))
            (now (nowNs))
            (st (fold (fn [(s (List Int64)) (c Cand)] -> (List Int64)
                        (let [(used (optionOr (listGet s 0) 0))]
                          (if (and (> used budgetBytes) (> (- now c.stamp) pinNs))
                            (let [(r (evictOne! root c pinNs dry))]
                              (if (= r 1)
                                (list (- used c.bytes) (+ (optionOr (listGet s 1) 0) c.bytes) (+ (optionOr (listGet s 2) 0) 1) (optionOr (listGet s 3) 0) (optionOr (listGet s 4) 0))
                                (if (< r 0)
                                  (list used (optionOr (listGet s 1) 0) (optionOr (listGet s 2) 0) (+ (optionOr (listGet s 3) 0) 1) (optionOr (listGet s 4) 0))
                                  s)))
                            s)))
                      (list total 0 0 0 0) cands))
            (evicted (optionOr (listGet st 2) 0))]
        (ok (GcReceipt :store root :budgetBytes budgetBytes :usedBytes (optionOr (listGet st 0) 0)
                       :freedBytes (optionOr (listGet st 1) 0) :evicted evicted
                       :kept (- (listLength cands) evicted) :failed (optionOr (listGet st 3) 0) :dryRun dry)))))

fn gcReceiptLine r: GcReceipt -> String
  (str "(:diskGc :store \"" r.store "\" :freedBytes " (stringFromInt64 r.freedBytes) " :evicted " (stringFromInt64 r.evicted)
       " :kept " (stringFromInt64 r.kept) " :usedBytes " (stringFromInt64 r.usedBytes) " :budgetBytes " (stringFromInt64 r.budgetBytes)
       " :failed " (stringFromInt64 r.failed) " :dryRun " (if r.dryRun "true" "false") ")")

fn configWord text: String key: String -> (Option String)
  (let [(flat (stringReplace (stringReplace text "\n" " ") "\t" " "))
        (at (match (stringIndexOf flat (str " " key " ")) ((some i) (some (+ i 1))) ((none) (match (stringIndexOf flat (str "(" key " ")) ((some i) (some (+ i 1))) ((none) (none))))))]
    (match at
      ((none) (none))
      ((some i) (let [(rest (stringTrim (optionOr (stringSlice flat (+ i (stringLength key)) (stringLength flat)) "")))
                      (tok (stringReplace (optionOr (listHead (stringSplit (stringReplace rest ")" " ") " ")) "") "\"" ""))]
                  (if (stringEmpty? tok) (none) (some tok))))))

; (:m :ref NATIVETEST-CACHE-GC-NODE2 :do "a key is read from the nearest .asl.config.asn above the working directory, then the home config; no environment variable carries a setting")
fn ! configuredWord! key: String -> (Option String)
  (let [(near (ncli/nearestConfigText! (resultOr (realPath ".") ".")))
        (home (match (getHomeDir) ((ok h) (resultOr (fileReadString (str h "/.asl/config.asn")) "")) ((err _) "")))]
    (match (configWord near key)
      ((some w) (some w))
      ((none) (configWord home key))))

fn optArg args: (List String) key: String -> (Option String)
  (match (listIndexOf args key) ((some i) (listGet args (+ i 1)) ) ((none) (none)))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(root (optionOr (listHead args) ""))
        (entry (optionOr (optArg args "--entry") ""))
        (depth (optionOr (stringToInt64 (optionOr (optArg args "--depth") (if (= entry "cli") "1" "2"))) 0))
        (budgetKey (optionOr (optArg args "--budget-key") ":diskGcBudget"))
        (budgetWord (match (optArg args "--budget") ((some w) (some w)) ((none) (configuredWord! budgetKey))))
        (pinWord (match (optArg args "--pin-min") ((some w) (some w)) ((none) (configuredWord! ":diskGcPinMin"))))
        (budget (match budgetWord ((some w) (nb/capValue w)) ((none) (none))))
        (pin (match pinWord ((some w) (nb/ageValue w)) ((none) (some 3600000000000))))
        (dry (listAny? (fn [(a String)] -> Bool (= a "--dry-run")) args))]
    (match budget
      ((none) (do (eprintln (str "usage: asl run asl/tools/fleet/diskGc.asl STORE --entry hex64|cli (required) [--depth N] [--budget 8G | row " budgetKey " in the config] [--pin-min M] [--dry-run]; no usable budget")) (ok 2)))
      ((some b) (match pin
                  ((none) (do (eprintln "diskGc: unusable pin window") (ok 2)))
                  ((some p) (match (gcStore! root entry depth b p dry)
                              ((err e) (do (eprintln e) (ok 2)))
                              ((ok r) (do (println (gcReceiptLine r)) (ok (if (> r.failed 0) 1 0))))))))))
