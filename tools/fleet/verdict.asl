(module asl-tools/fleet/verdict
  :x [rowExecuted rowRefuted rowKind rowBy linesOf cliDigest reachFiles! runnerDigest! classOf! classesOf! keyIn keyOf! keyFrom cacheDir runtimeArtifacts Facts Outcome outcomeOf digestOf runnerOf runnerWith storeDirIn rowPath leasePath fieldOf rowText rowOutcome! recordIn! mergeRow! takeRecordLock! lookupIn! errorsOf intField factsIn! startOf! leaseHeld? leaseIn! releaseIn! awaitIn! record! lookup! lease! Verdict fileDigest callArgs mentionedFiles dirOf dynamicDirPrefixes mentionedDirs walkDir closureFiles closureDigest Toolchain toolchainOf toolchainProbeCommand probeToolchain! toolchainHeader keyWithToolchain clangPath! clangStamp! toolchainMemoDir racy? writeMemo! libcWitnesses memoToolchain! probeToolchainOnce! cacheKey cachePath serialize deserialize readVerdictIn writeVerdictIn exportVerdict! importInto! spawnAtoms spawnsText? dirLines storeCap storeFloorNs pruneIntervalNs verdictKey? lockHeld? takePruneLock! verdictStamps pruneDir! pruneDue! pruneBounded! touchVerdictIn! reusable? flakyListed? reuseVerdictIn! testKey writeRefutesIn! refutesIn scanAtoms scansText? reusableFiles? evictVerdictIn! writeAtomic! ]
  :i [(asl-tools/testImpact :a ti) (asl-tools/fleet/run :a fr) (asl-tools/fleet/graph :a gr) (asl-cli/cliClosure :a cc)])

; (:m :ref VERDICT-ONE-MODEL :do "the verdict model on the asl side so asl/tools and tools/fleet share one key, one classifier and one store without asl/ importing tools/: it knows facts, outcomes, rows, leases and a key from an already computed closure digest; graphs and suite classes stay with the fleet tools")
; (:m :ref VERDICT-ONE-MODEL :do "the key of a run from its parts: CLS pure|spawn|tree|check, CLOSURE the digest of what the run read, RUNNER R, CLI the CLI closure digest; pure and check key on R, spawn and tree on R and CLI")
; (:m :ref SPAWN-CLASS-CLI :do "C joins only a cli or tree key: a spawn suite starts other programs, not the CLI, so a CLI source change keeps its key; it keys on R and its own marker so it never shares a pure key")
fn keyFrom cls: String suite: String closure: String runner: String cli: String -> String
  (let [(by (cond ((or (= cls "pure") (= cls "check")) runner)
                  ((= cls "spawn") (str runner "+spawn"))
                  (else (str runner "+" cli))))]

    (bytesSha256 (stringToBytes (str "v1\n" (if (= cls "check") "check" "suite") "\n" suite "\n" closure "\n" by))))

fn ! cacheDir -> String
  (optionOr (envGet "ASL_FLEET_CACHE") (str (optionOr (envGet "HOME") ".") "/.asl/run/fleetCache"))

fn runtimeArtifacts -> (List String)
  (list "asl/host/out/asl-host" "asl/host/out/libaslrt.a" "asl/host/out/libaslrt-asan.a")

; (:m :ref VERDICT-ONE-MODEL :do "one verdict model for every runner: keyIn! names a run by its kind, suite, closure content and runner, outcomeOf is the only classifier of a finished run, record! lookup! lease! are the one store; closure is a sorted (path blob) list from the graph, so equal sources share a key whatever build dir or worktree runs them; a pure suite keys on the test-verb runner R, a suite that can start a process also on the CLI import closure C, a whole-tree suite on the git tree id")
(schema Facts
  (:f suite String)
  (:f started Bool)
  (:f observed Bool)
  (:f exit Int64)
  (:f executed Int64)
  (:f declared Int64)
  (:f refuted Int64 :default 0)
  (:f baseExecuted Int64)
  (:f errors (List String))
  (:f killedBy String)
  (:f solo Bool)
  (:f ms Int64)
  (:f by String))

(schema Outcome
  (:f kind String)
  (:f why String)
  (:f executed Int64 :default -1))

fn outcomeOf f: Facts -> Outcome
  (let [(limit (or (= f.killedBy "suiteLimit") (and (= f.killedBy "none") (= f.exit 124))))
        (killed (or (listContains? (list "deadline" "signal" "descendantLimit" "poolLimit") f.killedBy)
                    (and (= f.killedBy "none") (or (= f.exit 125) (>= f.exit 128)))))
        (errorLine (not (listEmpty? f.errors)))]
    (cond
      ((or (not f.started) (not f.observed)) (Outcome :kind "unknown" :why "unobserved"))
      (killed (Outcome :kind "infra" :why "killed"))
      ((and limit (not f.solo)) (Outcome :kind "infra" :why "suiteLimit"))
      (limit (Outcome :kind "red" :why "timeout"))
      ((and (!= f.exit 0) (and (= f.executed 0) (not errorLine))) (Outcome :kind "infra" :why "launch"))
      ((and (= f.exit 0) (= f.executed 0)) (Outcome :kind "red" :why "vacuous"))
      ((!= f.exit 0) (Outcome :kind "red" :why "failed"))
      (errorLine (Outcome :kind "red" :why "errorLine"))
      ((and (>= f.declared 0) (!= f.executed f.declared)) (Outcome :kind "red" :why "assertLoss"))
      ((and (>= f.baseExecuted 0) (< f.executed f.baseExecuted)) (Outcome :kind "red" :why "assertLoss"))
      (else (Outcome :kind "pass" :why "ok"))))

