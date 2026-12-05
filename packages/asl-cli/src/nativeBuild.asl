(module asl-cli/nativeBuild
  :x [Build underBuildCapIn! stampFile shaOf shaPlain memoSha! memoShaIn! statFacts! asl1StampDir! setup! toolchainRootPaths variantKey! main suiteWorkersFor! suiteWorkersValue defaultSuiteWorkers storeCapFor! bucketsFor! bucketsValue defaultBuckets storeHardCapFor! storeHardMinAgeNs! defaultStoreHardCap claimWaitFor! lockGraceFor! buildPoolFor! underBuildCap! buildTokensValue defaultBuildTokens claimWaitValue defaultClaimWaitS capValue defaultStoreCap sweepOn? storeMinAgeNs! ageValue link! linkParts! inlineFor partsWith minPartBytes partsForSize linkPartsFor! linkLevelFor! levelFlag partsValue nativeKey compile! stage! stageKey! lookup! partsOf sanitizeFlags linkSanitized! asanRuntime! notraceRuntime! countedRuntime! transientFailure? envFailure? claimSlot! dropSlots! replayText ObjLink Keyed linkCached! cacheParts batchNames objKey objCompileArgv objDirOf objStoreFor! sweepObjects! sweepObjectsAs! receiptLine upstreamOf upstreamFile adopt! mainRootOfGit seedRcUpstream!]
  :i [(asl/packages/asl-cli/src/system :a sys) (asl/packages/asl-cli/src/nativeCli :a nc) (asl/packages/asl-cli/src/nativeRefresh :a nr) (asl/prelude/native/sha256 :a sh) (asl/packages/asl-cli/src/objStore :a os) (asl/packages/asl-proc/src/jobPool :a run) (asl/packages/asl-cli/src/irSplit :a ir) (asl-parser/ast :a a) (asl-parser/reader :a rd) (asl-checker/resolve :a r) (asl-tools/fleet/jobserver :a js) (asl-tools/fleet/buildCap :a bcap) (asl-tools/fleet/run :a fr)])

(schema Build
  (:f root String)
  (:f cache String)
  (:f tmp String)
  (:f lib String)
  (:f base String)
  (:f clangVersion String)
  (:f owner String)
  (:f deadlineNs Int64)
  (:f maxDesc Int64)
  (:f links (List String) :default (list))
  (:f objs String :default "")
  (:f buckets Int64 :default 128)
  (:f upstream String :default "")
  (:f take (List String) :default (list)))

fn seedField row: String key: String -> (Option String)
  (let [(parts (stringSplit row (str ":" key " ")))]
    (if (< (listLength parts) 2) (none)
      (let [(rest (optionOr (listGet parts 1) ""))]
        (if (stringStartsWith? rest "\"")
          (listHead (stringSplit (optionOr (stringSlice rest 1 (stringLength rest)) "") "\""))
          (listHead (stringSplit (stringReplace rest ")" " ") " "))))))

fn stripVersion s: String -> String
  (let [(n (stringLength s))]
    (if (and (> n 0) (stringContains? "0123456789." (optionOr (stringSlice s (- n 1) n) "x"))) (stripVersion (optionOr (stringSlice s 0 (- n 1)) "")) s))

; (:m :ref RV1 :do "a linux triple is keyed by its arch alone, as asl/seed names it (aarch64-linux-gnu and x86_64-pc-linux-gnu become aarch64-unknown-linux-gnu and x86_64-unknown-linux-gnu); others drop their OS version")
fn seedTriple triple: String -> String
  (let [(parts (stringSplit (stringTrim triple) "-"))
        (arch (optionOr (listHead parts) ""))]
    (if (listContains? parts "linux")
      (str (if (= arch "arm64") "aarch64" arch) "-unknown-linux-gnu")
      (stringJoin (listAppend (listTake parts (max 0 (- (listLength parts) 1))) (list (stripVersion (optionOr (listLast parts) "")))) "-")))

fn seedRow text: String key: String -> (Option String)
  (listHead (filter (fn [(l String)] -> Bool (and (stringStartsWith? l "(:seed ") (stringContains? l (str ":triple \"" key "\""))))
                    (map stringTrim (stringLines text))))

fn ! say! line: String -> Bool
  (do (eprintln line) true)

fn ! envInt! name: String fallback: Int64 -> Int64
  (optionOr (stringToInt64 (optionOr (envGet name) "")) fallback)

; (:m :ref CLI-CLANG-PROBE :do "the shared resolver: :native :clang row, CLANG, then clang and clang-19 .. clang-15 on PATH")
fn ! clang! -> String
  (nc/clangCommand!)

fn ! remainingS b: Build -> Int64
  (max 1 (/ (- b.deadlineNs (monotonicNs)) 1000000000))

fn ! ownerAlive? b: Build -> Bool
  (if (stringEmpty? b.owner) true
    (and (> (optionOr (stringToInt64 b.owner) 0) 1) (nc/alive? (optionOr (stringToInt64 b.owner) 0))))

; (:m :ref BUILD-DETACHED-ESCAPE :do "every child of a build carries the build owner pid in its limits, so the pool kills a running clang or asl1 emit as soon as the owner is gone instead of only refusing the next one")
fn ! ownedLimits b: Build -> run/Limits
  (run/Limits :timeoutMs (* (remainingS b) 1000) :maxDesc b.maxDesc :owner (optionOr (stringToInt64 b.owner) 0))

fn ! child! b: Build argv: (List String) -> run/Done
  (if (or (<= b.deadlineNs (monotonicNs)) (not (ownerAlive? b)))
    (run/Done :idx 0 :exit 1 :out "" :ms 0 :verdict (if (ownerAlive? b) "deadline" "owner-gone"))
    (run/runOneLimited (run/job argv b.root (run/childEnv (list (str "ASL_PRELUDE=" b.root "/asl/prelude/prelude.asl")))) (ownedLimits b)))

fn lastLines text: String -> String
  (let [(lines (stringLines (stringTrim text)))]
    (stringJoin (listDrop lines (max 0 (- (listLength lines) 20))) "\n"))

; (:m :ref NATIVECLI-STICKY-FAIL-20261018 :do "owner-gone/deadline (child!, compileParts!'s own ad hoc message) and timeout/runaway/spawnFailed (run/Done.verdict, via failure) are transient infrastructure causes, never a compiler diagnostic; only an 'exited N' message (failure's d.verdict = exit branch) reflects the compiler itself running and rejecting the input, which is the one case safe to cache and replay under the input digest. transientFailure? names every other message shape this module ever produces, by the fixed substrings failure/compileParts! always write for a non-exit verdict, so compile!'s .failed marker is written only for a deterministic failure")
; (:m :ref NATIVE-FAILMEMO-IO :do "a build environment failure is never a diagnostic of the sources: ERR_IO, a tmp file or dir that vanished (ld cannot open output, clang no such file), a full or read-only disk, permissions. 2026-11-28 node2: such texts were memoized under the asl1 key and replayed as ERR_NATIVE_STALE to every later build. A source diagnostic that merely mentions a missing file is retried too, which costs one build and never blocks")
fn envFailure? why: String -> Bool
  (let [(low (stringLower why))]
    (listAny? (fn [(p String)] -> Bool (stringContains? low p))
      (list "err_io" "open() failed" "errno=" "cannot open" "no such file or directory" "cannot write " "cannot create " "cannot read " "no space left" "permission denied" "read-only file system")))

fn transientFailure? why: String -> Bool
  (or (or (or (stringContains? why " was killed: ") (stringContains? why " did not run: "))
          (or (stringContains? why " exited -9: ") (stringContains? why " exited -15: ")))
      (envFailure? why))

fn failure what: String d: run/Done -> String
  (if (= d.verdict "exit")
    (str what " exited " (stringFromInt64 d.exit) ": " (lastLines d.out))
    (str what " was killed: " d.verdict))

fn passed? d: run/Done -> Bool
  (and (= d.verdict "exit") (= d.exit 0))

fn ! shaPlain path: String -> (Result String String)
  (match (fileReadBytes path)
    ((err e) (err (str "cannot read " path ": " e)))
    ((ok bytes) (ok (sh/bytesSha256 bytes))))

fn ! dropStampPart path: String -> Bool
  (if (not (fileExists? path)) true
    (match (pathRemove path) ((ok _) true) ((err e) (do (sys/sayErr! (str "digest stamp: cannot remove " path ": " e)) false))))

; (:m :ref WARMBUILD-DIGEST-STAMP-20261025 :do "sha256 in ASL costs about 380 instructions a byte, and a warm build hashed the 20 MB cached compiler plus 55 dependency files (8.7e9 of 28.1e9 instructions, 55% of sampled CPU). A digest is remembered beside the cache as 'dev ino ctime mtime size digest' under the sha256 of the real path and reused only while all five facts are unchanged (git-index style): touch -r, cp -p then mv, a retargeted symlink or an archive extraction keep mtime and size but change ino or ctime. The facts come from one batched stat(1) spawn (BSD -f or GNU -c form); FileStat has no ino/dev/ctime, and a field added to the compiler's own record cannot be used by asl-cli until the seed asl1 knows it. A failed spawn means no stamps, every file is hashed. Git's racy rule: a file with mtime or ctime within racyNs of now is never remembered. The stored digest must be 64 lowercase hex. Returns the digest and whether the stamp answered")
fn racyNs -> Int64
  2000000000

fn stampFile stampDir: String path: String -> String
  (str stampDir "/" (bytesSha256 (stringToBytes (resultOr (realPath path) path))))

fn hexChar? c: String -> Bool
  (some? (stringIndexOf "0123456789abcdef" c))

fn hex64? s: String -> Bool
  (and (= (stringLength s) 64) (= (listLength (filter hexChar? (stringChars s))) 64))

fn nsOfSeconds s: String -> Int64
  (optionOr (stringToInt64 (stringReplace s "." "")) 9000000000000000000)

fn racyFacts? facts: String window: Int64 -> Bool
  (let [(parts (stringSplit facts " "))
        (limit (- (nowNs) window))]
    (or (!= (listLength parts) 5)
      (or (>= (nsOfSeconds (optionOr (listGet parts 2) "")) limit)
          (>= (nsOfSeconds (optionOr (listGet parts 3) "")) limit))))

fn ! statLines! flags: (List String) paths: (List String) -> (Option (List String))
  (match (sys/capture! (listAppend (cons "stat" flags) (cons "--" paths)) (none))
    ((err _) (none))
    ((ok c) (let [(lines (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines c.stdout)))]
      (if (and (= c.exitCode 0) (= (listLength lines) (listLength paths))) (some lines) (none)))))

fn ! statFacts! paths: (List String) -> (List String)
  (if (listEmpty? paths) (list)
    (match (statLines! (list "-c" "%d %i %.9Z %.9Y %s") paths)
      ((some lines) lines)
      ((none) (match (statLines! (list "-f" "%d %i %Fc %Fm %z") paths)
        ((some lines) lines)
        ((none) (map (fn [(p String)] -> String "") paths))))))

fn ! sweepParts! stampDir: String -> Bool
  (let [(old (- (nowNs) 86400000000000))]
    (do (map (fn [(n String)] -> Bool
          (if (stringContains? n ".part.")
            (match (fileStat (str stampDir "/" n)) ((ok st) (if (< st.mtimeNs old) (ok? (pathRemove (str stampDir "/" n))) false)) ((err _) false))
            false))
        (resultOr (dirList stampDir) (list)))
        true))

fn ! recordStamp! stampDir: String path: String facts: String digest: String -> Bool
  (let [(file (stampFile stampDir path))
        (part (str file ".part." (stringFromInt64 (procSelf)) "x" (stringFromInt64 (nowNs))))]
    (match (dirCreate stampDir)
      ((err _) false)
      ((ok _) (do (sweepParts! stampDir) (match (fileWrite part (str facts " " digest "\n"))
        ((err _) (do (dropStampPart part) false))
        ((ok _) (match (pathRename part file)
          ((err _) (do (dropStampPart part) false))
          ((ok _) true))))))))

