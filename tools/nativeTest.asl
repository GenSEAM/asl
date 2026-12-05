(module asl-tools/nativeTest
  :x [leaseHit! leakMissing profileModeRows! testKeyIn! keyCtxIn! keyWith! KeyCtx treeDirty? reusedIn! reusedVerdict! recordRunIn! recordRun! rowExecuted cpuOutFor checkerRejection! format prune closureContext settleLostRace! heldSingle! entryLabelOf! storedBody replayedBody publishVariant! variantLookup variantNames slotVariantCap prepareTestMutant! placeWrapper! mutantSlot! closureHolds! mutantCopy? withoutRunnerSwitches reapOrphanedRuns! Watched PumpState runWatched limitLine runReceipt withoutPeakLines maxWallS selectionSource testFunctionsOf selectedVerdict prepareTestSelected workerPhasesWanted? prepareAll prepareAllIn suiteWorkersFor strideOrder takeLock! lockLive? unparsableStale? runTests main failLine suiteFailLine initPhaseOff initPhaseOn initVerdict judgeInit! selfSlotOf linkArchives closureDeps closureDepsPinned manifestTextWith exportsOf entryOf mainTakesArgs importPathOf wrapperSource reportCounts verdictOf suiteWall declaredWallS hostVerdictLine toolchainRoots slotKey suiteSlotKey suiteSlotKeyIn treeOf rcTag rcModeFor! linkMemoTry! linkMemoRecord! linkMemoParse linkMemoText linkMemoFile! linkMemoPrelude! LinkMemoRec relativeTo manifestText manifestHolds? manifestFileHolds? interfaceDigest ifaceMapOf initsInUnitOrder moduleCacheKey unitKey unitKeyIn optLevelFor soloWorkersOf soloWorkers! workerCount! soloSpread minWorkerBytes prepareInWith fullPreludeKey preludeDigestIn prepare prepareIn prepareTestSource ephemeralSlotIn! linkedWorktree? defaultCacheDirFor sweepStore! sweepStoreNow! sweepStoreWith! sweepStoreHardWith! sweepStoreBounded! leaseSlot! holdBuilt! releaseHold! releaseHeld! heldPaths! rotateRows! entryPinnedNow! slotEntriesHeld! moduleEntries! slotEntries! prepareRun prepareRunIn fingerprint fingerprintIn objectFp objectSeeds nonObjectImports objectClosureIn! objectClosureMemo! headerPrefix fpLinesIn rootCovered? artifactSlice compile compileIn Built Verdict Outcome ProcOut runProc runProcIn runProcWithin withEnvOverrides! withEnvStripped! fileDigest readVerifiedMeta WorkerProc WorkerWatch spawnWorker! awaitWorkersWithin! workersVerdict]
  :i [(asl-tools/corpusNative :a cn) (asl-tools/renderTag :a rtag) (asl-tools/fleet/buildCap :a bcap)
      (asl-parser/ast :a ast)
      (asl-parser/reader :a rd)
      (asl-ir/types :a irTy)
      (asl-ir/lower :a low)
      (asl-ir/link :a lk)
      (asl-target-llvm/ssa :a llvm)
      (asl-target-llvm :a nat)
      (asl-target-llvm/libc :a libc)
      (asl-target-llvm/sysRoute :a route)
      (asl-syntax/asl/paren :a paren)
      (asl-tools/fleet/run :a fr)
      (asl-tools/fleet/verdict :a fc)
      (asl-tools/fleet/graph :a gr)
      (asl-cli/nativeCli :a ncli)
      (asl/packages/asl-cli/src/system :a sys)
      (asl/packages/asl-cli/src/asl1Cache :a cache)
      (asl/packages/asl-cli/src/nativeBuild :a nb)
      (asl/packages/asl-cli/src/rcConfig :a rcc)
      (asl-cli/verify :a verify)
      (asl-compiler/checkCache :a ccache)
      (asl-checker/check :a chk)
      (asl-checker/checkCached :a ccd)
      (asl-checker/resolve :a rsv)])

(schema Verdict
  (:f exit Int64)
  (:f line String)
  (:f stderr String))

(schema ProcOut
  (:f exitCode Int64)
  (:f stdout String)
  (:f stderr String))

fn ! pumpCollect outFd: Int64 errFd: Int64 outAcc: String errAcc: String outOpen: Bool errOpen: Bool pid: Int64 -> ProcOut
  (if (and (not outOpen) (not errOpen))
    (let [(w (procWaitPid pid false))]
      (match w
        ((ok opt) (ProcOut :exitCode (optionOr opt 0) :stdout outAcc :stderr errAcc))
        ((err _) (ProcOut :exitCode 1 :stdout outAcc :stderr errAcc))))
    (let [(s (pumpStep outFd errFd outAcc errAcc outOpen errOpen))]
      (pumpCollect outFd errFd s.outAcc s.errAcc s.outOpen s.errOpen pid)))

; (:m :ref TEST-RUNNER-SELECT :do "one read of each open pipe, then a 50 ms poll when neither gave bytes: the step pumpCollect repeats until both pipes close, and pumpWatched between its limit checks")
(schema PumpState (:f outAcc String) (:f errAcc String) (:f outOpen Bool) (:f errOpen Bool))

fn ! pumpStep outFd: Int64 errFd: Int64 outAcc: String errAcc: String outOpen: Bool errOpen: Bool -> PumpState
  (let [(rOut (if outOpen (fdRead outFd 65536) (err "closed")))
        (hadOut (match rOut
                  ((ok c) (if (> (stringLength c) 0) true (let [(_ (fdClose outFd))] false)))
                  ((err _) false)))
        (nextOutAcc (match rOut ((ok c) (if (> (stringLength c) 0) (str outAcc c) outAcc)) ((err _) outAcc)))
        (nextOutOpen (if outOpen (match rOut ((ok c) (> (stringLength c) 0)) ((err _) true)) false))
        (rErr (if errOpen (fdRead errFd 65536) (err "closed")))
        (hadErr (match rErr
                  ((ok c) (if (> (stringLength c) 0) true (let [(_ (fdClose errFd))] false)))
                  ((err _) false)))
        (nextErrAcc (match rErr ((ok c) (if (> (stringLength c) 0) (str errAcc c) errAcc)) ((err _) errAcc)))
        (nextErrOpen (if errOpen (match rErr ((ok c) (> (stringLength c) 0)) ((err _) true)) false))
        (_ (if (and (not hadOut) (not hadErr) (or nextOutOpen nextErrOpen))
             (let [(fds (cond
                          ((and nextOutOpen nextErrOpen) (list (pair outFd 1) (pair errFd 1)))
                          (nextOutOpen (list (pair outFd 1)))
                          (else (list (pair errFd 1)))))]
               (do (fdPoll fds 50) ()))
             ()))]
    (PumpState :outAcc nextOutAcc :errAcc nextErrAcc :outOpen nextOutOpen :errOpen nextErrOpen))

fn ! runProc argv: (List String) envOpt: (Option (List String)) -> ProcOut
  (runProcIn argv (none) envOpt)

; (:m :ref ORPHAN-EVAL-ESCAPE :do "fr/ProcOut and this file's own ProcOut have the same fields but are nominally different schemas; runOne/evalExpression! now call fr/runGuarded, so their result needs converting back to this file's ProcOut for emit/judgeInit!/verdictOf")
fn ! fromFr p: fr/ProcOut -> ProcOut
  (ProcOut :exitCode p.exitCode :stdout p.stdout :stderr p.stderr)

; (:m :ref PROC-REAPER-ALL :do "a native test binary gets the same bounded fleet lease as a runGuarded suite: its own pgid is the lease key, the default suite timeout is its deadline, and the row is removed only after pumpCollect has reaped it; a later runGuarded can therefore kill the group if this runner dies first")
fn ! runProcIn argv: (List String) cwd: (Option String) envOpt: (Option (List String)) -> ProcOut
  (runProcWithin argv cwd envOpt (/ (fr/defaultLimits).timeoutMs 1000))

; (:m :ref NATIVETEST-PER-SUITE-WALL :do "runProcIn with the lease deadline wallS seconds after the start, so a suite binary runs under its declared wall; since TEST-RUNNER-SELECT it is runWatched without a cap or samples, the one bare start of this file, so the runner itself kills at the wall and the lease is the backstop")
fn ! runProcWithin argv: (List String) cwd: (Option String) envOpt: (Option (List String)) wallS: Int64 -> ProcOut
  (runWatched argv cwd envOpt wallS 0 false).out

; (:m :ref TEST-RUNNER-SELECT :do "a test binary run by asl test FILE under limits the runner enforces itself: the wall deadline and, with --max-rss, a resident-size cap sampled by ps about once a second; when one fires the runner kills the group and says which (killedBy wall or memory), so a -9 is never left unexplained. The fleet lease gets 60 s more than the wall, so the runner's own kill comes first and the lease stays the backstop for a runner that died")
(schema Watched
  (:f out ProcOut)
  (:f killedBy String)
  (:f sampledKb Int64)
  (:f wallMs Int64))

fn ! rssKbOf! pid: Int64 -> Int64
  (match (fr/shellOut (str "ps -o rss= -p " (stringFromInt64 pid)) 5000)
    ((ok text) (optionOr (stringToInt64 (stringTrim text)) -1))
    ((err _) -1))

fn ! killWatched! outFd: Int64 errFd: Int64 s: PumpState pid: Int64 reason: String peak: Int64 -> Watched
  (let [(_ (fr/killTree! pid))]
    (Watched :out (pumpCollect outFd errFd s.outAcc s.errAcc s.outOpen s.errOpen pid) :killedBy reason :sampledKb peak :wallMs 0))

fn ! pumpWatched outFd: Int64 errFd: Int64 s: PumpState pid: Int64 deadlineNs: Int64 capKb: Int64 sample: Bool nextSampleNs: Int64 sampledKb: Int64 -> Watched
  (if (and (not s.outOpen) (not s.errOpen))
    (waitWatched s pid deadlineNs capKb sample nextSampleNs sampledKb)
    (let [(now (monotonicNs))
          (due (and sample (>= now nextSampleNs)))
          (rss (if due (rssKbOf! pid) -1))
          (peak (max sampledKb rss))]
      (cond
        ((> now deadlineNs) (killWatched! outFd errFd s pid "wall" peak))
        ((and (> capKb 0) (> rss capKb)) (killWatched! outFd errFd s pid "memory" peak))
        (else (pumpWatched outFd errFd (pumpStep outFd errFd s.outAcc s.errAcc s.outOpen s.errOpen) pid deadlineNs capKb sample (if due (+ now 1000000000) nextSampleNs) peak)))))

; (:m :ref TEST-RUNNER-SELECT :do "the wait once both pipes closed: a binary that closed fd 1 and 2 still runs under the wall and the cap, so the wait never blocks; procWaitPid without hang each 50 ms, and at a limit the group is killed and reaped and the limit named")
fn ! waitWatched s: PumpState pid: Int64 deadlineNs: Int64 capKb: Int64 sample: Bool nextSampleNs: Int64 sampledKb: Int64 -> Watched
  (match (procWaitPid pid true)
    ((ok (some code)) (Watched :out (ProcOut :exitCode code :stdout s.outAcc :stderr s.errAcc) :killedBy "" :sampledKb sampledKb :wallMs 0))
    ((err _) (Watched :out (ProcOut :exitCode 1 :stdout s.outAcc :stderr s.errAcc) :killedBy "" :sampledKb sampledKb :wallMs 0))
    ((ok (none))
      (let [(now (monotonicNs))
            (due (and sample (>= now nextSampleNs)))
            (rss (if due (rssKbOf! pid) -1))
            (peak (max sampledKb rss))]
        (cond
          ((> now deadlineNs) (reapKilled! s pid "wall" peak))
          ((and (> capKb 0) (> rss capKb)) (reapKilled! s pid "memory" peak))
          (else (let [(_ (sleepMs 50))] (waitWatched s pid deadlineNs capKb sample (if due (+ now 1000000000) nextSampleNs) peak)))))))

fn ! reapKilled! s: PumpState pid: Int64 reason: String peak: Int64 -> Watched
  (let [(_ (fr/killTree! pid))
        (code (match (procWaitPid pid false) ((ok opt) (optionOr opt -9)) ((err _) -9)))]
    (Watched :out (ProcOut :exitCode code :stdout s.outAcc :stderr s.errAcc) :killedBy reason :sampledKb peak :wallMs 0))

fn ! runWatched argv: (List String) cwd: (Option String) envOpt: (Option (List String)) wallS: Int64 capKb: Int64 sample: Bool -> Watched
  (let [(startNs (monotonicNs))
        (wall (if (> wallS 0) wallS 3600))
        (spawnRes (procSpawnv argv cwd envOpt))]
    (match spawnRes
      ((err e) (Watched :out (ProcOut :exitCode 127 :stdout "" :stderr (str "spawn failed: " e)) :killedBy "" :sampledKb -1 :wallMs 0))
      ((ok sp)
        (let [(_ (fr/writeLease! sp.pid (procSelf) startNs (+ startNs (* (+ wall 60) 1000000000))))
              (_ (fdClose sp.stdin))
              (_ (fdNonBlocking sp.stdout true))
              (_ (fdNonBlocking sp.stderr true))
              (w (pumpWatched sp.stdout sp.stderr (PumpState :outAcc "" :errAcc "" :outOpen true :errOpen true) sp.pid (+ startNs (* wall 1000000000)) capKb (or sample (> capKb 0)) (+ startNs 250000000) -1))
              (_ (pathRemove (fr/leasePath sp.pid)))]
          (Watched :out w.out :killedBy w.killedBy :sampledKb w.sampledKb :wallMs (ms (- (monotonicNs) startNs)))))))

; (:m :ref TEST-RUNNER-SELECT :do "before a run with asl test options: a binary whose runner was killed (its lease owner is gone) is killed now through the fleet lease reaper, not when its lease runs out")
fn ! reapOrphanedRuns! -> Int64
  (fr/reapStaleLeases!)

fn signalName n: Int64 -> String
  (cond
    ((= n 1) "SIGHUP") ((= n 2) "SIGINT") ((= n 3) "SIGQUIT") ((= n 6) "SIGABRT") ((= n 9) "SIGKILL")
    ((= n 11) "SIGSEGV") ((= n 13) "SIGPIPE") ((= n 14) "SIGALRM") ((= n 15) "SIGTERM")
    ((= n 24) "SIGXCPU") ((= n 25) "SIGXFSZ")
    (else (str "signal " n)))

fn peakMarker -> String
  "ASL_TEST_PEAK_RSS_KB "

; (:m :ref TEST-RUNNER-SELECT :do "the wrapper's peak line, also where the test left an unterminated write before it on the same line")
fn peakLine? line: String -> Bool
  (stringContains? line (peakMarker))

fn peakAt line: String -> Int64
  (optionOr (stringIndexOf line (peakMarker)) 0)

; (:m :ref TEST-RUNNER-SELECT :do "the peak resident size the wrapper reports when the test entry returns (getrusage of the binary itself), else none: a run that raised or was killed reports none and the runner falls back to its own ps samples")
fn reportedPeakKb text: String -> Int64
  (match (listLast (filter peakLine? (stringLines text)))
    ((none) -1)
    ((some l) (optionOr (stringToInt64 (stringTrim (optionOr (stringSlice l (+ (peakAt l) (stringLength (peakMarker))) (stringLength l)) ""))) -1)))

fn withoutPeakLines text: String -> String
  (let [(kept (listFlatMap (fn [(l String)] -> (List String)
                             (if (peakLine? l)
                               (let [(before (optionOr (stringSlice l 0 (peakAt l)) ""))] (if (stringEmpty? before) (list) (list before)))
                               (list l)))
                           (textLines text)))]
    (if (listEmpty? kept) "" (str (stringJoin kept "\n") (if (stringEndsWith? text "\n") "\n" ""))))

; (:m :ref TEST-RUNNER-SELECT :do "the FAIL line of a binary that ended without an assertion report: killed by the runner at its wall or memory limit, naming the limit and where it came from, or, when the run gave --only, --keep-going, --wall, --max-rss or --stats, killed by a signal no runner limit sent; none otherwise, so a plain run keeps the line asl test printed before these options (native binary exited -N without an assertion report)")
fn limitLine label: String w: Watched wallS: Int64 wallFrom: String capMb: Int64 named: Bool -> (Option String)
  (cond
    ((= w.killedBy "wall") (some (str "FAIL " label ": ERR_LIMIT: the runner killed the native binary at its wall limit of " wallS " s (" wallFrom ") after " w.wallMs " ms")))
    ((= w.killedBy "memory") (some (str "FAIL " label ": ERR_LIMIT: the runner killed the native binary at its memory cap of " capMb " MB (--max-rss) with " (/ w.sampledKb 1024) " MB resident, after " w.wallMs " ms")))
    ((and named (< w.out.exitCode 0)) (some (str "FAIL " label ": native binary killed by " (signalName (- 0 w.out.exitCode)) " (signal " (- 0 w.out.exitCode) ") after " w.wallMs " ms without an assertion report; no runner limit fired (wall limit " wallS " s from " wallFrom (if (> capMb 0) (str ", memory cap " capMb " MB") ", no memory cap") "), so the signal came from outside the runner")))
    (else (none)))

; (:m :ref TEST-RUNNER-SELECT :do "the receipt line of one asl test FILE run on stderr after its verdict: wall time, peak resident size and where that came from (rusage when the entry returned, sampled when only the runner's ps samples saw it, none), the wall limit and its source, the cap, the verdict's exit and the exit status of the binary itself (non-zero after any failure it kept going past)")
fn runReceipt label: String w: Watched errText: String wallS: Int64 wallFrom: String capMb: Int64 exit: Int64 -> String
  (let [(reported (reportedPeakKb errText))
        (peak (if (> reported 0) reported w.sampledKb))
        (from (cond ((> reported 0) "rusage") ((> w.sampledKb 0) "sampled") (else "none")))]
    (str "(:testRun :file \"" (esc label) "\" :exit " exit " :binaryExit " w.out.exitCode " :wallMs " w.wallMs " :peakRssKb " (max peak 0) " :peakFrom " from
         " :wallLimitS " wallS " :wallFrom \"" wallFrom "\"" (if (> capMb 0) (str " :maxRssMb " capMb) "") (if (stringEmpty? w.killedBy) "" (str " :killedBy " w.killedBy)) ")"))


; (:m :ref TEST-RUNNER-SELECT :do "the switches only asl test sets for a run it marks as not a suite pass (--keep-going, --stats); a test binary never inherits them, a runner passes them as overrides")
fn runnerSwitches -> (List String)
  (list "ASL_ASSERT_KEEP_GOING" "ASL_NATIVE_TEST_STATS" "ASL_ALLOC_PROFILE" "ASL_CPU_PROFILE")

; (:m :ref TEST-RUNNER-SELECT :do "the one strip both test-binary paths share: asl test FILE (withEnvOverrides!) and the --all/--changed sweep (sweepJob, initProbeJob in asl-cli/native)")
; (:m :ref FIX-NT :do "the two profile mode switches are read once by this process (rcModeFor!) and never reach a test or run binary, so an asl child that program starts keeps the workspace :native :rc instead of inheriting the mode (no-env-config); a compile worker gets them as explicit rows from profileModeRows!")
fn profileModeRows! -> (List String)
  (fold (fn [(acc (List String)) (k String)] -> (List String)
          (match (envGet k) ((some v) (listAppend acc (list (str k "=" v)))) ((none) acc)))
        (list) (list "ASL_ALLOC_PROFILE" "ASL_CPU_PROFILE"))

fn withoutRunnerSwitches rows: (List String) -> (List String)
  (filter (fn [(row String)] -> Bool (not (listContains? (runnerSwitches) (optionOr (listHead (stringSplit row "=")) row)))) rows)

fn ! withEnvOverrides! given: (List String) -> (List String)
  (let [(overrides (if (listContains? (map (fn [(s String)] -> String (optionOr (listHead (stringSplit s "=")) s)) given) "ASL_NICE_STATE") given (cons (fr/niceStateRow) given)))
        (names (map (fn [(s String)] -> String (optionOr (listHead (stringSplit s "=")) s)) overrides))]
    (listAppend overrides
                (withoutRunnerSwitches
                  (filter (fn [(row String)] -> Bool
                            (let [(k (optionOr (listHead (stringSplit row "=")) row))]
                              (not (listContains? names k))))
                          (envList)))))

fn withEnvStripped! names: (List String) -> (List String)
  (filter (fn [(row String)] -> Bool
            (let [(k (optionOr (listHead (stringSplit row "=")) row))]
              (not (listContains? names k))))
          (envList))

fn format -> String
  "nativeTest/7;compile=-O2,-Wno-override-module,-c;link=-O2,-lm"

; (:m :ref NATIVE-CHDIR :do "the root is explicit: the CLI process bin/asl started (ASL_CLI_ENTRY_PID is this pid) uses ASL_CLI_ROOT, the tree that bin/asl belongs to, whatever its cwd; any other process keeps a toolchain cwd, then ASL_CLI_ROOT, then ASL_ROOT; the native CLI no longer chdirs to the root before calling in")
fn ! toolchainRoot? dir: String -> Bool
  (and (not (stringEmpty? dir)) (and (fileExists? (str dir "/asl/tools/nativeTest.asl")) (fileExists? (str dir "/asl/prelude/prelude.asl"))))

fn ! toolRoot -> String
  (let [(cli (optionOr (envGet "ASL_CLI_ROOT") ""))]
    (cond
      ((and (= (optionOr (envGet "ASL_CLI_ENTRY_PID") "") (stringFromInt64 (procSelf))) (toolchainRoot? cli)) cli)
      ((toolchainRoot? ".") ".")
      ((toolchainRoot? cli) cli)
      (else (optionOr (envGet "ASL_ROOT") "."))))

fn ! toolPath rel: String -> String
  (let [(root (toolRoot))]
    (if (= root ".") rel (str root "/" rel)))

fn ! absPath rel: String -> String
  (let [(root (toolRoot))]
    (if (= root ".") (str (resultOr (realPath ".") ".") "/" rel) (str root "/" rel)))

; (:m :ref GATE-SPEED :do "a linked git worktree (its .git is a file) shares the compile cache ~/.asl/run/nativeTest with every other one, as audit gates already does: entries are keyed by content, so a unit worktree compiles only what it changed (conductorTest 49 s CPU cold, 1.4 s on a shared hit); the main checkout and an explicit ASL_NATIVE_TEST_CACHE keep their choice")
fn ! linkedWorktree? root: String -> Bool
  (match (fileStat (str root "/.git"))
    ((ok st) (not st.isDir))
    ((err _) false))

; (:m :ref SANDBOX-NICE-FALLBACK :do "the shared home cache is used only when this process can create it: where a sandbox grants the workspace but not the home, a linked worktree falls back to the workspace .asl/cache/nativeTest (the CLI prints the one (:cache :denied) line); the choice is made in process, no restart")
fn ! homeWritable? dir: String -> Bool
  (match (dirCreate dir)
    ((err _) false)
    ((ok _) (let [(probe (str dir "/.probe." (stringFromInt64 (procSelf))))]
              (match (fileWrite probe "") ((err _) false) ((ok _) (do (pathRemove probe) true))))))

; (:m :ref NT-SLOT-PATHFREE :do "the main checkout shares the home store too, so a suite warm in one tree is a hit in every other: slots carry no tree path and lookup revalidates each closure file by content against the asking tree, so only a tree whose closure differs rebuilds")
fn ! defaultCacheDirFor root: String home: String -> String
  (if (and (not (stringEmpty? home)) (homeWritable? (str home "/.asl/run/nativeTest"))) (str home "/.asl/run/nativeTest") ".asl/cache/nativeTest")

fn ! cacheDir! -> String
  (let [(c (optionOr (envGet "ASL_NATIVE_TEST_CACHE") (defaultCacheDirFor (toolRoot) (optionOr (envGet "HOME") ""))))]
    (if (stringStartsWith? c "/") c (toolPath c)))

fn modulesDirIn cDir: String -> String
  (str cDir "/modules")

; (:m :ref FABLE-BOOTFIX :do "a wrapper imports its suite by a root-relative path, which resolves only under a .asl.config.asn; a tree that is just asl/ (the published subtree, a git archive of asl/) has none at its root or above, so there the wrapper goes under asl/, whose own config names the workspace asl and resolves asl/...")
fn ! configAbove? dir: String -> Bool
  (if (fileExists? (str dir "/.asl.config.asn")) true
    (let [(up (resultOr (realPath (str dir "/..")) dir))]
      (if (or (= up dir) (= dir "/")) false (configAbove? up))))

fn ! wrapperBase root: String -> String
  (if (or (configAbove? root) (not (fileExists? (str root "/asl/.asl.config.asn")))) ".asl/cache/nativeTest/entries" "asl/.asl/cache/nativeTest/entries")

fn ! wrapperDirIn cDir: String -> String
  (let [(full (resultOr (realPath cDir) cDir))
        (base (wrapperBase (selfRoot)))]
    (if (or (stringStartsWith? base "asl/") (stringStartsWith? (relativeTo (selfRoot) full) "/"))
      (toolPath (str base "/" (slotKey "entries" full)))
      (str cDir "/entries")))

fn modulesDir! -> String
  (modulesDirIn (cacheDir!))

fn wrapperDir! -> String
  (wrapperDirIn (cacheDir!))

fn shellQuote s: String -> String
  (str "'" (stringReplace s "'" "'\\''") "'")

fn headerOf src: String -> String
  (match (stringIndexOf src "\n\n")
    ((none) src)
    ((some i) (optionOr (stringSlice src 0 i) src)))

; (:m :ref SCRIPT-ENTRY :do "fn header lines with their tailrec marker dropped, so fn tailrec main and fn ! tailrec runTests read like fn main and fn ! runTests, as the parser reads them")
fn fnLine l: String -> String
  (let [(words (stringSplit l " ")) (rest (optionOr (listTail words) (list)))]
    (if (= (listHead words) (some "fn"))
      (stringJoin (cons "fn" (listAppend (filter (fn [(w String)] -> Bool (and (!= w "tailrec") (!= w ":tailrec"))) (listTake rest 2)) (listDrop rest 2))) " ")
      l))

fn fnLines src: String -> (List String)
  (map fnLine (stringLines src))

fn definesFn? lines: (List String) name: String -> Bool
  (listAny? (fn [l] (or (or (= l (str "fn " name)) (stringStartsWith? l (str "fn " name " ")))
                        (or (= l (str "fn ! " name)) (stringStartsWith? l (str "fn ! " name " ")))))
            lines)

fn moduleHeaded? lines: (List String) -> Bool
  (listAny? (fn [l] (or (= l "(module") (stringStartsWith? l "(module "))) lines)

; (:m :ref IMPLICIT-MODULE :do "a headerless source exports the entries it defines (main, runTests), as the parser's synthesised script header does")
; (:m :ref TOP-LEVEL-CODE :do "a column-0 paren form that is no declaration, data form or use line is top-level code, which the parser turns into main")
fn codeLine? l: String -> Bool
  (and (stringStartsWith? l "(")
       (not (listAny? (fn [p] (stringStartsWith? l p)) (list "(:" "(use " "(fn " "(defun " "(df " "(schema " "(defschema " "(dfs " "(enum " "(defenum " "(dfe "))))

; (:m :ref SCRIPT-ENTRY :do "a headerless file's entries are what the parser exports from its synthesised script header; the line heuristic is the fallback for a file that does not parse")
fn scriptExportsOf src: String -> (List String)
  (match (ast/parse src)
    ((ok forms) (listFlatMap (fn [(t ast/TopForm)] -> (List String) (match t ((ast/topModule m) (if (stringEmpty? m.path) m.exported (list))) (_ (list)))) forms))
    ((err _) (scriptExportsByLine src)))

fn scriptExportsByLine src: String -> (List String)
  (let [(lines (fnLines src))]
    (cond ((moduleHeaded? lines) (list))
          ((listAny? codeLine? lines) (cons "main" (filter (fn [n] (definesFn? lines n)) (list "runTests"))))
          (else (filter (fn [n] (definesFn? lines n)) (list "main" "runTests")))))

fn exportsOf src: String -> (List String)
  (let [(header (headerOf src))]
    (match (stringIndexOf header ":x [")
      ((none) (scriptExportsOf src))
      ((some i) (let [(rest (optionOr (stringSlice header (+ i 4) (stringLength header)) ""))
                      (body (optionOr (listHead (stringSplit rest "]")) ""))
                      (flat (stringReplace (stringReplace (stringReplace body "\n" " ") "\t" " ") "\r" " "))]
                  (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit flat " "))))))

fn entryOf src: String -> (Option String)
  (let [(xs (exportsOf src))]
    (cond
      ((listContains? xs "runTests") (some "runTests"))
      ((listContains? xs "main") (some "main"))
      (else (none))))

; (:m :ref MAIN-SUGAR :do "a bare fn main header line, the parser's sugared main, binds args, so it takes the argument list")
fn mainLine line: String -> Bool
  (or (or (stringStartsWith? line "fn main ") (stringStartsWith? line "fn ! main ")) (or (= line "fn main") (= line "fn ! main")))

fn mainReturnsBareInt64 src: String -> Bool
  (match (listHead (filter mainLine (fnLines src)))
    ((none) false)
    ((some l) (match (stringIndexOf l "->")
                ((none) false)
                ((some i) (let [(t (stringTrim (optionOr (stringSlice l (+ i 2) (stringLength l)) "")))]
                            (or (= t "Int64") (stringStartsWith? t "Int64 ")))))))

fn wrapperSourceRunInt64 importPath: String takesArgs: Bool -> String
  (str "(module nativeTestEntry\n"
       "  :x [main]\n"
       "  :i [(" importPath " :a suite)])\n\n"
       (dropEphemeralSource)
       "fn ! main args: (List String) -> (Result Int64 String)\n"
       "  (do (dropEphemeral!) (ok (suite/main" (if takesArgs " args" "") ")))\n")

; (:m :ref BIN-NO-PERSIST-20261026 :do "a run binary built into an ephemeral slot removes its own file and slot first thing in main unless ASL_NATIVE_KEEP_LL is set (the kept IR lives in the slot), so a script, -e or - leaves no binary behind once it is running; a binary anywhere else (prepare, tests) is left alone")
fn dropEphemeralSource -> String
  (str "fn ! dropEphemeral! -> Bool\n"
       "  (match (procExePath)\n"
       "    ((ok p) (if (and (not (some? (envGet \"ASL_NATIVE_KEEP_LL\"))) (and (stringContains? p \"/ephemeral/run.\") (stringEndsWith? p \"/run\"))) (ok? (pathRemove (optionOr (stringSlice p 0 (- (stringLength p) 4)) p))) false))\n"
       "    ((err _) false))\n\n")

fn mainTakesArgs src: String -> Bool
  (match (listHead (filter mainLine (fnLines src)))
    ((none) (let [(lines (stringLines src))] (and (not (moduleHeaded? lines)) (listAny? codeLine? lines))))
    ((some l) (let [(after (stringTrim (optionOr (listGet (stringSplit l " main ") 1) "")))]
                (not (stringStartsWith? after "->")))))

fn importPathOf path: String -> String
  (let [(p (if (stringStartsWith? path "./") (optionOr (stringSlice path 2 (stringLength path)) path) path))]
    (if (stringEndsWith? p ".asl") (optionOr (stringSlice p 0 (- (stringLength p) 4)) p) p))

fn entryBody entry: String takesArgs: Bool -> String
  (if (not (or (= entry "main") (= entry "run")))
    (str "  (let [(passed (suite/" entry ")) (_ (peakNote!))] (if passed (ok 0) (do (eprintln \"ERR_TEST_FAILED: " entry " returned false, not true\") (ok 1))))\n")
    (str "  (match (suite/main" (if (= entry "run") (if takesArgs " args" "") (if takesArgs " (list)" "")) ")\n"
         (if (= entry "run") "    ((ok code) (ok code))\n" "    ((ok _) (ok 0))\n")
         "    ((err e) (do (eprintln (str \"ERR_TEST_FAILED: main returned (err \" e \"), not (ok ...)\")) (ok 1))))\n"))

fn argvGuardMessage -> String
  "nativeTest: native test binary takes no arguments (spawned as a host via procExePath?)"

fn initPhaseEnv -> String
  "ASL_NATIVE_TEST_PHASE"

fn guardedBody entry: String takesArgs: Bool -> String
  (if (= entry "run")
    (entryBody entry takesArgs)
    (str "  (cond\n"
         "    ((= (envGet \"" (initPhaseEnv) "\") (some \"init\")) (ok 0))\n"
         "    ((not (listEmpty? args)) (do (eprintln \"" (argvGuardMessage) "\") (ok 97)))\n"
         "    (else " (entryBody entry takesArgs) "  ))\n"))

; (:m :ref TEST-RUNNER-SELECT :do "a test entry, when the runner sets ASL_NATIVE_TEST_STATS=1, prints the binary own peak resident size (getrusage) on stderr once the test function returns; the runner takes the line out of the text it shows and puts the number in its receipt")
fn peakNoteSource -> String
  (str "fn ! peakNote! -> Bool\n"
       "  (if (= (envGet \"ASL_NATIVE_TEST_STATS\") (some \"1\"))\n"
       "    (match (procRusage) ((ok u) (do (eprintln (str \"ASL_TEST_PEAK_RSS_KB \" u.selfMaxRssKb)) true)) ((err _) false))\n"
       "    false)\n\n")

fn wrapperSource importPath: String entry: String takesArgs: Bool -> String
  (str "(module nativeTestEntry\n"
       "  :x [main]\n"
       "  :i [(" importPath " :a suite)])\n\n"
       (if (= entry "run") (dropEphemeralSource) "")
       (if (or (= entry "run") (= entry "main")) "" (peakNoteSource))
       "fn ! main args: (List String) -> (Result Int64 String)\n"
       (if (= entry "run") (str "  (do (dropEphemeral!)\n" (guardedBody entry takesArgs) "  )\n") (guardedBody entry takesArgs)))

fn plainReport? words: (List String) -> Bool
  (and (some? (stringToInt64 (optionOr (listGet words 0) "")))
       (and (= (listGet words 1) (some "assertion(s)"))
            (and (= (listGet words 2) (some "executed,"))
                 (some? (stringToInt64 (optionOr (listGet words 3) ""))))))