fn digestOf lines: (List String) -> String
  (bytesSha256 (stringToBytes (stringJoin lines "\n")))

; (:m :ref VERDICT-ONE-MODEL :do "R from its parts: toolchain header and the digest of every host artifact and every file of the test-verb reach, read from ROOT")
fn ! runnerOf root: String header: String files: (List String) -> String
  (digestOf (cons header (map (fn [(p String)] -> String (str p ":" (match (fileReadBytes (str root "/" p)) ((ok b) (bytesSha256 b)) ((err _) "absent")))) (listSort (ti/listUnique files)))))

; (:m :ref VERDICT-ONE-MODEL :do "R: the host artifacts (asl-host, libaslrt) and the test-verb reach; they are in R, not in any suite closure digest, so one host change moves every key once")
fn ! runnerWith root: String header: String reach: (List String) -> String
  (runnerOf root header (listAppend (runtimeArtifacts) reach))

fn storeDirIn base: String -> String
  (str base "/v")

fn rowPath base: String key: String -> String
  (str (storeDirIn base) "/" key ".asn")

fn leasePath base: String key: String -> String
  (str (storeDirIn base) "/" key ".run")

fn fieldOf row: String name: String -> String
  (let [(mark (str " :" name " "))]
    (match (stringIndexOf row mark)
      ((none) "")
      ((some i) (let [(rest (optionOr (stringSlice row (+ i (stringLength mark)) (stringLength row)) ""))
                      (cut (fn [(c String)] -> Int64 (optionOr (stringIndexOf rest c) (stringLength rest))))]
                  (optionOr (stringSlice rest 0 (min (cut " ") (cut ")"))) "")))))

fn rowText key: String o: Outcome f: Facts flaky: Bool infraN: Int64 at: Int64 -> String
  (str "(:v :key " key " :kind suite :suite " f.suite " :outcome " o.kind " :why " o.why " :exit " f.exit " :executed " f.executed " :refuted " f.refuted " :declared " f.declared
       " :ms " f.ms " :infraN " infraN " :solo " (if f.solo "true" "false") " :flaky " (if flaky "true" "false") " :at " at " :by " (if (stringEmpty? f.by) "none" f.by)
       " :errors (" (stringJoin (map (fn [(e String)] -> String (str "\"" (stringReplace (stringReplace e "\"" "'") "\n" " ") "\"")) f.errors) " ") "))")

fn ! rowOutcome! base: String key: String -> (Option String)
  (match (fileReadString (rowPath base key))
    ((err _) (none))
    ((ok row) (some row)))

; (:m :ref VERDICT-ONE-MODEL :do "one row per key, atomic rename; a pass or red replaces infra, infra never replaces a pass or red (it only counts), pass against red at one key sets flaky and lists the suite in the flakyCounts file the readers already use; unknown writes nothing")
; (:m :ref VERDICT-ONE-MODEL :do "the read-merge-write of one row runs under <key>.rec, taken exclusive and reclaimed from a dead holder, so two recorders cannot lose a row; a lock not won in two seconds records nothing and reports unknown recordLock, never a guess")
fn ! recordIn! base: String key: String f: Facts -> Outcome
  (let [(_ (dirCreate (storeDirIn base)))
        (lock (str (storeDirIn base) "/" key ".rec"))]
    (if (not (takeRecordLock! lock 40)) (Outcome :kind "unknown" :why "recordLock")
      (let [(o (mergeRow! base key f))
            (_ (pathRemove lock))]
        o)))

fn ! mergeRow! base: String key: String f: Facts -> Outcome
  (let [(o (outcomeOf f))
        (old (rowOutcome! base key))
        (oldKind (match old ((some r) (fieldOf r "outcome")) ((none) "")))
        (oldInfra (match old ((some r) (optionOr (stringToInt64 (fieldOf r "infraN")) 0)) ((none) 0)))
        (oldFlaky (match old ((some r) (= (fieldOf r "flaky") "true")) ((none) false)))
        (at (/ (nowNs) 1000000))
        (dir (storeDirIn base))
        (put (fn [(text String)] -> Bool (and (ok? (dirCreate dir)) (writeAtomic! (rowPath base key) text))))]
    (cond
      ((= o.kind "unknown") o)
      ((and (= o.kind "infra") (or (= oldKind "pass") (= oldKind "red"))) o)
      ((= o.kind "infra") (do (put (rowText key o f oldFlaky (+ oldInfra 1) at)) o))
      (else
        (let [(flaky (or oldFlaky (and (!= oldKind "") (and (!= oldKind "infra") (!= oldKind o.kind)))))
              (_ (put (rowText key o f flaky oldInfra at)))
              (_ (if (and flaky (not (flakyListed? base f.suite)))
                   (ok? (fileAppend (str base "/flakyCounts") (str "1 " f.suite "\n")))
                   false))]
          o))))

fn ! takeRecordLock! path: String tries: Int64 -> Bool
  (let [(mine (str (procSelf) "\t" (startOf! (procSelf))))]
    (match (fileCreateExclusive path mine)
      ((ok _) true)
      ((err _) (cond
                 ((<= tries 0) false)
                 ((leaseHeld? path) (do (sleepMs 50) (takeRecordLock! path (- tries 1))))
                 (else (do (pathRemove path) (takeRecordLock! path (- tries 1))))))))