fn ! memoSha! stampDir: String path: String facts: String -> (Result (Pair String Bool) String)
  (memoShaIn! stampDir path facts (racyNs))

fn ! memoShaIn! stampDir: String path: String facts: String window: Int64 -> (Result (Pair String Bool) String)
  (let [(stored (sys/stripTrailingNewlines (resultOr (fileReadString (stampFile stampDir path)) "")))
        (want (str facts " "))
        (storedDigest (optionOr (stringSlice stored (stringLength want) (stringLength stored)) ""))]
    (if (and (not (stringEmpty? facts)) (and (stringStartsWith? stored want) (hex64? storedDigest)))
      (ok (pair storedDigest true))
      (match (shaPlain path)
        ((err e) (err e))
        ((ok digest)
          (do (if (and (not (stringEmpty? facts)) (not (racyFacts? facts window))) (recordStamp! stampDir path facts digest) false)
              (ok (pair digest false)))))))

; (:m :ref BUILD-DIGEST-MEMO :do "every digest of a source, compiler or runtime file in this module goes through the asl1Cache stamp store (dev ino ctime mtime size, git-index style, racy window 2 s), so a warm build hashes only files whose five facts changed; a failed stat spawn or a facts mismatch re-hashes, never reuses. The temp-file digest of a seed unpack uses shaPlain so no stamp is left for a path that vanishes")
fn ! asl1StampDir! -> String
  (str (let [(configured (optionOr (envGet "ASL_NATIVE_ASL1_CACHE") ""))]
         (if (not (stringEmpty? configured)) configured (str (optionOr (envGet "HOME") ".") "/.asl/run/asl1")))
       ".stamps")

; (:m :ref BUILD-DIGEST-MEMO :do "a stat(1) spawn costs about 20e6 instructions (measured 2026-12-01, /usr/bin/time -l, Darwin arm64) and hashing costs 151 an input byte, so a file under smallFileBytes (adopted 131072) is hashed directly and only a larger one pays the spawn for a stamp")
fn smallFileBytes -> Int64
  131072

fn ! shaOf path: String -> (Result String String)
  (match (fileStat path)
    ((err _) (shaPlain path))
    ((ok st)
      (if (< st.size (smallFileBytes))
        (shaPlain path)
        (match (memoSha! (asl1StampDir!) path (optionOr (listHead (statFacts! (list path))) ""))
          ((err e) (err e))
          ((ok hit) (ok (pairFirst hit)))))))

fn ! firstLine! b: Build argv: (List String) -> (Result String String)
  (let [(d (child! b argv))]
    (if (passed? d) (ok (stringTrim (optionOr (listHead (stringLines d.out)) ""))) (err (failure (stringJoin argv " ") d))))

; (:m :ref TRAIN-SUITES-COLD-CLI :do "a private native CLI cache may name a read-only upstream store in CACHE/upstream.asn, (:upstream :dir \"/abs\" :take (seed rt asl1 cli)): a test's scratch cache took 13 min on the mac and 26 on node2 to lower seed, runtime, asl1 and cli cold although the run's own store held every entry under the same content keys")
fn upstreamFile cacheDir: String -> String
  (str cacheDir "/upstream.asn")

fn unquote word: String -> String
  (stringTrim (stringReplace word "\"" ""))

fn upstreamOf text: String -> (Pair String (List String))
  (let [(items (rd/sexprToList (rd/parseSexpr text)))]
    (if (!= (optionOr (match (listHead items) ((some h) (some (rd/sexprHead h))) ((none) (none))) "") ":upstream")
      (pair "" (list))
      (pair (match (valueAfter items ":dir") ((some v) (if (rd/isAtom? v) (unquote (rd/sexprHead v)) "")) ((none) ""))
            (match (valueAfter items ":take") ((some v) (map (fn [(s rd/SExpr)] -> String (rd/sexprHead s)) (filter rd/isAtom? (rd/sexprToList v)))) ((none) (list))))))

fn ! withUpstream b: Build cacheDir: String -> Build
  (let [(row (upstreamOf (resultOr (fileReadString (upstreamFile cacheDir)) "")))
        (dir (pairFirst row))]
    (if (or (not (stringStartsWith? dir "/")) (= dir cacheDir)) b (with (with b :upstream dir) :take (pairSecond row))))

fn entryKind name: String -> String
  (optionOr (listHead (stringSplit name "-")) "")

; (:m :ref TRAIN-SUITES-COLD-CLI :do "an entry this cache lacks, of a taken kind, whose needed files all exist upstream is copied in by cp -R into this build's tmp, its needed files checked again in the copy (an upstream sweep may remove them mid-copy), and renamed into place: upstream is only read, never leased or touched; a failed copy leaves nothing and the caller builds as before")
fn ! adopt! b: Build dir: String needs: (List String) -> Bool
  (let [(name (sys/baseName dir))
        (from (str b.upstream "/" name))
        (part (str b.tmp "/adopt." name))]
    (cond
      ((stringEmpty? b.upstream) false)
      ((fileExists? dir) false)
      ((not (listContains? b.take (entryKind name))) false)
      ((not (listAll? (fn [(n String)] -> Bool (fileExists? (str from "/" n))) needs)) false)
      (else (let [(d (child! b (list "/bin/cp" "-R" from part)))]
              (if (and (passed? d) (and (listAll? (fn [(n String)] -> Bool (fileExists? (str part "/" n))) needs) (ok? (pathRename part dir))))
                (say! (str "(:adopt :entry " name " :from upstream)"))
                (do (child! b (list "/bin/rm" "-rf" part)) false))))))

; (:m :ref NATIVE-FAILMEMO-IO :do "a build's tmp slot is claimed atomically under the top-level dir tmp.PID that every older sweeper still reads as a live pid (a changed top-level name made them reap a live slot): cache/tmp.PID/N is made, then a claim file inside it is created exclusively, and a slot already claimed (an earlier build of this pid, a reused pid in another namespace) moves to the next N, so two builds never share a tmp dir")
fn ! claimSlotFrom! cache: String pid: String n: Int64 -> (Result String String)
  (if (> n 4096)
    (err (str "no free build slot under " cache))
    (let [(dir (str cache "/tmp." pid "/" (stringFromInt64 n)))]
      (match (dirCreate dir)
        ((err e) (err (str "cannot create " dir ": " e)))
        ((ok _) (match (fileCreateExclusive (str dir "/claim") (str pid "\n"))
                  ((ok _) (ok dir))
                  ((err _) (claimSlotFrom! cache pid (+ n 1))))))))

fn ! claimSlot! cache: String -> (Result String String)
  (claimSlotFrom! cache (stringFromInt64 (procSelf)) 0)

fn ! dropSlots! cache: String -> Int64
  (let [(top (str cache "/tmp." (stringFromInt64 (procSelf))))
        (n (listLength (resultOr (dirList top) (list))))
        (_ (pathRemove top))]
    n)

; (:m :ref NATIVE-FAILMEMO-IO :do "a replayed failure marker says so: its key, the unix second it was written, the original text and the command that clears it")
fn ! replayText entry: String key: String marker: String text: String -> String
  (let [(secs (match (fileStat marker) ((ok st) (/ st.mtimeNs 1000000000)) ((err _) 0)))]
    (str "(:replay :entry " entry " :key " key " :writtenUnix " (stringFromInt64 secs) " :clear \"rm " marker "\") an earlier build of " entry " with key " key " failed: " text))

fn ! setup! root: String cacheDir: String owner: String -> (Result (Pair Build String) String)
  (let [(lib (str root "/asl/host/out/libaslrt.a"))
        (buckets (bucketsFor! root))
        (start (withUpstream (Build :root root :cache cacheDir :tmp (str cacheDir "/tmp." (stringFromInt64 (procSelf))) :lib lib :base "" :clangVersion "" :owner owner :objs (if (objCacheOff? root) "" (objDirOf cacheDir)) :buckets (resultOr buckets (defaultBuckets))
                      :deadlineNs (+ (monotonicNs) (* (envInt! "ASL_NATIVE_CLI_TIMEOUT" 1800) 1000000000)) :maxDesc (envInt! "ASL_NATIVE_CLI_MAXDESC" 32)) cacheDir))]
    (match buckets
     ((err e) (err e))
     ((ok _) (cond
      ((not (sys/isFile? lib)) (err "asl/host/out/libaslrt.a is absent (sh asl/host/build.sh)"))
      (else (match (firstLine! start (list (clang!) "-print-target-triple"))
        ((err e) (err e))
        ((ok machine)
          (let [(triple (seedTriple machine))]
            (match (match (fileReadString (str root "/asl/seed/seed.asn")) ((err e) (none)) ((ok text) (seedRow text triple)))
              ((none) (err (str "no seed for " triple " in asl/seed/seed.asn")))
              ((some row)
                (match (firstLine! start (list (clang!) "--version"))
                  ((err e) (err e))
                  ((ok version)
                    (match (shaOf lib)
                      ((err e) (err e))
                        ((ok libSha) (match (claimSlot! cacheDir)
                        ((err e) (err e))
                        ((ok slot) (ok (pair (with (with (with start :tmp slot) :base (sh/bytesSha256 (stringToBytes (str row "\n" libSha "\n" version)))) :clangVersion version) row))))))))))))))))))

fn ! writeParts! ll: String parts: (List (Pair Int64 String)) -> (Result (List String) String)
  (match (listHead parts)
    ((none) (ok (list)))
    ((some p) (let [(path (str ll ".part" (stringFromInt64 (pairFirst p)) ".ll"))]
                (match (fileWrite path (pairSecond p))
                  ((err e) (err (str "cannot write " path ": " e)))
                  ((ok _) (match (writeParts! ll (optionOr (listTail parts) (list)))
                    ((err e) (err e))
                    ((ok rest) (ok (cons path rest)))))))))

fn ! partsOf ll: String n: Int64 -> (Result (List String) String)
  (partsWith ll n (ir/inlineLimit))

fn ! partsWith ll: String n: Int64 limit: Int64 -> (Result (List String) String)
  (match (fileReadString ll)
    ((err e) (err (str "cannot read " ll ": " e)))
    ((ok text) (match (ir/splitWith text n limit)
      ((err e) (err (str "cannot split " ll ": " e)))
      ((ok parts) (writeParts! ll (enumerate parts))))))

; (:m :ref WT-SHARED-CLI-BUILD :do "every clang a native build spawns (a part, a whole-module link) and its asl1 emit hold a token of the node build pool, a jobserver root of its own so tokens an asl test ancestor holds are not inherited: on node2 per-worktree builds ran min(cores,8) -O2 parts of ~1.3 GB each plus a ~1.6 GB emit with no bound, and memory became the writer limit (slots fell to 4 with 123 queued, 2026-10-30). The pool is the :native :buildPool row, ~/.asl/run/jobserver/build when absent; its size is the :native :buildTokens row, 1 to 64, 2 when absent or out of range, kept in the pool's config.asn")
fn defaultBuildTokens -> Int64
  2

fn buildTokensValue word: String -> (Option Int64)
  (match (stringToInt64 (stringTrim (stringReplace word "\"" "")))
    ((some n) (if (and (>= n 1) (<= n 64)) (some n) (none)))
    ((none) (none)))

fn ! buildPoolFor! dir: String -> String
  (let [(pool (match (configured! dir ":buildPool")
                ((some word) (let [(p (stringTrim (stringReplace word "\"" "")))] (if (stringEmpty? p) (str (js/rootDir "") "/build") p)))
                ((none) (str (js/rootDir "") "/build"))))
        (tokens (match (configured! dir ":buildTokens")
                  ((some word) (optionOr (buildTokensValue word) (defaultBuildTokens)))
                  ((none) (defaultBuildTokens))))
        (cfg (str pool "/config.asn"))
        (want (str "(:jobserver :tokens " (stringFromInt64 tokens) ")\n"))
        (_ (dirCreate (parentDir pool)))
        (_ (dirCreate pool))
        (_ (if (= (resultOr (fileReadString cfg) "") want) (ok ()) (fileWrite cfg want)))]
    pool)