; (:m :ref TEST-RUNNER-SELECT :do "the report record: N assertion(s) executed, M refutation(s) executed, and under --keep-going the same with , K failed; the runtime writes it at exit, last on stderr and on a fresh line when keep-going is on")
fn reportLine? line: String -> Bool
  (let [(words (stringSplit line " "))]
    (and (plainReport? words)
         (or (and (= (listLength words) 6) (stringEndsWith? line " refutation(s) executed"))
             (and (= (listLength words) 8)
                  (and (= (listGet words 5) (some "executed,"))
                       (and (= (listGet words 7) (some "failed"))
                            (some? (stringToInt64 (optionOr (listGet words 6) "")))))))))

; (:m :ref TEST-RUNNER-SELECT :do "the failed count of the last report record: K of a keep-going record, 0 of a plain one (a plain run raises at its first failure), -1 with no record")
fn reportFailed stderr: String -> Int64
  (match (listLast (filter reportLine? (stringLines stderr)))
    ((none) -1)
    ((some l) (let [(words (stringSplit l " "))]
                (if (= (listLength words) 8) (optionOr (stringToInt64 (optionOr (listGet words 6) "")) 1) 0))))

; (:m :ref TEST-RUNNER-SELECT :do "a site line rtError prints for an assertion or refutation that failed with no handler, anywhere in a line, so text written before it on the same line cannot hide it")
fn siteLine? line: String -> Bool
  (or (stringContains? line ": ERR_ASSERT: assertion failed: ") (stringContains? line ": ERR_REFUTE: refutation failed: "))

fn reportCounts stderr: String -> (Option (Pair Int64 Int64))
  (match (listLast (filter reportLine? (stringLines stderr)))
    ((none) (none))
    ((some l) (let [(words (stringSplit l " "))]
                (some (pair (optionOr (stringToInt64 (optionOr (listGet words 0) "")) 0)
                            (optionOr (stringToInt64 (optionOr (listGet words 3) "")) 0))))))

fn dropLastMatch lines: (List String) keep: (fn [String] -> Bool) -> (List String)
  (let [(rev (listReverse lines))
        (split (fold (fn [(acc (Pair Bool (List String))) (l String)] -> (Pair Bool (List String))
                       (if (and (not (pairFirst acc)) (not (keep l)))
                         (pair true (pairSecond acc))
                         (pair (pairFirst acc) (cons l (pairSecond acc)))))
                     (pair false (list)) rev))]
    (pairSecond split))

fn textLines text: String -> (List String)
  (let [(lines (stringLines text))]
    (if (stringEndsWith? text "\n") (listTake lines (- (listLength lines) 1)) lines))

fn errorLine? line: String -> Bool
  (and (stringStartsWith? line "ERR_") (stringContains? line ": "))

; (:m :ref TEST-RUNNER-SELECT :do "green only when the binary exited 0, its report record is there with no failures and, in a keep-going run, no site line of a failed assertion or refutation shows (a plain run aborts at its first failure with a non-zero exit, so there the rule is main's and a passing suite may echo such a line): the exit status rterr.exit forces non-zero after a kept failure and the failed count of the record the runtime writes last are the verdict, stderr text the program writes can add a failure but never remove one. Kept failures (--keep-going) get one FAIL line counting them, naming a later raise or exit after them; with none kept the verdict is the one asl test gave before --keep-going existed, and the blank lines the runtime wrote to start its lines fresh are not shown")
fn verdictOf path: String exitCode: Int64 stderr: String -> Verdict
  (let [(counts (reportCounts stderr))
        (failed (reportFailed stderr))
        (kept (> failed 0))
        (lines (textLines stderr))
        (keepRecord (match (listLast (filter reportLine? lines)) ((some l) (= (listLength (stringSplit l " ")) 8)) ((none) false)))
        (shown (if keepRecord (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) lines) lines))
        (withoutReport (dropLastMatch shown (fn [(l String)] -> Bool (not (reportLine? l)))))
        (errLine (listLast (filter errorLine? withoutReport)))
        (rest (if (and (!= exitCode 0) (some? errLine)) (dropLastMatch withoutReport (fn [(l String)] -> Bool (not (errorLine? l)))) withoutReport))
        (restText (stringJoin rest "\n"))]
    (match counts
      ((none) (Verdict :exit 1 :line (str "FAIL " path ": " (optionOr errLine (str "native binary exited " exitCode " without an assertion report"))) :stderr restText))
      ((some c) (let [(a (pairFirst c)) (r (pairSecond c))]
                  (cond
                    (kept (Verdict :exit 1 :line (str "FAIL " path ": ERR_ASSERT: " failed " assertion(s) or refutation(s) failed, execution kept going (--keep-going)" (cond ((some? errLine) (str "; then " (optionOr errLine ""))) ((and (!= exitCode 0) (!= exitCode 1)) (str "; then native binary exited " exitCode)) (else "")) " (after " a " asserts)") :stderr restText))
                    ((!= exitCode 0) (Verdict :exit 1 :line (str "FAIL " path ": " (optionOr errLine (str "native binary exited " exitCode)) " (after " a " asserts)") :stderr restText))
                    ((and keepRecord (listAny? siteLine? rest)) (Verdict :exit 1 :line (str "FAIL " path ": ERR_ASSERT: a failed assertion or refutation printed its site line, yet the binary exited 0 (after " a " asserts)") :stderr restText))
                    ((<= (+ a r) 0) (Verdict :exit 1 :line (str "FAIL " path ": ERR_TEST_FAILED: zero assertions executed (after 0 asserts)") :stderr restText))
                    (else (Verdict :exit 0 :line (str path ": " (cn/summary a r)) :stderr restText)))))))

; (:m :ref TEST-RUNNER-SELECT :do "the test functions asl test --only may name: every top-level fn of the file with no parameters returning Bool, runTests and suiteWallS aside, in source order; a file that does not parse has none")
fn testFunctionsOf src: String -> (List String)
  (match (ast/parse src)
    ((ok forms) (listFlatMap (fn [(t ast/TopForm)] -> (List String)
                               (match t
                                 ((ast/topDefun d) (if (and (listEmpty? d.params) (and (= (stringTrim d.retType) "Bool") (!= d.name "runTests"))) (list d.name) (list)))
                                 (_ (list))))
                             forms))
    ((err _) (list)))
; (:m :ref TEST-RUNNER-SELECT :do "the lowering lets the wrapper call only what the suite exports, and suites export runTests alone, so a selected run builds a copy of the file whose :x list also names the function; the copy is otherwise the same text, so its imports and positions are those of the file")
fn selectionSource src: String name: String -> (Result String String)
  (let [(header (headerOf src))]
    (match (stringIndexOf header ":x [")
      ((none) (err "the file has no module header with an :x [...] export list"))
      ((some i) (let [(at (+ i 4))]
                  (ok (str (optionOr (stringSlice src 0 at) "") name " " (optionOr (stringSlice src at (stringLength src)) "")))))))


; (:m :ref TEST-RUNNER-SELECT :do "the verdict of one selected function: the whole-suite verdict with its lines renamed path --only NAME, and a pass worded N assertion(s) ran in NAME, so nothing that counts N assertion(s) executed (audit gates, sweep totals, claim backing) can take a selected run for a suite pass; zero assertions in the function stay red")
fn selectedVerdict path: String only: String exitCode: Int64 stderr: String -> Verdict
  (let [(v (verdictOf path exitCode stderr))
        (counts (optionOr (reportCounts stderr) (pair 0 0)))
        (failHead (str "FAIL " path ": "))
        (rest (if (stringStartsWith? v.line failHead) (optionOr (stringSlice v.line (stringLength failHead) (stringLength v.line)) "") ""))]
    (if (!= v.exit 0)
      (Verdict :exit v.exit :line (str "FAIL " path " --only " only ": " (stringReplace rest "zero assertions executed" (str "zero assertions executed in " only))) :stderr v.stderr)
      (Verdict :exit 0 :line (str path " --only " only ": " (pairFirst counts) " assertion(s) ran in " only ", " (pairSecond counts) " refutation(s) ran (selected function, not a suite pass)") :stderr v.stderr)))

fn initAssertLine path: String asserts: Int64 refutes: Int64 -> String
  (str "FAIL " path ": ERR_ASSERT_AT_INIT: "
       (cond
         ((and (> asserts 0) (> refutes 0)) "assertion and refutation")
         ((> refutes 0) "refutation")
         (else "assertion"))
       " executed during module initialization of " (importPathOf path)
       " (" asserts " assertion(s), " refutes " refutation(s)); asserts and refutes run only from the test entry (D152) (after " asserts " asserts)")

fn initVerdict path: String exitCode: Int64 stderr: String -> (Option Verdict)
  (match (reportCounts stderr)
    ((none) (some (Verdict :exit 1 :line (str "FAIL " path ": ERR_TEST_FAILED: the module-initialization probe exited " exitCode " without an assertion report (after 0 asserts)") :stderr stderr)))
    ((some c) (cond
                ((> (+ (pairFirst c) (pairSecond c)) 0) (some (Verdict :exit 1 :line (initAssertLine path (pairFirst c) (pairSecond c)) :stderr "")))
                ((!= exitCode 0) (some (Verdict :exit 1 :line (str "FAIL " path ": ERR_TEST_FAILED: the module-initialization probe exited " exitCode " (after 0 asserts)") :stderr stderr)))
                (else (none)))))

fn initPhaseOff -> String
  (str (initPhaseEnv) "=")

fn initPhaseOn -> String
  (str (initPhaseEnv) "=init")

fn ! judgeInit! bin: String path: String prelude: String ran: Verdict -> Verdict
  (if (!= ran.exit 0)
    ran
    (let [(probe (runProc (listAppend (fr/niceWords) (list bin)) (some (withEnvOverrides! (list "ASL_ASSERT_REPORT=1" prelude (initPhaseOn))))))]
      (optionOr (initVerdict path probe.exitCode probe.stderr) ran)))

fn hostVerdictLine text: String -> String
  (let [(lines (stringLines text))
        (failLines (filter (fn [(l String)] -> Bool (stringStartsWith? l "FAIL ")) lines))]
    (match (listLast failLines)
      ((some f) f)
      ((none) (optionOr (listLast (filter (fn [(l String)] -> Bool (stringContains? l " assertion(s) executed")) lines)) ""))))

; (:m :ref HL-FIXWAVE :do "toolchainRoots fed its fingerprint hash two paths HL-DELETE can never produce again -- asl/host/out/asl-host and asl/host/out/libaslhost.a; both are dropped, leaving the native runtime archive, the prelude and the compiler sources that actually change the fingerprint")
fn ! toolchainRoots -> (List String)
  (map toolPath (nb/toolchainRootPaths))

fn ! fileDigest path: String -> String
  (match (fileReadBytes path)
    ((ok b) (bytesSha256 b))
    ((err e) (str "unreadable " e)))

fn ! digestLogPath -> (Option String)
  (envGet "ASL_NATIVE_DIGEST_LOG")

fn ! jobEventLog! line: String -> Unit
  (match (envGet "ASL_NATIVE_JOB_LOG")
    ((none) ())
    ((some _) (eprintln line)))

fn ! loggedDigest tag: String path: String -> String
  (let [(d (fileDigest path))
        (_ (match (digestLogPath)
             ((none) ())
             ((some logPath) (match (fileAppend logPath (str tag " " path "\n")) ((ok _) ()) ((err _) ())))))]
    d)

fn ! treeLines path: String -> (List String)
  (match (fileStat path)
    ((err e) (list (str path " missing " e)))
    ((ok st) (if st.isDir
               (match (dirList path)
                 ((err e) (list (str path " unlistable " e)))
                 ((ok names) (fold (fn [(acc (List String)) (n String)] -> (List String) (listAppend acc (treeLines (str path "/" n)))) (list) (listSort names))))
               (list (str path " " (fileDigest path))))))

; (:m :ref CLI-CLANG-PROBE :do "the shared resolver, from the toolchain root: :native :clang row, CLANG, then clang and clang-19 .. clang-15 on PATH")
fn ! clangCommand -> String
  (resultOr (ncli/clangFor! (toolRoot)) "clang")

fn ! jobSlots! -> Int64
  (let [(envJ (match (envGet "ASL_NATIVE_JOBS") ((none) 4) ((some s) (optionOr (stringToInt64 s) 4))))
        (cpus (resultOr (cpuCount) envJ))]
    (max 1 (min envJ cpus)))

fn ! optLevelFor mode: String -> String
  (optionOr (envGet "ASL_NATIVE_OPT") (if (= mode "test") "-O1" "-O2"))

fn ! fingerprintOf clangVersion: String targetTriple: String -> String
  (fingerprintIn (toolRoot) clangVersion targetTriple)

; (:m :ref FPNARROW :do "nativeTest.asl enters the fingerprint as its artifactSlice, not its bytes: a cached object, prelude, suite binary or checker verdict can only come from code the compile paths run, so editing a driver-only body (sweep, suite pool, test runner, verdict parsing, the key itself) or a top-level comment keeps every module warm; every other root still enters by content digest")
fn ! fpLinesIn root: String -> (List String)
  (let [(under (fn [(rel String)] -> String (if (= root ".") rel (str root "/" rel))))]
    (fold (fn [(acc (List String)) (r String)] -> (List String)
                       (listAppend acc (if (= r (selfSource))
                                         (list (match (fileReadString (under r))
                                                 ((err e) (str r " missing " e))
                                                 ((ok src) (str r " slice " (bytesSha256 (stringToBytes (artifactSlice src)))))))
                                         (map (fn [(l String)] -> String (relativeTo root l)) (treeLines (under r))))))
                     (list) (nb/toolchainRootPaths)))

fn ! fingerprintIn root: String clangVersion: String targetTriple: String -> String
  (let [(under (fn [(rel String)] -> String (if (= root ".") rel (str root "/" rel))))
        (lines (fpLinesIn root))
        (wide (bytesSha256 (stringToBytes (stringJoin (cons (format) (cons clangVersion (cons targetTriple lines))) "\n"))))
        (objLines (match (objectClosureCached! root lines)
                    ((none) lines)
                    ((some rels) (let [(kept (filter (fn [(l String)] -> Bool (let [(p (optionOr (listHead (stringSplit l " ")) ""))] (or (listContains? rels p) (not (stringStartsWith? p "asl/packages/"))))) lines))
                                       (outside (filter (fn [(p String)] -> Bool (not (rootCovered? p))) rels))]
                                   (listAppend kept (fold (fn [(acc (List String)) (p String)] -> (List String) (listAppend acc (map (fn [(l String)] -> String (relativeTo root l)) (treeLines (under p))))) (list) outside))))))
        (narrow (bytesSha256 (stringToBytes (stringJoin (cons "objectFp/1" (cons (format) (cons clangVersion (cons targetTriple objLines)))) "\n"))))]
    (str (optionOr (stringSlice narrow 0 32) narrow) (optionOr (stringSlice wide 0 32) wide)))

; (:m :ref NT-FP-NARROW :do "a 64-char fingerprint is two halves: the object half digests only the sources the compile path imports (objectClosureIn!) plus prelude, overlay, runtime archive and nativeTest's slice, and keys module and prelude objects; the whole fp, whose second half digests every toolchain root, still names slots, the self binary and checker verdicts, so a checker-only edit relinks and rechecks but compiles no module. A label fp (nativeOracle, tests) keys objects whole")
fn objectFp fp: String -> String
  (if (= (stringLength fp) 64) (optionOr (stringSlice fp 0 32) fp) fp)

; (:m :ref NT-FP-NARROW :do "nativeTest's imports that reach object bytes: lowering, linking (link imports asl-checker/check for match and script elaboration), LLVM emission and target routing; their resolver closure is the object half's source set")
fn objectSeeds -> (List String)
  (list "asl-ir/link" "asl-ir/lower" "asl-ir/types" "asl-target-llvm" "asl-target-llvm/ssa" "asl-target-llvm/libc" "asl-target-llvm/sysRoute"
        "asl-parser/ast" "asl-parser/reader" "asl-checker/check")

; (:m :ref NT-FP-NARROW :do "nativeTest's imports that only accept, reject, render, schedule or sweep: checker verdicts and their rendering, eval text balance, process guards, the CLI store and config, the resolver this key uses; fingerprintScopeTest fails when an import is in neither list, so a new import is classified before it can shape an object unkeyed")
fn nonObjectImports -> (List String)
  (list "asl-tools/corpusNative" "asl-tools/renderTag" "asl-syntax/asl/paren" "asl-tools/fleet/run" "asl-cli/nativeCli"
        "asl/packages/asl-cli/src/system" "asl/packages/asl-cli/src/asl1Cache" "asl/packages/asl-cli/src/nativeBuild" "asl/packages/asl-cli/src/rcConfig"
        "asl-cli/verify" "asl-compiler/checkCache" "asl-checker/checkCached" "asl-checker/resolve" "asl-tools/fleet/verdict")

; (:m :ref NT-FP-NARROW :do "the module header of a source: its lines up to the first column-0 form or comment after the module line (a header may hold blank lines, asl-target-llvm/ssa does); none when it does not open with (module or its parens do not balance outside strings, and then the closure memo is not trusted")
fn headerPrefix src: String -> (Option String)
  (let [(ls (stringLines src))
        (rest (optionOr (listTail ls) (list)))
        (stop (fn [(l String)] -> Bool (or (stringStartsWith? l "(") (or (stringStartsWith? l "fn ") (stringStartsWith? l ";")))))
        (body (stringJoin (cons (optionOr (listHead ls) "") (pairFirst (fold (fn [(acc (Pair (List String) Bool)) (l String)] -> (Pair (List String) Bool) (if (or (pairSecond acc) (stop l)) (pair (pairFirst acc) true) (pair (listAppend (pairFirst acc) (list l)) false))) (pair (list) false) rest))) "\n"))
        (bs (stringToBytes body))
        (depth (fold (fn [(acc (Pair Int64 Bool)) (i Int64)] -> (Pair Int64 Bool)
                       (let [(c (bytesGet bs i))]
                         (cond ((= c 34) (pair (pairFirst acc) (not (pairSecond acc))))
                               ((pairSecond acc) acc)
                               ((= c 40) (pair (+ (pairFirst acc) 1) false))
                               ((= c 41) (pair (- (pairFirst acc) 1) false))
                               (else acc))))
                     (pair 0 false) (range 0 (bytesLength bs))))]
    (if (and (stringStartsWith? body "(module") (and (= (pairFirst depth) 0) (not (pairSecond depth)))) (some body) (none)))

; (:m :ref NT-FP-NARROW :do "what can move the closure besides the closure files' headers: the seed list, every path under the roots (a new or removed module), and every config or manifest the resolver can read: the two workspace configs, a .asl.config.asn nested anywhere under a toolchain root, the configs of the directories above the root (the resolver scans up), and the manifest of every package under asl/packages, not only the root packages")
fn ! configsUnder! dir: String depth: Int64 -> (List String)
  (if (> depth 8)
    (list)
    (match (dirList dir)
      ((err _) (list))
      ((ok names)
       (fold (fn [(acc (List String)) (n String)] -> (List String)
               (let [(p (str dir "/" n))]
                 (cond
                   ((= n ".asl.config.asn") (listAppend acc (list p)))
                   ((match (fileStat p) ((ok st) st.isDir) ((err _) false)) (listAppend acc (configsUnder! p (+ depth 1))))
                   (else acc))))
             (list) (listSort names)))))

fn ! configsAbove! root: String -> (List String)
  (let [(parts (stringSplit (resultOr (realPath root) root) "/"))
        (dirs (map (fn [(i Int64)] -> String (stringJoin (listTake parts i) "/")) (range 1 (listLength parts))))]
    (filter (fn [(p String)] -> Bool (fileExists? p)) (map (fn [(d String)] -> String (str d "/.asl.config.asn")) dirs)))

fn ! closureContext root: String lines: (List String) -> String
  (let [(under (fn [(rel String)] -> String (if (= root ".") rel (str root "/" rel))))
        (pkgNames (listSort (resultOr (dirList (under "asl/packages")) (list))))
        (manifests (map (fn [(n String)] -> String (str "asl/packages/" n "/manifest.asn")) pkgNames))
        (nested (fold (fn [(acc (List String)) (r String)] -> (List String) (listAppend acc (configsUnder! (under r) 0))) (list) (nb/toolchainRootPaths)))
        (configs (listAppend (list ".asl.config.asn" "asl/.asl.config.asn") manifests))]
    (bytesSha256 (stringToBytes (stringJoin (listAppend (cons "closureMemo/2" (objectSeeds))
                                                        (listAppend (map (fn [(c String)] -> String (str c " " (fileDigest (under c)))) configs)
                                                                    (listAppend (map (fn [(c String)] -> String (str "nested " c " " (fileDigest c))) nested)
                                                                                (listAppend (map (fn [(c String)] -> String (str "above " c " " (fileDigest c))) (configsAbove! root))
                                                                                            (map (fn [(l String)] -> String (optionOr (listHead (stringSplit l " ")) "")) lines))))) "\n"))))

fn ! headerDigest root: String rel: String -> String
  (match (fileReadString (if (= root ".") rel (str root "/" rel)))
    ((err _) "")
    ((ok src) (match (headerPrefix src) ((none) "") ((some h) (bytesSha256 (stringToBytes h))))))

fn ! closureMemoPath root: String -> String
  (str (fingerprintMemoDir) "/closure-" (bytesSha256 (stringToBytes (resultOr (realPath root) root))))

; (:m :ref NT-FP-NARROW :do "a memo hit needs the same context and, for every remembered closure file, the same balanced header: the resolver costs about 2 s a call and only headers decide the closure, so a body edit anywhere keeps the memo and a header edit, new file, manifest or seed change re-resolves")
fn ! objectClosureMemo! root: String lines: (List String) -> (Option (List String))
  (match (fileReadString (closureMemoPath root))
    ((err _) (none))
    ((ok text) (let [(ls (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines text)))
                     (rows (map (fn [(l String)] -> (List String) (stringSplit l " ")) (optionOr (listTail ls) (list))))]
                 (if (and (= (optionOr (listHead ls) "") (closureContext root lines))
                          (and (not (listEmpty? rows))
                               (listAll? (fn [(r (List String))] -> Bool (let [(d (optionOr (listGet r 1) ""))] (and (not (stringEmpty? d)) (= d (headerDigest root (optionOr (listHead r) "")))))) rows)))
                   (some (map (fn [(r (List String))] -> String (optionOr (listHead r) "")) rows))
                   (none)))))

fn ! objectClosureCached! root: String lines: (List String) -> (Option (List String))
  (match (objectClosureMemo! root lines)
    ((some rels) (some rels))
    ((none) (let [(found (objectClosureIn! root))
                  (_ (match found
                       ((none) ())
                       ((some rels) (let [(rows (map (fn [(p String)] -> String (str p " " (headerDigest root p))) rels))]
                                      (if (listAny? (fn [(r String)] -> Bool (stringEndsWith? r " ")) rows)
                                        ()
                                        (do (dirCreate (fingerprintMemoDir))
                                            (writeAtomic (closureMemoPath root) (str (closureContext root lines) "\n" (stringJoin rows "\n") "\n"))
                                            ()))))))]
              found)))

fn rootCovered? rel: String -> Bool
  (listAny? (fn [(r String)] -> Bool (or (= rel r) (stringStartsWith? rel (str r "/")))) (nb/toolchainRootPaths))

; (:m :ref NT-FP-NARROW :do "root-relative sorted paths of the object seeds and their header-only resolver closure; none when a seed is missing, a closure has an error or unresolved import, or a path leaves the root, and then the object half covers every root")
fn ! objectClosureIn! root: String -> (Option (List String))
  (let [(real (resultOr (realPath root) root))
        (importer (str real "/" (selfSource)))
        (step (fn [(acc (Option (List String))) (seed String)] -> (Option (List String))
                (match acc
                  ((none) (none))
                  ((some ps) (let [(res (rsv/resolveImport! importer seed (rsv/emptyModIndex)))]
                               (match res.status
                                 ((resOk) (if (listContains? ps res.path)
                                            (some ps)
                                            (let [(c (rsv/loadModuleClosure! res.path false))]
                                              (if (and (listEmpty? c.errors) (listEmpty? c.unresolved))
                                                (some (fold (fn [(a (List String)) (p String)] -> (List String) (if (listContains? a p) a (listAppend a (list p)))) ps (cons res.path c.paths)))
                                                (none)))))
                                 (_ (none))))))))
        (found (fold step (some (list)) (objectSeeds)))]
    (match found
      ((none) (none))
      ((some ps) (let [(rels (map (fn [(p String)] -> String (relativeTo real (resultOr (realPath p) p))) ps))]
                   (if (listAny? (fn [(p String)] -> Bool (stringStartsWith? p "/")) rels) (none) (some (listSort rels)))))))


; (:m :ref FPNARROW :do "bodies that cannot shape a cached artifact: entry dispatch, the suite sweep and its pool, the test runner and verdict parsing, and the fingerprint itself; one of them still enters the slice when any other fn names it")
fn driverOnlyNames -> (List String)
  (list "main" "dispatch!" "testMain" "runTests" "prepareAll" "prepareAllIn" "suiteWorkersFor" "strideOrder" "unstride" "prepareCommand!"
        "runOne" "runFile" "runBuilt!" "runStaged!" "runKept!" "execStaged!" "evalExpression!"
        "verdictOf" "reportCounts" "hostVerdictLine" "failLine" "suiteFailLine" "initVerdict" "judgeInit!"
        "fingerprint" "fingerprintOf" "fingerprintIn" "fingerprintOr" "fingerprintMemoDir" "treeStamps" "toolchainRoots"
        "driverOnlyNames" "driverOnly?" "routeNames" "artifactSlice" "sliceStep" "sliceReach" "reachFrom" "scanLine" "closeToken" "identByte?" "itemNameOf")

; (:m :ref FPNARROW :do "main is driver-only for traversal, its routes to the runner and sweep stay out, yet its own text is hashed: the --compile-units route into compileUnitsWorker! runs in every worker, so an edit to main changes the fingerprint")
fn routeNames -> (List String)
  (list "main")

fn driverOnly? name: String -> Bool
  (or (listContains? (driverOnlyNames) name)
      (let [(bs (stringToBytes name))]
        (and (stringStartsWith? name "test") (> (bytesLength bs) 4) (>= (bytesGet bs 4) 65) (<= (bytesGet bs 4) 90))))

(schema LineScan
  (:f inString Bool)
  (:f text String)
  (:f idents (List String)))

(schema SliceItem
  (:f name String)
  (:f header Bool)
  (:f lines (List String))
  (:f idents (List String)))

(schema SliceAcc
  (:f inString Bool)
  (:f items (List SliceItem)))

fn identByte? b: Int64 -> Bool
  (or (and (>= b 97) (<= b 122)) (and (>= b 65) (<= b 90)) (and (>= b 48) (<= b 57)) (= b 95) (= b 33) (= b 63) (= b 45))

fn closeToken line: String tok: Int64 at: Int64 acc: (List String) -> (List String)
  (if (>= tok 0) (cons (optionOr (stringSlice line tok at) "") acc) acc)

; (:m :ref FPNARROW :do "one line, string state carried in: identifiers outside strings and comments are the references, and the text up to a comment is what the slice hashes")
fn scanLine line: String bs: Bytes n: Int64 i: Int64 inStr: Bool tok: Int64 acc: (List String) -> LineScan
  (cond
    ((>= i n) (LineScan :inString inStr :text line :idents (closeToken line tok n acc)))
    (inStr (let [(b (bytesGet bs i))]
             (cond ((= b 92) (scanLine line bs n (+ i 2) true -1 acc))
                   ((= b 34) (scanLine line bs n (+ i 1) false -1 acc))
                   (else (scanLine line bs n (+ i 1) true -1 acc)))))
    (else (let [(b (bytesGet bs i))]
            (cond ((identByte? b) (scanLine line bs n (+ i 1) false (if (>= tok 0) tok i) acc))
                  ((= b 59) (LineScan :inString false :text (optionOr (stringSlice line 0 i) "") :idents (closeToken line tok i acc)))
                  (else (scanLine line bs n (+ i 1) (= b 34) -1 (closeToken line tok i acc)))))))

fn itemNameOf line: String -> String
  (if (stringStartsWith? line "fn ")
    (let [(ws (stringSplit line " "))
          (w1 (optionOr (listGet ws 1) ""))]
      (if (= w1 "!") (optionOr (listGet ws 2) "") w1))
    "")

; (:m :ref FPNARROW :do "a line starting in column 0 outside a string opens a new top-level item; a misread boundary only moves lines into an item that is always kept, never out of one")
fn sliceStep acc: SliceAcc line: String -> SliceAcc
  (let [(bs (stringToBytes line))
        (n (bytesLength bs))
        (opens (or (listEmpty? acc.items) (and (not acc.inString) (> n 0) (!= (bytesGet bs 0) 32) (!= (bytesGet bs 0) 9))))
        (sc (scanLine line bs n 0 acc.inString -1 (list)))
        (cur (if opens (SliceItem :name (itemNameOf line) :header (stringStartsWith? line "(module") :lines (list) :idents (list))
                 (optionOr (listHead acc.items) (SliceItem :name "" :header false :lines (list) :idents (list)))))
        (rest (if opens acc.items (listDrop acc.items 1)))]
    (SliceAcc :inString sc.inString :items (cons (SliceItem :name cur.name :header cur.header :lines (if (and (not acc.inString) (stringEmpty? (stringTrim sc.text))) cur.lines (cons sc.text cur.lines)) :idents (listAppend sc.idents cur.idents)) rest)))

fn reachFrom refs: (Map String (List String)) todo: (List String) seen: (Map String Bool) -> (Map String Bool)
  (match (listHead todo)
    ((none) seen)
    ((some x) (if (or (mapHas? seen x) (not (mapHas? refs x)))
                (reachFrom refs (listDrop todo 1) seen)
                (reachFrom refs (listAppend (optionOr (mapGet refs x) (list)) (listDrop todo 1)) (mapSet seen x true)))))

; (:m :ref FPNARROW :do "kept fns: every fn not driver-only, every name a kept fn or a non-header item references, transitively; same-named fns merge their references")
fn sliceReach items: (List SliceItem) -> (Map String Bool)
  (let [(refs (fold (fn [(m (Map String (List String))) (it SliceItem)] -> (Map String (List String))
                      (if (stringEmpty? it.name) m (mapSet m it.name (listAppend it.idents (optionOr (mapGet m it.name) (list))))))
                    (mapEmpty) items))
        (seeds (fold (fn [(acc (List String)) (it SliceItem)] -> (List String)
                       (cond ((stringEmpty? it.name) (if it.header acc (listAppend it.idents acc)))
                             ((driverOnly? it.name) acc)
                             (else (cons it.name acc))))
                     (list) items))]
    (reachFrom refs seeds (mapEmpty)))

; (:m :ref FPNARROW :do "the module header, schemas, routeNames and kept fns in file order, comments and blank lines outside strings dropped")
fn artifactSlice src: String -> String
  (let [(items (listReverse (fold (fn [(acc SliceAcc) (l String)] -> SliceAcc (sliceStep acc l)) (SliceAcc :inString false :items (list)) (stringSplit src "\n")).items))
        (kept (sliceReach items))]
    (stringJoin (fold (fn [(acc (List String)) (it SliceItem)] -> (List String) (if (or (stringEmpty? it.name) (mapHas? kept it.name) (listContains? (routeNames) it.name)) (listAppend acc (listReverse it.lines)) acc))
                      (list) items)
                "\n"))

; (:m :ref RUN-ENTRY-REBUILD-COST :do "a stat walk of the toolchain roots: one path size mtime line per file and the newest mtime seen")
fn ! treeStamps path: String -> (Pair Int64 (List String))
  (match (fileStat path)
    ((err e) (pair 0 (list (str path " missing " e))))
    ((ok st) (if st.isDir
               (fold (fn [(acc (Pair Int64 (List String))) (n String)] -> (Pair Int64 (List String))
                       (let [(sub (treeStamps (str path "/" n)))]
                         (pair (max (pairFirst acc) (pairFirst sub)) (listAppend (pairSecond acc) (pairSecond sub)))))
                     (pair 0 (list)) (listSort (resultOr (dirList path) (list))))
               (pair st.mtimeNs (list (str path " " (stringFromInt64 st.size) " " (stringFromInt64 st.mtimeNs)))))))

fn ! fingerprintMemoDir -> String
  (str (cacheDir!) "/fingerprints")

; (:m :ref RUN-ENTRY-REBUILD-COST :do "every asl run fingerprints the toolchain (3.6 MB of compiler sources, 122 files, hashed per call: 280-420 ms of a warm run under fleet load, 2026-10-27); the digest is kept under the stat lines of those files, so an unchanged tree costs 122 stats. A tree with a file touched in the last 2 s is hashed and not kept, since an edit within the mtime grain could keep its stamp")
fn ! fingerprint -> String
  (let [(facts (ncli/clangFacts!))
        (clangVersion (optionOr (listGet facts 0) "clang absent"))
        (targetTriple (optionOr (listGet facts 1) "unknown-target"))
        (stamps (fold (fn [(acc (Pair Int64 (List String))) (r String)] -> (Pair Int64 (List String))
                        (let [(t (treeStamps r))] (pair (max (pairFirst acc) (pairFirst t)) (listAppend (pairSecond acc) (pairSecond t)))))
                      (pair 0 (list)) (toolchainRoots)))
        (memo (str (fingerprintMemoDir) "/" (bytesSha256 (stringToBytes (stringJoin (cons "fp/2" (cons (format) (cons clangVersion (cons targetTriple (pairSecond stamps))))) "\n")))))
        (kept (stringTrim (resultOr (fileReadString memo) "")))]
    (if (= (stringLength kept) 64)
      kept
      (let [(fp (fingerprintOf clangVersion targetTriple))
            (settled (< (pairFirst stamps) (- (nowNs) 2000000000)))
            (_ (if settled
                 (do (dirCreate (fingerprintMemoDir)) (writeAtomic memo fp) (prune (fingerprintMemoDir) (sys/baseName memo)))
                 ()))]
        fp)))