; (:m :ref VERDICT-ONE-MODEL :do "no row is unknown; a flaky row is unknown too, so a runner always reruns it and it never vouches")
fn ! lookupIn! base: String key: String -> Outcome
  (match (rowOutcome! base key)
    ((none) (Outcome :kind "unknown" :why "noRow"))
    ((some r) (if (= (fieldOf r "flaky") "true") (Outcome :kind "unknown" :why "flaky")
                (Outcome :kind (fieldOf r "outcome") :why (fieldOf r "why") :executed (optionOr (stringToInt64 (fieldOf r "executed")) -1)))))

fn errorsOf row: String -> (List String)
  (match (stringIndexOf row " :errors (")
    ((none) (list))
    ((some i)
      (let [(rest (optionOr (stringSlice row (+ i 10) (stringLength row)) ""))
            (body (stringTrim (optionOr (stringSlice rest 0 (max 0 (- (stringLength rest) 2))) "")))]
        (if (stringEmpty? body) (list) (map (fn [(e String)] -> String (stringReplace e "\"" "")) (stringSplit body "\" \""))))))

fn intField row: String name: String -> Int64
  (optionOr (stringToInt64 (fieldOf row name)) 0)

; (:m :ref V4-COMPARE :do "the facts of the stored row of a key, for a runner that reuses a verdict and prints its exit, executed count, errors and the runner that wrote it; none when there is no row")
fn ! factsIn! base: String key: String -> (Option Facts)
  (match (rowOutcome! base key)
    ((none) (none))
    ((some r)
      (some (Facts :suite (fieldOf r "suite") :started true :observed true :exit (intField r "exit") :executed (intField r "executed") :refuted (intField r "refuted")
                   :declared (intField r "declared") :baseExecuted -1 :errors (errorsOf r) :killedBy "none"
                   :solo (= (fieldOf r "solo") "true") :ms (intField r "ms") :by (fieldOf r "by")))))

; (:m :ref VERDICT-ONE-MODEL :do "accessors over the text of a stored row, so no caller parses row text itself: a reused pass prints the executed and refuted counts of the run that wrote it, the outcome kind and who wrote it")
fn rowExecuted row: String -> Int64
  (intField row "executed")

fn rowRefuted row: String -> Int64
  (intField row "refuted")

fn rowKind row: String -> String
  (fieldOf row "outcome")

fn rowBy row: String -> String
  (fieldOf row "by")

fn ! startOf! pid: Int64 -> String
  (stringTrim (resultOr (fr/shellOut (str "ps -o lstart= -p " pid) 5000) ""))

fn ! leaseHeld? path: String -> Bool
  (match (fileReadString path)
    ((err _) false)
    ((ok text) (let [(parts (stringSplit (stringTrim text) "\t"))]
                 (match (stringToInt64 (optionOr (listHead parts) ""))
                   ((none) false)
                   ((some pid) (and (> pid 1) (and (resultOr (procAlive? pid) false)
                                                   (= (startOf! pid) (stringJoin (optionOr (listTail parts) (list)) "\t")))))))))

; (:m :ref VERDICT-ONE-MODEL :do "<key>.run is created exclusive with pid and process start before a run; a dead holder or a reused pid (start differs) is reclaimed; the taker runs, any other taker awaits the row")
fn ! leaseIn! base: String key: String -> Bool
  (let [(path (leasePath base key))
        (mine (str (procSelf) "\t" (startOf! (procSelf))))
        (_ (dirCreate (storeDirIn base)))]
    (match (fileCreateExclusive path mine)
      ((ok _) true)
      ((err _) (if (leaseHeld? path) false
                 (do (pathRemove path) (ok? (fileCreateExclusive path mine)))))))

fn ! releaseIn! base: String key: String -> Bool
  (ok? (pathRemove (leasePath base key)))

; (:m :ref VERDICT-ONE-MODEL :do "wait for the row of a key another runner holds, at most LIMITMS; a lease that is gone or dead ends the wait at once as unknown so the caller can take it, a wait past the limit is unknown too, never a verdict")
fn ! awaitIn! base: String key: String limitMs: Int64 -> Outcome
  (let [(o (lookupIn! base key))]
    (cond
      ((!= o.kind "unknown") o)
      ((= o.why "flaky") o)
      ((not (leaseHeld? (leasePath base key))) (Outcome :kind "unknown" :why "leaseFree"))
      ((<= limitMs 0) (Outcome :kind "unknown" :why "waitLimit"))
      (else (do (sleepMs 200) (awaitIn! base key (- limitMs 200))))))

fn ! record! key: String f: Facts -> Outcome
  (recordIn! (cacheDir) key f)

fn ! lookup! key: String -> Outcome
  (lookupIn! (cacheDir) key)

fn ! lease! key: String -> Bool
  (leaseIn! (cacheDir) key)