; (:m :ref WT-SHARED-CLI-BUILD :do "the first token is waited for until the build deadline, after which the build runs holding nothing and says so on stderr; more, up to want, are taken only while free (a one-millisecond ticket that expires and is removed), so two builds never deadlock holding one token each; a pool the jobserver cannot use (unwritable, ps failed, a token held by an ancestor) runs with want slots and holds nothing")
fn ! takeSlots! dir: String want: Int64 waitMs: Int64 -> (Pair Int64 (List Int64))
  (let [(g (js/acquire dir "writer" (str "build" (procSelf)) (max 1 waitMs)))]
    (cond
      ((= g.state "ready") (let [(held (moreSlots! dir want g.idxs))] (pair (listLength held) held)))
      ((= g.state "expired") (let [(_ (say! (str "(:buildPool :note waitExpired :pool \"" dir "\" :waitMs " (stringFromInt64 waitMs) " :proceeding true)")))] (pair want (list))))
      (else (pair want (list)))))

fn ! moreSlots! dir: String want: Int64 held: (List Int64) -> (List Int64)
  (if (>= (listLength held) want) held
    (let [(g (tryToken! dir (monotonicNs)))]
      (if (listEmpty? g) held (moreSlots! dir want (listAppend held g)))))

fn ! tryToken! dir: String startNs: Int64 -> (List Int64)
  (let [(g (js/want dir "writer" (str "more" (procSelf)) 1))]
    (cond
      ((= g.state "ready") g.idxs)
      ((= g.state "wait") (if (> (- (monotonicNs) startNs) 50000000) (list) (do (sleepMs 2) (tryToken! dir startNs))))
      (else (list))))

fn ! withSlots! b: Build want: Int64 body: (fn [Int64] -> T) -> T
  (let [(dir (buildPoolFor! b.root))
        (slots (takeSlots! dir want (/ (- b.deadlineNs (monotonicNs)) 1000000)))
        (r (body (pairFirst slots)))
        (_ (js/releaseIdxs dir (pairSecond slots)))]
    r)


; (:m :ref BUILDPAR :do "one parts link for every clang shell-out that takes a whole module: split the .ll into up to n parts (irSplit keeps alwaysinline and small internal bodies available in every part), compile them through the bounded job pool and link the objects; one part, or a split that fails, links the whole .ll in one clang call. Returns the part count and, for a whole link, why")
fn ! compileWith! b: Build clang: String flags: (List String) ll: String paths: (List String) n: Int64 -> (Result (List String) String)
  (let [(jobs (map (fn [(p String)] -> run/Job (run/job (listAppend (cons clang flags) (list "-Wno-override-module" "-x" "ir" p "-c" "-o" (str p ".o"))) b.root (run/childEnv (list))))
                   paths))
        (done (if (or (<= b.deadlineNs (monotonicNs)) (not (ownerAlive? b))) (list) (withSlots! b n (fn [(slots Int64)] -> (List run/Done) (run/runPoolLimited jobs slots (ownedLimits b))))))
        (bad (filter (fn [(d run/Done)] -> Bool (not (passed? d))) done))]
    (cond
      ((!= (listLength done) (listLength paths)) (err (str "clang -c of the parts of " ll " did not run: " (if (ownerAlive? b) "deadline" "owner-gone"))))
      ((not (listEmpty? bad)) (match (listHead bad)
                                ((some d) (err (failure (str "clang -c of " (optionOr (listGet paths d.idx) ll)) d)))
                                ((none) (err (str "clang -c of the parts of " ll " failed")))))
      (else (ok (map (fn [(p String)] -> String (str p ".o")) paths)))))

fn ! linkObjs! b: Build clang: String flags: (List String) inputs: (List String) label: String out: String -> (Result String String)
  (let [(d (child! b (listAppend (cons clang flags) (listAppend inputs (cons b.lib (listAppend b.links (list "-lm" "-o" out)))))))]
    (if (passed? d) (ok out) (err (failure (str "clang link of " label) d))))

fn ! dropParts! paths: (List String) -> Int64
  (fold (fn [(acc Int64) (p String)] -> Int64 (let [(_ (pathRemove p)) (_ (pathRemove (str p ".o")))] (+ acc 1))) 0 paths)

; (:m :ref BUILDPAR :do "dev (-O1) builds the parts without the small-body copies: on asl1.asl split 8 ways -O1 alone was no faster than -O2 (clang 26.5 s vs 20.4 s wall, 80.9 vs 80.5 s user, 2026-10-25), so dev buys its speed by skipping the copies the release level needs for runtime parity")
fn inlineFor flags: (List String) -> Int64
  (if (listContains? flags "-O1") 0 (ir/inlineLimit))

fn ! linkParts! b: Build clang: String flags: (List String) ll: String out: String n: Int64 -> (Result (Pair Int64 String) String)
  (if (stringEmpty? b.objs) (linkPartsPlain! b clang flags ll out n)
    (match (linkCached! b clang flags ll out (max n 1))
      ((ok r) (ok (pair (listLength r.objects) "")))
      ((err e) (if (stringStartsWith? e "cannot split ") (do (say! (str "asl: native build: " e "; linking by size")) (linkPartsPlain! b clang flags ll out n)) (err e)))))

; (:m :ref BUILD-CACHE :do "the parts link without an object store, as before it")
fn ! linkPartsPlain! b: Build clang: String flags: (List String) ll: String out: String n: Int64 -> (Result (Pair Int64 String) String)
  (let [(whole (fn [(why String)] -> (Result (Pair Int64 String) String)
                 (match (withSlots! b 1 (fn [(slots Int64)] -> (Result String String) (linkObjs! b clang flags (list "-Wno-override-module" "-x" "ir" ll "-x" "none") (sys/baseName ll) out)))
                   ((err e) (err e))
                   ((ok _) (ok (pair 1 why))))))]
    (if (<= n 1) (whole "")
      (match (partsWith ll n (inlineFor flags))
        ((err e) (whole e))
        ((ok paths) (if (< (listLength paths) 2) (do (dropParts! paths) (whole ""))
                      (let [(linked (match (compileWith! b clang flags ll paths n)
                                      ((err e) (err e))
                                      ((ok objs) (match (linkObjs! b clang flags objs (sys/baseName ll) out)
                                                   ((err e) (err e))
                                                   ((ok _) (ok (pair (listLength objs) "")))))))
                            (_ (dropParts! paths))]
                        linked))))))

; (:m :ref BUILDPAR :do "the link shape is a workspace setting, :native (:parts N :level :dev|:release) in the nearest .asl.config.asn, else in ~/.asl/config.asn; absent, parts is min(online cores, 8) and the level is release (-O2), so a tree without the keys builds as before; dev is -O1")
fn valueAfter items: (List rd/SExpr) key: String -> (Option rd/SExpr)
  (match (listHead items)
    ((none) (none))
    ((some h) (if (and (rd/isAtom? h) (= (rd/sexprHead h) key)) (listGet items 1) (valueAfter (optionOr (listTail items) (list)) key))))

fn nativeKey text: String key: String -> (Option String)
  (match (valueAfter (rd/sexprToList (rd/parseSexpr text)) ":native")
    ((none) (none))
    ((some native) (match (valueAfter (rd/sexprToList native) key)
                     ((none) (none))
                     ((some v) (some (if (rd/isAtom? v) (rd/sexprHead v) (rd/renderSexpr v)))))))

fn levelFlag word: String -> (Result String String)
  (cond
    ((or (= word ":release") (= word "release")) (ok "-O2"))
    ((or (= word ":dev") (= word "dev")) (ok "-O1"))
    (else (err (str "ERR_CONFIG: :native :level must be :dev or :release, got " word))))

fn partsValue word: String -> (Result Int64 String)
  (match (stringToInt64 word)
    ((some n) (if (and (>= n 1) (<= n 64)) (ok n) (err (str "ERR_CONFIG: :native :parts must be 1..64, got " word))))
    ((none) (err (str "ERR_CONFIG: :native :parts must be an integer, got " word))))

fn parentDir dir: String -> String
  (let [(parts (stringSplit dir "/"))]
    (stringJoin (listTake parts (- (listLength parts) 1)) "/"))

fn ! nearestConfig! dir: String -> String
  (let [(cfg (str dir "/.asl.config.asn"))]
    (cond
      ((fileExists? cfg) (resultOr (fileReadString cfg) ""))
      ((or (stringEmpty? dir) (= dir "/")) "")
      (else (nearestConfig! (parentDir dir)))))

fn ! configured! dir: String key: String -> (Option String)
  (match (nativeKey (nearestConfig! dir) key)
    ((some v) (some v))
    ((none) (let [(home (optionOr (envGet "HOME") ""))]
              (if (stringEmpty? home) (none) (nativeKey (resultOr (fileReadString (str home "/.asl/config.asn")) "") key)))))

fn ! onlineCores! -> Int64
  (match (sys/capture! (list "getconf" "_NPROCESSORS_ONLN") (none))
    ((ok c) (if (= c.exitCode 0) (max 1 (optionOr (stringToInt64 (stringTrim c.stdout)) 1)) 1))
    ((err _) 1))

; (:m :ref BUILDPAR :do "a configured or default parts count is an upper bound: each part keeps at least minPartBytes of IR, so a module under 8 MB links whole. bench/native/soa.asl (270 KB, 181 bodies) ran 41% more instructions split 8 ways (440e6 -> 622e6) and gained nothing in link time (282 -> 225 ms); asl1.asl (53.7 MB) still splits 8 ways")
fn minPartBytes -> Int64
  4000000

fn partsForSize n: Int64 bytes: Int64 -> Int64
  (max 1 (min n (/ bytes (minPartBytes))))

fn ! linkPartsFor! dir: String -> (Result Int64 String)
  (match (configured! dir ":parts")
    ((some word) (partsValue word))
    ((none) (ok (min 8 (onlineCores!)))))

; (:m :ref BIN-NO-PERSIST-20261026 :do "the byte cap of a build store is the :native :storeCap row of the nearest .asl.config.asn or ~/.asl/config.asn, a count of bytes with an optional K, M or G suffix; 2G when absent or unreadable")
fn defaultStoreCap -> Int64
  2147483648

fn capValue word: String -> (Option Int64)
  (let [(w (stringTrim (stringReplace word "\"" "")))
        (unit (if (stringEmpty? w) "" (optionOr (stringSlice w (- (stringLength w) 1) (stringLength w)) "")))
        (scale (cond ((= unit "K") 1024) ((= unit "M") 1048576) ((= unit "G") 1073741824) (else 1)))
        (digits (if (= scale 1) w (optionOr (stringSlice w 0 (- (stringLength w) 1)) "")))]
    (match (stringToInt64 digits)
      ((some n) (if (and (> n 0) (<= n (/ 9223372036854775807 scale))) (some (* n scale)) (none)))
      ((none) (none))))

; (:m :ref BIN-NO-PERSIST-20261026 :do "the sweep of the native CLI store runs unless :native :sweep is false (it holds the build lock, leases and the 6 hour / newest-4 floor); a store entry used within :native :storeMinAge (minutes, or with an m or h suffix; 60m) is never swept, and the native CLI store keeps its 6 hour floor on top")
fn ! sweepOn? dir: String -> Bool
  (!= (optionOr (configured! dir ":sweep") "") "false")

fn ageValue word: String -> (Option Int64)
  (let [(w (stringTrim (stringReplace word "\"" "")))
        (unit (if (stringEmpty? w) "" (optionOr (stringSlice w (- (stringLength w) 1) (stringLength w)) "")))
        (scale (if (= unit "h") 3600000000000 60000000000))
        (digits (if (or (= unit "h") (= unit "m")) (optionOr (stringSlice w 0 (- (stringLength w) 1)) "") w))]
    (match (stringToInt64 digits)
      ((some n) (if (and (> n 0) (<= n (/ 9223372036854775807 scale))) (some (* n scale)) (none)))
      ((none) (none))))