fn wrapperVersion -> String
  "wrapper/4;argvGuard;initPhase;peakNote"

fn slotKey path: String suiteDigest: String -> String
  (bytesSha256 (stringToBytes (str (format) "\n" (wrapperVersion) "\n" path "\n" suiteDigest)))

; (:m :ref MODKEY-OPTLEVEL :do "the linked binary carries the opt level its objects were compiled at, so a slot built under another ASL_NATIVE_OPT is another slot")
; (:m :ref NT-SLOT-PATHFREE :do "tree is accepted for callers and left out of the key: a slot is named by mode, opt, rc, root-relative suite path and suite digest, and the manifest of each closure file's content decides whether it holds in the asking tree, so a worktree reuses a binary another one linked")
fn suiteSlotKeyIn tree: String mode: String opt: String rc: String logicalPath: String digest: String -> String
  (slotKey (str mode opt rc ":" (importPathOf logicalPath)) digest)

fn ! treeOf root: String -> String
  (resultOr (realPath root) root)

fn ! suiteSlotKey mode: String logicalPath: String actualPath: String -> String
  (suiteSlotKeyIn (treeOf (toolRoot)) mode (optLevelFor mode) (rcTag (rcModeFor! logicalPath)) logicalPath (fileDigest actualPath))

fn ! suiteSlotKeyFor mode: String only: String logicalPath: String actualPath: String -> String
  (suiteSlotKeyIn (treeOf (toolRoot)) (if (stringEmpty? only) mode (str mode "#only=" only)) (optLevelFor mode) (rcTag (rcModeFor! logicalPath)) logicalPath (fileDigest actualPath))

fn relativeTo root: String path: String -> String
  (if (stringStartsWith? path (str root "/")) (optionOr (stringSlice path (+ (stringLength root) 1) (stringLength path)) path) path)

fn ms ns: Int64 -> Int64
  (/ ns 1000000)

; (:m :ref LINK-FAIL-MEMO-RACE :do "a dep entry may carry the digest of the text the build parsed (path TAB sha, closureDepsPinned): an edit landing mid-build left the file stamped after the build, so a failure caused by the old text was served (cached) until a closure file changed; a pinned entry whose file now differs is stamped with the pinned digest and no size or mtime, so the stat shortcut cannot hold it and the next lookup misses")
fn depPath d: String -> String
  (optionOr (listHead (stringSplit d "\t")) d)

fn depPin d: String -> String
  (optionOr (listGet (stringSplit d "\t") 1) "")

fn ! manifestTextWith prev: (Map String (List String)) kind: String deps: (List String) -> String
  (str (format) " " kind "\n" (stringJoin (map (fn [(d String)] -> String (str (manifestStampPinned prev (depPath d) (depPin d)) " " (depPath d))) deps) "\n") "\n")

fn ! manifestStampPinned prev: (Map String (List String)) p: String pin: String -> String
  (let [(st (manifestStamp prev p))
        (sha (optionOr (listHead (stringSplit st " ")) ""))]
    (if (or (stringEmpty? pin) (= pin sha)) st (str pin " -1 -1")))

fn ! manifestText kind: String deps: (List String) -> String
  (manifestTextWith (mapEmpty) kind deps)

fn ! manifestStamp prev: (Map String (List String)) p: String -> String
  (let [(st (fileStat (resolveIn (toolRoot) p)))
        (curSize (match st ((ok s) (stringFromInt64 s.size)) ((err _) "-1")))
        (curMtime (match st ((ok s) (stringFromInt64 s.mtimeNs)) ((err _) "-1")))
        (prevFs (mapGet prev p))
        (sha (match prevFs
               ((some fs) (if (and (= (optionOr (listGet fs 1) "") curSize) (= (optionOr (listGet fs 2) "") curMtime))
                            (optionOr (listGet fs 0) "")
                            (loggedDigest "manifestStamp" (resolveIn (toolRoot) p))))
               ((none) (loggedDigest "manifestStamp" (resolveIn (toolRoot) p)))))]
    (str sha " " curSize " " curMtime))

; (:m :ref NATIVE-DIGEST-STAMP-RED :do "a variant is built in a temp dir beside its siblings (publishVariant!), so the temp dir has no manifest of its own: the stamps a rebuild may reuse are its own manifest and then those of the variants of the same key dir, so an edit of one dependency re-digests that file only and not the untouched suite")
fn ! manifestPrevStamps slot: String -> (Map String (List String))
  (let [(parent (stringJoin (listReverse (optionOr (listTail (listReverse (stringSplit slot "/"))) (list))) "/"))]
    (fold (fn [(acc (Map String (List String))) (n String)] -> (Map String (List String))
            (let [(sib (manifestStampsAt (str parent "/" n)))]
              (fold (fn [(m (Map String (List String))) (k String)] -> (Map String (List String)) (if (mapHas? m k) m (mapSet m k (optionOr (mapGet sib k) (list)))))
                    acc (mapKeys sib))))
          (manifestStampsAt slot) (variantNames parent)))

fn ! manifestStampsAt slot: String -> (Map String (List String))
  (match (fileReadString (str slot "/manifest"))
    ((err _) (mapEmpty))
    ((ok text) (fold (fn [(m (Map String (List String))) (e (Option (List String)))] -> (Map String (List String))
                       (match e
                         ((none) m)
                         ((some fs) (if (= (listLength fs) 4) (mapSet m (optionOr (listGet fs 3) "") fs) m))))
                     (mapEmpty) (manifestEntries text))))

fn manifestKind text: String -> String
  (optionOr (listGet (stringSplit (optionOr (listHead (stringLines text)) "") " ") 1) "")

fn manifestEntry stamped: Bool line: String -> (Option (List String))
  (let [(parts (stringSplit line " "))]
    (cond
      ((and (not stamped) (>= (listLength parts) 2))
       (some (list (optionOr (listGet parts 0) "") "-" "-" (stringJoin (listDrop parts 1) " "))))
      ((< (listLength parts) 4) (none))
      (else (some (list (optionOr (listGet parts 0) "") (optionOr (listGet parts 1) "") (optionOr (listGet parts 2) "")
                        (stringJoin (listDrop parts 3) " "))))))

fn manifestEntries text: String -> (List (Option (List String)))
  (let [(header (optionOr (listHead (stringLines text)) ""))
        (stamped (or (stringStartsWith? header "nativeTest/5") (or (stringStartsWith? header "nativeTest/6") (stringStartsWith? header "nativeTest/7"))))]
    (map (fn [(l String)] -> (Option (List String)) (manifestEntry stamped l))
         (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (optionOr (listTail (stringLines text)) (list)))))

fn manifestFiles text: String -> (List String)
  (map (fn [(e (Option (List String)))] -> String (match e ((some fs) (optionOr (listGet fs 3) "")) ((none) ""))) (manifestEntries text))

fn resolveIn root: String p: String -> String
  (if (or (= root ".") (stringStartsWith? p "/")) p (str root "/" p))

fn ! entryHolds? root: String manifestMtime: Int64 fields: (List String) -> Bool
  (let [(p (resolveIn root (optionOr (listGet fields 3) "")))
        (sha (optionOr (listGet fields 0) ""))
        (size (optionOr (listGet fields 1) ""))
        (mtime (optionOr (listGet fields 2) ""))]
    (match (fileStat p)
      ((err _) false)
      ((ok st) (or (and (= (stringFromInt64 st.size) size)
                        (and (= (stringFromInt64 st.mtimeNs) mtime) (< st.mtimeNs manifestMtime)))
                   (= (loggedDigest "entryHolds" p) sha)))))

fn ! manifestHoldsAt root: String manifestMtime: Int64 text: String -> Bool
  (let [(entries (manifestEntries text))]
    (and (not (listEmpty? entries))
         (fold (fn [(acc Bool) (e (Option (List String)))] -> Bool
                 (and acc (match e ((none) false) ((some fs) (entryHolds? root manifestMtime fs)))))
               true entries)))

fn ! manifestHolds? text: String -> Bool
  (manifestHoldsAt "." -1 text)

fn ! writeAtomic path: String text: String -> (Result Unit String)
  (let [(tmp (str path ".tmp." (stringFromInt64 (procSelf)) "." (monotonicNs)))]
    (match (fileWrite tmp text)
      ((err e) (err e))
      ((ok _) (pathRename tmp path))))

fn ! entryHoldsLine root: String manifestMtime: Int64 fields: (List String) -> (Pair Bool String)
  (let [(path (optionOr (listGet fields 3) ""))
        (p (resolveIn root path))
        (sha (optionOr (listGet fields 0) ""))
        (size (optionOr (listGet fields 1) ""))
        (mtime (optionOr (listGet fields 2) ""))
        (staleLine (str sha " " size " " mtime " " path))]
    (match (fileStat p)
      ((err _) (pair false staleLine))
      ((ok st)
       (if (and (= (stringFromInt64 st.size) size) (and (= (stringFromInt64 st.mtimeNs) mtime) (< st.mtimeNs manifestMtime)))
         (pair true staleLine)
         (if (= (loggedDigest "entryHolds" p) sha)
           (pair true (str sha " " (stringFromInt64 st.size) " " (stringFromInt64 st.mtimeNs) " " path))
           (pair false staleLine))))))

fn manifestHeader text: String -> String
  (optionOr (listHead (stringLines text)) "")

fn fieldsLine fields: (List String) -> String
  (str (optionOr (listGet fields 0) "") " " (optionOr (listGet fields 1) "") " " (optionOr (listGet fields 2) "") " " (optionOr (listGet fields 3) ""))

fn ! manifestHoldsRestampAt root: String manifestMtime: Int64 text: String -> (Pair Bool String)
  (let [(entries (manifestEntries text))
        (folded (fold (fn [(acc (Pair Bool (List String))) (e (Option (List String)))] -> (Pair Bool (List String))
                        (match e
                          ((none) (pair false (pairSecond acc)))
                          ((some fs)
                           (if (not (pairFirst acc))
                             (pair false (listAppend (pairSecond acc) (list (fieldsLine fs))))
                             (let [(r (entryHoldsLine root manifestMtime fs))]
                               (pair (pairFirst r) (listAppend (pairSecond acc) (list (pairSecond r)))))))))
                      (pair true (list)) entries))]
    (pair (and (not (listEmpty? entries)) (pairFirst folded))
          (str (manifestHeader text) "\n" (stringJoin (pairSecond folded) "\n") "\n")))

fn ! manifestFileHolds? root: String path: String text: String -> Bool
  (let [(manifestMtime (match (fileStat path) ((ok st) st.mtimeNs) ((err _) -1)))
        (result (manifestHoldsRestampAt root manifestMtime text))
        (holds (pairFirst result))
        (freshText (pairSecond result))
        (stillSame (= (match (fileStat path) ((ok st) st.mtimeNs) ((err _) -1)) manifestMtime))]
    (do (if (and holds (and (!= freshText text) stillSame)) (if (restampOwner? root path) (writeAtomic path freshText) (ok ())) (ok ()))
        holds))

; (:m :ref NT-VARIANT-HOLD-RACE :do "two trees sharing a variant disagree on its entries' mtimes, and each restamp in place made the other's stamps stale again (a ping-pong of manifest rewrites); the first tree to restamp a manifest writes its real root beside it, and a tree that is not that root still validates by digest but leaves the stamps alone")
fn ! restampOwner? root: String path: String -> Bool
  (let [(mark (str path ".root"))
        (mine (resultOr (realPath root) root))]
    (match (fileReadString mark)
      ((ok other) (= (stringTrim other) mine))
      ((err _) (do (writeAtomic mark (str mine "\n")) true))))

fn interfaceDigest forms: (List ast/TopForm) -> String
  (let [(modHead (fold (fn [(acc (Option ast/ModuleNode)) (t ast/TopForm)] -> (Option ast/ModuleNode)
                         (match acc ((some _) acc) ((none) (match t ((ast/topModule m) (some m)) (_ (none))))))
                       (none) forms))
        (modName (match modHead ((some m) m.path) ((none) "")))
        (exports (match modHead ((some m) m.exported) ((none) (list))))
        (items (fold (fn [(acc (List String)) (t ast/TopForm)] -> (List String)
                       (match t
                         ((ast/topDefun d)
                          (if (listContains? exports d.name)
                            (cons (str "fn " d.name (if d.effect " !" "") " [" (stringJoin (map (fn [(p ast/Param)] -> String (str p.name ": " p.type)) d.params) " ") "] -> " d.retType) acc)
                            acc))
                         ((ast/topSchema s)
                          (if (listContains? exports s.name)
                            (cons (str "schema " s.name " " (stringJoin (map (fn [(f ast/AstField)] -> String (str "(:f " f.name " " f.type ")")) s.fields) " ")) acc)
                            acc))
                         ((ast/topEnum e)
                          (if (listContains? exports e.name)
                            (cons (str "enum " e.name " " (stringJoin (map (fn [(c ast/EnumCase)] -> String (str "(" c.name " " (stringJoin (map (fn [(p ast/Param)] -> String (str p.name ": " p.type)) c.fields) " ") ")")) e.cases) " ")) acc)
                            acc))
                         ((ast/topModule _) acc)
                         ((ast/topExpr _) acc)))
                     (list) forms))
        (sorted (listSort items))
        (canonical (str "(interface " modName "\n  " (stringJoin sorted "\n  ") "\n)"))]
    (bytesSha256 (stringToBytes canonical)))

fn moduleCacheKey compVer: String path: String srcHash: String importHashes: (List String) -> String
  (let [(body (str "mod/1\n" compVer "\n" path "\n" srcHash "\n" (stringJoin (listSort importHashes) "\n")))]
    (bytesSha256 (stringToBytes body)))

(schema Built
  (:f binary (Option String))
  (:f reason String)
  (:f cache String)
  (:f recompiled (List String))
  (:f reused (List String))
  (:f depsMs Int64)
  (:f asl1Ms Int64)
  (:f clangMs Int64))

fn firstLines text: String n: Int64 -> String
  (stringJoin (listTake (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines text)) n) " | ")

fn ! storeFallback slot: String deps: (List String) reason: String t: (List Int64) -> Built
  (let [(prevStamps (manifestPrevStamps slot))
        (stored (match (writeAtomic (str slot "/reason") reason)
                  ((err e) (err e))
                  ((ok _) (writeAtomic (str slot "/manifest") (manifestTextWith prevStamps "fallback" deps)))))]
    (do (match stored
          ((err e) (eprintln (str "nativeTest: cannot cache the fallback in " slot ": " e)))
          ((ok _) ()))
        (Built :binary (none) :reason reason :cache "miss" :recompiled (list) :reused (list)
               :depsMs (optionOr (listGet t 0) 0) :asl1Ms (optionOr (listGet t 1) 0) :clangMs (optionOr (listGet t 2) 0))))

; (:m :ref NATIVETEST-CACHE-KEY-IMPORTS-20261022 :do "a closure-load failure names a module the manifest never lists (only the suite file is recorded), so a cached verdict could not notice an edit to an imported module and kept serving the failure; loading is a parse-only step, so the failure is reported without being stored")
fn uncachedFailure reason: String t: (List Int64) -> Built
  (Built :binary (none) :reason reason :cache "miss" :recompiled (list) :reused (list)
         :depsMs (optionOr (listGet t 0) 0) :asl1Ms (optionOr (listGet t 1) 0) :clangMs (optionOr (listGet t 2) 0))

(schema ModCompileResult
  (:f path String)
  (:f ok Bool)
  (:f obj String)
  (:f recompiled Bool)
  (:f preludeRefs (List String))
  (:f initName String)
  (:f err String))

fn ! readVerifiedMeta metaPath: String objPath: String -> (Option (List String))
  (if (not (and (fileExists? objPath) (fileExists? metaPath)))
    (none)
    (match (fileReadString metaPath)
      ((err _) (none))
      ((ok metaText)
       (let [(lines (filter (fn [(s String)] -> Bool (not (stringEmpty? s))) (stringLines metaText)))]
         (if (< (listLength lines) 3)
           (none)
           (let [(storedSha (optionOr (listGet lines 0) ""))
                 (storedSize (optionOr (listGet lines 1) ""))
                 (storedMtime (optionOr (listGet lines 2) ""))
                 (refs (listDrop lines 3))
                 (st (fileStat objPath))
                 (curSize (match st ((ok s) (stringFromInt64 s.size)) ((err _) "-1")))
                 (curMtime (match st ((ok s) (stringFromInt64 s.mtimeNs)) ((err _) "-1")))]
             (if (not (= storedSize curSize))
               (none)
               (if (or (= storedMtime curMtime) (= storedSha (loggedDigest "readVerifiedMeta" objPath)))
                 (do (fileUtime metaPath (nowNs)) (some refs))
                 (none)))))))))

; (:m :ref RUN-ENTRY-REBUILD-COST :do "the fingerprint holds clang's version and target triple, so the host's uname -s -m is the same for every build under one fingerprint: it is spawned once per fingerprint and kept beside its slots as fp/uname (a few bytes), and a warm build forks no uname")
fn ! unameIn! cDir: String fp: String -> (Result String String)
  (let [(dir (str cDir "/" fp))
        (memo (str dir "/uname"))
        (kept (resultOr (fileReadString memo) ""))]
    (if (not (stringEmpty? (stringTrim kept)))
      (ok kept)
      (let [(out (runProc (list "uname" "-s" "-m") (none)))]
        (if (!= out.exitCode 0)
          (err (str "uname -s -m exited " out.exitCode ": " out.stderr))
          (do (dirCreate dir) (writeAtomic memo out.stdout)
              (ok out.stdout))))))

fn ! nativeFacts! cDir: String fp: String -> (Option libc/TripleFacts)
  (match (unameIn! cDir fp)
    ((err e) (do (eprintln (str "nativeTest: " e "; building unrouted")) (none)))
    ((ok text)
      (match (route/hostFactsOf text)
        ((err e) (do (eprintln (str "nativeTest: " e "; building unrouted")) (none)))
        ((ok f) f))))

fn emitModuleFor facts: (Option libc/TripleFacts) m: irTy/SsaModule -> (Result String (List irTy/IrDiag))
  (match facts ((some f) (nat/emitLlvmModuleFor f m)) ((none) (llvm/emitLlvmModule m)))

fn emitProgramFor facts: (Option libc/TripleFacts) m: irTy/SsaModule entry: String -> (Result String (List irTy/IrDiag))
  (match facts ((some f) (nat/emitLlvmProgramFor f m entry)) ((none) (llvm/emitLlvmProgram m entry)))

; (:m :ref HL-FIXWAVE :do "the unrouted (facts none) branch used to add asl/host/out/libaslhost.a to the link, the same dead-archive fallback build.asl's linkLibs! carried (HL-DELETE: no host archive exists, routed or not); both branches now link libaslrt.a alone, matching build.asl's own fix")
fn ! linkArchives facts: (Option libc/TripleFacts) -> (List String)
  (match facts ((some _) (list (toolPath "asl/host/out/libaslrt.a"))) ((none) (list (toolPath "asl/host/out/libaslrt.a"))))

fn overlayNamesOf o: lk/LinkUnit -> (List String)
  (lk/definedNames o)

fn overlayFormName t: ast/TopForm -> (Option String)
  (match t ((ast/topDefun d) (some d.name)) (_ (none)))

; (:m :ref KNOWCARDS-OVERLAY-DUP-20261018 :do "lk/overlayUnitAt! scans every *.asl file directly under nativeOverlayDir and concatenates their forms; a leaked printHostValidLib.asl temp fixture (.asl_chk_print_*.asl, gitignored but orphaned when its owning process is killed mid-test) landing in that directory duplicated every overlay function's defun form, so overlayRewrite's :only lowering produced two SsaFunctions named prelude.parquetOpen and verify's functions+externs duplicate check correctly flagged it; dedupe the overlay's own defun forms by name (first occurrence wins) before appending to prelude, so a stray extra file in that directory can never double-define a claimed builtin again")
fn dedupeOverlayFold acc: (Pair (Map String Bool) (List ast/TopForm)) t: ast/TopForm -> (Pair (Map String Bool) (List ast/TopForm))
  (let [(seen (pairFirst acc))
        (out (pairSecond acc))
        (name (overlayFormName t))
        (dup (match name ((none) false) ((some n) (mapHas? seen n))))]
    (if dup
      acc
      (pair (match name ((none) seen) ((some n) (mapSet seen n true))) (listAppend out (list t)))))

fn dedupeOverlayForms forms: (List ast/TopForm) -> (List ast/TopForm)
  (pairSecond (fold dedupeOverlayFold (pair (mapEmpty) (list)) forms))

fn withOverlay prelude: lk/LinkUnit o: lk/LinkUnit -> lk/LinkUnit
  (lk/LinkUnit :path prelude.path :name prelude.name :forms (listAppend prelude.forms (dedupeOverlayForms (optionOr (listTail o.forms) (list)))) :positions prelude.positions :imports prelude.imports)

fn moduleBuiltinNames functions: (List irTy/SsaFunction) -> (List String)
  (dedupeStr (fold (fn [(a (List String)) (f irTy/SsaFunction)] -> (List String) (listAppend a (lk/functionBuiltinRefs f))) (list) functions))

fn overlayResolved names: (List String) -> (Map String String)
  (fold (fn [(m (Map String String)) (n String)] -> (Map String String) (mapSet m n (str "prelude." n))) (mapEmpty) names)

fn overlayRewrite m: irTy/SsaModule px: lk/LinkUnit names: (List String) -> (Result irTy/SsaModule (List irTy/IrDiag))
  (let [(claimed (filter (fn [(n String)] -> Bool (listContains? names n)) (moduleBuiltinNames m.functions)))]
    (if (listEmpty? claimed)
      (ok m)
      (match (low/lowerLinked px.forms px.positions (low/LinkScope :path px.path :imports (mapEmpty) :prelude (list) :strings (list) :only (some claimed)))
        ((err ds) (err ds))
        ((ok sm)
          (let [(callees (filter (fn [(f irTy/SsaFunction)] -> Bool (listContains? claimed (optionOr (stringSlice f.name 8 (stringLength f.name)) ""))) sm.functions))
                (rewritten (lk/rewriteModuleBuiltinsAgainst (overlayResolved claimed) callees m))
                (externs (map (fn [(f irTy/SsaFunction)] -> irTy/SsaExtern (irTy/ssaExternTyped f.name (map (fn [(p irTy/SsaParam)] -> irTy/SsaTy p.ty) f.params) f.retTy)) callees))]
            (ok (irTy/ssaModule m.name m.strings m.types m.records (listAppend m.externs externs) m.globals rewritten.functions)))))))

fn overlayRounds px: lk/LinkUnit names: (List String) acc: lk/LinkAcc -> lk/LinkAcc
  (let [(functions (lk/allFunctions acc.modules))
        (defined (map (fn [(f irTy/SsaFunction)] -> String f.name) functions))
        (seeds (filter (fn [(n String)] -> Bool (and (listContains? names n) (not (listContains? defined (str "prelude." n))))) (moduleBuiltinNames functions)))]
    (if (or (listEmpty? seeds) (not (listEmpty? acc.diags)))
      acc
      (match (low/lowerLinked px.forms px.positions (low/LinkScope :path px.path :imports (mapEmpty) :prelude (list) :strings acc.strings :only (some seeds)))
        ((err ds) (lk/LinkAcc :strings acc.strings :modules acc.modules :requested acc.requested :diags (listAppend acc.diags ds)))
        ((ok m) (overlayRounds px names (lk/lowerPrelude px (lk/LinkAcc :strings m.strings :modules (listAppend acc.modules (list m)) :requested (listAppend acc.requested seeds) :diags acc.diags)))))))

(schema PendingObj
  (:f path String)
  (:f pid Int64)
  (:f outFd Int64)
  (:f errFd Int64)
  (:f tmpLl String)
  (:f tmpO String)
  (:f objPath String)
  (:f metaPath String)
  (:f pExts (List String))
  (:f initName String)
  (:f lowerMs Int64)
  (:f emitMs Int64)
  (:f llcStart Int64)
  (:f opt String)
  (:f lock String))

(schema UnitStep
  (:f done (Option ModCompileResult))
  (:f pending (Option PendingObj)))

fn unitFailed path: String e: String -> UnitStep
  (UnitStep :done (some (ModCompileResult :path path :ok false :obj "" :recompiled true :preludeRefs (list) :initName "" :err e)) :pending (none))

; (:m :ref BIN-NO-PERSIST-20261026 :do "the key holds the unit name: an implicit script module is named by its path as seen from the cwd (greet from its own dir, asl/packages/.../greet from the root), and an object compiled under one name linked under the other left greet.main undefined once run binaries stopped being reused")
; (:m :ref RUN-ENTRY-REBUILD-COST :do "the entry wrapper is keyed by its text, imports and inits, not its path: an ephemeral run writes it under a per-run name, and the same text lowers to the same object wherever it sits, so a warm run reuses the wrapper object instead of compiling it again")
; (:m :ref LEONSERVE-COLD-START :do "a module inside the workspace is keyed by its path from the workspace root, not the absolute one: the object holds the module name and root-relative loci only, so a worktree at another path with the same source and imports reuses the objects instead of compiling the whole closure again (226 modules, 529 s for leonServe in a fresh worktree)")
fn ! unitKey fp: String opt: String u: lk/LinkUnit ifaceMap: (Map String String) isEntry: Bool inits: (List String) -> String
  (unitKeyIn (selfRoot) fp opt u ifaceMap isEntry inits)

fn ! unitKeyIn root: String fp: String opt: String u: lk/LinkUnit ifaceMap: (Map String String) isEntry: Bool inits: (List String) -> String
  (moduleCacheKey (objectFp fp) (if isEntry "@entry" (relativeTo root u.path)) (parsedDigest u)
                  (listAppend (map (fn [(imp (Pair String String))] -> String (str (relativeTo root (pairSecond imp)) " " (optionOr (mapGet ifaceMap (pairSecond imp)) ""))) u.imports)
                              (cons (str "@name " u.name) (cons (str "@opt " opt) (if isEntry (list (str "@inits " (stringJoin inits ","))) (list))))))

; (:m :ref STALE-LINK-CACHE :do "the digest of the text the unit was parsed from (readUnit! @sha256): the file read again at key time could already hold an edit made mid-build, which stored the old object under the new text's key and served it, link failure included, until the text changed again")
fn ! parsedDigest u: lk/LinkUnit -> String
  (optionOr (mapGet u.positions "@sha256") (fileDigest u.path))

; (:m :ref RUN-ENTRY-REBUILD-COST :do "an ephemeral slot keeps only the objects of transient text (-e, -, eval) and of an entry whose closure holds such text; a script's entry object goes to the shared module cache, content-addressed and swept like any other")
fn ! slotObject? slot: String u: lk/LinkUnit units: (List lk/LinkUnit) isEntry: Bool -> Bool
  (and (ephemeralSlot? slot)
       (or (slotSource? u.path)
           (and isEntry (not (listEmpty? (filter (fn [(x lk/LinkUnit)] -> Bool (slotSource? x.path)) units))))))

; (:m :ref TEST-MUTATE :do "a mutant copy .STEM.mut.PID.N.asl is transient text too: its object and the entry built over it stay in the ephemeral slot and go with it")
fn slotSource? path: String -> Bool
  (or (transientSource? path) (mutantCopy? path))

fn mutantCopy? path: String -> Bool
  (let [(base (optionOr (listLast (stringSplit path "/")) path))]
    (and (stringStartsWith? base ".") (and (stringContains? base ".mut.") (stringEndsWith? base ".asl"))))

fn hitResult path: String objPath: String refs: (List String) -> ModCompileResult
  (ModCompileResult :path path :ok true :obj objPath :recompiled false
                    :preludeRefs (filter (fn [(r String)] -> Bool (not (stringStartsWith? r "@init:"))) refs)
                    :initName (optionOr (listHead (map (fn [(r String)] -> String (optionOr (stringSlice r 6 (stringLength r)) "")) (filter (fn [(r String)] -> Bool (stringStartsWith? r "@init:")) refs))) "")
                    :err "")

fn ! unitObjPath cDir: String fp: String opt: String slot: String u: lk/LinkUnit units: (List lk/LinkUnit) ifaceMap: (Map String String) isEntry: Bool inits: (List String) -> String
  (str (if (slotObject? slot u units isEntry) slot (modulesDirIn cDir)) "/" (unitKey fp opt u ifaceMap isEntry inits))

; (:m :ref RUN-ENTRY-REBUILD-COST :do "every unit of the closure, the entry last with the inits of the units before it, as compileUnitsStep keys them; none at the first unit whose object is not cached")
fn ! cachedUnits cDir: String fp: String opt: String slot: String units: (List lk/LinkUnit) ifaceMap: (Map String String) entry: lk/LinkUnit -> (Option (List ModCompileResult))
  (fold (fn [(acc (Option (List ModCompileResult))) (u lk/LinkUnit)] -> (Option (List ModCompileResult))
          (match acc
            ((none) (none))
            ((some rs)
             (let [(isEntry (= u.name entry.name))
                   (stem (unitObjPath cDir fp opt slot u units ifaceMap isEntry (filter (fn [(n String)] -> Bool (not (stringEmpty? n))) (map (fn [(r ModCompileResult)] -> String r.initName) rs))))]
               (match (readVerifiedMeta (str stem ".meta") (str stem ".o"))
                 ((none) (none))
                 ((some refs) (some (listAppend rs (list (hitResult u.path (str stem ".o") refs))))))))))
        (some (list)) units)

; (:m :ref RUN-ENTRY-REBUILD-COST :do "a build whose every unit object and the full prelude object are cached links them at once: the prelude and the native overlay are not parsed and nothing is lowered, so a warm run spawns one clang, the link")
fn ! cachedLink! cDir: String fp: String opt: String slot: String bin: String key: String uRes: (Result (List lk/LinkUnit) (List irTy/IrDiag)) t0: Int64 -> (Option Built)
  (match uRes
    ((err _) (none))
    ((ok units)
     (if (or (listEmpty? units) (not (fullPreludeWanted?)))
       (none)
       (let [(darwin (hostDarwin? cDir fp))
             (pStem (str (modulesDirIn cDir) "/prelude-full-" (fullPreludeKey fp (preludeDigestIn (toolRoot)) (optLevelFor "run") (preludeSectionFlags darwin))))]
         (match (readVerifiedMeta (str pStem ".meta") (str pStem ".o"))
           ((none) (none))
           ((some _)
            (match (cachedUnits cDir fp opt slot units (ifaceMapOf units) (optionOr (listGet units (- (listLength units) 1)) (lk/emptyUnit "")))
              ((none) (none))
              ((some results)
               (let [(t1 (monotonicNs))
                     (_ (telemetry "NATIVE-PRELUDE-CACHE :hit :full"))]
                 (some (linkUnits! slot bin (closureDepsPinned units key) (str pStem ".o") results darwin (nativeFacts! cDir fp) t0 t1 t1)))))))))))

; (:m :ref NT-COMPILE-ONCE :do "N processes that miss one module or prelude key at once compiled it N times (node2 2026-10-30: 45 Leon writers, prelude 114x, modules 86x, 128 clang on 8 cores). A miss now claims KEY.o.lock (pid, created exclusively); a loser waits for the verified object or the holder's death, then takes the key over. The holder releases after the object and metadata landed or the compile failed. A lock this process already holds, or a wait past claimWaitNs, compiles unclaimed as before")
(schema Claim (:f hit (Option (List String))) (:f lock String))

fn ! claimWaitNs! -> Int64
  (nb/claimWaitFor! (toolRoot))

fn ! claimObject! objPath: String metaPath: String deadlineNs: Int64 -> Claim
  (let [(lock (str objPath ".lock"))]
    (match (readVerifiedMeta metaPath objPath)
      ((some refs) (Claim :hit (some refs) :lock ""))
      ((none)
       (cond
         ((takeLock! lock 3)
          (match (readVerifiedMeta metaPath objPath)
            ((some refs) (do (releaseClaim! lock) (Claim :hit (some refs) :lock "")))
            ((none) (Claim :hit (none) :lock lock))))
         ((= (optionOr (lockPid lock) 0) (procSelf)) (Claim :hit (none) :lock ""))
         ((>= (monotonicNs) deadlineNs) (Claim :hit (none) :lock ""))
         (else (do (sleepMs 200) (claimObject! objPath metaPath deadlineNs)))))))

fn ! releaseClaim! lock: String -> Unit
  (if (and (not (stringEmpty? lock)) (= (optionOr (lockPid lock) 0) (procSelf)))
    (match (pathRemove lock) ((ok _) ()) ((err _) ()))
    ())

fn ! settled! lock: String step: UnitStep -> UnitStep
  (match step.pending
    ((some _) step)
    ((none) (do (releaseClaim! lock) step)))