; (:m :ref FLEET-CACHE-KEY :do "two soundness gaps in the closure a suite's cache key was keyed on: (1) a suite reading a file through a dynamically built path, e.g. (fileReadString (str \"tests/golden/\" name \".ll\")), was invisible to the marker-text scan below, which only catches a literal marker-then-quote; mentionedDirs/walkDir now recover the literal directory prefix before the first dynamic segment and fold in every file under it, so any file added to or changed in that directory invalidates the cache even though no single call site names it; (2) the key only ever hashed the native CLI binary compare.asl itself invoked, never the stage-0 host or runtime libs a suite's own shell commands link against directly (asl/host/out/asl-host, libaslrt.a, libaslrt-asan.a, as nativeRunTest.asl's clang -x ir ... extra does) -- runtimeArtifacts is now folded into every suite's digest unconditionally, the smallest sound rule for a dependency every native-codegen suite can reach without ever naming it in a fileRead* call")
(schema Verdict
  (:f exit Int64)
  (:f executed Int64)
  (:f errors (List String)))

fn ! fileDigest path: String -> String
  (match (fileReadBytes path)
    ((ok b) (bytesSha256 b))
    ((err e) (str "absent:" e)))

fn ! callArgs source: String marker: String -> (List String)
  (map (fn [(chunk String)] -> String (optionOr (listHead (stringSplit chunk "\"")) ""))
       (optionOr (listTail (stringSplit source (str marker " \""))) (list)))

fn ! mentionedFiles source: String -> (List String)
  (ti/listUnique (fold (fn [(acc (List String)) (marker String)] -> (List String) (listAppend acc (callArgs source marker)))
                       (list) (list "fileReadString" "fileRead" "fileReadBytes")))

fn dirOf path: String -> String
  (stringJoin (listReverse (optionOr (listTail (listReverse (stringSplit path "/"))) (list))) "/")

fn ! dynamicDirPrefixes source: String marker: String -> (List String)
  (map (fn [(chunk String)] -> String (optionOr (listHead (stringSplit chunk "\"")) ""))
       (optionOr (listTail (stringSplit source (str marker " (str \""))) (list)))

fn ! mentionedDirs source: String -> (List String)
  (ti/listUnique (filter (fn [(d String)] -> Bool (and (not (stringEmpty? d)) (stringContains? d "/")))
    (map dirOf (fold (fn [(acc (List String)) (marker String)] -> (List String) (listAppend acc (dynamicDirPrefixes source marker)))
                     (list) (list "fileReadString" "fileRead" "fileReadBytes")))))

fn ! walkDir root: String rel: String -> (List String)
  (match (dirList (str root "/" rel))
    ((err _) (list))
    ((ok names)
      (fold (fn [(acc (List String)) (name String)] -> (List String)
              (let [(path (str rel "/" name))]
                (match (dirList (str root "/" path))
                  ((ok _) (listAppend acc (walkDir root path)))
                  ((err _) (listAppend acc (list path))))))
            (list) (listSort names))))

fn ! closureFiles root: String path: String seen: (List String) -> (List String)
  (if (listContains? seen path) seen
    (let [(full (str root "/" path))]
      (if (not (fileExists? full)) (listAppend seen (list path))
        (let [(source (resultOr (fileReadString full) ""))
              (names (ti/headerImports (ti/headerOf source)))
              (imported (map (fn [(n String)] -> String (str n ".asl")) names))
              (mentioned (filter (fn [(p String)] -> Bool (and (not (stringEmpty? p)) (fileExists? (str root "/" p)))) (mentionedFiles source)))
              (dynamic (fold (fn [(acc (List String)) (d String)] -> (List String) (listAppend acc (walkDir root d))) (list) (mentionedDirs source)))
              (withSelf (listAppend seen (list path)))]
          (fold (fn [(acc (List String)) (p String)] -> (List String) (closureFiles root p acc)) withSelf
                (listAppend imported (listAppend mentioned dynamic)))))))

fn ! closureDigest root: String path: String -> String
  (let [(files (listSort (ti/listUnique (closureFiles root path (list)))))]
    (bytesSha256 (stringToBytes (stringJoin (map (fn [(p String)] -> String (str p ":" (fileDigest (str root "/" p)))) files) "\n"))))

(schema Toolchain
  (:f triple String)
  (:f libc String)
  (:f clang String)
  (:f digest String))

fn toolchainOf triple: String libc: String clang: String binaryDigest: String -> Toolchain
  (Toolchain :triple triple :libc libc :clang clang
             :digest binaryDigest)

fn toolchainProbeCommand -> String
  (str "clang -print-target-triple 2>/dev/null || echo absent; "
       "clang -v 2>&1 | head -1 | grep . || echo absent; "
       "if [ \"$(uname -s)\" = Darwin ]; then echo libSystem-$(sw_vers -productVersion); else ldd --version 2>&1 | head -1; fi; "
       "command -v clang || echo absent")

fn ! probeToolchain! -> Toolchain
  (let [(lines (stringLines (resultOr (fr/shellOut (toolchainProbeCommand) 15000) "")))
        (at (fn [(i Int64)] -> String (stringTrim (optionOr (listGet lines i) "absent"))))
        (bin (at 3))]
    (toolchainOf (at 0) (at 2) (at 1) (if (= bin "absent") bin (fileDigest bin))))

fn toolchainHeader t: Toolchain -> String
  (str t.triple "\t" t.libc "\t" t.clang "\t" t.digest)

; (:m :ref VERDICT-ONE-MODEL :do "a verdict is only valid for the toolchain that produced it: target triple, libc, clang version and a digest of the clang binary are folded into the key, so a verdict computed on another triple or compiler can never hit a local key")
fn keyWithToolchain closureHash: String cliHash: String t: Toolchain -> String
  (bytesSha256 (stringToBytes (str closureHash "\n" cliHash "\n" t.triple "\n" t.libc "\n" t.clang "\n" t.digest)))