fn ! storeMinAgeNs! dir: String -> Int64
  (optionOr (match (configured! dir ":storeMinAge") ((some w) (ageValue w)) ((none) (none))) 3600000000000)

; (:m :ref NATIVETEST-CACHE-GC-NODE2 :do "the soft :storeCap sweep never runs while a build marker is live and spares everything used within :storeMinAge, so a long train grew one node2 store to 17G in 5h; :storeHardCap (8G adopted, 2026-11-23) bounds it: over it the oldest entries go even then, sparing only a leased entry or one used within :storeHardMinAge (10m adopted)")
fn defaultStoreHardCap -> Int64
  8589934592

fn ! storeHardCapFor! dir: String -> Int64
  (match (configured! dir ":storeHardCap")
    ((some word) (optionOr (capValue word) (defaultStoreHardCap)))
    ((none) (defaultStoreHardCap)))

fn ! storeHardMinAgeNs! dir: String -> Int64
  (optionOr (match (configured! dir ":storeHardMinAge") ((some w) (ageValue w)) ((none) (none))) 600000000000)

; (:m :ref NT-CLAIM-WAIT-CFG :do "how long a nativeTest process waits for another process compiling the same module or prelude key is the :native :claimWaitS row of the nearest .asl.config.asn or ~/.asl/config.asn, whole seconds 1 to 86400; 900 when absent, unreadable or out of range")
fn defaultClaimWaitS -> Int64
  900

fn claimWaitValue word: String -> (Option Int64)
  (match (stringToInt64 (stringTrim (stringReplace word "\"" "")))
    ((some n) (if (and (>= n 1) (<= n 86400)) (some n) (none)))
    ((none) (none)))

fn ! claimWaitFor! dir: String -> Int64
  (* 1000000000 (match (configured! dir ":claimWaitS")
                 ((some word) (optionOr (claimWaitValue word) (defaultClaimWaitS)))
                 ((none) (defaultClaimWaitS))))

; (:m :ref NT-CLAIM-WAIT-CFG :do "a nativeTest lock whose text holds no pid is broken only once its mtime is older than the :native :lockGraceS row, whole seconds 1 to 3600, 10 when absent or out of range, so a creator that has made the file and not yet written its pid is never broken")
fn ! lockGraceFor! dir: String -> Int64
  (* 1000000000 (match (configured! dir ":lockGraceS")
                 ((some word) (match (stringToInt64 (stringTrim (stringReplace word "\"" "")))
                                ((some n) (if (and (>= n 1) (<= n 3600)) n 10))
                                ((none) 10)))
                 ((none) 10)))

; (:m :ref NATIVE-WORKERS-DEFAULT :do "compile worker processes for one suite built alone; nativeTest caps the row at (cpus-2)/2 and uses 1 inside a sweep")
fn defaultSuiteWorkers -> Int64
  4

fn suiteWorkersValue word: String -> (Option Int64)
  (match (stringToInt64 (stringTrim (stringReplace word "\"" "")))
    ((some n) (if (and (>= n 1) (<= n 64)) (some n) (none)))
    ((none) (none)))

fn ! suiteWorkersFor! dir: String -> Int64
  (match (configured! dir ":suiteWorkers")
    ((some word) (optionOr (suiteWorkersValue word) (defaultSuiteWorkers)))
    ((none) (defaultSuiteWorkers)))

; (:m :ref CLI-MODULE-OBJECTS :do "the compile misses of a CLI link share this many clang processes, by module bucket; objects stay one per module part (CLI-PARTS-STABLE). When buckets were the cached unit, at 16 (about 9 MB of IR each) an edit of irSplit.asl recompiled 6.5 MB and one of system.asl baseName, a small body copied into its callers, 60 MB of 157; at 128 it is 0.8 MB and 27 MB of 170, near one part per module (0.8 and 25 MB of 180), 2026-11-25 on 66c698f7f. :native :buckets N in the nearest config, 0 meaning one clang per part")
fn defaultBuckets -> Int64
  128

; (:m :ref CLI-BUCKETS-LOWS :do "a row that is not an integer in 0..4096 is a config error the build reports, like :parts and :level, instead of silently building with the default")
fn bucketsValue word: String -> (Result Int64 String)
  (match (stringToInt64 (stringTrim (stringReplace word "\"" "")))
    ((some n) (if (and (>= n 0) (<= n 4096)) (ok n) (err (str "ERR_CONFIG: :native :buckets must be 0..4096, got " word))))
    ((none) (err (str "ERR_CONFIG: :native :buckets must be an integer, got " word))))

fn ! bucketsFor! dir: String -> (Result Int64 String)
  (match (configured! dir ":buckets")
    ((some word) (bucketsValue word))
    ((none) (ok (defaultBuckets))))

fn ! storeCapFor! dir: String -> Int64
  (match (configured! dir ":storeCap")
    ((some word) (optionOr (capValue word) (defaultStoreCap)))
    ((none) (defaultStoreCap)))

fn ! linkLevelFor! dir: String -> (Result String String)
  (match (configured! dir ":level")
    ((some word) (levelFlag word))
    ((none) (ok "-O2")))

fn ! link! b: Build ll: String out: String -> (Result String String)
  (let [(start (monotonicNs))
        (linked (match (linkPartsFor! b.root)
                  ((err e) (err e))
                  ((ok n) (linkParts! b (clang!) (list "-O2") ll out (partsForSize n (resultOr (fileSize ll) 0))))))]
    (do (match linked
          ((ok shape) (say! (str "asl: native build: link " (sys/baseName ll) (if (= (pairFirst shape) 1) (str " whole" (if (stringEmpty? (pairSecond shape)) "" (str " (" (pairSecond shape) ")"))) (str " parts " (stringFromInt64 (pairFirst shape)))))))
          ((err _) true))
        (say! (str "asl: native build: link " (sys/baseName ll) " " (stringFromInt64 (/ (- (monotonicNs) start) 1000000)) " ms"))
        (match linked ((err e) (err e)) ((ok _) (ok out)))))

fn ! sanitizeFlags -> (List String)
  (list "-O0" "-g" "-fno-omit-frame-pointer" "-fsanitize=address,undefined")

fn ! linkWithFlags! b: Build inputs: (List String) lib: String out: String sanitize: Bool label: String -> (Result String String)
  (let [(opt (if sanitize (sanitizeFlags) (list "-O2")))
        (d (child! b (listAppend (cons (clang!) opt) (listAppend inputs (list lib "-lm" "-o" out)))))]
    (if (passed? d) (ok out) (err (failure (str "clang link of " label (if sanitize " under ASan" "")) d))))

fn ! linkSanitized! b: Build ll: String lib: String out: String sanitize: Bool -> (Result String String)
  (linkWithFlags! b (list "-Wno-override-module" "-x" "ir" ll "-x" "none") lib out sanitize (sys/baseName ll))

fn ! emitLl! b: Build asl1: String src: String out: String -> (Result String String)
  (let [(d (child! b (list asl1 "build" src "-o" out)))]
    (if (passed? d) (ok out) (err (failure (str asl1 " build " src) d))))

fn ! compileObj! b: Build ll: String obj: String -> (Result String String)
  (let [(d (child! b (list (clang!) "-O2" "-Wno-override-module" "-c" "-x" "ir" ll "-o" obj)))]
    (if (passed? d) (ok obj) (err (failure (str "clang -c of " ll) d))))

fn ! arPack! b: Build out: String objs: (List String) -> (Result String String)
  (let [(d (child! b (listAppend (list "ar" "rcs" out) objs)))]
    (if (passed? d) (ok out) (err (failure (str "ar " out) d))))

fn ! buildEmitter! b: Build asl1: String src: String tmp: String name: String -> (Result String String)
  (let [(ll (str tmp "/" name "Emitter.ll")) (bin (str tmp "/" name "Emitter"))]
    (match (emitLl! b asl1 src ll)
      ((err e) (err e))
      ((ok _) (linkSanitized! b ll b.lib bin false))))

fn ! runEmitter! b: Build bin: String out: String extra: (List String) -> (Result String String)
  (let [(d (child! b (cons bin (cons out extra))))]
    (if (passed? d) (ok out) (err (failure (str bin " " out) d))))

fn ! emitModuleObj! b: Build asl1: String src: String tmp: String name: String extra: (List String) -> (Result String String)
  (match (buildEmitter! b asl1 src tmp name)
    ((err e) (err e))
    ((ok bin)
      (let [(ll (str tmp "/" name ".ll")) (obj (str tmp "/" name ".o"))]
        (match (runEmitter! b bin ll extra)
          ((err e) (err e))
          ((ok _) (compileObj! b ll obj))))))

fn ! emitObjs! b: Build asl1: String tmp: String specs: (List (Pair (Pair String String) (List String))) -> (Result (List String) String)
  (match (listHead specs)
    ((none) (ok (list)))
    ((some spec)
      (let [(loc (pairFirst spec)) (src (pairFirst loc)) (name (pairSecond loc)) (extra (pairSecond spec))]
        (match (emitModuleObj! b asl1 src tmp name extra)
          ((err e) (err e))
          ((ok obj) (match (emitObjs! b asl1 tmp (optionOr (listTail specs) (list)))
            ((err e) (err e))
            ((ok rest) (ok (cons obj rest)))))))))

fn ! asanRuntimeKey! b: Build packagesDir: String asl1: String -> (Result String String)
  (variantKey! b packagesDir asl1 "asan")

; (:m :ref VARIANTKEY-CLOSURE-20261025 :do "the variant runtime key hashes the source closure of its three root modules (the same resolver asl1Cache walks), not only the root files: an edit to gcAsl.asl or rc.asl, imported by gcRoute.asl, kept a stale libaslrt-notrace.a under .asl/cache/rcRuntime")
fn distinctSorted xs: (List String) -> (List String)
  (listReverse (fold (fn [(acc (List String)) (x String)] -> (List String) (if (= (optionOr (listHead acc) "") x) acc (cons x acc))) (list) (listSort xs)))

fn ! closureFiles! file: String root: String -> (Result (List String) String)
  (match (fileReadString file)
    ((err e) (err (str "cannot read " file ": " e)))
    ((ok src)
      (match (a/parse src)
        ((err pe) (err (str "cannot parse " file ":" (stringFromInt64 pe.line) ": " pe.msg)))
        ((ok forms)
          (let [(summary (r/collectSummary forms file))]
            (match (r/loadModuleDeps! (cons (r/parentDirOf file) (list root)) (r/mapValuesList summary.imports))
              ((err _) (err (str "cannot load the imports of " file)))
              ((ok closure) (ok (cons file (filter (fn [(k String)] -> Bool (stringStartsWith? k "/")) (mapKeys closure)))))))))))

fn ! hashFiles! paths: (List String) acc: String -> (Result String String)
  (match (listHead paths)
    ((none) (ok acc))
    ((some p) (match (shaOf p)
      ((err e) (err e))
      ((ok s) (hashFiles! (optionOr (listTail paths) (list)) (str acc s "\n"))))))

fn ! allClosureFiles! files: (List String) root: String acc: (List String) -> (Result (List String) String)
  (match (listHead files)
    ((none) (ok (distinctSorted acc)))
    ((some f) (match (closureFiles! f root)
      ((err e) (err e))
      ((ok found) (allClosureFiles! (optionOr (listTail files) (list)) root (listAppend acc found))))))

; (:m :ref SUITE-BIMODAL-COLD :do "the key holds the sha of the asl1 binary that lowers the runtime: a worktree with a codegen change outside the gcRoute/rtAbi/rtFloor closure must not adopt a runtime another compiler lowered, now that entries cross worktrees")
fn ! variantKey! b: Build packagesDir: String asl1: String variant: String -> (Result String String)
  (let [(src (str packagesDir "/asl-target-llvm/src"))]
    (match (shaOf asl1)
      ((err e) (err e))
      ((ok compiler)
        (match (allClosureFiles! (list (str src "/gcRoute.asl") (str src "/rtAbi.asl") (str src "/rtFloor.asl")) b.root (list))
          ((err e) (err e))
          ((ok files) (match (hashFiles! files "")
            ((err e) (err e))
            ((ok hashes) (ok (sh/bytesSha256 (stringToBytes (str b.clangVersion "\n" variant "\n" compiler "\n" hashes)))))))))))