fn ! compileUnitPrepare facts: (Option libc/TripleFacts) cDir: String fp: String u: lk/LinkUnit units: (List lk/LinkUnit) ifaceMap: (Map String String) prelude: lk/LinkUnit px: lk/LinkUnit ovlNames: (List String) entry: lk/LinkUnit slot: String counter: Int64 inits: (List String) opt: String -> UnitStep
  (let [(isEntry (= u.name entry.name))
        (uKey (unitKey fp opt u ifaceMap isEntry inits))
        (objDir (if (slotObject? slot u units isEntry) slot (modulesDirIn cDir)))
        (objPath (str objDir "/" uKey ".o"))
        (metaPath (str objDir "/" uKey ".meta"))
        (claim (claimObject! objPath metaPath (+ (monotonicNs) (claimWaitNs!))))]
    (match claim.hit
      ((some refs)
       (UnitStep :done (some (hitResult u.path objPath refs)) :pending (none)))
      ((none)
       (settled! claim.lock
       (let [(_ (if (fileExists? objPath) (pathRemove objPath) (ok ())))
             (_ (if (fileExists? metaPath) (pathRemove metaPath) (ok ())))
             (scope (low/LinkScope :path u.path :imports (lk/importForms units u) :prelude prelude.forms :strings (list) :only (none)))
             (lowerStart (monotonicNs))
             (mRes (match (low/lowerLinked u.forms u.positions scope) ((err ds0) (err ds0)) ((ok m0) (overlayRewrite m0 px ovlNames))))
             (lowerEnd (monotonicNs))
             (_ (telemetry (str "NATIVE-MODULE-PHASE " u.path " :lowerMs " (ms (- lowerEnd lowerStart)))))]
        (match mRes
          ((err ds) (unitFailed u.path (stringJoin (map (fn [(d irTy/IrDiag)] -> String (str d.locus ": [" d.code "] " d.message)) ds) "; ")))
          ((ok m)
           (let [(emitStart (monotonicNs))
                 (llRes (if isEntry
                          (match (emitProgramFor facts m (str m.name ".main"))
                            ((err ds) (err ds))
                            ((ok text) (match (llvm/linkInits text (cons "prelude" inits))
                                         ((ok linked) (ok linked))
                                         ((err e) (err (list (irTy/makeIrDiag "ERR_LLVM_ENTRY" e u.path)))))))
                          (emitModuleFor facts m)))
                 (emitEnd (monotonicNs))
                 (_ (telemetry (str "NATIVE-MODULE-PHASE " u.path " :emitMs " (ms (- emitEnd emitStart)))))]
             (match llRes
               ((err ds2) (unitFailed u.path (stringJoin (map (fn [(d irTy/IrDiag)] -> String (str d.locus ": [" d.code "] " d.message)) ds2) "; ")))
               ((ok ll)
                (let [(tmpLl (str slot "/" uKey "." (stringFromInt64 (procSelf)) "." (stringFromInt64 counter) ".ll"))
                      (tmpO (str slot "/" uKey "." (stringFromInt64 (procSelf)) "." (stringFromInt64 counter) ".part.o"))]
                  (match (writeAtomic tmpLl ll)
                    ((err we) (unitFailed u.path (str "cannot write " tmpLl ": " we)))
                    ((ok _)
                     (UnitStep :done (none)
                               :pending (some (PendingObj :path u.path :pid 0 :outFd -1 :errFd -1 :tmpLl tmpLl :tmpO tmpO :objPath objPath :metaPath metaPath
                                                          :pExts (filter (fn [(n String)] -> Bool (stringStartsWith? n "prelude.")) (map (fn [(e irTy/SsaExtern)] -> String e.name) m.externs))
                                                          :initName (if (llvm/definesInit? ll m.name) m.name "")
                                                          :lowerMs (ms (- lowerEnd lowerStart)) :emitMs (ms (- emitEnd emitStart)) :llcStart 0 :opt opt :lock claim.lock))))))))))))))))

fn ! compileUnitSpawn p: PendingObj -> UnitStep
  (match (procSpawnv (list (clangCommand) p.opt "-Wno-override-module" "-c" p.tmpLl "-o" p.tmpO) (none) (none))
    ((err e) (do (releaseClaim! p.lock) (unitFailed p.path (str "spawn failed: " e))))
    ((ok sp)
     (let [(_ (fdClose sp.stdin))
           (_ (fdNonBlocking sp.stdout true))
           (_ (fdNonBlocking sp.stderr true))
           (startNs (monotonicNs))
           (_ (jobEventLog! (str "NATIVE-JOB-SPAWN :pid " sp.pid " :tNs " startNs " :path " p.path)))]
       (UnitStep :done (none)
                 :pending (some (PendingObj :path p.path :pid sp.pid :outFd sp.stdout :errFd sp.stderr :tmpLl p.tmpLl :tmpO p.tmpO
                                            :objPath p.objPath :metaPath p.metaPath :pExts p.pExts :initName p.initName
                                            :lowerMs p.lowerMs :emitMs p.emitMs :llcStart startNs :opt p.opt :lock p.lock))))))

; (:m :ref NT-COMPILE-ONCE :do "the claim on the unit key is released only after the object and its metadata landed or the compile failed, so a waiter wakes to a verified hit or takes the key over")
fn ! compileUnitFinish p: PendingObj -> ModCompileResult
  (let [(r (compileUnitLand p))
        (_ (releaseClaim! p.lock))]
    r)

fn ! compileUnitLand p: PendingObj -> ModCompileResult
  (let [(cRes (pumpCollect p.outFd p.errFd "" "" true true p.pid))
        (finishNs (monotonicNs))
        (llcMs (ms (- finishNs p.llcStart)))
        (_ (telemetry (str "NATIVE-MODULE-PHASE " p.path " :llcMs " llcMs)))
        (_ (jobEventLog! (str "NATIVE-JOB-FINISH :pid " p.pid " :tNs " finishNs " :path " p.path)))
        (rmLl (if (some? (envGet "ASL_NATIVE_KEEP_LL")) (ok ()) (pathRemove p.tmpLl)))
        (fail (fn [(e String)] -> ModCompileResult (ModCompileResult :path p.path :ok false :obj "" :recompiled true :preludeRefs (list) :initName "" :err e)))]
    (if (!= cRes.exitCode 0)
      (fail (firstLines cRes.stderr 3))
      (match (pathRename p.tmpO p.objPath)
        ((err me) (fail (str "cannot move to " p.objPath ": " me)))
        ((ok _)
         (let [(objSha (fileDigest p.objPath))
               (objStat (fileStat p.objPath))
               (objSize (match objStat ((ok st) (stringFromInt64 st.size)) ((err _) "-1")))
               (objMtime (match objStat ((ok st) (stringFromInt64 st.mtimeNs)) ((err _) "-1")))
               (metaContent (stringJoin (cons objSha (cons objSize (cons objMtime (listAppend p.pExts (if (stringEmpty? p.initName) (list) (list (str "@init:" p.initName))))))) "\n"))]
           (match (writeAtomic p.metaPath metaContent)
             ((err me) (fail (str "cannot write metadata " p.metaPath ": " me)))
             ((ok _) (do (telemetry (str "NATIVE-MODULE-PHASES :lowerMs " p.lowerMs " :emitMs " p.emitMs " :llcMs " llcMs))
                         (ModCompileResult :path p.path :ok true :obj p.objPath :recompiled true :preludeRefs p.pExts :initName p.initName :err "")))))))))

(schema PreludeCompileResult
  (:f ok Bool)
  (:f obj String)
  (:f err String))

(schema PendingPrelude
  (:f pid Int64)
  (:f outFd Int64)
  (:f errFd Int64)
  (:f tmpPLl String)
  (:f tmpPO String)
  (:f preludeObj String)
  (:f preludeMeta String)
  (:f lock String))

(schema PreludeStep
  (:f done (Option PreludeCompileResult))
  (:f pending (Option PendingPrelude)))

fn dedupeStr xs: (List String) -> (List String)
  (fold (fn [(acc (List String)) (s String)] -> (List String) (if (listContains? acc s) acc (cons s acc))) (list) xs)

fn preludeFailed err: String -> PreludeStep
  (PreludeStep :done (some (PreludeCompileResult :ok false :obj "" :err err)) :pending (none))

fn ! compilePreludeSpawn slot: String preludeKey: String preludeObj: String preludeMeta: String rawLl: String counter: Int64 opt: String extra: (List String) lock: String -> PreludeStep
  (let [(pLl (llvm/ensureInit rawLl "prelude"))
        (tmpPLl (str slot "/prelude-" preludeKey "." (stringFromInt64 (procSelf)) "." (stringFromInt64 counter) ".ll"))
        (tmpPO (str slot "/prelude-" preludeKey "." (stringFromInt64 (procSelf)) "." (stringFromInt64 counter) ".part.o"))
        (wRes (writeAtomic tmpPLl pLl))]
    (match wRes
      ((err we) (do (releaseClaim! lock) (preludeFailed (str "cannot write " tmpPLl ": " we))))
      ((ok _)
       (match (procSpawnv (cons (clangCommand) (cons opt (listAppend extra (list "-Wno-override-module" "-c" tmpPLl "-o" tmpPO)))) (none) (none))
         ((err e) (do (releaseClaim! lock) (preludeFailed (str "spawn failed: " e))))
         ((ok sp)
          (let [(_ (fdClose sp.stdin))
                (_ (fdNonBlocking sp.stdout true))
                (_ (fdNonBlocking sp.stderr true))]
            (PreludeStep :done (none)
                         :pending (some (PendingPrelude :pid sp.pid :outFd sp.stdout :errFd sp.stderr :tmpPLl tmpPLl :tmpPO tmpPO :preludeObj preludeObj :preludeMeta preludeMeta :lock lock)))))))))

fn ! compilePreludeAwait pp: PendingPrelude -> PreludeCompileResult
  (let [(r (compilePreludeLand pp))
        (_ (releaseClaim! pp.lock))]
    r)