; (:m :ref VERDICT-ONE-MODEL :do "cacheKey runs once per suite and the probe spawns a shell and clang, so the probed Toolchain is memoized one file per clang path under a cache dir, stamped with that clang's size and mtimeNs read by fileStat (no spawn); a changed stamp reprobes and overwrites the same file, so the dir holds one file per clang path and nothing is keyed by pid; the probe is a closure so a test can count calls")
fn ! clangPath! -> String
  (optionOr (listHead (filter (fn [(p String)] -> Bool (fileExists? p))
                              (map (fn [(d String)] -> String (str d "/clang"))
                                   (stringSplit (optionOr (envGet "PATH") "") ":"))))
            "absent")

fn ! clangStamp! path: String -> String
  (match (fileStat path)
    ((err _) "absent")
    ((ok st) (str st.size ":" st.mtimeNs)))

fn ! toolchainMemoDir -> String
  (str (cacheDir) "/toolchain")

; (:m :ref VERDICT-ONE-MODEL :do "file mtimes move in kernel ticks (node2 kernel 6.8: about 4 ms, two writes in one tick share mtimeNs), so size and mtime cannot see a same-size rewrite in the tick the memo was written; as git does for a racily clean index entry, a memo whose clang mtime is not older than the memo file itself also stores the clang content digest and is trusted only while that digest matches; a matching read rewrites the memo, which drops the digest once the tick has passed")
fn ! racy? clang: String file: String -> Bool
  (match (fileStat clang)
    ((err _) false)
    ((ok c) (match (fileStat file) ((err _) true) ((ok m) (>= c.mtimeNs m.mtimeNs)))))

fn ! writeMemo! file: String stamp: String clang: String t: Toolchain -> Toolchain
  (let [(_ (fileWrite file (str stamp "\n" (toolchainHeader t) "\n")))
        (digest (if (racy? clang file) (fileDigest clang) ""))
        (_ (if (stringEmpty? digest) false (let [(_ (fileWrite file (str stamp "\n" (toolchainHeader t) "\n" digest "\n")))] true)))]
    t)

; (:m :ref MAIN-RED-SWEEP :do "the files whose change means the probed libc line may have changed: ldd on Linux, the system version list on macOS; the memo stamp covers them, because a memo stamped by clang alone kept the libc line of 2026-10-29 on node2 after a glibc package update, so a process reading the memo and one probing afresh computed different verdict keys (trainRecordOnDoneTest red there)")
fn libcWitnesses -> (List String)
  (list "/usr/bin/ldd" "/System/Library/CoreServices/SystemVersion.plist")

fn ! memoToolchain! dir: String clang: String witnesses: (List String) probe: (Fn [] Toolchain) -> Toolchain
  (let [(file (str dir "/" (bytesSha256 (stringToBytes clang))))
        (stamp (stringJoin (map clangStamp! (cons clang witnesses)) " "))
        (lines (stringLines (resultOr (fileReadString file) "")))
        (fields (stringSplit (optionOr (listGet lines 1) "") "\t"))
        (stored (optionOr (listGet lines 2) ""))]
    (if (and (= (optionOr (listHead lines) "") stamp) (= (listLength fields) 4) (or (stringEmpty? stored) (= stored (fileDigest clang))))
      (let [(t (Toolchain :triple (optionOr (listGet fields 0) "") :libc (optionOr (listGet fields 1) "") :clang (optionOr (listGet fields 2) "") :digest (optionOr (listGet fields 3) "")))]
        (if (stringEmpty? stored) t (writeMemo! file stamp clang t)))
      (let [(t (probe))
            (_ (dirCreate dir))]
        (writeMemo! file stamp clang t))))

fn ! probeToolchainOnce! -> Toolchain
  (memoToolchain! (toolchainMemoDir) (clangPath!) (libcWitnesses) (fn [] -> Toolchain (probeToolchain!)))

fn ! cacheKey closureHash: String cliHash: String -> String
  (keyWithToolchain closureHash cliHash (probeToolchainOnce!))

fn ! cachePath key: String -> String
  (str (cacheDir) "/" key)

fn serialize v: Verdict -> String
  (str v.exit "\t" v.executed "\n" (stringJoin v.errors "\n"))

fn deserialize text: String -> Verdict
  (let [(lines (stringLines text))
        (head (optionOr (listHead lines) "0\t0"))
        (fields (stringSplit head "\t"))
        (exit (optionOr (stringToInt64 (optionOr (listGet fields 0) "0")) 0))
        (executed (optionOr (stringToInt64 (optionOr (listGet fields 1) "0")) 0))
        (rest (optionOr (listTail lines) (list)))]
    (Verdict :exit exit :executed executed :errors (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) rest)))

; (:m :ref TRAIN-BLAME-PHASE-COST :do "readVerdict and writeVerdict over an explicit cache dir, so a caller that holds the dir as data (the blame phase's base cache, a test with its own scratch) reads and writes the same key files the env-selected dir holds")
fn ! readVerdictIn dir: String key: String -> (Option Verdict)
  (match (fileReadString (str dir "/" key))
    ((err _) (none))
    ((ok text) (some (deserialize text))))