fn ! asanRuntime! b: Build asl1: String packagesDir: String -> (Result String String)
  (variantRuntime! b asl1 packagesDir "asan" (list) (list "asan"))

fn ! notraceRuntime! b: Build asl1: String packagesDir: String -> (Result String String)
  (variantRuntime! b asl1 packagesDir "notrace" (list "notrace") (list))

; (:m :ref COUNTED-RT-KEY :do "the counted runtime is the traced one asl/host/build.sh packs, built here as a variant keyed by its source closure, so a gcAsl or rc edit reaches counted-mode links without a host rebuild instead of reusing a stale asl/host/out/libaslrt.a")
fn ! countedRuntime! b: Build asl1: String packagesDir: String -> (Result String String)
  (variantRuntime! b asl1 packagesDir "counted" (list) (list))

fn ! clearDir! dir: String -> (Result Unit String)
  (match (dirList dir)
    ((err e) (err (str "cannot list " dir ": " e)))
    ((ok names)
      (let [(left (filter (fn [(n String)] -> Bool (err? (pathRemove (str dir "/" n)))) names))]
        (cond
          ((not (listEmpty? left)) (err (str "cannot remove " dir "/" (optionOr (listHead left) ""))))
          (else (match (pathRemove dir)
            ((err e) (err (str "cannot remove " dir ": " e)))
            ((ok _) (ok ()))))))))

fn ! packVariant! b: Build asl1: String tmp: String specs: (List (Pair (Pair String String) (List String))) variant: String dir: String lib: String -> (Result String String)
  (match (emitObjs! b asl1 tmp specs)
    ((err e) (err e))
    ((ok objs) (match (arPack! b (str tmp "/libaslrt-" variant ".a") objs)
      ((err e) (err e))
      ((ok built) (match (dirCreate dir)
        ((err e) (err (str "cannot create " dir ": " e)))
        ((ok _) (match (pathRename built lib)
          ((err e) (err (str "cannot install " lib ": " e)))
          ((ok _) (ok lib)))))))))

; (:m :ref SUITE-BIMODAL-COLD :do "the main checkout a linked worktree belongs to, from the text of the worktree's .git file (gitdir: MAIN/.git/worktrees/NAME); empty for a main checkout, a bare name or anything else")
fn mainRootOfGit text: String -> String
  (let [(line (stringTrim (optionOr (listHead (stringLines text)) "")))
        (parts (stringSplit (stringTrim (optionOr (stringSlice line 7 (stringLength line)) "")) "/.git/worktrees/"))]
    (if (and (stringStartsWith? line "gitdir:") (and (= (listLength parts) 2) (stringStartsWith? (optionOr (listHead parts) "") "/"))) (optionOr (listHead parts) "") ""))

; (:m :ref SUITE-BIMODAL-COLD :do "a worktree's own variant-runtime cache (.asl/cache/rcRuntime) starts empty, so every suite that links an asan, notrace or counted runtime lowered and compiled all three cold: recordUnboxTest 272 s against 32 s warm on the mac, 15 s to 13 min on node2. The entries are content-keyed, so the cache names the main checkout's rcRuntime as read-only upstream (kind rt) unless it already has an upstream.asn; no main cache, no linked worktree or a failed write leaves the build as before")
fn ! seedRcUpstream! b: Build -> Bool
  (let [(main (mainRootOfGit (resultOr (fileReadString (str b.root "/.git")) "")))
        (up (str main "/.asl/cache/rcRuntime"))]
    (if (and (stringEndsWith? b.cache "/rcRuntime") (and (not (stringEmpty? main)) (and (not (= up b.cache)) (and (not (fileExists? (upstreamFile b.cache))) (fileExists? up)))))
      (and (ok? (dirCreate b.cache)) (ok? (fileWrite (upstreamFile b.cache) (str "(:upstream :dir \"" up "\" :take (rt))\n"))))
      false))

fn ! variantRuntime! b0: Build asl1: String packagesDir: String variant: String gcExtra: (List String) abiExtra: (List String) -> (Result String String)
  (let [(_ (seedRcUpstream! b0))
        (b (withUpstream b0 b0.cache))]
    (variantRuntime2! b asl1 packagesDir variant gcExtra abiExtra))

fn ! variantRuntime2! b: Build asl1: String packagesDir: String variant: String gcExtra: (List String) abiExtra: (List String) -> (Result String String)
  (match (variantKey! b packagesDir asl1 variant)
    ((err e) (err e))
    ((ok key)
      (let [(dir (str b.cache "/rt-" variant "-" key)) (lib (str dir "/libaslrt-" variant ".a")) (_ (adopt! b dir (list (str "libaslrt-" variant ".a")))) (_ (useEntry! b dir))]
        (if (sys/isFile? lib) (ok lib)
          (let [(tmp (str b.tmp "/rt-" variant "." (stringFromInt64 (procSelf))))
                (specs (list (pair (pair (str packagesDir "/asl-target-llvm/src/gcRoute.asl") "gcAsl") gcExtra)
                             (pair (pair (str packagesDir "/asl-target-llvm/src/rtAbi.asl") "rtAbi") abiExtra)
                             (pair (pair (str packagesDir "/asl-target-llvm/src/rtFloor.asl") "rtFloor") (list))))]
            (match (dirCreate tmp)
              ((err e) (err (str "cannot create " tmp ": " e)))
              ((ok _)
                (let [(built (packVariant! b asl1 tmp specs variant dir lib))]
                  (match (clearDir! tmp)
                    ((err e) (match built ((err first) (err (str first "; " e))) ((ok _) (err e))))
                    ((ok _) built))))))))))

; (:m :ref BIN-NO-PERSIST-20261026 :do "every seed, runtime, asl1 or cli entry a build reuses or makes is leased before use (nc/leaseEntry!), which pins it against a sweep while the build runs, and touched, so the sweep sees its last use")
fn ! useEntry! b: Build dir: String -> Unit
  (do (nc/leaseEntry! b.cache (sys/baseName dir) (nowNs))
      (fileUtime dir (nowNs))
      ())

fn seedDirOf b: Build row: String -> String
  (str b.cache "/seed-" (optionOr (seedField row "llSha256") "") "-" (optionOr (stringSlice b.base 0 16) b.base))

; (:m :ref GCR-SEED-NT :do "a seed row :rc notrace links the untraced libaslrt-notrace.a beside b.lib, a row without it the traced b.lib, so the seed IR never runs on a runtime of the other mode")
fn seedBuild b: Build row: String -> Build
  (if (and (= (seedField row "rc") (some "notrace")) (stringEndsWith? b.lib "/libaslrt.a"))
    (with b :lib (str (optionOr (stringSlice b.lib 0 (- (stringLength b.lib) (stringLength "libaslrt.a"))) "") "libaslrt-notrace.a"))
    b)

fn ! seed! b: Build row: String -> (Result String String)
  (let [(file (optionOr (seedField row "file") ""))
        (llSha (optionOr (seedField row "llSha256") ""))
        (dir (seedDirOf b row))
        (ll (str b.tmp "/seed.ll"))
        (_ (adopt! b dir (list "bin")))
        (_ (useEntry! b dir))]
    (cond
      ((or (stringEmpty? file) (!= (stringLength llSha) 64)) (err "the seed row lacks :file or :llSha256"))
      ((sys/executable? (str dir "/bin")) (ok (str dir "/bin")))
      (else
        (let [(d (child! b (list "/bin/sh" "-c" "exec gzip -dc \"$0\" > \"$1\"" (str b.root "/" file) ll)))]
          (cond
            ((not (passed? d)) (err (failure (str "gzip -dc " file) d)))
            ((!= (resultOr (shaPlain ll) "") llSha) (err (str "seed " file " did not unpack to llSha256 " llSha)))
            (else (match (link! (seedBuild b row) ll (str b.tmp "/seed.bin"))
                    ((err e) (err e))
                    ((ok bin) (match (dirCreate dir)
                      ((err e) (err (str "cannot create " dir ": " e)))
                      ((ok _) (match (pathRename bin (str dir "/bin"))
                        ((err e) (err (str "cannot install the seed: " e)))
                        ((ok _) (ok (str dir "/bin"))))))))))))))

fn rootRelative prefixes: (List String) line: String -> String
  (match (listHead (filter (fn [(p String)] -> Bool (stringStartsWith? line p)) prefixes))
    ((none) line)
    ((some p) (optionOr (stringSlice line (stringLength p) (stringLength line)) line)))

fn distinct xs: (List String) -> (List String)
  (listReverse (fold (fn [(acc (List String)) (x String)] -> (List String) (if (= (optionOr (listHead acc) "") x) acc (cons x acc))) (list) (listSort xs)))

fn ! depsOf! b: Build compiler: String entry: String extra: (List String) -> (Result (List String) String)
  (let [(out (str b.tmp "/deps.out"))
        (d (child! b (list "/bin/sh" "-c" "exec \"$0\" deps \"$1\" > \"$2\"" compiler entry out)))
        (prefixes (list (str (resultOr (realPath b.root) b.root) "/") (str b.root "/")))
        (natives (map (fn [(n String)] -> String (str "asl/prelude/native/" n))
                      (filter (fn [(n String)] -> Bool (stringEndsWith? n ".asl")) (resultOr (dirList (str b.root "/asl/prelude/native")) (list)))))]
    (if (not (passed? d))
      (err (failure (str compiler " deps " entry) d))
      (match (fileReadString out)
        ((err e) (err (str "cannot read " out ": " e)))
        ((ok text) (ok (distinct (listAppend (cons entry (cons "asl/prelude/prelude.asl" (map (fn [(l String)] -> String (rootRelative prefixes (stringTrim l)))
                                                                                         (filter (fn [(l String)] -> Bool (not (stringEmpty? (stringTrim l)))) (stringLines text)))))
                                             (listAppend natives extra))))))))

fn ! keyOf! b: Build src: String tag: String entry: String deps: (List String) -> (Result String String)
  (match (listHead deps)
    ((none) (ok (sh/bytesSha256 (stringToBytes (str b.base " " tag " " entry)))))
    ((some p) (match (shaOf (if (= src b.root) (nc/underRoot src p) (str src "/" p)))
      ((err e) (err e))
      ((ok digest) (match (keyOf! b src tag entry (optionOr (listTail deps) (list)))
        ((err e) (err e))
        ((ok rest) (ok (sh/bytesSha256 (stringToBytes (str p "\n" digest "\n" rest))))))))))

fn ! copyAll! from: String to: String paths: (List String) -> (Result Unit String)
  (match (listHead paths)
    ((none) (ok ()))
    ((some p) (let [(target (str to "/" p))]
                (match (match (dirCreate (sys/parentOf target)) ((err e) (err e)) ((ok _) (match (fileReadBytes (nc/underRoot from p)) ((err e) (err e)) ((ok bytes) (fileWrite target bytes)))))
                  ((err e) (err (str "cannot snapshot " p ": " e)))
                  ((ok _) (copyAll! from to (optionOr (listTail paths) (list))))))))

; (:m :ref MAC-CLI-REBUILD-STALL :do "the compile cache's toolchain roots, kept in nativeCli (a dep of this builder, so a change rebuilds it); install! writes them beside deps as the CLI dir's roots file")
fn toolchainRootPaths -> (List String)
  (nc/toolchainRootPaths)