fn ! compilePreludeLand pp: PendingPrelude -> PreludeCompileResult
  (let [(cRes (pumpCollect pp.outFd pp.errFd "" "" true true pp.pid))
        (rmLl (if (some? (envGet "ASL_NATIVE_KEEP_LL")) (ok ()) (pathRemove pp.tmpPLl)))]
    (if (!= cRes.exitCode 0)
      (do (if (fileExists? pp.tmpPO) (match (pathRemove pp.tmpPO) ((ok _) ()) ((err _) ())) ())
          (PreludeCompileResult :ok false :obj "" :err (firstLines cRes.stderr 3)))
      (match (pathRename pp.tmpPO pp.preludeObj)
        ((err me) (PreludeCompileResult :ok false :obj "" :err (str "cannot move to " pp.preludeObj ": " me)))
        ((ok _)
         (let [(objSha (fileDigest pp.preludeObj))
               (objStat (fileStat pp.preludeObj))
               (objSize (match objStat ((ok st) (stringFromInt64 st.size)) ((err _) "-1")))
               (objMtime (match objStat ((ok st) (stringFromInt64 st.mtimeNs)) ((err _) "-1")))
               (metaContent (stringJoin (list objSha objSize objMtime) "
"))
               (metaRes (writeAtomic pp.preludeMeta metaContent))]
           (match metaRes
             ((err me) (PreludeCompileResult :ok false :obj "" :err (str "cannot write metadata " pp.preludeMeta ": " me)))
             ((ok _) (PreludeCompileResult :ok true :obj pp.preludeObj :err ""))))))))

fn ! compilePreludeAwaitStep step: PreludeStep -> PreludeCompileResult
  (match step.pending
    ((some pp) (compilePreludeAwait pp))
    ((none) (optionOr step.done (PreludeCompileResult :ok false :obj "" :err "no prelude build was started"))))

fn ! hostDarwin? cDir: String fp: String -> Bool
  (match (unameIn! cDir fp)
    ((ok text) (= (optionOr (listHead (stringSplit (stringTrim text) " ")) "") "Darwin"))
    ((err _) false))

fn ! preludeSectionFlags darwin: Bool -> (List String)
  (if darwin (list) (list "-ffunction-sections" "-fdata-sections"))

fn ! deadStripFlags darwin: Bool -> (List String)
  (if darwin (list "-Wl,-dead_strip") (list "-Wl,--gc-sections"))

; (:m :ref NATIVE-LOWER-GAPS :do "a closure that does not load is the program's own error (an unresolved import), not a native gap: its reason leads with the first diagnostic's code, which failLine keeps as the FAIL code; a parse error carries its path:line:col")
fn loadFailure ds: (List irTy/IrDiag) -> String
  (str (match (listHead ds) ((some d) d.code) ((none) "ERR_NATIVE_UNSUPPORTED")) ": closure load failed: " (stringJoin (map (fn [(d irTy/IrDiag)] -> String (if (and (= d.code "ERR_LOWER_PARSE") (not (stringEmpty? d.locus))) (str d.locus ": " d.message) d.message)) ds) "; "))

; (:m :ref U4-MARKER-PARITY :do "a checker-rejected reason (cache :checker-reject) already names its own path:line:col CODE, cosmetically rewritten back to the logical path the caller knows (checkerRejection!'s stringReplace); failReason must not re-wrap that behind ERR_NATIVE_UNSUPPORTED just because it does not start with ERR_")
fn failReason reason: String path: String -> String
  (str (if (or (stringStartsWith? reason "ERR_") (stringStartsWith? reason path)) "" "ERR_NATIVE_UNSUPPORTED: ") reason)

fn failLine path: String reason: String -> String
  (str "FAIL " path ": " (failReason reason path) " (after 0 asserts)")

fn diagText ds: (List irTy/IrDiag) -> String
  (stringJoin (map (fn [(d irTy/IrDiag)] -> String (str d.locus ": [" d.code "] " d.message)) ds) "; ")

fn preludeLl facts: (Option libc/TripleFacts) prelude: lk/LinkUnit ovlNames: (List String) preludeFns: (List String) -> (Result String String)
  (if (listEmpty? preludeFns)
    (match (llvm/emitLlvmModule (irTy/ssaModule "prelude" (list) (list) (list) (list) (list) (list)))
      ((err ds) (err (stringJoin (map (fn [(d irTy/IrDiag)] -> String d.message) ds) "; ")))
      ((ok pLl) (ok pLl)))
    (match (low/lowerLinked prelude.forms prelude.positions
                         (low/LinkScope :path prelude.path :imports (mapEmpty) :prelude (list) :strings (list) :only (some preludeFns)))
      ((err ds) (err (diagText ds)))
      ((ok m0)
       (let [(initAcc (lk/LinkAcc :strings m0.strings :modules (list m0) :requested preludeFns :diags (list)))
             (withPrelude (overlayRounds prelude ovlNames (lk/lowerPrelude prelude initAcc)))]
         (if (not (listEmpty? withPrelude.diags))
           (err (diagText withPrelude.diags))
           (let [(preludeMods withPrelude.modules)
                 (allPDecls (fold (fn [(a (List irTy/SsaTypeDecl)) (m irTy/SsaModule)] -> (List irTy/SsaTypeDecl) (listAppend a m.types)) (list) preludeMods))
                 (allPRecs (fold (fn [(a (List irTy/SsaRecordDecl)) (m irTy/SsaModule)] -> (List irTy/SsaRecordDecl) (listAppend a m.records)) (list) preludeMods))
                 (preludeMod (lk/rewriteModuleBuiltins (overlayResolved (filter (fn [(n String)] -> Bool (listContains? ovlNames n)) (moduleBuiltinNames (lk/allFunctions preludeMods))))
                               (irTy/ssaModule "prelude" withPrelude.strings (lk/firstByName allPDecls) (lk/firstRecordByName allPRecs) (list) (list) (lk/allFunctions preludeMods))))]
             (match (emitModuleFor facts preludeMod)
               ((err ds2) (err (diagText ds2)))
               ((ok pLl) (ok pLl)))))))))

fn ! dropStale objPath: String metaPath: String -> Unit
  (do (if (fileExists? objPath) (match (pathRemove objPath) ((ok _) ()) ((err _) ())) ())
      (if (fileExists? metaPath) (match (pathRemove metaPath) ((ok _) ()) ((err _) ())) ()))

fn ! compileSubsetPrelude facts: (Option libc/TripleFacts) cDir: String fp: String allPreludeRefs: (List String) prelude: lk/LinkUnit ovlNames: (List String) slot: String counter: Int64 opt: String extra: (List String) -> PreludeStep
  (let [(preludeFns (map (fn [(n String)] -> String (optionOr (stringSlice n 8 (stringLength n)) n)) allPreludeRefs))
        (preludeKey (bytesSha256 (stringToBytes (str "prelude/2
" (objectFp fp) "
" (preludeDigestIn (toolRoot)) "
" (stringJoin (listSort preludeFns) ",")))))
        (preludeObj (str (modulesDirIn cDir) "/prelude-" preludeKey ".o"))
        (preludeMeta (str (modulesDirIn cDir) "/prelude-" preludeKey ".meta"))
        (claim (claimObject! preludeObj preludeMeta (+ (monotonicNs) (claimWaitNs!))))]
    (match claim.hit
      ((some _)
       (do (telemetry "NATIVE-PRELUDE-CACHE :hit :subset")
           (PreludeStep :done (some (PreludeCompileResult :ok true :obj preludeObj :err "")) :pending (none))))
      ((none)
       (let [(_ (dropStale preludeObj preludeMeta))]
         (match (preludeLl facts prelude ovlNames preludeFns)
           ((err e) (do (releaseClaim! claim.lock) (preludeFailed e)))
           ((ok pLl) (compilePreludeSpawn slot preludeKey preludeObj preludeMeta pLl counter opt extra claim.lock)))))))

; (:m :ref PRELUDEKEY :do "fp alone is the caller's claim and some callers pass a label (nativeOracle selfBuild), so a prelude object keyed by fp outlived its prelude: a 2026-10-18 object without HashMap was linked into units calling prelude.hashMapEmpty. Prelude keys now also cover the digests of the prelude source and native overlay files actually compiled")
fn ! preludeDigestIn root: String -> String
  (let [(at (fn [(rel String)] -> String (if (= root ".") rel (str root "/" rel))))
        (overlay (lk/nativeOverlayDir))
        (overlayDir (if (stringEndsWith? overlay "/") (optionOr (stringSlice overlay 0 (- (stringLength overlay) 1)) overlay) overlay))]
    (bytesSha256 (stringToBytes (stringJoin (map (fn [(l String)] -> String (relativeTo root l)) (listAppend (treeLines (at (lk/preludePath))) (treeLines (at overlayDir)))) "\n"))))

fn fullPreludeKey fp: String preludeDigest: String opt: String extra: (List String) -> String
  (bytesSha256 (stringToBytes (str "preludeFull/2\n" (objectFp fp) "\n" preludeDigest "\n" opt "\n" (stringJoin extra " "))))

fn ! compileFullPrelude facts: (Option libc/TripleFacts) cDir: String fp: String prelude: lk/LinkUnit ovlNames: (List String) slot: String counter: Int64 opt: String extra: (List String) -> (Option PreludeStep)
  (let [(key (fullPreludeKey fp (preludeDigestIn (toolRoot)) opt extra))
        (preludeObj (str (modulesDirIn cDir) "/prelude-full-" key ".o"))
        (preludeMeta (str (modulesDirIn cDir) "/prelude-full-" key ".meta"))
        (marker (str (modulesDirIn cDir) "/prelude-full-" key ".unsupported"))]
    (cond
      ((some? (readVerifiedMeta preludeMeta preludeObj))
       (do (telemetry "NATIVE-PRELUDE-CACHE :hit :full")
           (some (PreludeStep :done (some (PreludeCompileResult :ok true :obj preludeObj :err "")) :pending (none)))))
      ((fileExists? marker)
       (do (telemetry "NATIVE-PRELUDE-FULL :unsupported (cached); compiling the referenced subset")
           (none)))
      (else
       (let [(claim (claimObject! preludeObj preludeMeta (+ (monotonicNs) (claimWaitNs!))))]
         (match claim.hit
           ((some _)
            (do (telemetry "NATIVE-PRELUDE-CACHE :hit :full :waited")
                (some (PreludeStep :done (some (PreludeCompileResult :ok true :obj preludeObj :err "")) :pending (none)))))
           ((none)
            (let [(_ (dropStale preludeObj preludeMeta))
                  (names (listSort (dedupeStr (lk/definedNames prelude))))]
              (match (preludeLl facts prelude ovlNames names)
                ((err e)
                 (do (telemetry (str "NATIVE-PRELUDE-FULL :unsupported " (firstLines e 1) "; compiling the referenced subset"))
                     (match (writeAtomic marker e) ((ok _) ()) ((err we) (eprintln (str "nativeTest: cannot write " marker ": " we))))
                     (releaseClaim! claim.lock)
                     (none)))
                ((ok pLl)
                 (do (telemetry (str "NATIVE-PRELUDE-CACHE :miss :full :fns " (listLength names)))
                     (some (compilePreludeSpawn slot (str "full-" key) preludeObj preludeMeta pLl counter opt extra claim.lock))))))))))))

fn ! fullPreludeWanted? -> Bool
  (match (envGet "ASL_NATIVE_PRELUDE") ((some v) (!= v "subset")) ((none) true))

fn ! finishOldest acc: (List ModCompileResult) inFlight: (List PendingObj) -> (Pair (List ModCompileResult) (List PendingObj))
  (match (listHead inFlight)
    ((none) (pair acc inFlight))
    ((some p) (pair (listAppend acc (list (compileUnitFinish p))) (optionOr (listTail inFlight) (list)))))

fn ! drainAllPending acc: (List ModCompileResult) inFlight: (List PendingObj) -> (List ModCompileResult)
  (if (listEmpty? inFlight)
    acc
    (let [(r (finishOldest acc inFlight))]
      (drainAllPending (pairFirst r) (pairSecond r))))

; (:m :ref NT-CACHE-ABS-PATH-KEY :do "the entry's inits follow the closure order of their units, not the order the objects settled: cached units used to come before the ones still at llc, so the entry key and its init call order changed with the hit pattern, a worktree whose library objects were all cached never met the entry object built beside a compile (1 llc per suite), and a dependent's init could run before its import's")
fn initsInUnitOrder paths: (List String) named: (List (Pair String String)) -> (List String)
  (let [(byPath (fold (fn [(m (Map String String)) (n (Pair String String))] -> (Map String String) (mapSet m (pairFirst n) (pairSecond n))) (mapEmpty) named))]
    (filter (fn [(n String)] -> Bool (not (stringEmpty? n)))
            (map (fn [(p String)] -> String (optionOr (mapGet byPath p) "")) paths)))

; (:m :ref NATIVE-TEST-HANG-CLANG-ZOMBIES :do "a unit key another live process claims, with no verified object yet: the step that meets one first finishes every object it has in flight, releasing their claims, and only then waits. Waiting while holding claims let suites wait on each other in a cycle (node2 2026-11-20: four suites, each holding 2-3 module claims behind exited clang children, each waiting 900 s on another's), so a waiter now holds no unit claim and no wait cycle can form")
fn ! claimBusy! stem: String -> Bool
  (let [(obj (str stem ".o"))
        (lock (str obj ".lock"))]
    (and (lockLive? lock)
         (and (!= (optionOr (lockPid lock) 0) (procSelf))
              (none? (readVerifiedMeta (str stem ".meta") obj)))))

fn ! compileUnitsStep facts: (Option libc/TripleFacts) cDir: String fp: String units: (List lk/LinkUnit) allUnits: (List lk/LinkUnit) ifaceMap: (Map String String) prelude: lk/LinkUnit px: lk/LinkUnit ovlNames: (List String) entry: lk/LinkUnit slot: String idx: Int64 acc: (List ModCompileResult) inFlight: (List PendingObj) jobs: Int64 opt: String -> (Pair (List ModCompileResult) (List PendingObj))
  (match (listHead units)
    ((none) (pair acc inFlight))
    ((some u)
     (let [(_ (leaveIfOrphaned!))
           (inits (initsInUnitOrder (map (fn [(x lk/LinkUnit)] -> String x.path) allUnits)
                                    (listAppend (map (fn [(r ModCompileResult)] -> (Pair String String) (pair r.path r.initName)) acc)
                                                (map (fn [(p PendingObj)] -> (Pair String String) (pair p.path p.initName)) inFlight))))
           (preTrim (if (>= (listLength inFlight) jobs) (finishOldest acc inFlight) (pair acc inFlight)))
           (drained (if (and (not (listEmpty? (pairSecond preTrim)))
                             (claimBusy! (unitObjPath cDir fp opt slot u allUnits ifaceMap (= u.name entry.name) inits)))
                      (pair (drainAllPending (pairFirst preTrim) (pairSecond preTrim)) (list))
                      preTrim))
           (acc0 (pairFirst drained))
           (inFlight0 (pairSecond drained))
           (prepared (compileUnitPrepare facts cDir fp u allUnits ifaceMap prelude px ovlNames entry slot idx inits opt))
           (step (match prepared.pending ((some p) (compileUnitSpawn p)) ((none) prepared)))
           (acc1 (match step.done ((some r) (listAppend acc0 (list r))) ((none) acc0)))
           (inFlight1 (match step.pending ((some p) (listAppend inFlight0 (list p))) ((none) inFlight0)))
           (rest (optionOr (listTail units) (list)))]
       (compileUnitsStep facts cDir fp rest allUnits ifaceMap prelude px ovlNames entry slot (+ idx 1) acc1 inFlight1 jobs opt))))

; (:m :ref NATIVETEST-LIBKEY :do "the runtime archives a suite binary links are manifest dependencies like its sources, so a rebuilt libaslrt.a or libaslrt-notrace.a relinks the suite instead of running the old runtime")
fn ! closureDeps units: (List lk/LinkUnit) key: String -> (List String)
  (let [(root (selfRoot))]
    (listAppend (filter (fn [(p String)] -> Bool (and (not (stringEmpty? p)) (not (stringEndsWith? p (str key ".asl")))))
                        (map (fn [(u lk/LinkUnit)] -> String (relativeTo root u.path)) units))
                (cons "asl/host/out/libaslrt.a" (filter (fn [(p String)] -> Bool (fileExists? (toolPath p))) (list "asl/host/out/libaslrt-notrace.a")))))

; (:m :ref LINK-FAIL-MEMO-RACE :do "closureDeps with each unit's parsed-text digest (readUnit! @sha256) pinned, for the manifests a build writes after it ran")
fn ! closureDepsPinned units: (List lk/LinkUnit) key: String -> (List String)
  (let [(root (selfRoot))
        (pins (fold (fn [(m (Map String String)) (u lk/LinkUnit)] -> (Map String String) (match (mapGet u.positions "@sha256") ((some d) (mapSet m (relativeTo root u.path) d)) ((none) m))) (mapEmpty) units))]
    (map (fn [(d String)] -> String (match (mapGet pins d) ((some sha) (str d "\t" sha)) ((none) d))) (closureDeps units key)))

fn ! leaveIfOrphaned! -> Unit
  (match (envGet "ASL_NATIVE_SELF_PARENT")
    ((none) ())
    ((some text)
     (match (stringToInt64 text)
       ((none) ())
       ((some pid) (if (pidAlive? pid)
                     ()
                     (do (eprintln (str "nativeTest: the self builder " pid " is gone, so this stage stops"))
                         (match (procKill (procSelf) "SIGTERM") ((ok _) ()) ((err _) ()))))))))

; (:m :ref NATIVETEST-CACHE-KEY-IMPORTS-20261022 :do "a unit's digest covers its import closure: its own interface and, by import name, the closure digest of each import, so an interface edit two or more imports away gives every dependent another object key; keyed on the direct imports alone, a unit that reaches a type through an unchanged signature kept the object lowered against the old type")
fn ifaceRound units: (List lk/LinkUnit) base: (Map String String) prev: (Map String String) -> (Map String String)
  (fold (fn [(acc (Map String String)) (u lk/LinkUnit)] -> (Map String String)
          (mapSet acc u.path
                  (bytesSha256 (stringToBytes (str "ifaceClosure/1\n" (optionOr (mapGet base u.path) "") "\n"
                                                   (stringJoin (listSort (map (fn [(imp (Pair String String))] -> String (str (pairFirst imp) " " (optionOr (mapGet acc (pairSecond imp)) ""))) u.imports)) "\n"))))))
        prev units)

fn ifaceLine units: (List lk/LinkUnit) m: (Map String String) -> String
  (stringJoin (map (fn [(u lk/LinkUnit)] -> String (optionOr (mapGet m u.path) "")) units) " ")

; (:m :ref NATIVETEST-CACHE-KEY-IMPORTS-20261022 :do "rounds repeat until no digest moves, so the result does not depend on the order of the units; an import cycle never settles and stops at one round per unit, still a function of the sources alone")
fn ifaceSettle units: (List lk/LinkUnit) base: (Map String String) prev: (Map String String) left: Int64 -> (Map String String)
  (let [(next (ifaceRound units base prev))]
    (if (or (<= left 0) (= (ifaceLine units next) (ifaceLine units prev))) next (ifaceSettle units base next (- left 1))))

fn ifaceMapOf units: (List lk/LinkUnit) -> (Map String String)
  (let [(base (fold (fn [(acc (Map String String)) (u lk/LinkUnit)] -> (Map String String) (mapSet acc u.path (interfaceDigest u.forms))) (mapEmpty) units))]
    (ifaceSettle units base (mapEmpty) (listLength units)))

; (:m :ref NATIVE-WORKERS-DEFAULT :do "the count for a suite built alone: the :native :suiteWorkers config row, capped at (cpus-2)/2 so its workers leave room for the clang jobs; ASL_NATIVE_WORKERS, when set, still names the count outright, capped at the cpus")
fn soloWorkersOf asked: (Option Int64) configured: Int64 cpus: Int64 -> Int64
  (match asked
    ((some n) (max 1 (min n cpus)))
    ((none) (max 1 (min configured (/ (- cpus 2) 2)))))

fn ! askedWorkers! -> (Option Int64)
  (match (envGet "ASL_NATIVE_WORKERS") ((none) (none)) ((some s) (stringToInt64 s)))

fn ! soloWorkers! -> Int64
  (soloWorkersOf (askedWorkers!) (nb/suiteWorkersFor! (toolRoot)) (resultOr (cpuCount) 1))

; (:m :ref NATIVE-WORKERS-DEFAULT :do "a worker costs about 0.5 s to start and load the prelude, so the config default gives each one at least minWorkerBytes of uncached source: a small suite (emojiGuardTest, 3 units) ran 1.28 s alone and 1.74 s over 3 workers on 2026-11-11; an explicit ASL_NATIVE_WORKERS is taken as asked")
fn minWorkerBytes -> Int64
  65536

fn soloSpread k: Int64 bytes: Int64 -> Int64
  (max 1 (min k (/ bytes (minWorkerBytes))))

; (:m :ref NATIVE-WORKERS-DEFAULT :do "cap 0 means a suite built alone (soloWorkers!); a sweep passes 1, since it already builds suites in parallel")
fn ! workerCount! cap: Int64 jobs: Int64 -> Int64
  (max 1 (min (if (> cap 0) cap (soloWorkers!)) jobs))

; (:m :ref NATIVETEST-HOSTLESS :do "workers run one self binary: asl/tools/nativeTest.asl compiled once per fingerprint into the self cache (never the suite cache, so a suite's module and prelude counts never include nativeTest's own closure), only when ASL_NATIVE_WORKERS asks for two or more, and never the running executable; the self build itself and a worker get none")
; (:m :ref NATIVE-WORKERS-DEFAULT :do "the self binary costs about 90 s cold, more than workers save on the largest suite, so the config default uses workers only once it is built; an explicit ASL_NATIVE_WORKERS still builds it")
fn ! selfWarm? fp: String -> Bool
  (let [(root (selfRoot))]
    (some? (selfBinaryOf (selfCacheIn root fp) root fp)))

fn ! runningExe? bin: String -> Bool
  (= (resultOr (realPath bin) bin) (resultOr (realPath (resultOr (procExePath) "")) ""))

fn ! buildSelfWorker! root: String fp: String cDir: String -> (Option String)
  (if (and (ok? (dirCreate cDir)) (takeLock! (str cDir "/lock") 3))
    (let [(_ (prune (selfDirIn root) fp))
          (_ (telemetry (str "NATIVE-SELF :build :fp " fp " :cache " cDir)))
          (t0 (monotonicNs))
          (built (prepareRunIn cDir (selfSource) fp))
          (_ (pathRemove (str cDir "/lock")))
          (_ (telemetry (str "NATIVE-SELF :" (if (some? built.binary) "built" "failed") " :fp " fp " :ms " (ms (- (monotonicNs) t0)) (if (some? built.binary) "" (str " " built.reason)))))]
      built.binary)
    (do (telemetry (str "NATIVE-SELF :busy :fp " fp " (another process holds " cDir "/lock, so this compile runs without workers)")) (none)))

fn ! selfWorker! fp: String -> (Option String)
  (let [(root (selfRoot))
        (cDir (selfCacheIn root fp))]
    (match (selfBinaryOf cDir root fp)
      ((some b) (some b))
      ((none) (buildSelfWorker! root fp cDir))))

fn ! workerArgv cDir: String fp: String -> (Option (List String))
  (cond
    ((some? (envGet "ASL_NATIVE_WORKER")) (none))
    ((and (none? (askedWorkers!)) (not (selfWarm? fp))) (do (telemetry "NATIVE-WORKERS :self-cold (the default runs without workers until the self binary is built)") (none)))
    ((stringStartsWith? cDir (selfDirIn (selfRoot))) (none))
    (else (match (selfWorker! fp)
            ((some b) (if (runningExe? b) (none) (some (list b))))
            ((none) (none)))))

fn ! uncachedUnits cDir: String fp: String opt: String units: (List lk/LinkUnit) entry: lk/LinkUnit ifaceMap: (Map String String) -> (List lk/LinkUnit)
  (filter (fn [(u lk/LinkUnit)] -> Bool
            (and (!= u.name entry.name)
                 (let [(k (unitKey fp opt u ifaceMap false (list)))]
                   (none? (readVerifiedMeta (str (modulesDirIn cDir) "/" k ".meta") (str (modulesDirIn cDir) "/" k ".o"))))))
          units)

fn ! sourceSize u: lk/LinkUnit -> Int64
  (match (fileStat u.path) ((ok st) st.size) ((err _) 0))

fn leastLoaded groups: (List (Pair Int64 (List String))) -> Int64
  (pairFirst (fold (fn [(best (Pair Int64 Int64)) (i Int64)] -> (Pair Int64 Int64)
                     (let [(load (pairFirst (optionOr (listGet groups i) (pair 0 (list)))))]
                       (if (< load (pairSecond best)) (pair i load) best)))
                   (pair 0 (pairFirst (optionOr (listGet groups 0) (pair 0 (list)))))
                   (range 0 (listLength groups))))

fn ! balancedGroups todo: (List lk/LinkUnit) n: Int64 startupCost: Int64 -> (List (List String))
  (let [(sized (listSortBy (fn [(p (Pair Int64 String))] -> Int64 (- 0 (pairFirst p))) (map (fn [(u lk/LinkUnit)] -> (Pair Int64 String) (pair (sourceSize u) u.path)) todo)))
        (empty (map (fn [(i Int64)] -> (Pair Int64 (List String)) (pair (if (= i 0) 0 startupCost) (list))) (range 0 n)))
        (filled (fold (fn [(gs (List (Pair Int64 (List String)))) (p (Pair Int64 String))] -> (List (Pair Int64 (List String)))
                        (let [(target (leastLoaded gs))]
                          (map (fn [(i Int64)] -> (Pair Int64 (List String))
                                 (let [(g (optionOr (listGet gs i) (pair 0 (list))))]
                                   (if (= i target) (pair (+ (pairFirst g) (+ 1 (pairFirst p))) (listAppend (pairSecond g) (list (pairSecond p)))) g)))
                               (range 0 (listLength gs)))))
                      empty sized))]
    (map pairSecond filled))

(schema WorkerProc
  (:f pid Int64)
  (:f outFd Int64)
  (:f errFd Int64)
  (:f units Int64))

(schema WorkerPlan
  (:f procs (List WorkerProc))
  (:f own (List String))
  (:f planned (List String))
  (:f jobs Int64))

fn ! spawnWorker! t0: Int64 base: (List String) env: (Option (List String)) acc: (List WorkerProc) g: (List String) -> (List WorkerProc)
  (match (procSpawnv (listAppend base g) (none) env)
    ((err e) (do (telemetry (str "NATIVE-WORKERS :spawn-failed " e " (the parent compiles these units after its workers)")) acc))
    ((ok sp) (do (fdClose sp.stdin) (fdNonBlocking sp.stdout true) (fdNonBlocking sp.stderr true)
                 (telemetry (str "NATIVE-WORKERS :worker-start :pid " sp.pid " :ms " (ms (- (monotonicNs) t0))))
                 (listAppend acc (list (WorkerProc :pid sp.pid :outFd sp.stdout :errFd sp.stderr :units (listLength g)))))))

fn ! fullPreludePending? cDir: String fp: String opt: String extra: (List String) -> Bool
  (let [(key (fullPreludeKey fp (preludeDigestIn (toolRoot)) opt extra))
        (stem (str (modulesDirIn cDir) "/prelude-full-" key))]
    (and (fullPreludeWanted?)
         (none? (readVerifiedMeta (str stem ".meta") (str stem ".o")))
         (not (fileExists? (str stem ".unsupported")))))

; (:m :ref NATIVE-WORKERS-DEFAULT :do "balancedGroups weights each worker by its startup cost, so a short todo leaves some worker groups empty; those are not spawned, since a worker with no units only prints its usage")
fn ! spawnUnitWorkers! t0: Int64 cap: Int64 cDir: String fp: String mode: String slot: String wrapper: String units: (List lk/LinkUnit) entry: lk/LinkUnit ifaceMap: (Map String String) jobs: Int64 parentBusy: Bool -> WorkerPlan
  (let [(_ (leaveIfOrphaned!))
        (k0 (workerCount! cap jobs))
        (todo0 (if (>= k0 2) (uncachedUnits cDir fp (optLevelFor mode) units entry ifaceMap) (list)))
        (k (if (or (> cap 0) (some? (askedWorkers!))) k0 (soloSpread k0 (fold (fn [(a Int64) (u lk/LinkUnit)] -> Int64 (+ a (sourceSize u))) 0 todo0))))
        (argv (if (>= (min k (listLength todo0)) 2) (workerArgv cDir fp) (none)))
        (todo (if (some? argv) todo0 (list)))
        (n (min k (listLength todo)))]
    (if (< n 2)
      (WorkerPlan :procs (list) :own (list) :planned (list) :jobs jobs)
      (let [(perWorker (max 1 (/ jobs n)))
            (env (some (withEnvOverrides! (listAppend (profileModeRows!) (list (str "ASL_NATIVE_JOBS=" perWorker) "ASL_NATIVE_WORKERS=1" (if (telemetryQuiet?) "ASL_NATIVE_WORKER=quiet" "ASL_NATIVE_WORKER=1"))))))
            (base (listAppend (optionOr argv (list)) (list "--compile-units" cDir fp mode slot wrapper)))
            (meanSize (/ (fold (fn [(a Int64) (u lk/LinkUnit)] -> Int64 (+ a (sourceSize u))) 0 todo) (max 1 (listLength todo))))
            (groups (balancedGroups todo n (if parentBusy 0 (/ (* 3 meanSize) 2))))
            (spawned (filter (fn [(g (List String))] -> Bool (not (listEmpty? g))) (if parentBusy groups (listDrop groups 1))))
            (_ (telemetry (str "NATIVE-WORKERS :k " n " :units " (listLength todo) " :workers " (listLength spawned) " :jobsPerWorker " perWorker (if parentBusy " :parent prelude" ""))))]
        (WorkerPlan :procs (fold (fn [(acc (List WorkerProc)) (g (List String))] -> (List WorkerProc) (spawnWorker! t0 base env acc g)) (list) spawned)
                    :own (if parentBusy (list) (optionOr (listHead groups) (list)))
                    :planned (map (fn [(u lk/LinkUnit)] -> String u.path) todo)
                    :jobs perWorker))))

fn ! compileOwnGroup! facts: (Option libc/TripleFacts) cDir: String fp: String plan: WorkerPlan units: (List lk/LinkUnit) ifaceMap: (Map String String) prelude: lk/LinkUnit px: lk/LinkUnit ovlNames: (List String) entry: lk/LinkUnit slot: String opt: String -> Unit
  (if (listEmpty? plan.own)
    ()
    (let [(mine (filter (fn [(u lk/LinkUnit)] -> Bool (listContains? plan.own u.path)) units))
          (raw (compileUnitsStep facts cDir fp mine units ifaceMap prelude px ovlNames entry slot 0 (list) (list) plan.jobs opt))
          (_ (drainAllPending (pairFirst raw) (pairSecond raw)))]
      ()))

(schema WorkerWatch
  (:f proc WorkerProc)
  (:f outOpen Bool)
  (:f errOpen Bool)
  (:f errText String)
  (:f groups (List Int64))
  (:f known (List Int64))
  (:f verdict String)
  (:f exit Int64)
  (:f done Bool))

fn ! workerLimits! -> fr/Limits
  (let [(secs (match (envGet "ASL_NATIVE_WORKER_TIMEOUT") ((none) 1800) ((some s) (optionOr (stringToInt64 s) 1800))))
        (maxDesc (match (envGet "ASL_NATIVE_WORKER_MAXDESC") ((none) 64) ((some s) (optionOr (stringToInt64 s) 64))))]
    (fr/limits (max 1 secs) (max 1 maxDesc)))

fn ! readSome fd: Int64 isOpen: Bool -> (Pair Bool String)
  (if (not isOpen) (pair false "")
    (match (fdRead fd 65536)
      ((ok c) (if (> (stringLength c) 0) (pair true c) (do (fdClose fd) (pair false ""))))
      ((err _) (pair true ""))))

fn ! pumpWatch w: WorkerWatch -> (Pair Bool WorkerWatch)
  (if w.done (pair false w)
    (let [(o (readSome w.proc.outFd w.outOpen))
          (e (readSome w.proc.errFd w.errOpen))]
      (pair (not (stringEmpty? (str (pairSecond o) (pairSecond e))))
            (WorkerWatch :proc w.proc :outOpen (pairFirst o) :errOpen (pairFirst e) :errText (str w.errText (pairSecond e))
                         :groups w.groups :known w.known :verdict w.verdict :exit w.exit :done w.done))))

fn ! reapWorker pid: Int64 -> Int64
  (match (procWaitPid pid false) ((ok status) (optionOr status 1)) ((err _) 1))

fn ! settleWatch t0: Int64 w: WorkerWatch -> WorkerWatch
  (if (or w.done (or w.outOpen w.errOpen)) w
    (let [(exit (reapWorker w.proc.pid))
          (_ (telemetry (str "NATIVE-WORKERS :worker-done :pid " w.proc.pid " :ms " (ms (- (monotonicNs) t0)))))]
      (WorkerWatch :proc w.proc :outOpen false :errOpen false :errText w.errText :groups w.groups :known w.known
                   :verdict w.verdict :exit exit :done true)))

; (:m :ref NT-KNOWN-ADDNEW :do "a breach kills with this check's tree: its groups and the pins of its members, found with the pins carried from the previous check, so a setsid child seen in the tree and then orphaned out of the lineage dies with the worker; fr/killTree! started from nothing and missed it")
fn ! judgeWatch lim: fr/Limits now: Int64 t0: Int64 snap: (List fr/Proc) self: Int64 checked: Bool w: WorkerWatch -> WorkerWatch
  (if w.done w
    (let [(overTime (> (/ (- now t0) 1000000) lim.timeoutMs))
          (tree (if checked (fr/treeOf snap w.proc.pid w.groups w.known self) (pair w.known w.groups)))
          (known (fr/pinsOf snap (pairFirst tree)))
          (descN (if checked (listLength (pairFirst tree)) 0))
          (verdict (cond (overTime "timeout") ((> descN lim.maxDesc) "runaway") (else "")))]
      (if (stringEmpty? verdict)
        (WorkerWatch :proc w.proc :outOpen w.outOpen :errOpen w.errOpen :errText w.errText :groups (pairSecond tree) :known known
                     :verdict "" :exit w.exit :done false)
        (let [(left (fr/killTreeWith! w.proc.pid (pairSecond tree) known))
              (_ (if w.outOpen (do (fdClose w.proc.outFd) ()) ()))
              (_ (if w.errOpen (do (fdClose w.proc.errFd) ()) ()))
              (_ (reapWorker w.proc.pid))]
          (WorkerWatch :proc w.proc :outOpen false :errOpen false
                       :errText (str w.errText "\nNATIVE-WORKERS :killed :verdict :" verdict " :pid " w.proc.pid " :desc " descN " :timeoutMs " lim.timeoutMs " :maxDesc " lim.maxDesc " :left " left "\n")
                       :groups (pairSecond tree) :known known :verdict verdict :exit (if (= verdict "timeout") 124 125) :done true)))))

fn watchFds ws: (List WorkerWatch) -> (List (Pair Int64 Int64))
  (fold (fn [(acc (List (Pair Int64 Int64))) (w WorkerWatch)] -> (List (Pair Int64 Int64))
          (listAppend acc (listAppend (if w.outOpen (list (pair w.proc.outFd 1)) (list)) (if w.errOpen (list (pair w.proc.errFd 1)) (list)))))
        (list) ws)

fn ! watchLoop lim: fr/Limits t0: Int64 ws: (List WorkerWatch) lastCheck: Int64 -> (List WorkerWatch)
  (if (listEmpty? (filter (fn [(w WorkerWatch)] -> Bool (not w.done)) ws)) ws
    (let [(pumped (map pumpWatch ws))
          (progress (fold (fn [(acc Bool) (p (Pair Bool WorkerWatch))] -> Bool (or acc (pairFirst p))) false pumped))
          (now (monotonicNs))
          (checked (>= (- now lastCheck) 250000000))
          (snap (if checked (fr/procSnapshot) (list)))
          (self (if checked (procSelf) -1))
          (states (map (fn [(w WorkerWatch)] -> WorkerWatch (judgeWatch lim now t0 snap self checked (settleWatch t0 w))) (map pairSecond pumped)))
          (finished (- (listLength (filter (fn [(w WorkerWatch)] -> Bool w.done) states)) (listLength (filter (fn [(w WorkerWatch)] -> Bool w.done) ws))))]
      (do (if (and (not progress) (= finished 0)) (do (fdPoll (watchFds states) 50) ()) ())
          (watchLoop lim t0 states (if checked now lastCheck)))))

fn ! awaitWorkersWithin! procs: (List WorkerProc) t0: Int64 lim: fr/Limits -> (List WorkerWatch)
  (watchLoop lim t0 (map (fn [(p WorkerProc)] -> WorkerWatch
                           (WorkerWatch :proc p :outOpen true :errOpen true :errText "" :groups (list p.pid) :known (list) :verdict "" :exit 0 :done false))
                         procs)
             0)

fn workersVerdict ws: (List WorkerWatch) -> String
  (let [(killed (filter (fn [(w WorkerWatch)] -> Bool (not (stringEmpty? w.verdict))) ws))]
    (if (listEmpty? killed) ""
      (str "unit workers killed: " (stringJoin (map (fn [(w WorkerWatch)] -> String (str "pid " w.proc.pid " " w.verdict " (" w.proc.units " units)")) killed) "; "))))

fn ! awaitUnitWorkers! procs: (List WorkerProc) t0: Int64 -> String
  (if (listEmpty? procs)
    ""
    (let [(ws (awaitWorkersWithin! procs t0 (workerLimits!)))
          (_ (map (fn [(w WorkerWatch)] -> Unit (eprintText w.errText)) ws))
          (failed (listLength (filter (fn [(w WorkerWatch)] -> Bool (!= w.exit 0)) ws)))
          (verdict (workersVerdict ws))]
      (do (telemetry (str "NATIVE-WORKERS :done :ms " (ms (- (monotonicNs) t0)) " :failed " failed (if (stringEmpty? verdict) "" (str " :error " verdict))))
          verdict)))

fn workerWrapperSource imports: (List String) -> String
  (str "(module nativeTestWorker\n  :x [main]\n  :i ["
       (stringJoin (map (fn [(i Int64)] -> String (str "(" (optionOr (listGet imports i) "") " :a w" (stringFromInt64 i) ")")) (range 0 (listLength imports))) "\n      ")
       "])\n\nfn ! main args: (List String) -> (Result Int64 String)\n  (ok 0)\n")

fn ! workerClosure! wrapper: String slot: String paths: (List String) -> (Result (List lk/LinkUnit) (List irTy/IrDiag))
  (let [(root (selfRoot))
        (imports (map (fn [(p String)] -> String (let [(rel (relativeTo root p))] (if (stringStartsWith? rel "/") "" (importPathOf rel)))) paths))
        (narrow (str slot "/worker-" (stringFromInt64 (procSelf)) ".asl"))]
    (if (listAny? stringEmpty? imports)
      (lk/loadClosure! wrapper)
      (match (fileWrite narrow (workerWrapperSource imports))
        ((err _) (lk/loadClosure! wrapper))
        ((ok _)
         (let [(res (lk/loadClosure! narrow))
               (_ (pathRemove narrow))
               (covered (match res ((ok us) (listAll? (fn [(p String)] -> Bool (listAny? (fn [(u lk/LinkUnit)] -> Bool (= u.path p)) us)) paths)) ((err _) false)))]
           (if covered res (lk/loadClosure! wrapper)))))))

fn ! compileUnitsWorker! args: (List String) -> (Result Int64 String)
  (let [(cDir (optionOr (listGet args 0) ""))
        (fp (optionOr (listGet args 1) ""))
        (mode (optionOr (listGet args 2) ""))
        (slot (optionOr (listGet args 3) ""))
        (wrapper (optionOr (listGet args 4) ""))
        (paths (listDrop args 5))
        (failWith (fn [(what String) (ds (List irTy/IrDiag))] -> (Result Int64 String) (do (eprintln (str "nativeTest --compile-units: " what ": " (diagText ds))) (ok 1))))]
    (if (or (stringEmpty? wrapper) (listEmpty? paths))
      (do (eprintln "usage: nativeTest --compile-units CACHEDIR FINGERPRINT MODE SLOT WRAPPER UNIT...") (ok 2))
      (let [(t0 (monotonicNs))
            (closure (workerClosure! wrapper slot paths))
            (t1 (monotonicNs))
            (preludeRes (lk/loadClosure! (toolPath (lk/preludePath))))
            (t2 (monotonicNs))
            (overlayRes (lk/overlayUnitAt! (toolPath (lk/nativeOverlayDir))))
            (t3 (monotonicNs))]
      (match closure
        ((err ds) (failWith "closure load failed" ds))
        ((ok units)
         (match preludeRes
           ((err pds) (failWith "prelude load failed" pds))
           ((ok pUnits)
            (match overlayRes
              ((err ods) (failWith "native overlay load failed" ods))
              ((ok o)
               (let [(prelude (optionOr (listHead pUnits) (lk/LinkUnit :path "" :name "prelude" :forms (list) :positions (mapEmpty) :imports (list))))
                     (entryUnit (optionOr (listGet units (- (listLength units) 1)) prelude))
                     (mine (filter (fn [(u lk/LinkUnit)] -> Bool (and (listContains? paths u.path) (!= u.name entryUnit.name))) units))
                     (raw (compileUnitsStep (nativeFacts! cDir fp) cDir fp mine units (ifaceMapOf units) prelude (withOverlay prelude o) (overlayNamesOf o) entryUnit slot 0 (list) (list) (jobSlots!) (optLevelFor mode)))
                     (results (drainAllPending (pairFirst raw) (pairSecond raw)))
                     (t4 (monotonicNs))
                     (_ (traceOnly (str "NATIVE-WORKER-PHASES :units " (stringFromInt64 (listLength mine)) " :closure " (stringFromInt64 (listLength units)) " :closureMs " (ms (- t1 t0)) " :preludeMs " (ms (- t2 t1)) " :overlayMs " (ms (- t3 t2)) " :compileMs " (ms (- t4 t3)))))
                     (bad (filter (fn [(r ModCompileResult)] -> Bool (not r.ok)) results))]
                 (do (map (fn [(r ModCompileResult)] -> Unit (eprintln (str "nativeTest --compile-units: " r.path ": " r.err))) bad)
                     (ok (if (and (listEmpty? bad) (= (listLength mine) (listLength paths))) 0 1)))))))))))))

; (:m :ref NATIVETEST-RC :do "the RC pass needs the whole program (its user set and the routed helpers), so a suite under a .asl.config.asn :native :rc other than :tracing is linked and emitted as one module and linked with that mode's runtime; :tracing keeps the per-module cached pipeline")
; (:m :ref ALLOC-SITE-PROFILE :do "asl run|test FILE --alloc-profile sets ASL_ALLOC_PROFILE=1 on this process, which overrides the workspace mode with allocProfile for every suite it builds")
; (:m :ref PROF-SAMPLE :do "asl run|test FILE --profile cpu sets ASL_CPU_PROFILE=1 the same way for RC mode cpuProfile: the tracing program plus the sampler, linked with the tracing runtime at the run optimisation level")
fn ! rcModeFor! path: String -> (Result String String)
  (cond
    ((= (optionOr (envGet "ASL_ALLOC_PROFILE") "") "1") (ok "allocProfile"))
    ((= (optionOr (envGet "ASL_CPU_PROFILE") "") "1") (ok "cpuProfile"))
    (else (rcc/rcModeIn! (sys/parentOf (resultOr (realPath path) (absPath path))) "0")))

fn rcTag rc: (Result String String) -> String
  (match rc ((ok m) (if (= m "0") "" (str ":rc=" m))) ((err _) ":rc=invalid"))

fn ! unbuilt reason: String -> Built
  (Built :binary (none) :reason reason :cache "miss" :recompiled (list) :reused (list) :depsMs 0 :asl1Ms 0 :clangMs 0)

fn entryFor mode: String src: String -> (Option String)
  (if (= mode "run") (if (listContains? (exportsOf src) "main") (some "run") (none)) (entryOf src))

fn ! checkRootsForNative -> (List String)
  (list "." "asl/packages" "asl")

; (:m :ref NT-CHECK-PORTABLE :do "the verdict key names a suite by its path under the nearest .asl.config.asn (basename when none), the rule checkCache's entryLabel! applies for asl check, so identical suites at a/ and b/ of one tree get two verdicts and the same relative path in two trees shares one")
fn ! configRootOf! parts: (List String) -> String
  (let [(dir (stringJoin parts "/"))]
    (if (listEmpty? parts) ""
      (if (fileExists? (str dir "/.asl.config.asn")) dir (configRootOf! (listTake parts (- (listLength parts) 1))))))

fn ! entryLabelOf! actualPath: String -> String
  (let [(real (resultOr (realPath actualPath) actualPath))
        (root (configRootOf! (stringSplit real "/")))
        (prefix (str root "/"))]
    (if (and (not (stringEmpty? root)) (stringStartsWith? real prefix))
      (optionOr (stringSlice real (stringLength prefix) (stringLength real)) real)
      (optionOr (listLast (stringSplit real "/")) real)))

; (:m :ref U4-MARKER-PARITY :do "test and run used to compile straight from AST to IR/SSA/LLVM with no static check at all (compileSeparate! and compileWhole! both lower unconditionally), so a type error only ever surfaced if the VM or the native runtime happened to trap it, in a different format with no line:col, or (when the fixture has no main/runTests, like the sem/invalid corpus) not at all before ERR_NO_ENTRY. checkerRejection! runs asl-checker's own checkFile! once per entry, through the same digest-keyed on-disk Verdict cache asl1's own check subcommand already uses (asl-compiler/checkCache), so a repeat test/run of an unchanged entry (and unchanged checker) replays the cached verdict instead of rechecking; a hit with diagnostics renders them through asl-cli/verify's formatDiags, the exact formatter asl check's own printDiag! uses, so the three subcommands name the same site. actualPath is read (checkFile! does its own fileReadString); logicalPath is only substituted into the rendered text, so a staged or root-relative name still shows the form check would print")
fn ! checkerRejection! actualPath: String logicalPath: String fp: String -> (Option String)
  (let [(inline (inlineStaged? logicalPath))
        (shown (if inline (inlineName logicalPath) logicalPath))]
    (match (ccache/verdictKeyWith! actualPath (if inline (str "inline " shown) (entryLabelOf! actualPath)) (str "nativeTest render " (rtag/renderTagIn! (toolRoot)) " " fp))
      ((none) (freshRejection! actualPath shown (none)))
      ((some key)
       (match (ccache/lookup! key)
         ((some v) (if (= v.exitCode 0) (none) (some (replayedBody v.body (ccache/rootPairs! actualPath)))))
         ((none) (freshRejection! actualPath shown (some key)))))))

; (:m :ref NT-CHECK-PORTABLE :do "a stored rejection names the writing tree's entry directory and working root by placeholder tokens (cc/portable) and a replay substitutes the asking tree's (cc/localize), so a cached rejection never sends the reader to another tree's dependency path")
fn storedBody body: String roots: (List (Pair String String)) -> String
  (let [(v (ccache/portable (ccache/Verdict :exitCode 1 :body body) roots))] v.body)

fn replayedBody body: String roots: (List (Pair String String)) -> String
  (let [(v (ccache/localize (ccache/Verdict :exitCode 1 :body body) roots))] v.body)

; (:m :ref NT-VERDICT-KEY-COVERS-RENDER :do "the verdict key carries asl-tools/renderTag: the cached body is rendered text and the toolchain fingerprint does not cover asl-cli/verify, so the key digests verify and its direct imports and a renderer edit misses old bodies")
; (:m :ref SCRIPT-RUN-UNCHECKED :do "a file the checker cannot key or read is checked uncached or rejected, never let through unchecked")
fn ! freshRejection! actualPath: String logicalPath: String key: (Option String) -> (Option String)
  (match (pairFirst (ccd/checkFileCached! actualPath (checkRootsForNative) (ccd/stampedCache!)))
    ((err e) (some (str logicalPath ":0:0: ERR_IO " e)))
    ((ok verdict)
     (let [(diags verdict.diags)
           (body (if (listEmpty? diags) "" (stringReplace (verify/formatDiagsHinted! diags) actualPath logicalPath)))
           (_ (match key
                ((some k) (match (ccache/store! k (ccache/Verdict :exitCode (if (listEmpty? diags) 0 1) :body (storedBody body (ccache/rootPairs! actualPath)))) ((ok _) ()) ((err _) ())))
                ((none) ())))]
       (if (listEmpty? diags) (none) (some body)))))

; (:m :ref TEST-MUTATE :do "under an override the check runs uncached and unstamped (ccd/overrideCache) and its verdict is never stored: the verdict key digests the original closure, so a stored mutant verdict would be found by the next plain run")
fn ! checkerRejectionOver! actualPath: String logicalPath: String fp: String ovr: (Map String String) -> (Option String)
  (if (= (mapSize ovr) 0)
    (checkerRejection! actualPath logicalPath fp)
    (match (pairFirst (ccd/checkFileCached! actualPath (checkRootsForNative) (ccd/overrideCache ovr)))
      ((err e) (some (str logicalPath ":0:0: ERR_IO " e)))
      ((ok verdict) (if (listEmpty? verdict.diags) (none) (some (stringReplace (verify/formatDiagsHinted! verdict.diags) actualPath logicalPath))))))

fn ! closureOver! wrapper: String ovr: (Map String String) -> (Result (List lk/LinkUnit) (List irTy/IrDiag))
  (if (= (mapSize ovr) 0) (lk/loadClosure! wrapper) (lk/loadClosureOver! wrapper ovr))

fn ! linkOver! wrapper: String ovr: (Map String String) -> (Result irTy/SsaModule (List irTy/IrDiag))
  (if (= (mapSize ovr) 0) (lk/linkEntry! wrapper) (lk/linkEntryOver! wrapper ovr))

fn ! rcRuntime! rc: String -> (Result (Pair String (List String)) String)
  (let [(root (toolRoot))
        (plain (toolPath "asl/host/out/libaslrt.a"))
        (clang (clangCommand))
        (cacheDir (str root "/.asl/cache/rcRuntime"))
        (ctx (sys/Context :root root :scriptDir "" :argv0 "" :hostBin ""))
        (b (nb/Build :root root :cache cacheDir :tmp cacheDir :lib plain :base "" :clangVersion "" :owner ""
                     :deadlineNs (+ (monotonicNs) 900000000000) :maxDesc 16))]
    (cond
      ((= rc "1") (ok (pair plain (list (optLevelFor "test")))))
      ((= rc "cpuProfile") (ok (pair plain (list (optLevelFor "run")))))
      (else
      (match (dirCreate cacheDir)
        ((err e) (err (str "cannot create " cacheDir ": " e)))
        ((ok _) (match (cache/nativeAsl1! ctx plain clang)
          ((err e) (err (str "native asl1: " e)))
          ((ok asl1) (if (= rc "asan")
                       (match (nb/asanRuntime! b asl1 (toolPath "asl/packages")) ((err e) (err e)) ((ok lib) (ok (pair lib (nb/sanitizeFlags)))))
                       (match (nb/notraceRuntime! b asl1 (toolPath "asl/packages")) ((err e) (err e)) ((ok lib) (ok (pair lib (list (optLevelFor "test"))))))))))))))

fn ! linkWhole! slot: String bin: String ll: String deps: (List String) libFlags: (Pair String (List String)) t0: Int64 t1: Int64 -> Built
  (let [(part (str bin ".part" (monotonicNs)))
        (args (listAppend (cons (clangCommand) (pairSecond libFlags)) (list "-Wno-override-module" "-x" "ir" ll "-x" "none" (pairFirst libFlags) "-lm" "-o" part)))
        (t2 (monotonicNs))
        (linked (runProc args (none)))
        (t3 (monotonicNs))
        (_ (pathRemove ll))]
    (cond
      ((!= linked.exitCode 0)
       (do (pathRemove part)
           (storeFallback slot deps (str "clang link failed (exit " linked.exitCode "): " (firstLines linked.stderr 3)) (list (ms (- t1 t0)) (ms (- t2 t1)) (ms (- t3 t2))))))
      ((err? (pathRename part bin)) (unbuilt (str "cannot move " part " to " bin)))
      (else
       (do (match (writeAtomic (str slot "/manifest") (manifestTextWith (manifestPrevStamps slot) "binary" deps))
             ((err e) (eprintln (str "nativeTest: cannot write the manifest in " slot ": " e)))
             ((ok _) ()))
           (Built :binary (some bin) :reason "" :cache "miss" :recompiled deps :reused (list)
                  :depsMs (ms (- t1 t0)) :asl1Ms (ms (- t2 t1)) :clangMs (ms (- t3 t2)))))))

fn ! compileWhole! cDir: String path: String src: String slot: String key: String mode: String rc: String only: String ovr: (Map String String) -> Built
  (let [(wrapper (str (wrapperDirIn cDir) "/" key ".asl"))
        (bin (str slot "/" mode))
        (ll (str slot "/" mode ".ll"))
        (t0 (monotonicNs))]
    (match (if (stringEmpty? only) (entryFor mode src) (some only))
      ((none) (storeFallback slot (list path) (str "ERR_NO_ENTRY: " path " exports neither runTests nor main") (list)))
      ((some e)
       (match (dirCreate (wrapperDirIn cDir))
         ((err e1) (unbuilt (str "cannot create " (wrapperDirIn cDir) ": " e1)))
         ((ok _)
          (match (fileWrite wrapper (if (and (= e "run") (mainReturnsBareInt64 src))
                                   (wrapperSourceRunInt64 (importPathOf path) (mainTakesArgs src))
                                   (wrapperSource (importPathOf path) e (mainTakesArgs src))))
            ((err e2) (unbuilt (str "cannot write " wrapper ": " e2)))
            ((ok _)
             (match (closureOver! wrapper ovr)
               ((err ds) (uncachedFailure (loadFailure ds) (list)))
               ((ok units)
                (let [(deps (closureDepsPinned units key))]
                  (match (linkOver! wrapper ovr)
                    ((err ds) (storeFallback slot deps (loadFailure ds) (list)))
                    ((ok m)
                     (match (nat/emitLlvmProgramNativeWith! m (str m.name ".main") rc)
                       ((err ds) (storeFallback slot deps (str "ERR_NATIVE_UNSUPPORTED: RC mode " rc " emission failed: " (diagText ds)) (list)))
                       ((ok code)
                        (let [(t1 (monotonicNs))]
                          (match (fileWrite ll code)
                            ((err we) (unbuilt (str "cannot write " ll ": " we)))
                            ((ok _)
                             (match (rcRuntime! rc)
                               ((err re) (unbuilt (str "ERR_NATIVE_UNSUPPORTED: the " rc " runtime: " re)))
                               ((ok libFlags) (linkWhole! slot bin ll deps libFlags t0 t1))))))))))))))))))))

fn ! compileIn cDir: String path: String actualPath: String src: String slot: String key: String fp: String mode: String -> Built
  (compileInWith 0 cDir path actualPath src slot key fp mode "" (mapEmpty))

(schema LinkMemoRec (:f digest String) (:f prelude String) (:f deps (List String)) (:f units (List (Pair String String))))

; (:m :ref RUN-COMPILE-CACHE :do "a warm run re-parsed its whole closure with bodies only to learn that every unit object and the full prelude object were cached; the link memo keeps, per entry, tool, fingerprint and opt, the closure's path+sha digest, the prelude object and the unit objects in link order, so an unchanged closure links them at once; the digest comes from the closure memo (stat token plus content sha), every object is re-verified against its meta, and any doubt falls back to the full build")
fn ! linkMemoFile! cDir: String tool: String fp: String opt: String real: String -> String
  (str cDir "/linkMemo/" (bytesSha256 (stringToBytes (stringJoin (list "aslLinkMemo 1" tool fp opt real) "\n"))) ".memo")

; (:m :ref BIN-NO-PERSIST-20261026 :do "transient text (-e, -, eval) and mutant copies are never link-memoized: each distinct text would file a memo in the store that nothing sweeps")
fn ! linkMemoEligible? mode: String only: String ovr: (Map String String) path: String -> Bool
  (and (= mode "run")
       (and (not (slotSource? path))
       (and (stringEmpty? only)
            (and (= (mapSize ovr) 0)
                 (match (rcModeFor! path) ((ok rc) (= rc "0")) ((err _) false))))))

fn ! linkMemoPrelude! cDir: String fp: String -> String
  (let [(darwin (hostDarwin? cDir fp))]
    (str (modulesDirIn cDir) "/prelude-full-" (fullPreludeKey fp (preludeDigestIn (toolRoot)) (optLevelFor "run") (preludeSectionFlags darwin))))

fn linkMemoText digest: String prelude: String deps: (List String) units: (List (Pair String String)) -> String
  (str "aslLinkMemo 1\ndigest " digest "\nprelude " prelude "\n"
       (stringJoin (map (fn [(d String)] -> String (str "dep " d)) deps) "\n") "\n"
       (stringJoin (map (fn [(q (Pair String String))] -> String (str "unit " (pairFirst q) "\t" (pairSecond q))) units) "\n") "\nend\n")

fn linkMemoParse text: String -> (Option LinkMemoRec)
  (let [(lines (stringLines text))
        (digest (optionOr (listGet lines 1) ""))
        (prelude (optionOr (listGet lines 2) ""))
        (units (map (fn [(l String)] -> (Pair String String)
                      (let [(body (optionOr (stringSlice l 5 (stringLength l)) ""))
                            (k (optionOr (stringIndexOf body "\t") 0))]
                        (pair (optionOr (stringSlice body 0 k) "") (optionOr (stringSlice body (+ k 1) (stringLength body)) ""))))
                    (filter (fn [(l String)] -> Bool (stringStartsWith? l "unit ")) lines)))]
    (if (and (= (optionOr (listHead lines) "") "aslLinkMemo 1")
             (and (stringStartsWith? digest "digest ")
                  (and (stringStartsWith? prelude "prelude ")
                       (and (= (optionOr (listLast (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) lines)) "") "end")
                            (not (listEmpty? units))))))
      (some (LinkMemoRec :digest (optionOr (stringSlice digest 7 (stringLength digest)) "")
                         :prelude (optionOr (stringSlice prelude 8 (stringLength prelude)) "")
                         :deps (map (fn [(l String)] -> String (optionOr (stringSlice l 4 (stringLength l)) "")) (filter (fn [(l String)] -> Bool (stringStartsWith? l "dep ")) lines))
                         :units units))
      (none)))

fn ! linkMemoUnits! stems: (List (Pair String String)) acc: (List ModCompileResult) -> (Option (List ModCompileResult))
  (match (listHead stems)
    ((none) (some acc))
    ((some q) (match (readVerifiedMeta (str (pairSecond q) ".meta") (str (pairSecond q) ".o"))
      ((none) (none))
      ((some refs) (linkMemoUnits! (optionOr (listTail stems) (list)) (listAppend acc (list (hitResult (pairFirst q) (str (pairSecond q) ".o") refs))))))))

fn ! linkMemoTry! cDir: String tool: String actualPath: String slot: String fp: String mode: String -> (Option Built)
  (match (realPath actualPath)
    ((err _) (none))
    ((ok real)
     (match (fileReadString (linkMemoFile! cDir tool fp (optLevelFor mode) real))
       ((err _) (none))
       ((ok text)
        (match (linkMemoParse text)
          ((none) (none))
          ((some m)
           (let [(closure (ccache/closureMemoWith! (ccache/cacheDir!) tool real))
                 (pStem (linkMemoPrelude! cDir fp))]
             (if (or (stringEmpty? closure.digest) (or (not (= closure.digest m.digest)) (or (not (= pStem m.prelude)) (not (fullPreludeWanted?)))))
               (none)
               (match (readVerifiedMeta (str pStem ".meta") (str pStem ".o"))
                 ((none) (none))
                 ((some _)
                  (match (linkMemoUnits! m.units (list))
                    ((none) (none))
                    ((some results)
                     (let [(t0 (monotonicNs))
                           (_ (telemetry "NATIVE-LINK-MEMO :hit"))]
                       (some (linkUnits! slot (str slot "/" mode) m.deps (str pStem ".o") results (hostDarwin? cDir fp) (nativeFacts! cDir fp) t0 t0 t0)))))))))))))))

fn ! linkMemoRecord! cDir: String tool: String actualPath: String wrapper: String slot: String fp: String mode: String key: String -> Unit
  (match (realPath actualPath)
    ((err _) ())
    ((ok real)
     (let [(before (ccache/closureMemoWith! (ccache/cacheDir!) tool real))]
       (if (or (stringEmpty? before.digest) (not (fileExists? wrapper))) (telemetry (str "NATIVE-LINK-MEMO :skip noDigestOrWrapper " (stringFromInt64 (stringLength before.digest)) " " wrapper))
         (match (lk/loadClosure! wrapper)
           ((err _) (telemetry "NATIVE-LINK-MEMO :skip loadClosure"))
           ((ok units)
            (match (cachedUnits cDir fp (optLevelFor mode) slot units (ifaceMapOf units) (optionOr (listGet units (- (listLength units) 1)) (lk/emptyUnit "")))
              ((none) (telemetry "NATIVE-LINK-MEMO :skip cachedUnits"))
              ((some results)
               (let [(after (ccache/closureMemoWith! (ccache/cacheDir!) tool real))
                     (stems (map (fn [(r ModCompileResult)] -> (Pair String String) (pair r.path (optionOr (stringSlice r.obj 0 (- (stringLength r.obj) 2)) r.obj))) results))
                     (file (linkMemoFile! cDir tool fp (optLevelFor mode) real))
                     (tmp (str file ".tmp." (stringFromInt64 (procSelf)) "x" (stringFromInt64 (nowNs))))]
                 (if (or (not (= after.digest before.digest)) (listAny? (fn [(q (Pair String String))] -> Bool (or (stringContains? (pairFirst q) "\t") (or (stringContains? (pairFirst q) "\n") (stringContains? (pairSecond q) "\n")))) stems)) (telemetry "NATIVE-LINK-MEMO :skip digestMoved")
                   (match (dirCreate (str cDir "/linkMemo"))
                     ((err _) ())
                     ((ok _) (match (fileWrite tmp (linkMemoText before.digest (linkMemoPrelude! cDir fp) (closureDeps units key) stems))
                       ((err _) (match (pathRemove tmp) ((ok _) ()) ((err _) ())))
                       ((ok _) (match (pathRename tmp file) ((ok _) ()) ((err _) (match (pathRemove tmp) ((ok _) ()) ((err _) ()))))))))))))))))))

fn ! compileBuild! cap: Int64 cDir: String path: String actualPath: String src: String slot: String key: String fp: String mode: String only: String ovr: (Map String String) -> Built
  (if (= mode "eval")
    (compileSeparate! cap cDir path src slot key fp mode only ovr)
    (match (rcModeFor! path)
      ((err e) (storeFallback slot (list path) e (list)))
      ((ok rc) (if (= rc "0") (compileSeparate! cap cDir path src slot key fp mode only ovr) (compileWhole! cDir path src slot key mode rc only ovr)))))

fn ! compileMemoized! cap: Int64 cDir: String path: String actualPath: String src: String slot: String key: String fp: String mode: String only: String ovr: (Map String String) -> Built
  (match (if (linkMemoEligible? mode only ovr path) (ccache/toolchainId!) (none))
    ((none) (do (telemetryTrace (str "NATIVE-LINK-MEMO :off eligible=" (if (linkMemoEligible? mode only ovr path) "y" "n") " tool=" (optionOr (optionMap (fn [(t String)] -> String t) (ccache/toolchainId!)) "none"))) (compileBuild! cap cDir path actualPath src slot key fp mode only ovr)))
    ((some tool) (match (linkMemoTry! cDir tool actualPath slot fp mode)
      ((some b) b)
      ((none) (let [(built (compileBuild! cap cDir path actualPath src slot key fp mode only ovr))
                    (_ (if (and (some? built.binary) (or (= built.cache "hit") (= built.cache "miss"))) (linkMemoRecord! cDir tool actualPath (str (wrapperDirIn cDir) "/" key ".asl") slot fp mode key) ()))]
               built)))))

fn ! compileInWith cap: Int64 cDir: String path: String actualPath: String src: String slot: String key: String fp: String mode: String only: String ovr: (Map String String) -> Built
  (match (if (or (= mode "test") (= mode "run")) (checkerRejectionOver! actualPath path fp ovr) (none))
    ((some body) (Built :binary (none) :reason body :cache "checker-reject" :recompiled (list) :reused (list) :depsMs 0 :asl1Ms 0 :clangMs 0))
    ((none) (compileMemoized! cap cDir path actualPath src slot key fp mode only ovr)))

; (:m :ref RUN-ENTRY-REBUILD-COST :do "the link of a separate build, shared by the compiling path and the all-cached path: the prelude object, the unit objects in closure order and the runtime archive")
fn ! linkUnits! slot: String bin: String deps: (List String) preludeObj: String unitResults: (List ModCompileResult) darwin: Bool facts: (Option libc/TripleFacts) t0: Int64 t1: Int64 t2: Int64 -> Built
  (let [(unitObjs (map (fn [(r ModCompileResult)] -> String r.obj) unitResults))
        (allObjs (cons preludeObj unitObjs))
        (part (str bin ".part" (monotonicNs)))
        (linkArgs (listAppend (list (clangCommand) "-O2") (listAppend (deadStripFlags darwin) (listAppend allObjs (listAppend (linkArchives facts) (list "-lm" "-o" part))))))
        (tClang0 (monotonicNs))
        (linked (runProc linkArgs (none)))
        (t3 (monotonicNs))]
    (cond
      ((!= linked.exitCode 0)
       (do (pathRemove part)
           (storeFallback slot deps (str "clang link failed (exit " linked.exitCode "): " (firstLines linked.stderr 3)) (list (ms (- t1 t0)) (ms (- t2 t1)) (ms (- t3 tClang0))))))
      ((err? (pathRename part bin))
       (Built :binary (none) :reason (str "cannot move " part " to " bin) :cache "miss" :recompiled (list) :reused (list) :depsMs (ms (- t1 t0)) :asl1Ms (ms (- t2 t1)) :clangMs (ms (- t3 tClang0))))
      (else
       (let [(root (selfRoot))
             (recompiled (map (fn [(r ModCompileResult)] -> String (relativeTo root r.path)) (filter (fn [(r ModCompileResult)] -> Bool r.recompiled) unitResults)))
             (reused (map (fn [(r ModCompileResult)] -> String (relativeTo root r.path)) (filter (fn [(r ModCompileResult)] -> Bool (not r.recompiled)) unitResults)))
             (prevStamps (manifestPrevStamps slot))
             (_ (match (writeAtomic (str slot "/manifest") (manifestTextWith prevStamps "binary" deps))
                  ((err e3) (eprintln (str "nativeTest: cannot write the manifest in " slot ": " e3)))
                  ((ok _) ())))]
         (Built :binary (some bin) :reason ""
                :cache (if (listEmpty? recompiled) "hit" "miss")
                :recompiled recompiled :reused reused
                :depsMs (ms (- t1 t0)) :asl1Ms (ms (- t2 t1)) :clangMs (ms (- t3 tClang0)))))))

fn roWorkspace -> String
  "nativeTestRo"

fn roConfigSource -> String
  (str "(:aslConfig :workspace \"" (roWorkspace) "\" :root true)\n")

fn roTargetSource -> String
  (str "(module " (roWorkspace) "/target :x [main] :i [])\n\nfn ! main args: (List String) -> (Result Int64 String)\n  (ok 0)\n")

; (:m :ref NODE-CLI-REBUILD-PER-TREE :do "the entry wrapper goes under the tree (wrapperDirIn), where its import of the entry resolves; when the tree cannot be written (a read-only tool root in a jail) it goes under the cache dir as CDIR/roEntries/KEY, a root workspace of its own whose wrapper imports a placeholder module nativeTestRo/target, and an override resolves that placeholder to the entry's real path, so the entry and everything it imports load from the tree by their own locations; returns the wrapper and the overrides to load it with")
fn ! placeWrapper! cDir: String path: String key: String wrapper: String text: String ovr: (Map String String) -> (Result (Pair String (Map String String)) String)
  (if (and (ok? (dirCreate (wrapperDirIn cDir))) (ok? (fileWrite wrapper text)))
    (ok (pair wrapper ovr))
    (let [(alt (str cDir "/roEntries/" key))
          (target (str alt "/target.asl"))
          (aw (str alt "/" key ".asl"))
          (entry (if (stringStartsWith? path "/") path (toolPath path)))
          (real (resultOr (realPath entry) entry))
          (made (and (ok? (dirCreate alt)) (and (ok? (fileWrite (str alt "/.asl.config.asn") (roConfigSource))) (ok? (fileWrite target (roTargetSource))))))]
      (cond
        ((not made) (err (str "cannot write " wrapper " nor a wrapper under " alt)))
        ((not (fileExists? real)) (err (str "cannot find the entry " entry)))
        (else (match (fileWrite aw (stringReplace text (str "(" (importPathOf path) " :a suite)") (str "(" (roWorkspace) "/target :a suite)")))
                ((err e) (err (str "cannot write " aw ": " e)))
                ((ok _) (ok (pair aw (mapSet ovr (resultOr (realPath target) target) real)))))))))

fn ! compileSeparate! cap: Int64 cDir: String path: String src: String slot: String key: String fp: String mode: String only: String ovr: (Map String String) -> Built
  (let [(entry (if (not (stringEmpty? only)) (some only) (if (or (= mode "run") (= mode "eval")) (if (listContains? (exportsOf src) "main") (some (if (= mode "eval") "main" "run")) (none)) (entryOf src))))
        (wrapper (if (= mode "eval") path (str (wrapperDirIn cDir) "/" key ".asl")))
        (bin (str slot "/" mode))]
    (match entry
      ((none) (storeFallback slot (list path) (str "ERR_NO_ENTRY: " path " exports neither runTests nor main") (list)))
      ((some e)
       (match (if (= mode "eval") (ok (pair wrapper ovr))
                (placeWrapper! cDir path key wrapper
                  (if (and (= e "run") (mainReturnsBareInt64 src))
                    (wrapperSourceRunInt64 (importPathOf path) (mainTakesArgs src))
                    (wrapperSource (importPathOf path) e (mainTakesArgs src)))
                  ovr))
         ((err why) (Built :binary (none) :reason why :cache "miss" :recompiled (list) :reused (list) :depsMs 0 :asl1Ms 0 :clangMs 0))
         ((ok placed) (compileSeparateAt! (if (= (pairFirst placed) wrapper) cap 1) cDir path src slot key fp mode only (pairSecond placed) (pairFirst placed) bin))))))

; (:m :ref NODE-CLI-REBUILD-PER-TREE :do "the part of compileSeparate! after the entry wrapper is placed: wrapper is the file the closure loads and ovr its overrides (the read-only route adds one), cap 1 there keeps workers, which load the wrapper without overrides, off")
; (:m :ref BUILD-CONCURRENCY-CAP :do "the compiling path of a test build (an all-cached link never reaches it) holds one slot of kind obj, 2 by default, node-wide: a conductor run peaked at 10.6 GB RAM plus 6.3 GB swap with several builds at once. A wait past its window is a Built with no binary and the holder named in the reason; the slot is released after the build, whatever it returned")
fn ! underObjCap! label: String run: (fn [] -> Built) -> Built
  (let [(c (bcap/takeBuild! "" "obj" label (bcap/waitMs "")))]
    (if (= c.state "expired")
      (Built :binary (none) :reason c.why :cache "miss" :recompiled (list) :reused (list) :depsMs 0 :asl1Ms 0 :clangMs 0)
      (let [(b (run))
            (_ (bcap/releaseBuild! "" "obj" c))]
        b)))

fn ! compileSeparateAt! cap: Int64 cDir: String path: String src: String slot: String key: String fp: String mode: String only: String ovr: (Map String String) wrapper: String bin: String -> Built
  (match (dirCreate (modulesDirIn cDir))
               ((err err3) (Built :binary (none) :reason (str "cannot create " (modulesDirIn cDir) ": " err3) :cache "miss" :recompiled (list) :reused (list) :depsMs 0 :asl1Ms 0 :clangMs 0))
               ((ok _)
                (let [(tA (monotonicNs))
                      (uA (if (= mode "eval") (lk/loadClosure! wrapper) (closureOver! wrapper ovr)))]
                 (match (cachedLink! cDir fp (optLevelFor mode) slot bin key uA tA)
                  ((some b) b)
                  ((none) (underObjCap! slot (fn [] -> Built
                (let [(t0 tA)
                      (uRes uA)
                      (units0 (match uRes ((ok us) us) ((err _) (list))))
                      (ifaceMap0 (ifaceMapOf units0))
                      (jobs (jobSlots!))
                      (darwin (hostDarwin? cDir fp))
                      (pExtra (preludeSectionFlags darwin))
                      (preludeOpt (optLevelFor "run"))
                      (plan (if (listEmpty? units0)
                              (WorkerPlan :procs (list) :own (list) :planned (list) :jobs jobs)
                              (spawnUnitWorkers! t0 cap cDir fp mode slot wrapper units0 (optionOr (listGet units0 (- (listLength units0) 1)) (lk/emptyUnit "")) ifaceMap0 jobs (fullPreludePending? cDir fp preludeOpt pExtra))))
                      (pRes (lk/loadClosure! (toolPath (lk/preludePath))))
                      (t1 (monotonicNs))]
                  (match uRes
                    ((err ds) (uncachedFailure (loadFailure ds) (list (ms (- t1 t0)) 0 0)))
                    ((ok units)
                     (match pRes
                       ((err pds) (do (awaitUnitWorkers! plan.procs t0) (storeFallback slot (list path) (str "prelude load failed: " (stringJoin (map (fn [(d irTy/IrDiag)] -> String d.message) pds) "; ")) (list (ms (- t1 t0)) 0 0))))
                       ((ok pUnits)
                        (let [(prelude (optionOr (listHead pUnits) (lk/LinkUnit :path "" :name "prelude" :forms (list) :positions (mapEmpty) :imports (list))))
                              (ovl (lk/overlayUnitAt! (toolPath (lk/nativeOverlayDir))))
                              (ovlErr (match ovl ((ok _) "") ((err ods) (str "native overlay load failed: " (stringJoin (map (fn [(d irTy/IrDiag)] -> String (str d.locus ": [" d.code "] " d.message)) ods) "; ")))))
                              (px (match ovl ((ok o) (withOverlay prelude o)) ((err _) prelude)))
                              (ovlNames (match ovl ((ok o) (overlayNamesOf o)) ((err _) (list))))
                              (entryUnit (optionOr (listGet units (- (listLength units) 1)) prelude))
                              (ifaceMap ifaceMap0)
                              (facts (nativeFacts! cDir fp))
                              (opt (optLevelFor mode))
                              (preludeStart (monotonicNs))
                              (earlyPrelude (if (and (stringEmpty? ovlErr) (fullPreludeWanted?)) (compileFullPrelude facts cDir fp px ovlNames slot (listLength units) preludeOpt pExtra) (none)))
                              (_ (if (stringEmpty? ovlErr) (compileOwnGroup! facts cDir fp plan units ifaceMap prelude px ovlNames entryUnit slot opt) ()))
                              (workerErr (awaitUnitWorkers! plan.procs t0))
                              (rawUnits (if (and (stringEmpty? ovlErr) (stringEmpty? workerErr)) (compileUnitsStep facts cDir fp units units ifaceMap prelude px ovlNames entryUnit slot 0 (list) (list) jobs opt) (pair (list) (list))))
                              (doneSoFar (pairFirst rawUnits))
                              (stillPending (pairSecond rawUnits))
                              (allPreludeRefs (dedupeStr (listAppend (fold (fn [(acc (List String)) (r ModCompileResult)] -> (List String) (listAppend acc r.preludeRefs)) (list) doneSoFar)
                                                                      (fold (fn [(acc (List String)) (p PendingObj)] -> (List String) (listAppend acc p.pExts)) (list) stillPending))))
                              (preludeStep (cond ((not (stringEmpty? ovlErr)) (preludeFailed ovlErr)) ((not (stringEmpty? workerErr)) (preludeFailed workerErr))
                                                 (else (match earlyPrelude ((some st) st) ((none) (compileSubsetPrelude facts cDir fp allPreludeRefs px ovlNames slot (listLength units) preludeOpt pExtra))))))
                              (unitResults (map (fn [(r ModCompileResult)] -> ModCompileResult (if (listContains? plan.planned r.path) (ModCompileResult :path r.path :ok r.ok :obj r.obj :recompiled true :preludeRefs r.preludeRefs :initName r.initName :err r.err) r))
                                                (drainAllPending doneSoFar stillPending)))
                              (failedUnits (filter (fn [(r ModCompileResult)] -> Bool (not r.ok)) unitResults))
                              (failedUnit (cond ((not (stringEmpty? ovlErr)) (some ovlErr)) ((not (stringEmpty? workerErr)) (some workerErr)) ((listEmpty? failedUnits) (none)) (else (some (str "compile unit failed: " (stringJoin (map (fn [(r ModCompileResult)] -> String r.err) failedUnits) "; ") (if (> (listLength failedUnits) 1) (str " (" (stringFromInt64 (listLength failedUnits)) " units)") ""))))))
                              (t2 (monotonicNs))
                              (deps (closureDepsPinned units key))
                              (pCompRes (compilePreludeAwaitStep preludeStep))
                              (preludeEnd (monotonicNs))]
                          (match failedUnit
                            ((some bad) (if (stringEmpty? workerErr)
                                          (storeFallback slot deps bad (list (ms (- t1 t0)) (ms (- t2 t1)) 0))
                                          (Built :binary (none) :reason bad :cache "miss" :recompiled (list) :reused (list) :depsMs (ms (- t1 t0)) :asl1Ms (ms (- t2 t1)) :clangMs 0)))
                            ((none)
                             (if (not pCompRes.ok)
                                 (storeFallback slot deps (str "prelude compile failed: " pCompRes.err) (list (ms (- t1 t0)) (ms (- t2 t1)) 0))
                                 (let [(_ (telemetry (str "NATIVE-PRELUDE-PHASES :prepareMs " (ms (- preludeEnd preludeStart)))))]
                                   (linkUnits! slot bin deps pCompRes.obj unitResults darwin facts t0 t1 t2))))))))))))))))))

; (:m :ref NATIVETEST-CACHE-GC-NODE2 :do "a cache hit leases the entry before anything execs it: the variant dir, its binary and the key dir above it get mtime now, so a gc that ranks entries by the key dir or the binary file (not only the tree walk) sees a binary in use; the stamp of the binary doubles as the existence check: a binary a gc removed between the hit and this call makes the lookup a miss (rebuild), never an exec of a missing path")
fn ! leaseHit! slot: String mode: String -> Bool
  (let [(now (nowNs))
        (parts (stringSplit slot "/"))
        (keyDir (stringJoin (listTake parts (- (listLength parts) 1)) "/"))]
    (if (ok? (fileUtime (str slot "/" mode) now))
      (let [(_ (fileUtime slot now))
            (_ (if (stringEmpty? keyDir) (ok ()) (fileUtime keyDir now)))]
        true)
      false))

fn ! lookup slot: String mode: String -> (Option Built)
  (match (fileReadString (str slot "/manifest"))
    ((err _) (none))
    ((ok text) (if (not (manifestFileHolds? (toolRoot) (str slot "/manifest") text))
                 (none)
                 (cond
                   ((and (= (manifestKind text) "binary")
                         (and (fileExists? (str slot "/" mode))
                              (match (fileStat (str slot "/" mode)) ((ok st) (> st.size 0)) ((err _) false))))
                    (if (leaseHit! slot mode) (some (Built :binary (some (str slot "/" mode)) :reason "" :cache "hit" :recompiled (list) :reused (manifestFiles text) :depsMs 0 :asl1Ms 0 :clangMs 0)) (none)))
                   ((= (manifestKind text) "fallback")
                    (some (Built :binary (none) :reason (str (resultOr (fileReadString (str slot "/reason")) "reason unreadable") " (cached)") :cache "fallback-hit" :recompiled (list) :reused (list) :depsMs 0 :asl1Ms 0 :clangMs 0)))
                   (else (none))))))

fn ! newestMtimeNs path: String -> Int64
  (match (fileStat path)
    ((err _) 0)
    ((ok st) (if st.isDir
               (fold (fn [(acc Int64) (n String)] -> Int64 (max acc (newestMtimeNs (str path "/" n)))) st.mtimeNs (resultOr (dirList path) (list)))
               st.mtimeNs)))

fn ! slotBusy? path: String -> Bool
  (or (lockLive? (str path "/lock"))
      (< (- (nowNs) (newestMtimeNs path)) 600000000000))

; (:m :ref NT-FP-MEMO-LOWS :do "closure-<root digest> memos are one per tree root that ever fingerprinted and nothing else removed them; prune keeps the closureMemoKeep most recently written and removes the rest")
fn closureMemoKeep -> Int64
  8

fn ! pruneClosureMemos! dir: String -> Unit
  (let [(names (filter (fn [(n String)] -> Bool (and (stringStartsWith? n "closure-") (not (stringContains? n ".tmp.")))) (resultOr (dirList dir) (list))))
        (stamped (map (fn [(n String)] -> (Pair String Int64) (pair n (match (fileStat (str dir "/" n)) ((ok st) st.mtimeNs) ((err _) 0)))) names))
        (stale (listDrop (listReverse (listSortBy (fn [(p (Pair String Int64))] -> Int64 (pairSecond p)) stamped)) (closureMemoKeep)))]
    (fold (fn [(acc Unit) (p (Pair String Int64))] -> Unit
            (match (pathRemove (str dir "/" (pairFirst p)))
              ((ok _) acc)
              ((err e) (eprintln (str "nativeTest: cannot prune " (pairFirst p) ": " e)))))
          () stale))

fn ! prune dir: String current: String -> Unit
  (do (pruneClosureMemos! dir) (pruneFingerprints! dir current))

fn ! pruneFingerprints! dir: String current: String -> Unit
  (match (dirList dir)
    ((err _) ())
    ((ok names)
     (let [(others (filter (fn [(n String)] -> Bool (and (= (stringLength n) 64) (and (!= n current) (not (slotBusy? (str dir "/" n)))))) names))
           (stamped (map (fn [(n String)] -> (Pair String Int64) (pair n (match (fileStat (str dir "/" n)) ((ok st) st.mtime) ((err _) 0)))) others))
           (stale (listDrop (listReverse (listSortBy (fn [(p (Pair String Int64))] -> Int64 (pairSecond p)) stamped)) 2))]
       (fold (fn [(acc Unit) (p (Pair String Int64))] -> Unit
               (match (pathRemove (str dir "/" (pairFirst p)))
                 ((ok _) acc)
                 ((err e) (eprintln (str "nativeTest: cannot prune " (pairFirst p) ": " e)))))
             () stale))))

; (:m :ref BIN-NO-PERSIST-20261026 :do "scripts, -e, - and eval build into an ephemeral slot run.PID.NS under the store: the entry module and any inline or eval source keep their objects in the slot, the binary is exec'd and drops itself, and nothing of it stays in the store; library modules still reuse the shared object cache")
fn ephemeralDirIn cDir: String -> String
  (str cDir "/ephemeral")

fn ephemeralSlot? slot: String -> Bool
  (stringContains? slot "/ephemeral/run.")

fn transientSource? path: String -> Bool
  (or (stringContains? path ".asl/cache/nativeTest/outside/inline") (stringContains? path ".asl/cache/nativeTest/evals/"))

fn ! ephemeralSlotIn! cDir: String -> String
  (let [(dir (ephemeralDirIn cDir))
        (_ (dirCreate dir))
        (abs (resultOr (realPath dir) dir))]
    (str abs "/run." (stringFromInt64 (procSelf)) "." (stringFromInt64 (monotonicNs))))

fn ! keepOnly! slot: String keep: String -> Unit
  (fold (fn [(acc Unit) (n String)] -> Unit (if (= n keep) acc (match (pathRemove (str slot "/" n)) ((ok _) acc) ((err _) acc))))
        () (resultOr (dirList slot) (list)))

fn ! buildEphemeral! cDir: String actualPath: String logicalPath: String fp: String mode: String slot: String -> Built
  (match (fileReadString actualPath)
    ((err _) (unbuilt (str "cannot read " actualPath)))
    ((ok src) (let [(key (slotKey (str mode (rcTag (rcModeFor! logicalPath)) ":" (importPathOf logicalPath) ":" slot) (fileDigest actualPath)))]
                (match (dirCreate slot)
                  ((err e) (unbuilt (str "cannot create " slot ": " e)))
                  ((ok _) (let [(built (dropWrapperIn cDir key (compileIn cDir logicalPath actualPath src slot key fp mode)))
                                (_ (sweepStore! cDir))]
                            built))))))

; (:m :ref BIN-NO-PERSIST-20261026 :do "the store holds slots of every fingerprint and the shared module objects, grouped by key stem; on each build the oldest of them go until the store fits the :native :storeCap bytes (2G), a slot with a live lock is pinned, nothing used within :native :storeMinAge (60m) goes (a build touches every object and slot it reuses as it starts), and an ephemeral slot whose process is dead is removed")
fn stemOfName n: String -> String
  (let [(parts (stringSplit n "."))]
    (if (< (listLength parts) 2) n (stringJoin (listTake parts (- (listLength parts) 1)) ".")))

; (:m :ref NATIVETEST-SWEEP-LOCK-SPLIT :do "a module's files are KEY.o, KEY.meta and, while a compile holds the claim, KEY.o.lock; they group by KEY (the name up to its first dot), so the lock lands in the object's entry, and a live lock pins it: stemOfName grouped KEY.o.lock under KEY.o and a held claim pinned nothing")
fn moduleStem n: String -> String
  (optionOr (listHead (stringSplit n ".")) n)

fn ! moduleEntries! dir: String -> (List ncli/StoreEntry)
  (let [(groups (fold (fn [(m (Map String (List String))) (n String)] -> (Map String (List String))
                        (mapSet m (moduleStem n) (cons (str dir "/" n) (mapGetOr m (moduleStem n) (list)))))
                      (mapEmpty) (resultOr (dirList dir) (list))))
        (held (fn [(ps (List String))] -> Bool (listAny? (fn [(p String)] -> Bool (and (stringEndsWith? p ".lock") (lockLive? p))) ps)))]
    (map (fn [(k String)] -> ncli/StoreEntry (ncli/storeEntry! (mapGetOr groups k (list)) (held (mapGetOr groups k (list))))) (mapKeys groups)))

fn hexKey? n: String -> Bool
  (= (stringLength n) 64)

; (:m :ref NATIVETEST-CACHE-GC-NODE2 :do "a build hands its binaries to its runs and init probes after the slot lease is gone, so prepareAllIn records them in cDir/holds/PID and the sweep pins every slot a live pid holds until releaseHold! (a dead pid's hold is removed when seen)")
fn ! holdsDirIn cDir: String -> String
  (str cDir "/holds")

; (:m :ref NATIVETEST-CACHE-GC-NODE2 :do "a hold is keyed by its owner's pid and process start, the owner being the process that called prepareAllIn, not the parMap worker that wrote the file (workers exit when parMap returns); a hold whose owner is dead or whose start differs is removed when seen")
fn ! holdLive? owner: Int64 start: String -> Bool
  (and (pidAlive? owner) (or (stringEmpty? start) (= start (ncli/startOf! owner))))

fn ! heldPaths! cDir: String -> (List String)
  (let [(dir (holdsDirIn cDir))]
    (fold (fn [(acc (List String)) (n String)] -> (List String)
            (match (stringToInt64 (optionOr (listHead (stringSplit n ".")) n))
              ((some pid) (let [(lines (stringSplit (resultOr (fileReadString (str dir "/" n)) "") "\n"))
                                (start (stringReplace (optionOr (listHead (filter (fn [(l String)] -> Bool (stringStartsWith? l "start=")) lines)) "") "start=" ""))]
                            (if (holdLive? pid start)
                              (listAppend acc (filter (fn [(l String)] -> Bool (not (or (stringEmpty? l) (stringStartsWith? l "start=")))) lines))
                              (do (pathRemove (str dir "/" n)) acc))))
              ((none) acc)))
          (list) (resultOr (dirList dir) (list))))

fn ! holdBuilt! cDir: String owner: Int64 start: String b: Built -> Built
  (let [(dir (holdsDirIn cDir))
        (_ (dirCreate dir))
        (_ (match b.binary
             ((some bin) (fileWrite (str dir "/" (stringFromInt64 owner) "." (stringFromInt64 (monotonicNs)) "." (bytesSha256 (stringToBytes bin))) (str "start=" start "\n" bin)))
             ((none) (ok ()))))]
    b)

fn ! releaseHold! cDir: String -> Bool
  (let [(prefix (str (stringFromInt64 (procSelf)) "."))]
    (fold (fn [(acc Bool) (n String)] -> Bool (if (stringStartsWith? n prefix) (and (ok? (pathRemove (str (holdsDirIn cDir) "/" n))) acc) acc))
          true (resultOr (dirList (holdsDirIn cDir)) (list))))

fn ! releaseHeld! -> Bool
  (releaseHold! (cacheDir!))

fn ! heldBy? held: (List String) path: String -> Bool
  (listAny? (fn [(h String)] -> Bool (stringStartsWith? h (str path "/"))) held)

fn ! entryPinnedNow! held: (List String) e: ncli/StoreEntry -> Bool
  (listAny? (fn [(p String)] -> Bool (or (heldBy? held p) (or (lockLive? (str p "/lock")) (and (stringEndsWith? p ".lock") (lockLive? p))))) e.paths)

fn ! slotEntries! cDir: String -> (List ncli/StoreEntry)
  (slotEntriesHeld! cDir (heldPaths! cDir))

fn ! slotEntriesHeld! cDir: String held: (List String) -> (List ncli/StoreEntry)
  (fold (fn [(acc (List ncli/StoreEntry)) (f String)] -> (List ncli/StoreEntry)
          (listAppend acc (map (fn [(n String)] -> ncli/StoreEntry (ncli/storeEntry! (list (str cDir "/" f "/" n)) (or (lockLive? (str cDir "/" f "/" n "/lock")) (heldBy? held (str cDir "/" f "/" n)))))
                               (filter hexKey? (resultOr (dirList (str cDir "/" f)) (list))))))
        (list) (filter hexKey? (resultOr (dirList cDir) (list))))

fn ! deadEphemeral? name: String -> Bool
  (match (listGet (stringSplit name ".") 1)
    ((some pid) (not (pidAlive? (optionOr (stringToInt64 pid) 0))))
    ((none) false))

; (:m :ref BIN-NO-PERSIST-20261026 :do "a sweep walks every file of the store (539 ms on 40000 files, 2026-10-27), so a build sweeps at most once a minute per store, marked by the swept file")
fn ! sweepStore! cDir: String -> Int64
  (sweepStoreBounded! cDir (nb/storeCapFor! (toolRoot)) (nb/storeMinAgeNs! (toolRoot)) (nb/storeHardCapFor! (toolRoot)) (nb/storeHardMinAgeNs! (toolRoot)))

; (:m :ref NATIVETEST-CACHE-GC-NODE2 :do "while a build marker is live only the hard sweep runs, otherwise the soft sweep and then the hard one")
fn ! sweepStoreBounded! cDir: String cap: Int64 minAgeNs: Int64 hardCap: Int64 hardAgeNs: Int64 -> Int64
  (if (buildingLive? cDir)
    (let [(mark (str cDir "/sweptHard"))]
      (if (< (- (nowNs) (ncli/entryStamp! mark)) 60000000000)
        0
        (do (fileWrite mark "") (sweepStoreHardWith! cDir hardCap hardAgeNs))))
    (let [(mark (str cDir "/swept"))]
      (if (< (- (nowNs) (ncli/entryStamp! mark)) 60000000000)
        0
        (do (fileWrite mark "")
            (+ (sweepStoreWith! cDir cap minAgeNs) (sweepStoreHardWith! cDir hardCap hardAgeNs))))))

; (:m :ref NATIVE-SWEEP-PARALLEL-COMPILE :do "prepareAllIn writes cDir/building.PID (own marker per builder, name carries the pid) while parMap workers build; any live marker holds off store pruning, a dead pid marker is removed when seen")
fn ! markerLive? cDir: String name: String -> Bool
  (let [(live (match (stringToInt64 (optionOr (listGet (stringSplit name ".") 1) "")) ((some pid) (pidAlive? pid)) ((none) false)))]
    (if live true (do (pathRemove (str cDir "/" name)) false)))

fn ! buildingLive? cDir: String -> Bool
  (listAny? (fn [(l Bool)] -> Bool l)
    (map (fn [(n String)] -> Bool (markerLive? cDir n))
         (filter (fn [(n String)] -> Bool (stringStartsWith? n "building.")) (resultOr (dirList cDir) (list)))))

; (:m :ref BIN-NO-PERSIST-20261026 :do "one sweep at a time per store, under sweep.lock; a build leases its slot with slot/lock while it fills it, and sweepEntries! re-stamps each entry right before deleting it")
fn ! sweepStoreNow! cDir: String -> Int64
  (sweepStoreWith! cDir (nb/storeCapFor! (toolRoot)) (nb/storeMinAgeNs! (toolRoot)))

fn ! sweepStoreWith! cDir: String capBytes: Int64 minAgeNs: Int64 -> Int64
  (sweepStoreKind! cDir capBytes minAgeNs "soft")

; (:m :ref NATIVETEST-CACHE-GC-NODE2 :do "the hard sweep bounds the store at :storeHardCap even while a build marker is live: slots a build fills hold slot/lock leases and are pinned, anything used within :storeHardMinAge stays, the rest goes oldest first; each sweep that removes something appends one (:sweep ...) row with freed bytes and entries to cDir/sweeps.asn")
fn ! sweepStoreHardWith! cDir: String capBytes: Int64 minAgeNs: Int64 -> Int64
  (sweepStoreKind! cDir capBytes minAgeNs "hard")

fn ! sweepStoreKind! cDir: String capBytes: Int64 minAgeNs: Int64 kind: String -> Int64
  (let [(lock (str cDir "/sweep.lock"))]
    (if (not (takeLock! lock 1))
      0
      (let [(eDir (ephemeralDirIn cDir))
            (stale (filter (fn [(n String)] -> Bool (and (stringStartsWith? n "run.") (and (deadEphemeral? n) (ok? (pathRemove (str eDir "/" n)))))) (resultOr (dirList eDir) (list))))
            (held (heldPaths! cDir))
            (entries (listAppend (slotEntriesHeld! cDir held) (moduleEntries! (modulesDirIn cDir))))
            (before (ncli/storeBytes entries))
            (swept (ncli/sweepEntriesWith! entries capBytes minAgeNs (fn [(e ncli/StoreEntry)] -> Bool (entryPinnedNow! held e))))
            (_ (if (> (pairSecond swept) 0)
                 (fileAppend (str cDir "/sweeps.asn") (str "(:sweep :kind " kind " :at " (stringFromInt64 (nowNs)) " :freedBytes " (stringFromInt64 (- before (pairFirst swept))) " :entries " (stringFromInt64 (pairSecond swept)) " :capBytes " (stringFromInt64 capBytes) ")\n"))
                 (ok ())))
            (_ (rotateRows! (str cDir "/sweeps.asn") 200))
            (_ (pathRemove lock))]
        (+ (listLength stale) (pairSecond swept)))))

; (:m :ref NATIVETEST-CACHE-GC-NODE2 :do "the receipt file keeps its last keep rows")
fn ! rotateRows! path: String keep: Int64 -> Bool
  (let [(rows (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringSplit (resultOr (fileReadString path) "") "\n")))]
    (if (> (listLength rows) keep)
      (ok? (fileWrite path (str (stringJoin (listDrop rows (- (listLength rows) keep)) "\n") "\n")))
      true))

; (:m :ref NATIVETEST-CACHE-GC-NODE2 :do "a lease lost to a sweep that removed the slot dir between dirCreate and the write is retried once after recreating it")
fn ! leaseOnce! slot: String -> Bool
  (or (leaseSlot! slot) (do (dirCreate slot) (leaseSlot! slot)))

fn ! leaseSlot! slot: String -> Bool
  (ok? (fileWrite (str slot "/lock") (stringFromInt64 (procSelf))))

fn ! leasedBuild! slot: String b: Built -> Built
  (do (pathRemove (str slot "/lock")) b)

fn ! dropWrapperIn cDir: String key: String b: Built -> Built
  (let [(dir (wrapperDirIn cDir))
        (w (str dir "/" key ".asl"))]
    (do (if (fileExists? w)
          (match (pathRemove w)
            ((ok _) ())
            ((err e) (eprintln (str "nativeTest: cannot remove " w ": " e))))
          ())
        (if (and (stringStartsWith? dir ".asl/cache/nativeTest/entries/")
                 (match (dirList dir) ((ok names) (listEmpty? names)) ((err _) false)))
          (match (pathRemove dir) ((ok _) ()) ((err _) ()))
          ())
        b))

fn ! dropWrapper key: String b: Built -> Built
  (dropWrapperIn (cacheDir!) key b)

fn ! compile path: String src: String slot: String key: String fp: String -> Built
  (compileIn (cacheDir!) path path src slot key fp "test")

; (:m :ref OUT-OF-ROOT-USERPATH :do "a run/test FILE argument is the caller's own, resolved against the caller's cwd like any other CLI tool (NATIVE-CHDIR: the native CLI never chdirs to the toolchain root first); only the toolchain's own internal lookups (cache dirs, dep manifests) are root-relative, so prepareIn reads and digests path as given, never through resolveIn (toolRoot)")
; (:m :ref NT-SLOT-PATHFREE :do "a slot name (cDir/fp/KEY) is a directory of variants, one per closure content: each build is made in a temp dir b.PID.NS and renamed to the sha of its manifest's content lines, so a tree whose closure differs from every variant builds a new one and never rewrites a variant another tree runs or links; lookup takes the first variant whose manifest holds for the asking tree; the variants are capped at slotVariantCap, oldest by mtime out unless a live pid holds it")
fn slotVariantCap -> Int64
  4

fn ! variantNames keyDir: String -> (List String)
  (filter hexKey? (resultOr (dirList keyDir) (list)))

fn ! variantLookup keyDir: String mode: String -> (Option Built)
  (fold (fn [(acc (Option Built)) (n String)] -> (Option Built) (match acc ((some _) acc) ((none) (lookup (str keyDir "/" n) mode))))
        (none) (variantNames keyDir))

; (:m :ref VERDICT-ONE-MODEL :do "asl test keys a suite run by fc/keyIn on the HEAD graph of a clean tree, the same key compare, train and admission compute; a dirty tree has no key because its closure bytes are not the graph's, and err names why there is none, so the run neither records nor reuses")
fn ! treeDirty? root: String -> Bool
  (not (stringEmpty? (stringTrim (fr/runOne (fr/job (list "git" "-C" root "status" "--porcelain") root (fr/childEnv (list)))).out)))

(schema KeyCtx (:f runner String) (:f cli String) (:f graph gr/Graph))

; (:m :ref VERDICT-ONE-MODEL :do "the parts of a verdict key that hold for the whole run: the runner digest R (about 4 s) and the HEAD graph with the CLI digest, computed once per asl test run and shared by every suite; a dirty tree has none, and err names why")
fn ! keyCtxIn! root: String -> (Result KeyCtx String)
  (if (treeDirty? root)
    (err "dirtyTree")
    (match (fc/runnerDigest! root)
      ((err e) (err e))
      ((ok runner) (match (gr/graphFor! root root "HEAD")
                     ((err e) (err e))
                     ((ok g) (ok (KeyCtx :runner runner :cli (fc/cliDigest g) :graph g)))))))

fn ! keyWith! root: String k: KeyCtx rel: String -> String
  (fc/keyIn k.graph rel (fc/classOf! root k.graph rel) k.runner k.cli)

fn ! testKeyIn! root: String rel: String -> (Result String String)
  (match (keyCtxIn! root)
    ((err e) (err e))
    ((ok k) (ok (keyWith! root k rel))))

fn rowExecuted row: String -> Int64
  (optionOr (stringToInt64 (optionOr (listHead (stringSplit (optionOr (listGet (stringSplit row " :executed ") 1) "") " ")) "")) 0)

; (:m :ref VERDICT-ONE-MODEL :do "the stored verdict of key as asl test prints it: a pass is the pass line plus (cached) and exit 0, a red is a FAIL line with its why and exit 1, both followed by the (:verdict :src reused) row; none for unknown, infra and flaky keys, which run")
fn ! reusedIn! base: String key: String path: String -> (Option (Pair Int64 String))
  (let [(o (fc/lookupIn! base key))
        (n (rowExecuted (resultOr (fileReadString (str base "/v/" key ".asn")) "")))
        (tag (str "(:verdict :src reused :key " key " :outcome " o.kind " :why " o.why " :executed " (stringFromInt64 n) ")"))]
    (cond
      ((= o.kind "pass") (some (pair 0 (str path ": " (stringFromInt64 n) " assertion(s) executed (" (stringFromInt64 n) " passed) (cached)\n" tag))))
      ((= o.kind "red") (some (pair 1 (str "FAIL " path ": reused red verdict (" o.why ") (after " (stringFromInt64 n) " asserts)\n" tag))))
      (else (none))))

fn ! reusedVerdict! key: String path: String -> (Option (Pair Int64 String))
  (reusedIn! (fc/cacheDir) key path)

; (:m :ref VERDICT-ONE-MODEL :do "records a finished asl test run under key through the one outcome rules; the executed count is assertions plus refutations, the declared count and the base count are unknown (-1), a suite-limit kill is not solo so it is infra, never red; prunes the store at most once an hour")
fn ! recordRunIn! base: String key: String rel: String exit: Int64 executed: Int64 errors: (List String) limited: Bool -> fc/Outcome
  (let [(o (fc/recordIn! base key (fc/Facts :suite rel :started true :observed true :exit exit :executed executed :declared -1 :baseExecuted -1
                                            :errors errors :killedBy (if limited "suiteLimit" "none") :solo false :ms 0 :by "asl test")))
        (_ (fc/pruneBounded! base (fc/storeCap) (fc/storeFloorNs) (fc/pruneIntervalNs) (nowNs)))]
    o)

fn ! recordRun! key: String rel: String exit: Int64 executed: Int64 errors: (List String) limited: Bool -> fc/Outcome
  (recordRunIn! (fc/cacheDir) key rel exit executed errors limited)


fn ! closureDigestOf manifest: String -> String
  (bytesSha256 (stringToBytes (stringJoin (map (fn [(e (Option (List String)))] -> String (match e ((some fs) (str (optionOr (listGet fs 0) "") " " (optionOr (listGet fs 3) ""))) ((none) ""))) (manifestEntries manifest)) "\n")))

fn ! rebased b: Built from: String to: String -> Built
  (Built :binary (match b.binary ((some p) (some (if (stringStartsWith? p from) (str to (optionOr (stringSlice p (stringLength from) (stringLength p)) "")) p))) ((none) (none)))
         :reason b.reason :cache b.cache :recompiled b.recompiled :reused b.reused :depsMs b.depsMs :asl1Ms b.asl1Ms :clangMs b.clangMs)

fn ! evictVariants! cDir: String keyDir: String -> Unit
  (let [(names (variantNames keyDir))]
    (if (<= (listLength names) (slotVariantCap))
      ()
      (let [(held (heldPaths! cDir))
            (oldest (listSortBy (fn [(n String)] -> Int64 (match (fileStat (str keyDir "/" n)) ((ok st) st.mtimeNs) ((err _) 0))) names))
            (drop (filter (fn [(n String)] -> Bool (not (heldBy? held (str keyDir "/" n)))) (listTake oldest (- (listLength names) (slotVariantCap)))))]
        (do (fold (fn [(acc Unit) (n String)] -> Unit (match (pathRemove (str keyDir "/" n)) ((ok _) acc) ((err _) acc))) () drop) ()))))

fn ! publishVariant! cDir: String keyDir: String mode: String build: (fn [String] -> Built) -> Built
  (let [(tmp (str keyDir "/b." (stringFromInt64 (procSelf)) "." (stringFromInt64 (monotonicNs))))
        (_ (dirCreate tmp))
        (b (build tmp))]
    (match (fileReadString (str tmp "/manifest"))
      ((err _) (do (pathRemove tmp) b))
      ((ok text)
       (let [(final (str keyDir "/" (closureDigestOf text)))]
         (match (if (fileExists? (str final "/manifest")) (lookup final mode) (none))
           ((some held) (do (pathRemove tmp) held))
           ((none)
            (match (pathRename tmp final)
              ((ok _) (do (evictVariants! cDir keyDir) (rebased b tmp final)))
              ((err _) (settleLostRace! cDir keyDir mode tmp final b)))))))))

; (:m :ref NT-VARIANT-HOLD-RACE :do "rename onto a non-empty directory fails, so the loser of a publish race never deletes the winner's variant: it re-reads final, uses it when it holds, and replaces it only when it does not (a broken or stale variant, which no run can use)")
fn ! settleLostRace! cDir: String keyDir: String mode: String tmp: String final: String b: Built -> Built
  (match (lookup final mode)
    ((some winner) (do (pathRemove tmp) winner))
    ((none)
     (match (do (pathRemove final) (pathRename tmp final))
       ((err _) (do (pathRemove tmp) b))
       ((ok _) (do (evictVariants! cDir keyDir) (rebased b tmp final))))))

; (:m :ref NT-VARIANT-HOLD-RACE :do "a single asl test or run holds its variant like prepareAllIn does (cDir/holds/PID, pinned until the process ends), so variant eviction by another build cannot delete the binary this process is about to exec")
fn ! heldSingle! cDir: String b: Built -> Built
  (let [(owner (procSelf))]
    (holdBuilt! cDir owner (ncli/startOf! owner) b))

fn ! prepareIn cDir: String path: String fp: String mode: String -> Built
  (heldSingle! cDir (prepareInWith 0 cDir path fp mode))

fn ! prepareInWith cap: Int64 cDir: String path: String fp: String mode: String -> Built
  (match (fileReadString path)
    ((err _) (Built :binary (none) :reason (str "cannot read " path) :cache "miss" :recompiled (list) :reused (list) :depsMs 0 :asl1Ms 0 :clangMs 0))
    ((ok src) (let [(key (suiteSlotKey mode path path))
                    (slot (str cDir "/" fp "/" key))]
                (match (variantLookup slot mode)
                  ((some b) b)
                  ((none) (match (dirCreate slot)
                            ((err e) (Built :binary (none) :reason (str "cannot create " slot ": " e) :cache "miss" :recompiled (list) :reused (list) :depsMs 0 :asl1Ms 0 :clangMs 0))
                            ((ok _) (let [(built (if (leaseOnce! slot) (leasedBuild! slot (dropWrapperIn cDir key (publishVariant! cDir slot mode (fn [(tmp String)] -> Built (compileInWith cap cDir path path src tmp key fp mode "" (mapEmpty)))))) (unbuilt (str "cannot lease " slot))))
                                          (_ (sweepStore! cDir))]
                                      built))))))))

fn ! prepareSourceIn cDir: String actualPath: String logicalPath: String fp: String mode: String -> Built
  (prepareSourceSelectIn cDir actualPath logicalPath fp mode "")

; (:m :ref TEST-RUNNER-SELECT :do "only names the one test function the wrapper calls in place of the entry (asl test FILE --only NAME); its slot key carries the name, so a selected binary never shares a slot, wrapper or cached link with the whole-suite binary of the same file")
fn ! prepareSourceSelectIn cDir: String actualPath: String logicalPath: String fp: String mode: String only: String -> Built
  (heldSingle! cDir (prepareSourceSelectRaw cDir actualPath logicalPath fp mode only))

fn ! prepareSourceSelectRaw cDir: String actualPath: String logicalPath: String fp: String mode: String only: String -> Built
  (match (fileReadString actualPath)
    ((err _) (Built :binary (none) :reason (str "cannot read " actualPath) :cache "miss" :recompiled (list) :reused (list) :depsMs 0 :asl1Ms 0 :clangMs 0))
    ((ok src) (let [(key (suiteSlotKeyFor mode only logicalPath actualPath))
                    (slot (str cDir "/" fp "/" key))]
                (match (variantLookup slot mode)
                  ((some b) b)
                  ((none) (match (dirCreate slot)
                            ((err e) (Built :binary (none) :reason (str "cannot create " slot ": " e) :cache "miss" :recompiled (list) :reused (list) :depsMs 0 :asl1Ms 0 :clangMs 0))
                            ((ok _) (let [(built (if (leaseOnce! slot) (leasedBuild! slot (dropWrapperIn cDir key (publishVariant! cDir slot mode (fn [(tmp String)] -> Built (compileInWith 0 cDir logicalPath actualPath src tmp key fp mode only (mapEmpty)))))) (unbuilt (str "cannot lease " slot))))
                                          (_ (sweepStore! cDir))]
                                      built))))))))

fn ! prepareTestSource actualPath: String logicalPath: String fp: String -> Built
  (prepareSourceIn (cacheDir!) actualPath logicalPath fp "test")

fn ! prepareTestSelected actualPath: String logicalPath: String fp: String only: String -> Built
  (prepareSourceSelectIn (cacheDir!) actualPath logicalPath fp "test" only)

; (:m :ref TEST-MUTATE :do "asl mutate builds the suite at actualPath with the module at real path original resolved to the mutant copy standIn, into an ephemeral slot the caller made with mutantSlot! and removes after the run: no slot of the store is looked up or filled, the check is uncached, workers are off (cap 1, so no process loads the closure without the override), and every object key carries the copy's path, so no artifact of a mutant can be found by a build of the original")
fn ! prepareTestMutant! actualPath: String logicalPath: String fp: String original: String standIn: String slot: String -> Built
  (let [(cDir (cacheDir!))]
    (match (fileReadString actualPath)
      ((err _) (unbuilt (str "cannot read " actualPath)))
      ((ok src) (let [(key (slotKey (str "test#mutant:" (importPathOf logicalPath) ":" slot) (fileDigest standIn)))]
                  (match (dirCreate slot)
                    ((err e) (unbuilt (str "cannot create " slot ": " e)))
                    ((ok _) (dropWrapperIn cDir key (compileInWith 1 cDir logicalPath actualPath src slot key fp "test" "" (mapSet (mapEmpty) original standIn)))))))))

fn ! mutantSlot! -> String
  (ephemeralSlotIn! (cacheDir!))

; (:m :ref TEST-MUTATE :do "whether the module at real path target is in the import closure of entryPath, loaded as a build would load it; asl mutate refuses a FILE outside it, since every mutant of it would survive")
fn ! closureHolds! entryPath: String target: String -> (Result Bool String)
  (match (lk/loadClosure! entryPath)
    ((err ds) (err (loadFailure ds)))
    ((ok units) (ok (listAny? (fn [(u lk/LinkUnit)] -> Bool (= (resultOr (realPath u.path) u.path) target)) units))))

fn ! prepare path: String fp: String -> Built
  (prepareIn (cacheDir!) path fp "test")

; (:m :ref SWEEP-STRIDE :do "parMap hands each worker one contiguous chunk, and cold suites cluster by directory, so one worker got the whole cold tail (measured 2026-11-10: one worker busy for an hour while three sat done); dealing paths round-robin spreads them, and the inverse puts results back in input order")
fn strideOrder n: Int64 w: Int64 -> (List Int64)
  (fold (fn [(acc (List Int64)) (r Int64)] -> (List Int64) (listAppend acc (filter (fn [(i Int64)] -> Bool (= (mod i w) r)) (range 0 n)))) (list) (range 0 w))

fn unstride order: (List Int64) xs: (List Built) -> (List Built)
  (let [(byIndex (fold (fn [(m (Map Int64 Built)) (p (Pair Int64 Built))] -> (Map Int64 Built) (mapSet m (pairFirst p) (pairSecond p))) (mapEmpty) (zip order xs)))]
    (map (fn [(i Int64)] -> Built (optionOr (mapGet byIndex i) (Built :binary (none) :reason "stride lost a result" :cache "miss" :recompiled (list) :reused (list) :depsMs 0 :asl1Ms 0 :clangMs 0))) (range 0 (listLength order))))

fn ! prepareAllIn cDir: String paths: (List String) fp: String k: Int64 -> (List Built)
  (let [(owner (procSelf))
        (ownerStart (ncli/startOf! owner))
        (build (fn [(p String)] -> Built (holdBuilt! cDir owner ownerStart (prepareInWith 1 cDir p fp "test"))))
        (marker (str cDir "/building." (stringFromInt64 (procSelf))))
        (_ (if (fileExists? cDir) true (do (dirCreate cDir) true)))
        (_ (fileWrite marker ""))
        (w (suiteWorkersFor k (resultOr (cpuCount) 1)))
        (order (strideOrder (listLength paths) w))
        (built (if (> w 1) (unstride order (parMap build (map (fn [(i Int64)] -> String (optionOr (listGet paths i) "")) order) w)) (map build paths)))
        (_ (pathRemove marker))
        (_ (sweepStore! cDir))]
    built)

; (:m :ref NATIVE-SWEEP-PARALLEL-COMPILE :do "each suite worker may run jobSlots! (default 4) clang jobs of its own, so suite workers are capped at (cpus - 2) / 2: 4 on 10 cpus, a peak of 16 short clang jobs plus 4 lowerings, and two cpus left for the principal (U7-K)")
fn suiteWorkersFor k: Int64 cpus: Int64 -> Int64
  (max 1 (min k (/ (- cpus 2) 2)))

fn ! prepareAll paths: (List String) fp: String k: Int64 -> (List Built)
  (prepareAllIn (cacheDir!) paths fp k)

fn ! prepareRunIn cDir: String path: String fp: String -> Built
  (prepareIn cDir path fp "run")

fn ! prepareRun path: String fp: String -> Built
  (prepareRunIn (cacheDir!) path fp)

fn ! prepareEval path: String src: String fp: String slot: String -> Built
  (let [(cDir (cacheDir!))
        (key (slotKey (str "eval:" (importPathOf path) ":" slot) (bytesSha256 (stringToBytes src))))]
    (match (fileWrite path src)
      ((err e) (unbuilt (str "cannot write " path ": " e)))
      ((ok _) (let [(built (match (dirCreate slot)
                              ((err e) (unbuilt (str "cannot create " slot ": " e)))
                              ((ok _) (compileIn cDir path path src slot key fp "eval"))))
                    (_ (pathRemove path))
                    (_ (sweepStore! cDir))]
                built))))

fn singleBalancedForm? expr: String -> Bool
  (let [(tree (paren/parseString expr))]
    (and (not (paren/hasErrors tree)) (= (paren/topLevelFormCount tree) 1)))

; (:m :ref NATIVECACHE-EVALNAME :do "the eval source is named by its text, pid and clock, not its text alone: two evals of the same text at once (parallel suites) wrote one file and the first to finish removed it under the other's compile")
fn ! evalExpression! expr: String fp: String -> Int64
  (if (not (singleBalancedForm? expr))
    (do (eprintln "usage: nativeTest eval EXPR (exactly one balanced ASL form required)") 2)
    (let [(digest (bytesSha256 (stringToBytes expr)))
        (path (toolPath (str ".asl/cache/nativeTest/evals/" digest "x" (stringFromInt64 (procSelf)) "x" (stringFromInt64 (monotonicNs)) ".asl")))
        (src (str "(module nativeEval :x [main] :i [])\n\n"
                  "fn ! main -> (Result Int64 String)\n"
                  "  (do (println (stringFromInt64 " expr "\n  )) (ok 0))\n"))
        (made (dirCreate (toolPath ".asl/cache/nativeTest/evals")))]
    (match made
      ((err e) (do (eprintln (str "native eval: cannot create cache: " e)) 1))
      ((ok _) (let [(slot (ephemeralSlotIn! (cacheDir!)))
                    (built (prepareEval path src fp slot))]
                (match built.binary
                  ((none) (do (pathRemove slot) (eprintln (str "native eval: " built.reason)) 1))
                  ((some bin) (let [(out (fromFr (fr/runGuarded (list bin) "." (withEnvOverrides! (list (str "ASL_PRELUDE=" (absPath "asl/host/out/prelude.asl")))) (fr/defaultLimits))))
                                    (_ (pathRemove slot))]
                                (do (if (not (stringEmpty? out.stdout)) (print out.stdout) ())
                                    (if (not (stringEmpty? out.stderr)) (eprintText out.stderr) ())
                                    (if (= out.exitCode 0)
                                      (do (telemetry (str "NATIVE-EVAL :cache :" built.cache " :recompiled " (listLength built.recompiled)
                                                         " :depsMs " built.depsMs " :asl1Ms " built.asl1Ms " :linkMs " built.clangMs)) 0)
                                      out.exitCode))))))))))

(schema Outcome
  (:f exit Int64)
  (:f line String)
  (:f native Bool)
  (:f built Built)
  (:f runMs Int64))

fn ! eprintText text: String -> Unit
  (if (stringEmpty? text) () (eprintln (if (stringEndsWith? text "\n") (optionOr (stringSlice text 0 (- (stringLength text) 1)) text) text)))

fn ! emit out: ProcOut v: Verdict -> Unit
  (do (print out.stdout)
      (eprintText v.stderr)
      (if (= v.exit 0) (println v.line) (eprintln v.line)))

fn defaultWallS -> Int64
  1800

fn maxWallS -> Int64
  7200

; (:m :ref SUITEWALL-DECL-PARSE :do "a suite declares its wall as a top-level fn suiteWallS -> Int64 (the parser lists a module's defuns as top-level forms) with no params whose body is one integer literal, read from the parsed source, so the same text inside a string or a nested form is no declaration; none when absent, not an integer or the source does not parse")
fn declaredWallS text: String -> (Option Int64)
  (match (ast/parse text)
    ((ok forms) (listHead (listFlatMap wallsOfTop forms)))
    ((err _) (none)))

fn wallsOfTop t: ast/TopForm -> (List Int64)
  (match t
    ((ast/topDefun d) (wallsOfDefun d))
    (_ (list)))

fn wallsOfDefun d: ast/DefunNode -> (List Int64)
  (if (and (= d.name "suiteWallS") (and (= (listLength d.params) 0) (= (stringTrim d.retType) "Int64")))
    (match (if (= (listLength d.body) 1) (listHead d.body) (none))
      ((some b) (match b
                  ((rd/sexprAtom v) (match (stringToInt64 v) ((some n) (list n)) ((none) (list))))
                  (_ (list))))
      ((none) (list)))
    (list))

; (:m :ref NATIVETEST-PER-SUITE-WALL :do "the wall a suite binary runs under: the 1800 s default, raised to a declared suiteWallS, never above 7200 s")
fn suiteWall text: String -> Int64
  (match (declaredWallS text)
    ((some s) (min (maxWallS) (max (defaultWallS) s)))
    ((none) (defaultWallS)))

; (:m :ref PROF-SAMPLE :do "asl test --profile cpu gives each suite its own table, OUT.<suite> (and OUT.<suite>.folded), so suites run together never interleave")
fn ! cpuOutFor path: String -> (List String)
  (match (envGet "ASL_CPU_PROFILE_OUT")
    ((none) (list))
    ((some out) (if (stringEmpty? out) (list) (list (str "ASL_CPU_PROFILE_OUT=" out "." (stringReplace (optionOr (listLast (stringSplit path "/")) path) ".asl" ""))))))

fn ! runOne path: String fp: String -> Outcome
  (let [(built (prepare path fp))]
    (match built.binary
      ((some bin)
       (let [(t0 (monotonicNs))
             (prelude (str "ASL_PRELUDE=" (absPath "asl/host/out/prelude.asl")))
             (wall (suiteWall (resultOr (fileReadString path) "")))
             (out (fromFr (fr/runGuarded (listAppend (fr/niceWords) (list bin)) "." (withEnvOverrides! (listAppend (list "ASL_ASSERT_REPORT=1" prelude (initPhaseOff)) (cpuOutFor path))) (fr/limits wall 64))))
             (took (ms (- (monotonicNs) t0)))
             (v (judgeInit! bin path prelude (verdictOf path out.exitCode out.stderr)))]
         (do (emit out v)
             (Outcome :exit v.exit :line v.line :native true :built built :runMs took))))
      ((none)
       (let [(line (failLine path built.reason))]
         (do (eprintln line)
             (Outcome :exit 1 :line line :native false :built built :runMs 0))))))

fn esc s: String -> String
  (stringReplace (stringReplace (stringReplace s "\\" "\\\\") "\"" "\\\"") "\n" "\\n")

; (:m :ref NATIVETEST-HOSTLESS :do "--expect FILE replaces the retired --compare oracle (asl-host as a live interpreter): each suite's native verdict line is compared with the line recorded for it in FILE, rows (:verdict :suite PATH :line LINE)")
fn quotedField row: String key: String -> (Option String)
  (match (stringIndexOf row (str key " \""))
    ((none) (none))
    ((some i) (let [(rest (optionOr (stringSlice row (+ i (+ (stringLength key) 2)) (stringLength row)) ""))]
                (some (stringReplace (stringReplace (fieldBody rest 0) "\\\"" "\"") "\\\\" "\\")))))

fn fieldBody text: String i: Int64 -> String
  (cond
    ((>= i (stringLength text)) text)
    ((= (optionOr (stringSlice text i (+ i 1)) "") "\\") (fieldBody text (+ i 2)))
    ((= (optionOr (stringSlice text i (+ i 1)) "") "\"") (optionOr (stringSlice text 0 i) text))
    (else (fieldBody text (+ i 1))))

fn expectedLine text: String path: String -> (Option String)
  (optionOr (listHead (filter (fn [(o (Option String))] -> Bool (some? o)) (map (fn [(row String)] -> (Option String) (if (= (quotedField row ":suite") (some path)) (quotedField row ":line") (none))) (stringLines text)))) (none))

fn ! expectOne path: String o: Outcome expected: (Option String) -> Bool
  (let [(same (and o.native (= expected (some o.line))))
        (b o.built)]
    (do (println (str "(:nativeCompare :suite \"" (esc path) "\" :match " same " :native " o.native " :cache :" b.cache
                      " :recompiled " (listLength b.recompiled) " :reused " (listLength b.reused)
                      " :exit " o.exit " :runMs " o.runMs " :depsMs " b.depsMs " :asl1Ms " b.asl1Ms " :clangMs " b.clangMs
                      (if o.native "" (str " :reason \"" (esc b.reason) "\""))
                      (if same "" (str " :line \"" (esc o.line) "\" :expected \"" (esc (optionOr expected "none recorded")) "\""))
                      ")"))
        same))

fn ! testMain args: (List String) fpOpt: (Option String) -> (Result Int64 String)
  (let [(expectAt (listIndexOf args "--expect"))
        (expectFile (match expectAt ((some i) (listGet args (+ i 1))) ((none) (none))))
        (compare (some? expectAt))
        (operands (match expectAt ((some i) (listAppend (listTake args i) (listDrop args (+ i 2)))) ((none) args)))
        (expectText (match expectFile ((some f) (resultOr (fileReadString f) "")) ((none) "")))
        (paths (filter (fn [(a String)] -> Bool (not (stringStartsWith? a "--"))) operands))
        (unknown (filter (fn [(a String)] -> Bool (stringStartsWith? a "--")) operands))]
    (cond
      ((not (listEmpty? unknown)) (do (eprintln (str "nativeTest: unknown option " (optionOr (listHead unknown) "") "; usage: nativeTest [--expect FILE] SUITE...")) (ok 2)))
      ((and compare (stringEmpty? expectText)) (do (eprintln (str "nativeTest: --expect needs a readable file of (:verdict :suite PATH :line LINE) rows: " (optionOr expectFile ""))) (ok 2)))
      ((listEmpty? paths) (do (eprintln "usage: nativeTest [--expect FILE] SUITE...") (ok 2)))
      ((not (fileExists? (toolPath "asl/host/out/libaslrt.a"))) (do (eprintln (str "nativeTest: " (toolPath "asl/host/out/libaslrt.a") " not found; set ASL_ROOT to the asl toolchain root or run sh asl/host/build.sh")) (ok 2)))
      (else
       (let [(fp (fingerprintOr fpOpt))
             (pruned (prune (cacheDir!) fp))
             (results (map (fn [(p String)] -> (Pair Int64 Bool)
                             (let [(o (runOne p fp))]
                               (pair o.exit (if compare (expectOne p o (expectedLine expectText p)) true))))
                           paths))
             (firstBad (listHead (filter (fn [(r (Pair Int64 Bool))] -> Bool (!= (pairFirst r) 0)) results)))
             (allSame (fold (fn [(acc Bool) (r (Pair Int64 Bool))] -> Bool (and acc (pairSecond r))) true results))]
         (ok (cond
               (compare (if allSame 0 1))
               (else (match firstBad ((none) 0) ((some r) (pairFirst r))))))))))

fn ! outsideRelPath digest: String -> String
  (str ".asl/cache/nativeTest/outside/" digest ".asl")

fn ! writeStaged! dest: String rel: String src: String -> (Result String String)
  (if (fileExists? dest)
    (ok rel)
    (match (fileWrite dest src)
      ((err e3) (err (str "cannot write " dest ": " e3)))
      ((ok _) (ok rel))))

; (:m :ref OUT-OF-ROOT-USERPATH :do "a copy outside toolRoot (no file of that name ever shares the real module's own declared path) cannot be given to the wrapper as a bare module name, the same class of gap stageOutside! already closed for asl-cli's run!; stageOutsideFile! mirrors it here so runFile works the same whether reached through bin/asl run or (as testDownstream and selfTestBinary! do) by calling asl/tools/nativeTest.asl's own compiled binary directly")
fn ! stageOutsideFile! root: String absFile: String -> (Result String String)
  (match (fileReadString absFile)
    ((err e) (err (str "cannot read " absFile ": " e)))
    ((ok src)
      (let [(digest (bytesSha256 (stringToBytes src)))
            (rel (outsideRelPath digest))
            (dest (str root "/" rel))
            (dir (str root "/.asl/cache/nativeTest/outside"))]
        (match (if (fileExists? dir) (ok ()) (dirCreate dir))
          ((err e2) (err (str "cannot create " dir ": " e2)))
          ((ok _) (writeStaged! dest rel src))))))

fn ! execStaged! bin: String args: (List String) -> Int64
  (match (procExecv (cons bin args) (some (withEnvOverrides! (list (str "ASL_PRELUDE=" (absPath "asl/host/out/prelude.asl"))))))
    ((ok _) 0)
    ((err e2) (do (eprintln (str "nativeTest: cannot execute " bin ": " e2)) 127)))

; (:m :ref SCRIPT-ENTRY :do "asl -e and asl - stage their text as outside/inline<pid>x<digest>.asl; the run execs its binary, so the staged text is removed once the binary is built, before the exec")
fn inlineStaged? rel: String -> Bool
  (stringStartsWith? rel ".asl/cache/nativeTest/outside/inline")

; (:m :ref SCRIPT-ENTRY :do "a failure of inline text names it as the user typed it (-e, -, or the shebang file's name) from the stage name's e, s or f mark, never the staged file")
fn inlineName rel: String -> String
  (let [(stem (optionOr (stringSlice rel 36 (- (stringLength rel) 4)) ""))]
    (cond ((stringStartsWith? stem "e") "-e")
          ((stringStartsWith? stem "f") (match (stringIndexOf stem "x-") ((some i) (optionOr (stringSlice stem (+ i 2) (stringLength stem)) stem)) ((none) stem)))
          (else "-")))

fn stemOf rel: String -> String
  (if (stringEndsWith? rel ".asl") (optionOr (stringSlice rel 0 (- (stringLength rel) 4)) rel) rel)

; (:m :ref FIX-HINT-PATH-ESCAPE :do "the rendered body names rel raw in diagnostics, once escaped as the :indentFix :file string and twice inside its :fix string; each quoted site takes name escaped to its own depth, so a name with a quote or backslash still reads back as itself")
fn quotedNamed reason: String rel: String name: String -> String
  (stringReplace (stringReplace reason (str "\\\"" (esc (esc rel)) "\\\"") (str "\\\"" (esc (esc name)) "\\\""))
                 (str "\"" (esc rel) "\"") (str "\"" (esc name) "\""))

; (:m :ref SCRIPT-RUN-UNCHECKED :do "a staged copy of an outside file is named by the path the user gave (run --as), as asl check names it")
fn failText root: String rel: String path: String shown: String reason: String -> String
  (if (or (inlineStaged? rel) (not (stringEmpty? shown)))
    (let [(name (if (inlineStaged? rel) (inlineName rel) shown))]
      (str "FAIL " name ": " (fold (fn [(acc String) (p String)] -> String (stringReplace acc p name)) (quotedNamed reason rel name) (list (str root "/" rel) (str root "/" (stemOf rel)) rel (stemOf rel)))))
    (str "FAIL " path ": " reason))

; (:m :ref PAREN-OUTSIDE-PATH :do "a checker-rejected suite staged from outside the workspace (outside/ or outsidePkg/) is named by the path the user gave in its FAIL line, diagnostics and :indentFix hint, as run --as and asl check name it; an in-root suite keeps its root-relative name")
fn suiteFailLine root: String rel: String path: String reason: String -> String
  (if (stringStartsWith? rel ".asl/cache/nativeTest/outside")
    (str (failText root rel path path (failReason reason rel)) " (after 0 asserts)")
    (failLine rel reason))

; (:m :ref INTEG9-F1 :do "a script that was prepared on purpose (nativeTest prepare FILE leaves a binary in the store) runs from that binary when its sources still match, so a tool that must start where fork is gone (fleet guard) needs no compile; a script nobody prepared still builds into an ephemeral slot and leaves nothing")
fn ! keptRun root: String rel: String fp: String -> (Option String)
  (if (inlineStaged? rel)
    (none)
    (match (fileReadString (str root "/" rel))
      ((err _) (none))
      ((ok _) (let [(key (suiteSlotKeyIn (treeOf root) "run" (optLevelFor "run") (rcTag (rcModeFor! rel)) rel (fileDigest (str root "/" rel))))]
                (match (variantLookup (str (cacheDir!) "/" fp "/" key) "run")
                  ((some b) b.binary)
                  ((none) (none)))))))

; (:m :ref GUARD-FORKFREE-PREPARE :do "the fleet guard must start where fork is gone (a full process table is what it is there to clear), so its run keeps its binary: the first run builds it into the store as nativeTest prepare would, and every later run under the same fingerprint and sources execs it with no compile; every other script stays ephemeral")
fn keptScript? rel: String -> Bool
  (= rel "tools/fleet/guard.asl")

fn ! runStaged! root: String rel: String path: String shown: String args: (List String) fp: String -> Int64
  (match (keptRun root rel fp)
    ((some bin) (do (telemetry (str "NATIVE-CACHE " path " :cache :hit")) (execStaged! bin args)))
    ((none) (if (keptScript? rel) (runKept! root rel path shown args fp) (runBuilt! root rel path shown args fp))))

fn ! runKept! root: String rel: String path: String shown: String args: (List String) fp: String -> Int64
  (let [(built (prepareSourceIn (cacheDir!) (str root "/" rel) rel fp "run"))]
    (match built.binary
      ((some bin) (do (telemetry (str "NATIVE-CACHE " path " :cache :" built.cache " :kept")) (execStaged! bin args)))
      ((none) (do (eprintln (failText root rel path shown (failReason built.reason rel))) 1))))

fn ! runBuilt! root: String rel: String path: String shown: String args: (List String) fp: String -> Int64
  (let [(cDir (cacheDir!))
        (slot (ephemeralSlotIn! cDir))
        (built (buildEphemeral! cDir (str root "/" rel) rel fp "run" slot))
        (_ (if (inlineStaged? rel) (pathRemove (str root "/" rel)) (ok ())))
        (keepLl? (some? (envGet "ASL_NATIVE_KEEP_LL")))]
    (match built.binary
      ((some bin) (do (telemetry (str "NATIVE-CACHE " path " :cache :" built.cache))
                      (if keepLl? () (keepOnly! slot (sys/baseName bin)))
                      (let [(code (execStaged! bin args))
                            (_ (if keepLl? (ok ()) (pathRemove slot)))]
                        code)))
      ((none) (do (pathRemove slot) (eprintln (failText root rel path shown (failReason built.reason (if (inlineStaged? rel) (inlineName rel) rel)))) 1))))

; (:m :ref OUT-OF-ROOT-USERPATH :do "runFile's path is the caller's own (cwd-relative or absolute, per prepareIn's own note); an in-root file is read where it stands and named by stripping toolRoot (matching prepareCommand!'s prepareSourceIn split); an out-of-root file (testDownstream's downstream copy, a /tmp driver fixture) is staged into root first so its logical name is a real, resolvable one")
fn ! runFile path: String shown: String args: (List String) fp: String -> Int64
  (let [(root (resultOr (realPath (toolRoot)) (toolRoot)))
        (absFile (resultOr (realPath path) path))
        (inRoot (stringStartsWith? absFile (str root "/")))
        (staged (if inRoot (ok (relativeTo root absFile)) (stageOutsideFile! root absFile)))]
    (match staged
      ((err e) (do (eprintln (str "FAIL " path ": ERR_NATIVE_UNSUPPORTED: cannot stage " path ": " e)) 1))
      ((ok rel) (runStaged! root rel path shown args fp))))

fn ! fingerprintOr fpOpt: (Option String) -> String
  (match fpOpt ((some f) f) ((none) (fingerprint)))

fn selfSource -> String
  "asl/tools/nativeTest.asl"

fn ! selfRoot -> String
  (resultOr (realPath (toolRoot)) (toolRoot))

fn ! selfDirIn root: String -> String
  (optionOr (envGet "ASL_NATIVE_SELF_DIR") (str root "/.asl/cache/nativeSelf"))

fn ! selfCacheIn root: String fp: String -> String
  (str (selfDirIn root) "/" fp)

; (:m :ref NATIVE-WORKERS-DEFAULT :do "the self slot is the one prepareRunIn writes, keyed like any run slot by tree, opt level, rc and digest; the old run: key named a slot nothing wrote, so a built self binary always read as absent")
fn ! selfSlotOf cDir: String root: String fp: String -> String
  (let [(abs (str root "/" (selfSource)))]
    (str cDir "/" fp "/" (suiteSlotKeyIn (treeOf root) "run" (optLevelFor "run") (rcTag (rcModeFor! abs)) (selfSource) (fileDigest abs))))

(schema SelfState
  (:f binary (Option String))
  (:f failure (Option String)))

fn ! selfStateOf cDir: String root: String fp: String -> SelfState
  (let [(keyDir (selfSlotOf cDir root fp))]
    (fold (fn [(acc SelfState) (n String)] -> SelfState
            (match acc.binary
              ((some _) acc)
              ((none) (match acc.failure ((some _) acc) ((none) (selfStateAt (str keyDir "/" n) root))))))
          (SelfState :binary (none) :failure (none)) (variantNames keyDir)))

fn ! selfStateAt slot: String root: String -> SelfState
  (let [(bin (str slot "/run"))
        (unknown (SelfState :binary (none) :failure (none)))]
    (match (fileReadString (str slot "/manifest"))
      ((err _) unknown)
      ((ok text)
       (cond
         ((not (manifestFileHolds? root (str slot "/manifest") text)) unknown)
         ((and (= (manifestKind text) "binary") (match (fileStat bin) ((ok st) (> st.size 0)) ((err _) false)))
          (SelfState :binary (some bin) :failure (none)))
         ((= (manifestKind text) "fallback")
          (SelfState :binary (none) :failure (some (resultOr (fileReadString (str slot "/reason")) "reason unreadable"))))
         (else unknown)))))

fn ! selfBinaryOf cDir: String root: String fp: String -> (Option String)
  (selfStateOf cDir root fp).binary

; (:m :ref NATIVE-WORKERS-DEFAULT :do "a compile worker is quiet when the process that spawned it was: its pid never matches the parent's ASL_NATIVE_QUIET_PID, so the parent says so in ASL_NATIVE_WORKER")
fn ! telemetryQuiet? -> Bool
  (and (!= (optionOr (envGet "ASL_NATIVE_TRACE") "") "1")
       (or (= (optionOr (envGet "ASL_NATIVE_QUIET_PID") "") (stringFromInt64 (procSelf)))
           (= (optionOr (envGet "ASL_NATIVE_WORKER") "") "quiet")))

; (:m :ref RUN-COMPILE-CACHE :do "a state of the cache that is not user output (the link memo is off or not eligible) prints only on ASL_NATIVE_TRACE=1, the same switch the other phase lines use; a memo that is on and fails still prints through telemetry")
fn ! telemetryTrace line: String -> Unit
  (if (= (optionOr (envGet "ASL_NATIVE_TRACE") "") "1")
    (do (eprintln line) ())
    ())

fn ! telemetry line: String -> Unit
  (if (telemetryQuiet?)
    ()
    (do (eprintln line) ()))

; (:m :ref WORKER-PHASES-QUIET :do "a line only a trace asks for prints on ASL_NATIVE_TRACE=1 alone; telemetry also prints whenever no parent said quiet, which a compile worker never sees")
fn workerPhasesWanted? trace: String -> Bool
  (= trace "1")

fn ! traceOnly line: String -> Unit
  (if (workerPhasesWanted? (optionOr (envGet "ASL_NATIVE_TRACE") ""))
    (do (eprintln line) ())
    ())

fn ! lockPid path: String -> (Option Int64)
  (match (fileReadString path)
    ((err _) (none))
    ((ok text) (stringToInt64 (stringTrim text))))

; (:m :ref BIN-NO-PERSIST-20261026 :do "liveness asks procAlive?, as asl-cli/nativeCli does, instead of sending the pid a real SIGCONT")
fn ! pidAlive? pid: Int64 -> Bool
  (and (> pid 1) (resultOr (procAlive? pid) false))

; (:m :ref LOCKLIVE-UNPARSABLE :do "a lock with no pid in it is live while it is younger than the :native :lockGraceS row, the same rule takeLock! uses to break it, and dead after; the sweep therefore never treats a creator mid-write as dead and never keeps a long-dead empty lock")
fn ! lockLive? path: String -> Bool
  (and (fileExists? path)
       (match (lockPid path) ((none) (not (unparsableStale? path))) ((some pid) (pidAlive? pid))))

fn ! breakLock! path: String deadPid: Int64 -> Unit
  (let [(stale (str path ".stale." (stringFromInt64 (procSelf))))]
    (match (pathRename path stale)
      ((err _) ())
      ((ok _)
       (let [(moved (resultOr (fileReadString stale) ""))]
         (do (if (= (stringToInt64 (stringTrim moved)) (some deadPid))
               ()
               (match (fileCreateExclusive path moved) ((ok _) ()) ((err _) ())))
             (match (pathRemove stale) ((ok _) ()) ((err _) ())))))))

; (:m :ref NT-CLAIM-WAIT-CFG :do "an unparsable lock counts as dead only when it is older than the grace row, because a live creator has the file before it has the pid in it")
fn ! unparsableStale? path: String -> Bool
  (match (fileStat path)
    ((ok st) (> (- (nowNs) st.mtimeNs) (nb/lockGraceFor! (toolRoot))))
    ((err _) false))

; (:m :ref NT-CLAIM-WAIT-CFG :do "a lock file whose text holds no pid cannot belong to a live process, so it is moved aside and removed at once instead of being waited on to the deadline; a file that vanished meanwhile is left alone")
fn ! breakUnparsable! path: String -> Unit
  (let [(stale (str path ".stale." (stringFromInt64 (procSelf))))]
    (match (pathRename path stale)
      ((err _) ())
      ((ok _) (match (pathRemove stale) ((ok _) ()) ((err _) ())))))

fn ! takeLock! path: String tries: Int64 -> Bool
  (match (fileCreateExclusive path (stringFromInt64 (procSelf)))
    ((ok _) true)
    ((err _) (if (<= tries 0)
               false
               (match (lockPid path)
                 ((none) (if (unparsableStale? path) (do (breakUnparsable! path) (takeLock! path (- tries 1))) false))
                 ((some pid) (if (pidAlive? pid) false (do (breakLock! path pid) (takeLock! path (- tries 1)))))))))

fn ! prepareCommand! path: String fp: String -> Int64
  (let [(root (resultOr (realPath (toolRoot)) (toolRoot)))
        (logicalPath (relativeTo root path))
        (built (prepareSourceIn (cacheDir!) path logicalPath fp "run"))]
    (match built.binary
      ((some bin) (do (println bin) 0))
      ((none) (do (eprintln (str "nativeTest: " path " does not build natively: " built.reason)) 1))))

; (:m :ref GCR-LEAK-GATE :do "nativeTest leak FILE [ARGS]: builds FILE as one whole-program module in rc mode notraceStats (untraced RC plus the freed/fresh/reused counters), runs it with ASL_RC_STATS=1 and prints one (:leak ...) row from the runtime's own exit report; live = fresh + reused - freed. A file whose source carries the marker (:leak0) is red when live grows from n to 2n or when no report came back, and exit 2 when the report lacks a field (never green on a missing number); an unmarked file only reports. The slot is ephemeral and removed, so a stale binary can never answer")
fn leakField text: String key: String -> Int64
  (match (stringIndexOf text (str ":" key " "))
    ((none) -1)
    ((some at) (let [(rest (optionOr (stringSlice text (+ at (+ (stringLength key) 2)) (stringLength text)) ""))
                     (digits (optionOr (listHead (stringSplit rest " ")) ""))]
                 (optionOr (stringToInt64 (optionOr (listHead (stringSplit digits ")")) digits)) -1))))

fn leakMissing stats: String -> (List String)
  (filter (fn [(k String)] -> Bool (= (leakField stats k) -1)) (list "fresh" "freed" "reused" "pinned" "stuck"))

fn leakLive stats: String -> Int64
  (- (+ (leakField stats "fresh") (leakField stats "reused")) (leakField stats "freed"))

fn leakStatsLine stderr: String -> String
  (optionOr (listLast (filter (fn [(l String)] -> Bool (stringContains? l "(:rcStats ")) (stringLines stderr))) "")

fn leakRow path: String argv: (List String) marked: Bool stats: String -> String
  (str "(:leak :suite \"" (esc path) "\" :args \"" (esc (stringJoin argv " ")) "\" :live " (stringFromInt64 (leakLive stats))
       " :fresh " (stringFromInt64 (leakField stats "fresh")) " :freed " (stringFromInt64 (leakField stats "freed"))
       " :reused " (stringFromInt64 (leakField stats "reused")) " :pinned " (stringFromInt64 (leakField stats "pinned"))
       " :stuck " (stringFromInt64 (leakField stats "stuck")) " :leak0 " (if marked "true" "false") ")")

(schema LeakRun
  (:f exit Int64)
  (:f stats String)
  (:f err String))

; (:m :ref GCR-LEAK-GATE :do "ASL_NATIVE_KEEP_LL keeps the ephemeral binary on disk (it otherwise removes itself first thing in main), so one build can run at n and at 2n")
fn ! leakExec! bin: String argv: (List String) -> LeakRun
  (let [(prelude (str "ASL_PRELUDE=" (absPath "asl/host/out/prelude.asl")))
        (out (fromFr (fr/runGuarded (listAppend (fr/niceWords) (cons bin argv)) "." (withEnvOverrides! (list "ASL_RC_STATS=1" "ASL_NATIVE_KEEP_LL=1" "ASL_ASSERT_REPORT=1" prelude)) (fr/limits (defaultWallS) 64))))
        (stats (leakStatsLine out.stderr))]
    (LeakRun :exit (if (stringEmpty? stats) 3 out.exitCode) :stats stats :err out.stderr))

fn leakDoubled argv: (List String) -> (Option (List String))
  (match (listHead argv)
    ((some a) (match (stringToInt64 a) ((some v) (some (cons (stringFromInt64 (* v 2)) (optionOr (listTail argv) (list))))) ((none) (none))))
    ((none) (none)))

fn ! leakVerdict! path: String bin: String argv: (List String) marked: Bool -> Int64
  (let [(first (leakExec! bin argv))
        (doubled (if marked (leakDoubled argv) (none)))
        (second (match doubled ((some a) (some (leakExec! bin a))) ((none) (none))))
        (_ (println (leakRow path argv marked first.stats)))
        (_ (match second ((some r) (println (leakRow path (optionOr doubled (list)) marked r.stats))) ((none) ())))
        (bad (if (!= first.exit 0) (some first) (match second ((some r) (if (!= r.exit 0) (some r) (none))) ((none) (none)))))]
    (cond
      ((some? bad) (do (eprintln (str "nativeTest leak: " path " exited non-zero or printed no (:rcStats ...) report: " (match bad ((some r) (firstLines r.err 3)) ((none) "")))) 1))
      ((not (listEmpty? (listAppend (leakMissing first.stats) (match second ((some r) (leakMissing r.stats)) ((none) (list))))))
       (do (eprintln (str "nativeTest leak: " path " report lacks field(s) " (stringJoin (listAppend (leakMissing first.stats) (match second ((some r) (leakMissing r.stats)) ((none) (list)))) " "))) 2))
      ((and marked (not (some? second))) (do (eprintln (str "nativeTest leak: " path " is marked (:leak0): give a numeric first argument so live can be compared at n and 2n")) 2))
      (else (match second
              ((some r) (if (> (leakLive r.stats) (leakLive first.stats)) 1 0))
              ((none) 0)))))

fn ! leakRun! path: String argv: (List String) fpOpt: (Option String) -> Int64
  (match (fileReadString path)
    ((err e) (do (eprintln (str "nativeTest leak: cannot read " path ": " e)) 2))
    ((ok src)
     (let [(cDir (cacheDir!))
           (fp (fingerprintOr fpOpt))
           (mode (if (listContains? (exportsOf src) "main") "run" "test"))
           (slot (ephemeralSlotIn! cDir))
           (key (slotKey (str "leak:" mode ":" (importPathOf path) ":" slot) (fileDigest path)))]
       (match (dirCreate slot)
         ((err e) (do (eprintln (str "nativeTest leak: cannot create " slot ": " e)) 2))
         ((ok _)
          (let [(built (dropWrapperIn cDir key (compileWhole! cDir path src slot key mode "notraceStats" "" (mapEmpty))))]
            (match built.binary
              ((none) (do (pathRemove slot) (eprintln (str "nativeTest leak: " path " does not build: " built.reason)) 2))
              ((some bin) (let [(code (leakVerdict! path bin argv (stringContains? src "(:leak0)")))]
                            (do (pathRemove slot) code))))))))))

fn ! dispatch! args: (List String) fpOpt: (Option String) -> (Result Int64 String)
  (match (listHead args)
    ((some cmd)
     (cond
       ((= cmd "run")
        (match (listGet args 1)
          ((none) (do (eprintln "usage: nativeTest run [--as NAME] FILE [ARGS...]") (ok 2)))
          ((some path)
            (if (and (= path "--as") (>= (listLength args) 4))
              (ok (runFile (optionOr (listGet args 3) "") (optionOr (listGet args 2) "") (listDrop args 4) (fingerprintOr fpOpt)))
              (ok (runFile path "" (optionOr (listSlice args 2 (listLength args)) (list)) (fingerprintOr fpOpt)))))))
       ((= cmd "prepare")
        (match (listGet args 1)
          ((none) (do (eprintln "usage: nativeTest prepare FILE") (ok 2)))
          ((some path) (ok (prepareCommand! path (fingerprintOr fpOpt))))))
       ((= cmd "leak")
        (match (listGet args 1)
          ((none) (do (eprintln "usage: nativeTest leak FILE [ARGS...]") (ok 2)))
          ((some path) (ok (leakRun! path (listDrop args 2) fpOpt)))))
       ((= cmd "eval")
        (let [(expr (stringJoin (optionOr (listSlice args 1 (listLength args)) (list)) " "))]
          (if (stringEmpty? expr) (do (eprintln "usage: nativeTest eval EXPR") (ok 2)) (ok (evalExpression! expr (fingerprintOr fpOpt))))))
       (else (testMain args fpOpt))))
    ((none) (testMain args fpOpt)))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(head (optionOr (listHead args) ""))]
    (cond
      ((= head "--self-fp") (dispatch! (listDrop args 2) (listGet args 1)))
      ((= head "--compile-units") (compileUnitsWorker! (listDrop args 1)))
      ((= head "--fingerprint") (do (println (fingerprint)) (ok 0)))
      (else (dispatch! args (none)))))

fn testHeaderParsing -> Bool
  (let [(src "(module a/b\n  :x [helper\n      runTests]\n  :i [])\n\nfn main -> Int64\n  1\n")
        (mainOnly "(module a/c :x [main other] :i [])\n\nfn ! main args: (List String) -> (Result Int64 String)\n  (ok 0)\n")
        (bare "(module a/d :i [])\n\nfn f -> Int64\n  (:x [runTests])\n")]
    (do (assert (= (exportsOf src) (list "helper" "runTests")) "exports read across lines of the :x vector")
        (assert (mainReturnsBareInt64 src) "a main header that ends at -> Int64 returns a bare Int64")
        (assert (mainReturnsBareInt64 "(module a/e :x [main] :i [])\n\nfn main -> Int64   (+ 1 2)\n") "a body on the header line after -> Int64 is still a bare Int64 main")
        (refute (mainReturnsBareInt64 mainOnly) "a Result main is not a bare Int64 main")
        (assert (= (entryOf src) (some "runTests")) "runTests is the entry when exported")
        (assert (= (entryOf mainOnly) (some "main")) "main is the entry when runTests is not exported")
        (assert (none? (entryOf bare)) "an :x after the header is not an export")
        (assert (mainTakesArgs mainOnly) "fn ! main args takes the argument list")
        (refute (mainTakesArgs src) "fn main -> takes nothing")
        (assert (= (importPathOf "./asl/packages/p/tests/xTest.asl") "asl/packages/p/tests/xTest") "import path drops ./ and .asl")
        (assert (stringContains? (wrapperSource "tools/tests/xTest" "runTests" false) ":i [(tools/tests/xTest :a suite)]") "the entry imports the suite by its root path")
        (assert (stringContains? (wrapperSource "t/x" "main" true) "(suite/main (list))") "a main with a parameter gets the empty argument list")
        (refute (stringContains? (wrapperSource "t/x" "main" false) "(list)") "a main without a parameter gets no argument")
        (assert (stringContains? (wrapperSource "t/x" "runTests" false) "(ok 97)") "a runTests entry refuses arguments with exit 97")
        (assert (stringContains? (wrapperSource "t/x" "runTests" false) "(some \"init\")) (ok 0))") "a test entry stops after module initialization in the init phase")
        (refute (stringContains? (wrapperSource "t/x" "run" true) (initPhaseEnv)) "a run entry has no init phase")
        (assert (stringContains? (wrapperSource "t/x" "main" true) (argvGuardMessage)) "a main test entry refuses arguments")
        (refute (stringContains? (wrapperSource "t/x" "run" true) "(ok 97)") "a run entry passes its arguments through")
        true))

fn testVerdictParsing -> Bool
  (let [(pass (verdictOf "s.asl" 0 "note\n7 assertion(s) executed, 2 refutation(s) executed\n"))
        (noRefute (verdictOf "s.asl" 0 "5 assertion(s) executed, 0 refutation(s) executed\n"))
        (fail (verdictOf "s.asl" 1 "ERR_ASSERT: assertion failed: boom\n3 assertion(s) executed, 1 refutation(s) executed\n"))
        (zero (verdictOf "s.asl" 0 "0 assertion(s) executed, 0 refutation(s) executed\n"))
        (crash (verdictOf "s.asl" 139 "partial\n"))
        (crashWithErr (verdictOf "s.asl" 1 "ERR_STACK_DEPTH: native call stack exceeded the 1073741824-byte body thread stack\n"))]
    (do (assert (= (reportCounts "x\n1 assertion(s) executed, 0 refutation(s) executed\n9 assertion(s) executed, 4 refutation(s) executed\n") (some (pair 9 4))) "the last report line wins")
        (assert (none? (reportCounts "s.asl: 9 assertion(s) executed (9 passed)\n")) "an asl-host summary is not a native report")
        (assert (= pass.line "s.asl: 7 assertion(s) executed, 2 refutation(s) executed (9 passed)") "a pass reads as asl-host test prints it")
        (assert (= pass.exit 0) "a pass exits 0")
        (assert (= pass.stderr "note") "the suite's own stderr stays, the report line goes")
        (assert (= noRefute.line "s.asl: 5 assertion(s) executed (5 passed)") "no refutations: the short form")
        (assert (= fail.line "FAIL s.asl: ERR_ASSERT: assertion failed: boom (after 3 asserts)") "a failure names the error and the asserts executed")
        (assert (= fail.exit 1) "a failure exits 1")
        (assert (stringEmpty? fail.stderr) "the error line moves into the FAIL line")
        (assert (= zero.line "FAIL s.asl: ERR_TEST_FAILED: zero assertions executed (after 0 asserts)") "zero assertions fail as on the host")
        (assert (= crash.exit 1) "a run without a report fails")
        (assert (stringContains? crash.line "exited 139 without an assertion report") "and says so")
        (assert (= crashWithErr.exit 1) "a crash with a named error still fails")
        (assert (= crashWithErr.line "FAIL s.asl: ERR_STACK_DEPTH: native call stack exceeded the 1073741824-byte body thread stack") "a crash whose stderr names an ERR_ code (a hard trap, e.g. the stack guard page handler) shows that code instead of the generic exited-without-a-report message")
        (assert (= (hostVerdictLine "out\nFAIL a.asl: ERR_X: y (after 2 asserts)\n") "FAIL a.asl: ERR_X: y (after 2 asserts)") "the host verdict is its FAIL line")
        (assert (none? (initVerdict "s.asl" 0 "0 assertion(s) executed, 0 refutation(s) executed\n")) "a clean module initialization adds no verdict")
        (assert (= (optionMap (fn [(v Verdict)] -> String v.line) (initVerdict "t/s.asl" 0 "2 assertion(s) executed, 0 refutation(s) executed\n"))
                   (some "FAIL t/s.asl: ERR_ASSERT_AT_INIT: assertion executed during module initialization of t/s (2 assertion(s), 0 refutation(s)); asserts and refutes run only from the test entry (D152) (after 2 asserts)"))
                "an assertion during module initialization is ERR_ASSERT_AT_INIT naming the module")
        (assert (stringContains? (optionOr (optionMap (fn [(v Verdict)] -> String v.line) (initVerdict "s.asl" 0 "0 assertion(s) executed, 1 refutation(s) executed\n")) "") "ERR_ASSERT_AT_INIT: refutation executed during module initialization") "a refutation during module initialization says refutation")
        (assert (= (optionMap (fn [(v Verdict)] -> Int64 v.exit) (initVerdict "s.asl" 139 "boom\n")) (some 1)) "a probe without a report fails")
        true))

fn ! testManifestAndSlots dir: String -> Bool
  (let [(f1 (str dir "/dep1"))
        (f2 (str dir "/dep2"))
        (w1 (fileWrite f1 "alpha"))
        (w2 (fileWrite f2 "beta"))
        (t (manifestText "binary" (list f1 f2)))
        (h (manifestHolds? t))]
    (do (assert (ok? w1) "f1 is written")
        (assert (ok? w2) "f2 is written")
        (assert h "the manifest holds against untouched files")
        (assert (= (manifestKind t) "binary") "kind is extracted")
        (assert (= (manifestFiles t) (list f1 f2)) "manifest files are parsed")
        (refute (manifestHolds? "nativeTest/1 binary\n") "an empty manifest never holds")
        (assert (= (slotKey "t/x" "aa") (slotKey "t/x" "aa")) "slot key is deterministic")
        (refute (= (slotKey "t/x" "aa") (slotKey "t/x" "ab")) "the slot depends on the suite content")
        (assert (= (relativeTo "/w" "/w/a/b.asl") "a/b.asl") "a path under the root becomes relative")
        (assert (= (relativeTo "/w" "/wx/b.asl") "/wx/b.asl") "a sibling of the root stays absolute")
        true))

fn ! testManifestStamp dir: String -> Bool
  (let [(f (str dir "/stamped"))
        (m (str dir "/stamped.manifest"))
        (second (* (- (/ (nowNs) 1000000000) 5) 1000000000))
        (w1 (fileWrite f "one"))
        (u1 (fileUtime f (+ second 123456789)))
        (t (manifestText "binary" (list f)))
        (wm (fileWrite m t))
        (fresh (manifestFileHolds? "." m t))
        (w2 (fileWrite f "two"))
        (u2 (fileUtime f second))]
    (do (assert (and (ok? w1) (and (ok? u1) (and (ok? wm) (and (ok? w2) (ok? u2))))) "the stamped file and its manifest are written")
        (assert fresh "the manifest holds while the file is untouched")
        (refute (manifestFileHolds? "." m t) "a same-size edit whose mtime is reset to the recorded second does not hold")
        (assert (= (wrapperDirIn "rel/cache") "rel/cache/entries") "the entry wrapper lives under a cache root inside the workspace")
        (assert (stringStartsWith? (wrapperDirIn "/c") ".asl/cache/nativeTest/entries/") "a cache root outside the workspace keeps its wrappers inside it, where imports resolve")
        (refute (= (wrapperDirIn "/c") (wrapperDirIn "/d")) "one entries directory per outside cache root")
        (assert (configAbove? (resultOr (realPath dir) dir)) "a directory inside this workspace has a .asl.config.asn above it")
        (assert (= (wrapperBase (selfRoot)) ".asl/cache/nativeTest/entries") "a root with a config above keeps its wrappers under its own .asl")
        (assert (= (wrapperBase (str (resultOr (realPath dir) dir) "/absent")) ".asl/cache/nativeTest/entries") "a root without asl/.asl.config.asn keeps the default")
        true))

fn ! testLock dir: String -> Bool
  (let [(lock (str dir "/lock"))
        (held (fileCreateExclusive lock (stringFromInt64 (procSelf))))
        (_ (breakLock! lock 999999))
        (kept (lockPid lock))
        (cleared (pathRemove lock))
        (dead (fileCreateExclusive lock "999999"))
        (taken (takeLock! lock 3))
        (owner (lockPid lock))
        (released (pathRemove lock))]
    (do (assert (= kept (some (procSelf))) (str "breaking a lock for another pid leaves the live holder's lock: " kept))
        (assert (and (ok? held) (and (ok? cleared) (and (ok? dead) (ok? released)))) "the lock files are written and removed")
        (refute (pidAlive? 999999) "pid 999999 is not alive")
        (assert taken "a lock held by a dead pid is taken")
        (assert (= owner (some (procSelf))) "and then holds this process's pid")
        true))

fn ! testRoots -> Bool
  (let [(roots (toolchainRoots))]
    (do (refute (listContains? roots "asl/host/out/asl-host") "toolchainRoots no longer names the retired asl-host (HL-DELETE: it can never exist again)")
        (assert (listContains? roots "asl/host/out/libaslrt.a") "toolchainRoots includes libaslrt.a")
        (assert (listContains? roots "asl/tools/nativeTest.asl") "toolchainRoots includes nativeTest.asl")
        true))

fn testEvalInputValidation -> Bool
  (do (assert (singleBalancedForm? "(+ 1 (* 2 3))") "one nested expression is accepted")
      (refute (singleBalancedForm? "(+ 1 2) (+ 3 4)") "multiple top-level forms are rejected")
      (refute (singleBalancedForm? "x)) (fn ! injected -> Int64 0)") "unbalanced input cannot escape the expression form")
      true)

fn ! testNativeExecution cacheDir: String -> Bool
  (let [(fixturePath "tools/tests/fixtures/nativeTest/passingSuite.asl")
        (fp (fingerprint))
        (b1 (prepareIn cacheDir fixturePath fp "test"))
        (bin1 (optionOr b1.binary ""))
        (run1 (if (stringEmpty? bin1) (ProcOut :exitCode 1 :stdout "" :stderr "no bin") (runProc (listAppend (fr/niceWords) (list bin1)) (some (withEnvOverrides! (list "ASL_ASSERT_REPORT=1" "ASL_PRELUDE=asl/host/out/prelude.asl"))))))
        (v (verdictOf fixturePath run1.exitCode run1.stderr))
        (b2 (prepareIn cacheDir fixturePath fp "test"))]
    (do (assert (some? b1.binary) (str "native compilation of passingSuite succeeds: " b1.reason))
        (refute (= b1.cache "fallback-hit") "passingSuite does not fall back")
        (assert (= b1.cache "miss") "first build is a cache miss")
        (assert (= run1.exitCode 0) "native binary exit code is 0")
        (assert (= v.exit 0) "verdict exit is 0")
        (assert (stringContains? run1.stdout "passing fixture ran") "stdout contains fixture output")
        (assert (stringContains? v.line "4 assertion(s) executed, 2 refutation(s) executed (6 passed)") "verdict reports 4 assertions and 2 refutations")
        (assert (some? b2.binary) (str "warm build succeeds: " b2.reason))
        (assert (= b2.cache "hit") "second build hits the cache")
        true))

fn ! runTests -> Bool
  (let [(dir (str ".asl/cache/nativeTest-self-" (monotonicNs)))
        (made (dirCreate dir))
        (result (and (ok? made)
                     (and (testHeaderParsing)
                          (and (testVerdictParsing)
                               (and (testManifestAndSlots dir)
                                    (and (testManifestStamp dir)
                                    (and (testLock dir)
                                    (and (testRoots)
                                         (and (testEvalInputValidation)
                                              (testNativeExecution (str dir "/cache")))))))))))
        (removed (pathRemove dir))]
    (do (assert (ok? made) "the scratch directory is created")
        (assert (ok? removed) "the scratch directory is removed")
        result))