fn ! writeVerdictIn dir: String key: String v: Verdict -> Bool
  (match (dirCreate dir)
    ((err _) false)
    ((ok _) (match (fileWrite (str dir "/" key) (serialize v)) ((ok _) true) ((err _) false))))

; (:m :ref VERDICT-ONE-MODEL :do "verdicts travel between nodes as files named by key under an export dir, first line the producing toolchain header; the importing node copies only files whose header equals its own toolchain, so a foreign-triple verdict is never placed where readVerdict looks")
fn ! exportVerdict! exportDir: String key: String t: Toolchain v: Verdict -> Bool
  (match (dirCreate exportDir)
    ((err _) false)
    ((ok _) (match (fileWrite (str exportDir "/" key) (str (toolchainHeader t) "\n" (serialize v))) ((ok _) true) ((err _) false))))

fn ! importInto! exportDir: String cacheRoot: String t: Toolchain -> Int64
  (match (dirList exportDir)
    ((err _) 0)
    ((ok names)
      (fold (fn [(n Int64) (name String)] -> Int64
              (match (fileReadString (str exportDir "/" name))
                ((err _) n)
                ((ok text)
                  (let [(lines (stringLines text))
                        (head (optionOr (listHead lines) ""))
                        (body (stringJoin (optionOr (listTail lines) (list)) "\n"))]
                    (if (and (= head (toolchainHeader t)) (ok? (dirCreate cacheRoot)))
                      (match (fileWrite (str cacheRoot "/" name) body) ((ok _) (+ n 1)) ((err _) n))
                      n)))))
            0 names)))

; (:m :ref SUITE-CACHE-HITRATE :do "the cache key named the whole native CLI build (cli-<digest of 230 sources>) for every suite, so one merge touching any CLI source (15 of 56 node2 trains, 2026-11-22) voided the whole cache; a suite is run by the test verb of the CLI, so what can change its verdict is the files that verb reaches, the toolchain roots, every non-.asl dep and the clang version (the same split nativeCli testPinned? keeps a CLI by), plus the rest of the CLI only when the suite can start a process, because only then it can run another verb; coreSalt digests that core from the build dir's own source copies and falls back to the full salt whenever the dir, its deps or roots, a reached file or a copy is unreadable, so the narrower key is never used on a guess")
fn spawnAtoms -> (List String)
  (list "processRun" "processSpawn" "procSpawnv" "procExecv" "execCmd")

fn spawnsText? text: String -> Bool
  (listAny? (fn [(a String)] -> Bool (stringContains? text a)) (spawnAtoms))

fn ! dirLines dir: String name: String -> (List String)
  (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines (resultOr (fileReadString (str dir "/" name)) "")))

; (:m :ref ASL-RESULT-STORE :do "the verdict dir grew without bound (node2 41984 files, mac 61000, 2026-11-25); the prune keeps at most storeCap entries by least recent use (a hit touches its entry, the mtime is the use stamp), never removes one younger than the floor age even over the cap, and runs under dir/prune.lock so two pruners never walk one dir; adopted: cap 20000 entries, floor 7 days, at most once per hour")
fn storeCap -> Int64
  20000

fn storeFloorNs -> Int64
  604800000000000

fn pruneIntervalNs -> Int64
  3600000000000

fn verdictKey? name: String -> Bool
  (and (= (stringLength name) 64) (not (stringContains? name ".")))

fn ! lockHeld? lock: String -> Bool
  (match (fileReadString lock)
    ((err _) false)
    ((ok text) (match (stringToInt64 (stringTrim text))
                 ((some pid) (and (> pid 1) (resultOr (procAlive? pid) false)))
                 ((none) false))))

fn ! takePruneLock! lock: String -> Bool
  (match (fileCreateExclusive lock (stringFromInt64 (procSelf)))
    ((ok _) true)
    ((err _) (if (lockHeld? lock) false
               (do (pathRemove lock)
                   (ok? (fileCreateExclusive lock (stringFromInt64 (procSelf))))))))

fn ! verdictStamps dir: String -> (List (Pair Int64 String))
  (fold (fn [(acc (List (Pair Int64 String))) (n String)] -> (List (Pair Int64 String))
          (if (not (verdictKey? n)) acc
            (match (fileStat (str dir "/" n))
              ((ok st) (if st.isDir acc (listAppend acc (list (pair st.mtimeNs n)))))
              ((err _) acc))))
        (list) (resultOr (dirList dir) (list)))

; (:m :ref ASL-RESULT-STORE :do "removes the least recently used entries beyond cap, oldest first, skipping every entry whose last use is within minAgeNs of now; returns the number removed; only 64-character key files are candidates, so the toolchain memo dir, flakyCounts and every other state file stay")
fn ! pruneDir! dir: String cap: Int64 minAgeNs: Int64 now: Int64 -> Int64
  (let [(lock (str dir "/prune.lock"))]
    (if (not (takePruneLock! lock)) 0
      (let [(stamps (listSortBy (fn [(p (Pair Int64 String))] -> Int64 (pairFirst p)) (verdictStamps dir)))
            (excess (- (listLength stamps) cap))
            (victims (if (<= excess 0) (list)
                       (listTake (filter (fn [(p (Pair Int64 String))] -> Bool (>= (- now (pairFirst p)) minAgeNs)) stamps) excess)))
            (removed (fold (fn [(n Int64) (p (Pair Int64 String))] -> Int64 (if (ok? (pathRemove (str dir "/" (pairSecond p)))) (+ n 1) n)) 0 victims))
            (_ (pathRemove lock))]
        removed)))