fn ! install! b: Build name: String tag: String entry: String key: String dir: String deps: (List String) bin: String -> (Result String String)
  (let [(staged (str b.tmp "/" name ".dir"))]
    (match (match (dirCreate staged) ((err e) (err e)) ((ok _) (match (fileWrite (str staged "/deps") (str (stringJoin deps "\n") "\n"))
      ((err e) (err e)) ((ok _) (match (fileWrite (str staged "/clang-version") (str b.clangVersion "\n")) ((err e) (err e)) ((ok _) (match (fileWrite (str staged "/rc") "notrace\n") ((err e) (err e)) ((ok _) (fileWrite (str staged "/roots") (nc/rootsText entry))))))))))
      ((err e) (err (str "cannot stage " staged ": " e)))
      ((ok _) (match (copyAll! b.root (str staged "/src") deps)
        ((err e) (err e))
        ((ok _) (if (!= (resultOr (keyOf! b (str staged "/src") tag entry deps) "") key)
          (err (str "the sources of " entry " changed during its build; the next call rebuilds"))
          (match (pathRename bin (str staged "/bin"))
            ((err e) (err (str "cannot stage " bin ": " e)))
            ((ok _) (match (pathRename staged dir)
              ((ok _) (ok dir))
              ((err e) (if (sys/executable? (str dir "/bin")) (ok dir) (err (str "cannot install " dir ": " e)))))))))))))

fn ! compile! b: Build name: String compiler: String tag: String entry: String dir: String deps: (List String) key: String -> (Result String String)
  (let [(ll (str b.tmp "/" name ".ll"))
        (start (monotonicNs))
        (built (withSlots! b 1 (fn [(slots Int64)] -> run/Done (child! b (list compiler "build" entry "-o" ll "--rc" "notrace")))))
        (_ (say! (str "asl: native build: build " entry " " (stringFromInt64 (/ (- (monotonicNs) start) 1000000)) " ms")))
        (failed (fn [(why String)] -> (Result String String)
                  (do (if (transientFailure? why) (ok ()) (fileWrite (str dir ".failed") (str why "\n"))) (err why))))]
    (cond
      ((= built.verdict "exit") (if (= built.exit 0)
                                  (match (link! b ll (str b.tmp "/" name ".bin"))
                                    ((err e) (failed e))
                                    ((ok bin) (install! b name tag entry key dir deps bin)))
                                  (failed (failure (str compiler " build " entry) built))))
      (else (err (failure (str compiler " build " entry) built)))))

; (:m :ref NATIVECLI-STICKY-FAIL-20261018 :do "a .failed marker written before this fix (or by another process) can itself carry a transient-shaped message; a marker whose own stored text is transient is read as absent, not replayed, and is removed so it is not re-parsed on every later call")
fn ! stageKey! b: Build name: String compiler: String tag: String entry: String extra: (List String) -> (Result (Pair String (List String)) String)
  (match (depsOf! b compiler entry extra)
    ((err e) (err e))
    ((ok deps) (match (keyOf! b b.root (str tag "+notrace") entry deps)
      ((err e) (err e))
      ((ok key) (ok (pair key deps))))))

fn ! stage! b: Build name: String compiler: String tag: String entry: String extra: (List String) -> (Result String String)
  (match (stageKey! b name compiler tag entry extra)
    ((err e) (err e))
    ((ok found) (let [(key (pairFirst found))
                      (deps (pairSecond found))]
      (let [(dir (str b.cache "/" name "-" key))
                       (_ (adopt! b dir (list "bin" "deps")))
                       (_ (useEntry! b dir))
                       (marker (str dir ".failed"))
                       (markerPresent (sys/isFile? marker))
                       (markerText (if markerPresent (stringTrim (resultOr (fileReadString marker) "")) ""))
                       (stuckTransient (and markerPresent (transientFailure? markerText)))
                       (cleared (if stuckTransient (pathRemove marker) (ok ())))]
                  (cond
                    ((sys/executable? (str dir "/bin")) (ok dir))
                    ((and markerPresent (not stuckTransient)) (err (replayText entry key marker markerText)))
                    (else (do (say! (str "asl: native build: " entry " with " (sys/baseName (sys/parentOf compiler))))
                              (compile! b name compiler (str tag "+notrace") entry dir deps key))))))))

; (:m :ref CLI-STALE-BY-CONTENT :do "lookup! is the lock-free half of a refresh: the keys build! would compute (seed dir, asl1 and cli stage keys from the deps the stage compilers list) without building, leasing or touching; a complete cli-KEY (bin and deps, installed by one rename) is the hit, and the name of the deepest entry it reached (cli-KEY, asl1-KEY or seed-...) names the build lock, so builds of different keys never wait on each other and two roots with the same key take the same lock; anything it cannot compute is a miss with an empty name, the shared lock")
fn entryComplete? dir: String -> Bool
  (and (sys/executable? (str dir "/bin")) (sys/isFile? (str dir "/deps")))

fn ! lookupWith! b: Build row: String -> (Pair String String)
  (let [(seedDir (seedDirOf b row))]
    (if (not (sys/executable? (str seedDir "/bin")))
      (pair "" (sys/baseName seedDir))
      (match (stageKey! b "asl1" (str seedDir "/bin") (sys/baseName seedDir) "asl/packages/asl-compiler/src/asl1.asl" (list))
        ((err _) (pair "" (sys/baseName seedDir)))
        ((ok k1) (let [(dir1 (str b.cache "/asl1-" (pairFirst k1)))]
          (if (not (entryComplete? dir1))
            (pair "" (sys/baseName dir1))
            (match (stageKey! b "cli" (str dir1 "/bin") (sys/baseName dir1) "asl/packages/asl-cli/src/native.asl"
                     (listAppend (stringLines (stringTrim (resultOr (fileReadString (str dir1 "/deps")) ""))) (list "asl/host/out/libaslrt.a" "asl/seed/seed.asn")))
              ((err _) (pair "" (sys/baseName dir1)))
              ((ok k2) (let [(dir2 (str b.cache "/cli-" (pairFirst k2)))]
                (pair (if (entryComplete? dir2) dir2 "") (sys/baseName dir2)))))))))))

fn ! lookup! root: String cacheDir: String -> (Pair String String)
  (match (setup! root cacheDir "")
    ((err _) (pair "" ""))
    ((ok ready) (let [(b (pairFirst ready))
                      (found (lookupWith! b (pairSecond ready)))
                      (_ (pathRemove b.tmp))]
                  found)))

fn ! writeHead! b: Build dir: String -> (Result String String)
  (let [(head (nc/headPath b.cache b.root))
        (part (str head ".part." (stringFromInt64 (procSelf))))]
    (match (fileWrite part (str dir "\n"))
      ((err e) (err (str "cannot write " part ": " e)))
      ((ok _) (match (pathRename part head) ((err e) (err (str "cannot install " head ": " e))) ((ok _) (ok dir))))))

fn withLib b: Build lib: String -> Build
  (with b :lib lib)

fn ! build! root: String cacheDir: String owner: String -> (Result String String)
  (match (setup! root cacheDir owner)
    ((err e) (err e))
    ((ok ready)
      (let [(b (pairFirst ready))]
        (match (seed! b (pairSecond ready))
          ((err e) (err e))
          ((ok seedBin) (match (notraceRuntime! b seedBin (str root "/asl/packages"))
            ((err e) (err e))
            ((ok ntLib) (let [(nb (withLib b ntLib))]
              (match (stage! nb "asl1" seedBin (sys/baseName (sys/parentOf seedBin)) "asl/packages/asl-compiler/src/asl1.asl" (list))
                ((err e) (err e))
                ((ok stage1) (let [(asl1Deps (stringLines (stringTrim (resultOr (fileReadString (str stage1 "/deps")) ""))))]
                  (match (stage! nb "cli" (str stage1 "/bin") (sys/baseName stage1) "asl/packages/asl-cli/src/native.asl"
                              (listAppend asl1Deps (list "asl/host/out/libaslrt.a" "asl/seed/seed.asn")))
                    ((err e) (err e))
                    ((ok cli) (if (nc/probe? root cli) (writeHead! b cli) (err "the built native CLI failed its self-probe")))))))))))))))

fn flagValue args: (List String) flag: String -> (Option String)
  (match (listIndexOf args flag)
    ((none) (none))
    ((some i) (listGet args (+ i 1))))

fn ! releaseLock! cacheDir: String owner: String -> Bool
  (let [(lock (str cacheDir "/lock"))
        (held (stringTrim (resultOr (fileReadString (str lock "/pid")) "")))]
    (if (and (not (stringEmpty? held)) (or (= held (stringFromInt64 (procSelf))) (= held owner))) (ok? (pathRemove lock)) false))

; (:m :ref BIN-ASL-ASL :do "buildCode! is the build half of main (no lock release), shared by the locked entry and by refresh")
; (:m :ref BUILD-CONCURRENCY-CAP :do "one native build at a time per node by default: the slot of kind cold (asl-tools/fleet/buildCap, limit from buildCap.asn, 1 when absent) is held for the whole build and released on the way out, whatever the outcome; a build that waits past its window fails loud with the holder named, never runs without the slot. A pool that cannot be written (a jail with a read-only home) prints a note and builds: its builds are bounded by the shared-store adoption, not by this cap, because a jail's pid namespace cannot see the holders of another namespace")
fn ! underBuildCap! kind: String label: String cls: String hit: (fn [] -> Bool) run: (fn [] -> Int64) -> Int64
  (underBuildCapIn! "" kind label cls hit run)

; (:m :ref CAPCOLD-AFTER-KEY :do "the cap root is a parameter so a fixture pool proves the wiring: a held cold slot and a content hit still run the build at once")
fn ! underBuildCapIn! dir: String kind: String label: String cls: String hit: (fn [] -> Bool) run: (fn [] -> Int64) -> Int64
  (let [(c (bcap/takeBuildUnlessHit! dir kind label (if (stringEmpty? cls) (bcap/classOf dir label) (bcap/capClassOk cls)) (bcap/waitMs dir) hit))]
    (if (= c.state "expired")
      (do (say! (str "asl: native build failed: " c.why)) 1)
      (let [(code (run))
            (_ (bcap/releaseBuild! dir kind c))]
        code)))

fn ! buildCode! root: String cacheDir: String owner: String -> Int64
  (buildCodeAs! root cacheDir owner "")

; (:m :ref COLD-LOCK-MERGE-FIRST :do "cls is the queue class of the cold slot: the --cap-class flag of a direct caller (train, writer or background), else the class of the tree from the :trainRoots row of buildCap.asn, else writer; never an environment variable")
; (:m :ref CAPCOLD-AFTER-KEY :do "a tree whose CLI is already in the content store adopts it without waiting for a cold slot: the slot is claimed only on a lookup miss")
fn ! buildCodeAs! root: String cacheDir: String owner: String cls: String -> Int64
  (underBuildCap! "cold" root cls (fn [] -> Bool (not (stringEmpty? (pairFirst (lookup! root cacheDir))))) (fn [] -> Int64 (buildCodeUncapped! root cacheDir owner)))

fn ! buildCodeUncapped! root: String cacheDir: String owner: String -> Int64
  (let [(pid (stringFromInt64 (procSelf)))
        (_ (say! (str "asl: native build pid " pid " started for " root)))
        (code (match (build! root cacheDir owner)
                ((ok dir) (do (say! (str "asl: native build: " dir))
                               (if (sweepOn? root) (do (say! (str "asl: native build swept " (stringFromInt64 (nc/sweepNativeCache! cacheDir (storeCapFor! root) (storeMinAgeNs! root))) " cache entries"))
                                                     (say! (str "asl: native build swept " (stringFromInt64 (sweepObjects! cacheDir (storeCapFor! root) (storeMinAgeNs! root))) " objects"))) true)
                               0))
                ((err e) (do (say! (str "asl: native build failed: " e)) 1))))
        (_ (dropSlots! cacheDir))
        (_ (nc/dropLeases! cacheDir))]
    code)

; (:m :ref BUILD-OWNER-GONE-RED :do "the refresh build is owned by the process that started aslNativeBuild refresh (bin/asl, which since 8df67aaf3 sends a headless tree here instead of build.sh, whose cold-watch stopped the build once bin/asl was gone); an orphaned caller (ppid 1) names no owner")
fn ! callerPid! -> Int64
  (match (listHead (filter (fn [(p run/Proc)] -> Bool (= p.pid (procSelf))) (run/procSnapshot)))
    ((some p) (if (> p.ppid 1) p.ppid 0))
    ((none) 0))

; (:m :ref BUILD-OWNER-GONE-RED :do "the in-process stages (IR split, keys, token and cap waits) run with no child for minutes, so the owner limits of the children alone left the build running after a killed bin/asl: the sentinel stops the builder, kills the tree of each child and then the builder")
fn ! stopBuilder! builder: Int64 -> Int64
  (let [(_ (procKill builder "SIGSTOP"))
        (kids (map pairFirst (filter (fn [(p (Pair Int64 Int64))] -> Bool (and (= (pairSecond p) builder) (!= (pairFirst p) (procSelf)))) (run/psSnapshot))))
        (_ (map (fn [(k Int64)] -> Int64 (fr/killTree! k)) kids))
        (_ (procKill builder "SIGKILL"))]
    1)

fn ! watchOwner! owner: Int64 builder: Int64 deadlineNs: Int64 -> Int64
  (cond
    ((> (monotonicNs) deadlineNs) 0)
    ((not (resultOr (procAlive? builder) false)) 0)
    ((resultOr (procAlive? owner) false) (do (sleepMs 250) (watchOwner! owner builder deadlineNs)))
    (else (stopBuilder! builder)))

fn ! ownedBuild! root: String cacheDir: String owner: Int64 -> Int64
  (if (<= owner 1) (buildCode! root cacheDir "")
    (let [(ms (+ (bcap/waitMs "") (+ (* (envInt! "ASL_NATIVE_CLI_TIMEOUT" 1800) 1000) 60000)))
          (builder (procSelf))
          (sentinel (fr/forkLimited! "/dev/null" (fr/limits (/ ms 1000) 16) (fn [] -> Int64 (watchOwner! owner builder (+ (monotonicNs) (* ms 1000000))))))
          (_ (match sentinel ((ok _) true) ((err e) (say! (str "(:nativeBuild :note ownerSentinelFailed :why \"" e "\" :proceeding true)")))))
          (code (buildCode! root cacheDir (stringFromInt64 owner)))
          (_ (match sentinel ((ok f) (do (fr/forkKill! f "done") true)) ((err _) false)))]
      code))

fn ! coldCode! root: String cacheDir: String -> Int64
  (let [(head (stringTrim (resultOr (fileReadString (nc/headPath cacheDir root)) "")))]
    (if (and (nc/fresh? root head) (nc/probe? root head)) 0 (ownedBuild! root cacheDir (callerPid!))))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(root (optionOr (listHead args) ""))
        (second (optionOr (listGet args 1) "--"))
        (cacheDir (optionOr (flagValue args "--cache") (if (stringStartsWith? second "--") (nc/cacheDir!) second)))
        (owner (optionOr (flagValue args "--lock-owner") ""))
        (pid (stringFromInt64 (procSelf)))]
    (cond
      ((= root "guard") (ok (nr/guard! (optionOr (listGet args 1) ""))))
      ((= root "refresh") (ok (nr/refresh! (optionOr (listGet args 1) "") (optionOr (listGet args 2) (nc/cacheDir!)) (if (= (optionOr (listGet args 3) "") "--") (listDrop args 4) (list)) (fn [r c] (lookup! r c)) (fn [r c] (coldCode! r c)))))
      ((= root "key") (let [(found (lookup! (optionOr (listGet args 1) "") (optionOr (listGet args 2) (nc/cacheDir!))))]
                        (do (println (str "(:nativeKey :hit \"" (pairFirst found) "\" :lock \"" (pairSecond found) "\")")) (ok 0))))
      ((stringEmpty? root) (do (say! "usage: nativeBuild ROOT [CACHE] [--if-cold] [--lock-owner PID] [--cap-class train|writer|background]") (ok 2)))
      ((and (listContains? args "--if-cold") (let [(head (stringTrim (resultOr (fileReadString (nc/headPath cacheDir root)) "")))] (and (nc/fresh? root head) (nc/probe? root head)))) (ok 0))
      ((and (not (stringEmpty? owner)) (or (<= (optionOr (stringToInt64 owner) 0) 1) (not (nc/alive? (optionOr (stringToInt64 owner) 0))))) (do (releaseLock! cacheDir owner) (ok 1)))
      (else
        (let [(code (buildCodeAs! root cacheDir owner (optionOr (flagValue args "--cap-class") "")))
              (_ (releaseLock! cacheDir owner))
              (_ (if (= code 0) (pathRemove (nr/failMark cacheDir root)) (fileWrite (nr/failMark cacheDir root) "failed\n")))]
          (do (say! (str "asl: native build pid " pid " exit " (stringFromInt64 code)))
              (ok code))))))

; (:m :ref BUILD-CACHE :do "the content-addressed object store: a part's object is keyed by the digest of the format word, clang's version line and target triple, the clang flags and the part's IR text, so the same part under the same clang is compiled once for every worktree, version and build that reaches it; the store is the obj directory of the native CLI cache (shared across worktrees), or the :native :objStore row of the nearest config for bin/asl build, absent meaning no object cache")
(schema ObjLink
  (:f objects (List String))
  (:f compiled (List String))
  (:f reused (List String))
  (:f corrupt (List String))
  (:f runs Int64 :default 0))

fn objFormat -> String
  "obj/1"

; (:m :ref BUILD-CACHE :do "the object cache of CLI builds is on unless :native :objCache is false in the nearest config")
fn ! objCacheOff? dir: String -> Bool
  (= (configured! dir ":objCache") (some "false"))

fn objDirOf cache: String -> String
  (str cache "/obj")

; (:m :ref BUILD-CACHE :do "the object store of asl build is the :native :objStore row, off when absent; a relative row is taken against the directory of the config that holds it (or ~/.asl for the home config), so every cwd and worktree reaches the same store")
fn ! objStoreFor! dir: String -> String
  (match (configured! dir ":objStore")
    ((none) "")
    ((some w) (let [(p (stringTrim (stringReplace w "\"" "")))]
                (cond ((stringEmpty? p) "")
                      ((stringStartsWith? p "/") p)
                      (else (str (configDirOf! dir ":objStore") "/" p))))))

fn ! configDirOf! dir: String key: String -> String
  (cond
    ((fileExists? (str dir "/.asl.config.asn")) (if (some? (nativeKey (resultOr (fileReadString (str dir "/.asl.config.asn")) "") key)) dir (str (optionOr (envGet "HOME") "") "/.asl")))
    ((or (stringEmpty? dir) (= dir "/")) (str (optionOr (envGet "HOME") "") "/.asl"))
    (else (configDirOf! (parentDir dir) key)))

fn objKey ident: String flags: (List String) text: String -> String
  (sh/bytesSha256 (stringToBytes (str (objFormat) "\n" ident "\n" (stringJoin flags " ") "\n" text)))

fn objCompileArgv clang: String flags: (List String) ll: String out: String -> (List String)
  (listAppend (cons clang flags) (list "-Wno-override-module" "-x" "ir" ll "-c" "-o" out))

; (:m :ref BUILD-CACHE :do "the toolchain identity in every object key: clang version line, target triple, and the SDKROOT and MACOSX_DEPLOYMENT_TARGET a build runs with, since both change the object clang writes; the values only enter the key and are never printed")
fn ! clangIdent! b: Build clang: String -> String
  (str (resultOr (firstLine! b (list clang "--version")) clang) " " (resultOr (firstLine! b (list clang "-print-target-triple")) "")
       " SDKROOT=" (optionOr (envGet "SDKROOT") "") " MACOSX_DEPLOYMENT_TARGET=" (optionOr (envGet "MACOSX_DEPLOYMENT_TARGET") ""))

(schema Keyed (:f name String) (:f key String) (:f text String))

fn kOf p: (Pair Int64 Keyed) -> Keyed
  (pairSecond p)

fn kName p: (Pair Int64 Keyed) -> String
  (let [(k (kOf p))] k.name)

fn kKey p: (Pair Int64 Keyed) -> String
  (let [(k (kOf p))] k.key)

fn kText p: (Pair Int64 Keyed) -> String
  (let [(k (kOf p))] k.text)

; (:m :ref CLI-PARTS-STABLE :do "objects are cached per module part, keyed by its text alone, so :native :buckets only decides how the misses share clang processes: the misses of one bucket go to one clang -c of several inputs. Keyed by bucket text, a change of the bucket count lost every object (node2 long4 18 parts, long5 122, link 230-403 s); per part it reuses all of them")
fn batchesOf misses: (List (Pair Int64 Keyed)) n: Int64 -> (List (List (Pair Int64 Keyed)))
  (let [(grouped (fold (fn [(acc (Pair (Map String (List (Pair Int64 Keyed))) (List String))) (p (Pair Int64 Keyed))] -> (Pair (Map String (List (Pair Int64 Keyed))) (List String))
                         (let [(m (pairFirst acc)) (k (ir/bucketOf (kName p) n))]
                           (pair (mapSet m k (cons p (mapGetOr m k (list)))) (if (mapHas? m k) (pairSecond acc) (cons k (pairSecond acc))))))
                       (pair (mapEmpty) (list)) misses))
        (batches (map (fn [(k String)] -> (List (Pair Int64 Keyed)) (listReverse (mapGetOr (pairFirst grouped) k (list)))) (listReverse (pairSecond grouped))))]
    (listSortBy (fn [(xs (List (Pair Int64 Keyed)))] -> Int64 (- 0 (listSum (map (fn [(p (Pair Int64 Keyed))] -> Int64 (stringLength (kText p))) xs)))) batches))

fn batchNames names: (List String) n: Int64 -> (List (List String))
  (map (fn [(xs (List (Pair Int64 Keyed)))] -> (List String) (map kName xs))
       (batchesOf (enumerate (map (fn [(s String)] -> Keyed (Keyed :name s :key "" :text "")) names)) n))

fn cacheParts ident: String flags: (List String) text: String limit: Int64 -> (Result (List Keyed) String)
  (match (ir/splitBuckets text limit 0)
    ((err e) (err e))
    ((ok parts) (ok (map (fn [(p ir/Named)] -> Keyed (Keyed :name p.name :key (objKey ident flags p.text) :text p.text)) parts))))

fn batchDir objs: String k: Int64 -> String
  (str objs "/batch" (stringFromInt64 k) ".o.tmp." (stringFromInt64 (procSelf)))

fn llName p: (Pair Int64 Keyed) -> String
  (str "p" (stringFromInt64 (pairFirst p)) ".ll")

fn oName p: (Pair Int64 Keyed) -> String
  (str "p" (stringFromInt64 (pairFirst p)) ".o")

fn batchArgv clang: String flags: (List String) batch: (List (Pair Int64 Keyed)) -> (List String)
  (listAppend (cons clang flags) (listAppend (list "-Wno-override-module" "-x" "ir") (listAppend (map llName batch) (list "-c"))))

fn ! writeBatch! dir: String batch: (List (Pair Int64 Keyed)) -> (Result (List String) String)
  (match (dirCreate dir)
    ((err e) (err (str "cannot create " dir ": " e)))
    ((ok _) (collect! (map (fn [(p (Pair Int64 Keyed))] -> (Result String String)
                             (let [(ll (str dir "/" (llName p)))]
                               (match (fileWrite ll (kText p)) ((err e) (err (str "cannot write " ll ": " e))) ((ok _) (ok ll)))))
                           batch))))