fn ! pruneDue! dir: String intervalNs: Int64 now: Int64 -> Bool
  (match (fileStat (str dir "/pruned"))
    ((ok st) (>= (- now st.mtimeNs) intervalNs))
    ((err _) true))

; (:m :ref ASL-RESULT-STORE :do "the call a writer makes after a write: prunes at most once per interval, marked by dir/pruned, so a train or test run pays the directory walk once an hour")
fn ! pruneBounded! dir: String cap: Int64 minAgeNs: Int64 intervalNs: Int64 now: Int64 -> Int64
  (if (not (pruneDue! dir intervalNs now)) 0
    (do (fileWrite (str dir "/pruned") "") (pruneDir! dir cap minAgeNs now)))

fn ! touchVerdictIn! dir: String key: String -> Bool
  (ok? (fileUtime (str dir "/" key) (nowNs)))

fn reusable? v: Verdict -> Bool
  (and (= v.exit 0) (and (> v.executed 0) (listEmpty? v.errors)))

fn ! flakyListed? dir: String path: String -> Bool
  (listAny? (fn [(l String)] -> Bool (stringEndsWith? (stringTrim l) (str " " path))) (stringLines (resultOr (fileReadString (str dir "/flakyCounts")) "")))

; (:m :ref VERDICT-ONE-MODEL :do "asl test of an unchanged suite reuses a pass: a hit is a verdict under the key that is green by the train's rule (exit 0, executed above 0), has no error line and whose path is not in the dir's flakyCounts; a hit touches the entry for the LRU; anything else runs, and only a green run is written, so a fail is never stored as a pass and never replaces one")
fn ! reuseVerdictIn! dir: String key: String path: String -> (Option Verdict)
  (if (flakyListed? dir path) (none)
    (match (readVerdictIn dir key)
      ((none) (none))
      ((some v) (if (reusable? v) (do (touchVerdictIn! dir key) (some v)) (none)))))

; (:m :ref VERDICT-ONE-MODEL :do "key of a suite run: sourceDigest names what the suite binary was built from and read at run time, the salt is the full CLI identity when the suite can start a process and empty otherwise, the toolchain half is cacheKey's")
fn ! testKey sourceDigest: String salt: String -> String
  (cacheKey (bytesSha256 (stringToBytes (str "test\n" sourceDigest))) salt)

; (:m :ref VERDICT-ONE-MODEL :do "a cached pass prints the line a run prints, assertions and refutations apart, so the verdict header carries the refutation count as a third tab field; deserialize reads the first two fields and ignores the rest, so every other reader of the dir is unaffected")
fn ! writeRefutesIn! dir: String key: String executed: Int64 refutes: Int64 -> Bool
  (match (dirCreate dir)
    ((err _) false)
    ((ok _) (ok? (fileWrite (str dir "/" key) (str "0\t" executed "\t" refutes "\n")))))

fn ! refutesIn dir: String key: String -> Int64
  (let [(head (optionOr (listHead (stringLines (resultOr (fileReadString (str dir "/" key)) ""))) ""))]
    (optionOr (stringToInt64 (optionOr (listGet (stringSplit head "\t") 2) "0")) 0))

; (:m :ref VERDICT-ONE-MODEL :do "a suite that scans the tree or starts a process reads inputs no closure digest names (testScratchHomeLintTest lists git ls-files, so an edit of any unrelated tracked file can turn it red); such a suite is never reused: its compiled files, or an unreadable .asl among them, carry a spawn or a scan atom")
fn scanAtoms -> (List String)
  (list "ls-files" "gitRun" "fileList" "dirList" "shellOut" "runShell" "walkDir" "findFiles")

fn scansText? text: String -> Bool
  (or (spawnsText? text) (listAny? (fn [(a String)] -> Bool (stringContains? text a)) (scanAtoms)))

fn ! reusableFiles? files: (List String) -> Bool
  (not (listAny? (fn [(p String)] -> Bool (match (fileReadString p) ((ok t) (scansText? t)) ((err _) true))) files))

; (:m :ref VERDICT-ONE-MODEL :do "a run that is not a pass removes the stored verdict for its key, so a stale green never outlives a fresh red")
fn ! evictVerdictIn! dir: String key: String -> Bool
  (if (stringEmpty? key) false (ok? (pathRemove (str dir "/" key))))

fn ! writeAtomic! path: String text: String -> Bool
  (let [(tmp (str path ".tmp." (procSelf)))]
    (match (fileWrite tmp text)
      ((err _) false)
      ((ok _) (match (pathRename tmp path) ((ok _) true) ((err _) (do (pathRemove tmp) false))))))


fn linesOf g: gr/Graph paths: (List String) -> (List String)
  (listSort (map (fn [(p String)] -> String (str p " " (match (mapGet g.entries p) ((some e) e.blob) ((none) "absent")))) (gr/uniqStrings paths)))

; (:m :ref VERDICT-ONE-MODEL :do "C: the content of the files the CLI is compiled from; blob ids, never a build dir id or binary bytes")
fn cliDigest g: gr/Graph -> String
  (digestOf (linesOf g (gr/importClosure g (cc/testEntry))))

fn ! reachFiles! root: String -> (Result (List String) String)
  (let [(real (resultOr (realPath root) root))]
    (match (cc/closureOf! (str real "/" (cc/testEntry)) (list "main") (cc/testCuts) (cc/testGates))
      ((err e) (err (str "(:err :reachUnavailable :why \"" e "\")")))
      ((ok files)
        (let [(inside (filter (fn [(p String)] -> Bool (stringStartsWith? p (str real "/"))) files))]
          (if (!= (listLength inside) (listLength files)) (err "(:err :reachOutsideRoot)")
            (ok (map (fn [(p String)] -> String (optionOr (stringSlice p (+ (stringLength real) 1) (stringLength p)) p)) inside)))))))

fn ! runnerDigest! root: String -> (Result String String)
  (match (reachFiles! root)
    ((err e) (err e))
    ((ok files) (ok (runnerWith root (toolchainHeader (probeToolchainOnce!)) files))))

; (:m :ref VERDICT-ONE-MODEL :do "pure: no closure file can start a process; spawn: one can, so the CLI closure joins the key; tree: the suite judges the whole tree; an unreadable .asl counts as spawning")
fn ! classOf! root: String g: gr/Graph suite: String -> String
  (optionOr (mapGet (classesOf! root g (list suite)) suite) "cli")

; (:m :ref SPAWN-CLASS-CLI :do "1425 of 2011 suites carried C because a text match of spawn atoms anywhere in the closure made them spawn, only 326 name bin/asl; a class now comes from call sites: an atom right after an open paren or an alias slash, so a name in a table or a string is no call; the CLI helpers' home asl/tools/fleet/run.asl is not scanned, since importing it is not calling the CLI")
fn cliHelpers -> (List String)
  (list "nativeCli!" "nativeCliPath!" "nativeCliFor" "builtBinary!")

fn cliHome -> String
  "asl/tools/fleet/run.asl"

fn callsAtom? text: String a: String -> Bool
  (listAny? (fn [(p String)] -> Bool (stringContains? text p))
            (list (str "(" a " ") (str "(" a ")") (str "(" a "\n") (str "/" a " ") (str "/" a ")") (str "/" a "\n")))

fn callsCli? path: String text: String -> Bool
  (and (!= path (cliHome))
       (or (listAny? (fn [(a String)] -> Bool (callsAtom? text a)) (cliHelpers))
           (listAny? (fn [(h String)] -> Bool (stringContains? text h)) (cliHeads))))

; (:m :ref SPAWN-CLASS-CLI :do "the CLI path as an argv head or command head; spelled in pieces so this file does not hold the patterns it scans for")
fn cliHeads -> (List String)
  (let [(q "\"") (cli (str "bin" "/asl"))]
    (list (str q "./" cli q) (str q cli q) (str q "./" cli " ") (str q cli " ") (str q "/" cli q)))

fn callsSpawn? text: String -> Bool

  (listAny? (fn [(a String)] -> Bool (callsAtom? text a)) (spawnAtoms))

fn fileClass path: String text: String -> String
  (cond ((callsCli? path text) "cli") ((callsSpawn? text) "spawn") (else "pure"))


; (:m :ref VERDICT-ONE-MODEL :do "classOf! for many suites with one scan of the union of their closures, so a train classifies 1500 suites by reading each closure file once")
fn ! classesOf! root: String g: gr/Graph suites: (List String) -> (Map String String)
  (let [(byFile (fold (fn [(m (Map String String)) (p String)] -> (Map String String)
                        (mapSet m p (match (fileReadString (str root "/" p)) ((ok t) (fileClass p t)) ((err _) (if (stringEndsWith? p ".asl") "cli" "pure")))))
                      (mapEmpty) (gr/closureUnion g suites)))
        (tree (fn [(s String)] -> Bool (or (listContains? (list "tools/tests/noSelfHostTest.asl" "asl/packages/asl-gates/tests/docLedgerTest.asl") s)
                                           (stringContains? (resultOr (fileReadString (str root "/" s)) "") "fn suiteReadsTree"))))]
    (fold (fn [(m (Map String String)) (s String)] -> (Map String String)
            (mapSet m s (cond ((tree s) "tree")
                              ((listAny? (fn [(p String)] -> Bool (= (optionOr (mapGet byFile p) "cli") "cli")) (gr/closureFiles g s)) "cli")
                              ((listAny? (fn [(p String)] -> Bool (= (optionOr (mapGet byFile p) "cli") "spawn")) (gr/closureFiles g s)) "spawn")
                              (else "pure"))))
          (mapEmpty) suites))

; (:m :ref VERDICT-ONE-MODEL :do "CLS pure|spawn|tree|check; the closure is the sorted (path blob) of the suite closure, of the git tree id for tree, of the import closure of the file for check; R for pure and check, R+C for spawn and tree")
fn keyIn g: gr/Graph suite: String cls: String runner: String cli: String -> String
  (let [(closure (cond ((= cls "tree") g.tree)
                       ((= cls "check") (digestOf (linesOf g (gr/importClosure g suite))))
                       (else (digestOf (linesOf g (gr/closureFiles g suite))))))]
    (keyFrom cls suite closure runner cli))

fn ! keyOf! root: String suite: String cls: String -> (Result String String)
  (match (runnerDigest! root)
    ((err e) (err e))
    ((ok runner)
      (match (gr/graphFor! root root "HEAD")
        ((err e) (err e))
        ((ok g) (ok (keyIn g suite cls runner (cliDigest g)))))))