; (:m :ref CLI-PARTS-STABLE :do "clang writes each object of a batch under a temp name and renames it when that input compiled, so an object present in the batch directory is whole even when another input of the same clang failed; those objects still land in the store, so the next build compiles only what failed")
fn ! installBatch! objs: String dir: String batch: (List (Pair Int64 Keyed)) -> (List (Result String String))
  (map (fn [(p (Pair Int64 Keyed))] -> (Result String String)
         (let [(o (str dir "/" (oName p)))]
           (if (fileExists? o) (os/installObj! objs (kKey p) o) (err (str "clang -c wrote no object for part " (kName p))))))
       batch)

fn ! dropBatch! dir: String batch: (List (Pair Int64 Keyed)) -> Bool
  (let [(_ (map (fn [(p (Pair Int64 Keyed))] -> Bool (let [(_ (pathRemove (str dir "/" (llName p)))) (_ (pathRemove (str dir "/" (oName p))))] true)) batch))]
    (ok? (pathRemove dir)))

fn ! dropBatches! qs: (List (Pair String (List (Pair Int64 Keyed)))) -> Bool
  (listAll? (fn [(b Bool)] -> Bool b) (map (fn [(q (Pair String (List (Pair Int64 Keyed))))] -> Bool (dropBatch! (pairFirst q) (pairSecond q))) qs))

fn ! compileMisses! b: Build clang: String flags: (List String) objs: String batches: (List (List (Pair Int64 Keyed))) n: Int64 -> (Result (List String) String)
  (let [(qs (zip (map (fn [(k Int64)] -> String (batchDir objs k)) (range 0 (listLength batches))) batches))]
    (match (collect! (map (fn [(q (Pair String (List (Pair Int64 Keyed))))] -> (Result String String)
                            (match (writeBatch! (pairFirst q) (pairSecond q)) ((err e) (err e)) ((ok _) (ok (pairFirst q)))))
                          qs))
      ((err e) (do (dropBatches! qs) (err e)))
      ((ok _) (let [(jobs (map (fn [(q (Pair String (List (Pair Int64 Keyed))))] -> run/Job (run/job (batchArgv clang flags (pairSecond q)) (pairFirst q) (run/childEnv (list)))) qs))
                    (done (if (or (listEmpty? jobs) (or (<= b.deadlineNs (monotonicNs)) (not (ownerAlive? b)))) (list)
                            (withSlots! b (max 1 (min n (listLength jobs))) (fn [(slots Int64)] -> (List run/Done) (run/runPoolLimited jobs slots (ownedLimits b))))))
                    (bad (filter (fn [(d run/Done)] -> Bool (not (passed? d))) done))]
                (if (!= (listLength done) (listLength jobs))
                  (do (dropBatches! qs) (err (str "clang -c of the module parts did not run: " (if (ownerAlive? b) "deadline" "owner-gone"))))
                  (let [(installed (listFlatMap (fn [(q (Pair String (List (Pair Int64 Keyed))))] -> (List (Result String String)) (installBatch! objs (pairFirst q) (pairSecond q))) qs))
                        (_ (dropBatches! qs))]
                    (match (listHead bad)
                      ((some d) (err (failure (str "clang -c of part " (stringJoin (map kName (optionOr (listGet batches d.idx) (list))) " ")) d)))
                      ((none) (collect! installed)))))))))

fn collectFrom xs: (List (Result String String)) acc: (List String) -> (Result (List String) String)
  (match (listHead xs)
    ((none) (ok (listReverse acc)))
    ((some r) (match r ((err e) (err e)) ((ok s) (collectFrom (optionOr (listTail xs) (list)) (cons s acc))))))

fn ! collect! xs: (List (Result String String)) -> (Result (List String) String)
  (collectFrom xs (list))

fn receiptLine r: ObjLink -> String
  (str "(:build :objects " (stringFromInt64 (listLength r.objects)) " :compiled " (stringFromInt64 (listLength r.compiled)) " :reused " (stringFromInt64 (listLength r.reused))
       " :corrupt " (stringFromInt64 (listLength r.corrupt)) " :runs " (stringFromInt64 r.runs) " :parts (" (stringJoin (map (fn [(n String)] -> String (str "\"" n "\"")) (listTake r.compiled 12)) " ") "))")

; (:m :ref JAIL-SHARES-BUILD-STORE :do "a private cache that names an upstream store taking obj in CACHE/upstream.asn adopts every part object its own store lacks from <upstream>/obj before the misses are counted (os/adoptObj!: verified by size and sha256, copied, never linked or written upstream), so a worktree whose sources fit no shared CLI entry compiles only the parts that really differ; node2 2026-12-03: a jail with an empty private store compiled the whole CLI for 950 s while the shared store held 4066 objects (2.1 GB) under the same content keys. Says how many it took")
fn ! upstreamObjs b: Build -> String
  (if (and (not (stringEmpty? b.upstream)) (listContains? b.take "obj")) (objDirOf b.upstream) "")

fn ! adoptMissing! b: Build keyed: (List Keyed) -> Int64
  (let [(up (upstreamObjs b))
        (n (if (stringEmpty? up) 0
             (fold (fn [(acc Int64) (k Keyed)] -> Int64
                     (if (or (fileExists? (os/objPath b.objs k.key)) (fileExists? (os/metaPath b.objs k.key))) acc
                       (if (os/adoptObj! up b.objs k.key (procSelf)) (+ acc 1) acc)))
                   0 keyed)))
        (_ (if (> n 0) (say! (str "(:adoptObjs :n " (stringFromInt64 n) " :of " (stringFromInt64 (listLength keyed)) " :from upstream)")) true))]
    n)

; (:m :ref BUILD-CACHE :do "miss batches are compiled largest first, so with the two tokens of the build pool the biggest batch never starts last and leaves one token idle")
; (:m :ref BUILD-CACHE :do "the cached link: split the program's IR into module parts, take every part whose key the store holds verified, compile only the others through the build pool straight into the store, then link the objects in part order (the same IR always links the same objects in the same order). Returns the receipt: objects linked and which parts were compiled, reused or found corrupt")
fn ! linkCached! b: Build clang: String flags: (List String) ll: String out: String n: Int64 -> (Result ObjLink String)
  (match (fileReadString ll)
    ((err e) (err (str "cannot read " ll ": " e)))
    ((ok text) (match (cacheParts (clangIdent! b clang) flags text (inlineFor flags))
      ((err e) (err (str "cannot split " ll " by module: " e)))
      ((ok keyed) (match (dirCreate b.objs)
        ((err e) (err (str "cannot create " b.objs ": " e)))
        ((ok _) (let [(adopted (adoptMissing! b keyed))
                      (state (map (fn [(k Keyed)] -> Int64 (os/partState! b.objs k.key)) keyed))
                      (tagged (zip state keyed))
                      (misses (filter (fn [(p (Pair Int64 (Pair Int64 Keyed)))] -> Bool (> (pairFirst (pairSecond p)) 0)) (enumerate tagged)))
                      (missKeyed (listSortBy (fn [(p (Pair Int64 Keyed))] -> Int64 (- 0 (stringLength (kText p))))
                                             (map (fn [(p (Pair Int64 (Pair Int64 Keyed)))] -> (Pair Int64 Keyed) (pair (pairFirst p) (pairSecond (pairSecond p)))) misses)))
                      (batches (batchesOf missKeyed b.buckets))
                      (t0 (monotonicNs))]
                  (match (compileMisses! b clang flags b.objs batches n)
                    ((err e) (err e))
                    ((ok _) (let [(objects (map (fn [(k Keyed)] -> String (os/objPath b.objs k.key)) keyed))
                                  (r (ObjLink :objects objects
                                              :compiled (map (fn [(p (Pair Int64 Keyed))] -> String (kName p)) missKeyed) :runs (listLength batches)
                                              :reused (map (fn [(p (Pair Int64 Keyed))] -> String (kName p)) (filter (fn [(p (Pair Int64 Keyed))] -> Bool (= (pairFirst p) 0)) tagged))
                                              :corrupt (map (fn [(p (Pair Int64 Keyed))] -> String (kName p)) (filter (fn [(p (Pair Int64 Keyed))] -> Bool (= (pairFirst p) 2)) tagged))))
                                  (_ (say! (receiptLine r)))
                                  (t1 (monotonicNs))
                                  (linked (withSlots! b 1 (fn [(slots Int64)] -> (Result String String) (linkObjs! b clang flags objects (sys/baseName ll) out))))
                                  (_ (say! (str "(:linkTime :compileMs " (stringFromInt64 (/ (- t1 t0) 1000000)) " :linkMs " (stringFromInt64 (/ (- (monotonicNs) t1) 1000000)) ")")))]
                              (match linked
                                ((err e) (err e))
                                ((ok _) (ok r)))))))))))))

fn tmpOwner name: String -> Int64
  (optionOr (stringToInt64 (optionOr (listLast (stringSplit name ".tmp.")) "")) 0)

; (:m :ref BUILD-CACHE :do "another build is in flight when a lease of a live pid other than self is held, or a live tmp.PID build dir of another pid exists; it may hold any object, so then the sweep removes nothing but tmp files of dead pids")
fn ! othersBuilding? cache: String self: Int64 -> Bool
  (or (listAny? (fn [(n String)] -> Bool (let [(pid (optionOr (stringToInt64 (optionOr (listLast (stringSplit n "@")) "")) 0))] (and (!= pid self) (nc/alive? pid))))
                (resultOr (dirList (str cache "/leases")) (list)))
      (listAny? (fn [(n String)] -> Bool (let [(pid (if (stringStartsWith? n "tmp.") (optionOr (stringToInt64 (optionOr (stringSlice n 4 (stringLength n)) "")) 0) 0))] (and (!= pid self) (nc/alive? pid))))
                (resultOr (dirList cache) (list))))

fn metaKey name: String -> String
  (optionOr (stringSlice name 0 (- (stringLength name) 5)) "")

; (:m :ref BUILD-CACHE :do "the object store is held under capBytes by last use (the meta file's mtime, touched at every hit): oldest first, an entry goes only when it is older than minAgeNs and no other build is in flight; a tmp object whose pid is dead always goes. Returns the count of entries and tmp files removed")
fn ! sweepObjectsAs! cache: String objs: String capBytes: Int64 minAgeNs: Int64 self: Int64 -> Int64
  (let [(names (resultOr (dirList objs) (list)))
        (deadTmp (listLength (filter (fn [(n String)] -> Bool (and (stringContains? n ".tmp.") (and (not (nc/alive? (tmpOwner n))) (ok? (pathRemove (str objs "/" n)))))) names)))]
    (if (othersBuilding? cache self)
      deadTmp
      (let [(now (nowNs))
            (metas (filter (fn [(n String)] -> Bool (stringEndsWith? n ".meta")) names))
            (entries (map (fn [(n String)] -> (Pair String (Pair Int64 Int64))
                            (let [(k (metaKey n))
                                  (m (os/statOf (os/metaPath objs k)))
                                  (o (os/statOf (os/objPath objs k)))]
                              (pair k (pair (pairSecond m) (+ (max 0 (pairFirst m)) (max 0 (pairFirst o)))))))
                          metas))
            (total (fold (fn [(acc Int64) (e (Pair String (Pair Int64 Int64)))] -> Int64 (+ acc (pairSecond (pairSecond e)))) 0 entries))
            (oldestFirst (listSortBy (fn [(e (Pair String (Pair Int64 Int64)))] -> Int64 (pairFirst (pairSecond e))) entries))
            (swept (fold (fn [(acc (Pair Int64 Int64)) (e (Pair String (Pair Int64 Int64)))] -> (Pair Int64 Int64)
                           (if (and (> (pairFirst acc) capBytes) (> (- now (pairFirst (pairSecond e))) minAgeNs))
                             (do (os/dropObj! objs (pairFirst e)) (pair (- (pairFirst acc) (pairSecond (pairSecond e))) (+ (pairSecond acc) 1)))
                             acc))
                         (pair total 0) oldestFirst))]
        (+ deadTmp (pairSecond swept)))))

fn ! sweepObjects! cache: String capBytes: Int64 minAgeNs: Int64 -> Int64
  (sweepObjectsAs! cache (objDirOf cache) capBytes minAgeNs (procSelf))
