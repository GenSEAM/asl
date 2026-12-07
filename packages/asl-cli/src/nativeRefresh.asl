(module asl-cli/nativeRefresh
  :x [refresh! refreshBody! refreshKeyed! lockPath acquire! guard! failMark under? rebuildAllowed? refusalReceipt suspect? staleFail parsePreflightWith! preflightGate! pinFallbackWith! changedSources!]
  :i [(asl/packages/asl-cli/src/nativeCli :a nc) (asl/packages/asl-cli/src/system :a sys) (asl-parser/ast :a ast) (asl-forms/indent :a ind) (asl-gates/dyck :a dyck)])

; (:m :ref BIN-ASL-ASL :do "the slow half of bin/asl, moved out of the shell: a native CLI whose deps list names a source that is missing or newer than the head is suspect and never runs before this refresh has taken the shared build lock (lock/pid, created exclusively, dead holders cleared), verified the binary byte for byte or rebuilt it through the builder closure, rewritten the head and checked the sources did not move again; a failure is one ERR_NATIVE_STALE line on stdout and exit 2, progress goes to stderr")
fn ! mtime path: String -> Int64
  (match (fileStat path) ((ok st) st.mtimeNs) ((err _) 0))

; (:m :ref SUSPECT-TIE-ALIGN :do "a dep not older than the stamp is suspect: a tie is stale, as in tools/fleet/train.asl#suspect? and bin/asl#suspect, so a same-tick edit never keeps the old CLI")
fn ! depSuspect? root: String stamp: Int64 deps: (List String) n: Int64 -> Bool
  (match (listHead deps)
    ((none) (= n 0))
    ((some p) (cond
      ((stringEmpty? p) (depSuspect? root stamp (optionOr (listTail deps) (list)) n))
      ((not (fileExists? (str root "/" p))) true)
      ((>= (mtime (str root "/" p)) stamp) true)
      (else (depSuspect? root stamp (optionOr (listTail deps) (list)) (+ n 1))))))

fn ! suspect? root: String dir: String stampPath: String -> Bool
  (match (fileReadString (str dir "/deps"))
    ((err _) true)
    ((ok text) (depSuspect? root (mtime stampPath) (stringLines text) 0)))

fn ! staleFail cache: String dir: String why: String -> Int64
  (do (println (str "(:asl :status :failed :error ERR_NATIVE_STALE :message \"the native CLI " dir " predates its sources and " why "; see " cache "/build.log\")"))
      2)

fn ! headDir cache: String root: String -> String
  (stringTrim (resultOr (fileReadString (nc/headPath cache root)) ""))

fn ! envInt name: String fallback: Int64 -> Int64
  (optionOr (stringToInt64 (optionOr (envGet name) "")) fallback)

fn ! heldPid lock: String -> String
  (stringTrim (resultOr (fileReadString (str lock "/pid")) ""))

fn ! sinceS beganNs: Int64 -> Int64
  (/ (- (monotonicNs) beganNs) 1000000000)

; (:m :ref NATIVE-LOCK-PIDNS :do "lock/pid is created exclusively with its identity (lock/id.PID); an empty pid file counts a try and is dropped after five; a holder that nc/lockStale! names stale (foreign pid namespace, own pid or ancestor, dead, start time changed, older than the wait budget) is dropped by an atomic rename that only succeeds on the pid file that was judged, then the loop claims again")
fn ! acquire! lock: String beganNs: Int64 deadlineNs: Int64 nextReportNs: Int64 tries: Int64 waitS: Int64 reportS: Int64 -> (Result Int64 String)
  (if (nc/claimLock! lock (procSelf))
    (ok (sinceS beganNs))
    (let [held (heldPid lock)
          heldN (optionOr (stringToInt64 held) 0)
          emptyHeld (stringEmpty? held)
          tries2 (if emptyHeld (+ tries 1) tries)
          why (if emptyHeld "" (nc/lockStale! lock waitS))
          _drop (if (and emptyHeld (> tries2 5)) (ok? (pathRemove (str lock "/pid"))) (if (stringEmpty? why) false (nc/dropStale! lock heldN)))]
      (if (and (>= (monotonicNs) deadlineNs) (not _drop))
        (err (str "the build lock stayed held by pid " (if emptyHeld "unknown" held) " for " (stringFromInt64 (sinceS beganNs)) "s, past the budget ASL_NATIVE_BUILD_WAIT=" (stringFromInt64 waitS) "s"))
        (let [report (and (not _drop) (>= (monotonicNs) nextReportNs))
              _say (if report (do (eprintln (str "(:wait :nativeCli :lockPid " (if emptyHeld "unknown" held) " :elapsedS " (stringFromInt64 (sinceS beganNs)) " :budgetS " (stringFromInt64 waitS) ")")) true) false)
              _sleep (if _drop false (do (sleepMs 1000) true))
              _mk (dirCreate lock)]
          (acquire! lock beganNs deadlineNs (if report (+ (monotonicNs) (* reportS 1000000000)) nextReportNs) tries2 waitS reportS)))))

fn ! installHead! cache: String root: String dir: String -> Bool
  (let [head (nc/headPath cache root)
        part (str head ".part." (stringFromInt64 (procSelf)))]
    (and (ok? (fileWrite part (str dir "\n"))) (ok? (pathRename part head))))

; (:m :ref WT-MAIN-HOME-REBUILD :do "a rebuild starts only in the caller's own tree: ASL_NATIVE_CLI_CACHE names the pin store explicitly, or the tree lives under the caller's HOME (so the pin path resolves under it), or the caller's cwd is inside the tree; otherwise (bin/asl run with HOME overridden against another user's or another agent's worktree) the answer is one (:err :code rebuildRefused :tree :home) receipt and exit 2, nothing is built")
fn under? path: String dir: String -> Bool
  (and (not (stringEmpty? dir)) (or (= path dir) (stringStartsWith? path (str dir "/"))))

fn rebuildAllowed? root: String home: String cwd: String explicitCache: Bool -> Bool
  (or explicitCache (or (under? root home) (under? cwd root)))

fn escaped s: String -> String
  (stringReplace (stringReplace s "\\" "\\\\") "\"" "\\\"")

fn refusalReceipt root: String home: String -> String
  (str "(:err :code rebuildRefused :tree \"" (escaped root) "\" :home \"" (escaped home) "\")")

fn ! guard! root: String -> Int64
  (let [(rootReal (resultOr (realPath root) root))
        (home (optionOr (envGet "HOME") ""))
        (homeReal (if (stringEmpty? home) "" (resultOr (realPath home) home)))
        (cwdReal (resultOr (realPath ".") "."))
        (explicit (not (stringEmpty? (optionOr (envGet "ASL_NATIVE_CLI_CACHE") ""))))]
    (if (rebuildAllowed? rootReal homeReal cwdReal explicit)
      0
      (do (println (refusalReceipt rootReal homeReal)) 2)))

; (:m :ref CLI-STALE-BY-CONTENT :do "the build lock is per key: CACHE/lock-KEY for the entry lookup names, the shared CACHE/lock only when no key could be computed")
fn lockPath cache: String key: String -> String
  (if (stringEmpty? key) (str cache "/lock") (str cache "/lock-" key))

fn ! adopt! cache: String root: String dir: String -> Int64
  (if (installHead! cache root dir)
    (do (eprintln (str "(:cli contentHit :dir \"" dir "\")")) 0)
    (staleFail cache dir (str "cannot rewrite " (nc/headPath cache root))))

; (:m :ref CLI-STALE-BY-CONTENT :do "a headless or stale head is matched byte for byte against complete cli-KEY entries before any lock, prefiltered by each dep's size against the entry's src snapshot, so identical content adopts a warm CLI with no seed, asl1 or clang spawn; entries whose deps miss a prelude/native source are skipped")
fn ! sizeOf path: String -> Int64
  (match (fileStat path) ((ok st) st.size) ((err _) (- 0 1)))

fn ! sizeSame? root: String dir: String deps: (List String) -> Bool
  (match (listHead deps)
    ((none) true)
    ((some p) (and (= (sizeOf (nc/underRoot root p)) (sizeOf (str dir "/src/" p)))
                   (sizeSame? root dir (optionOr (listTail deps) (list))))))

fn ! depLines dir: String -> (List String)
  (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines (resultOr (fileReadString (str dir "/deps")) "")))

fn ! coversNatives? root: String deps: (List String) -> Bool
  (listAll? (fn [(n String)] -> Bool (listContains? deps (str "asl/prelude/native/" n)))
    (filter (fn [(n String)] -> Bool (stringEndsWith? n ".asl")) (resultOr (dirList (str root "/asl/prelude/native")) (list))))

fn ! candidate? root: String dir: String -> Bool
  (if (not (sys/executable? (str dir "/bin")))
    false
    (let [(deps (depLines dir))]
      (and (not (listEmpty? deps))
        (and (coversNatives? root deps)
          (and (sizeSame? root dir deps) (nc/sameOrVerified? root dir deps))))))

fn ! contentHitIn! root: String cache: String names: (List String) -> String
  (match (listHead names)
    ((none) "")
    ((some n) (let [(dir (str cache "/" n))]
                (if (candidate? root dir) dir (contentHitIn! root cache (optionOr (listTail names) (list)))))))

fn ! contentHit! root: String cache: String -> String
  (match (dirList cache)
    ((err _) "")
    ((ok names) (contentHitIn! root cache (filter (fn [(n String)] -> Bool (stringStartsWith? n "cli-")) names))))

fn ! findHit! root: String cache: String lookup: (fn [String String] -> (Pair String String)) -> (Pair String String)
  (let [(local (contentHit! root cache))]
    (if (not (stringEmpty? local)) (pair local "") (lookup root cache)))

; (:m :ref BIN-ASL-ASL :do "build is the in-process verify-or-rebuild of the builder (exit code); the caller holds no lock")
fn ! refreshBody! root: String cache: String cmd: (List String) build: (fn [String String] -> Int64) -> Int64
  (refreshKeyed! root cache cmd (fn [(r String) (c String)] -> (Pair String String) (pair "" "")) build)

; (:m :ref CLI-STALE-BY-CONTENT :do "a suspect head is judged by content before any lock: lookup gives (HIT NAME); a hit repoints the head and returns, so a tree whose mtimes moved but whose sources match a built CLI neither builds nor waits; a miss takes lock-NAME, looks again under it (a same-key build that just finished is a hit) and only then verifies the head by mtime or builds")
fn ! refreshLocked! root: String cache: String cmd: (List String) lookup: (fn [String String] -> (Pair String String)) build: (fn [String String] -> Int64) -> Int64
  (if (or (nc/kept? root (headDir cache root) (nc/headPath cache root) cmd) (nc/relayPinned? root (headDir cache root) (nc/headPath cache root) cmd))
    (do (eprintln "asl: native CLI pinned: kept for this command") 0)
  (let [found (findHit! root cache lookup)]
   (if (not (stringEmpty? (pairFirst found)))
    (adopt! cache root (pairFirst found))
  (let [head (nc/headPath cache root)
        dir0 (headDir cache root)
        waitS (envInt "ASL_NATIVE_BUILD_WAIT" 3600)
        reportS (envInt "ASL_NATIVE_WAIT_REPORT_S" 30)
        beganNs (monotonicNs)
        lock (lockPath cache (pairSecond found))
        _say (eprintln (str "asl: native CLI " dir0 " predates its sources; verifying or rebuilding it (waiting up to ASL_NATIVE_BUILD_WAIT=" (stringFromInt64 waitS) "s)"))
        made (dirCreate lock)]
    (if (not (ok? made))
      (staleFail cache dir0 (str "cannot create " lock))
      (match (acquire! lock beganNs (+ beganNs (* waitS 1000000000)) (+ beganNs (* reportS 1000000000)) 0 waitS reportS)
        ((err why) (staleFail cache dir0 why))
        ((ok waited)
          (let [_got (if (> waited 0) (do (eprintln (str "(:wait :nativeCli :ms " (stringFromInt64 (* waited 1000)) " :lock got)")) true) false)
                again (pairFirst (findHit! root cache lookup))
                dir1 (headDir cache root)]
            (cond
              ((not (stringEmpty? again)) (let [rc (adopt! cache root again)] (do (pathRemove lock) rc)))
              ((and (fileExists? (str dir1 "/bin")) (not (suspect? root dir1 head)))
                (do (installHead! cache root dir1) (pathRemove lock) 0))
              (else
              (let [rc (build root cache)]
                (if (!= rc 0)
                  (do (pathRemove lock) (staleFail cache dir1 (str "its rebuild exited " (stringFromInt64 rc))))
                  (let [dir2 (headDir cache root)]
                    (cond
                      ((not (fileExists? (str dir2 "/bin"))) (do (pathRemove lock) (staleFail cache dir2 (str "the rebuild left no head at " head))))
                      ((not (installHead! cache root dir2)) (do (pathRemove lock) (staleFail cache dir2 (str "cannot rewrite " head))))
                      ((suspect? root dir2 head) (do (pathRemove lock) (staleFail cache dir2 "its sources moved again during the rebuild")))
                      (else (do (pathRemove lock) 0))))))))))))))))

; (:m :ref FORMS-PINNED-CLI :do "the failed-rebuild mark of one tree, written by the detached builder when it exits non-zero and removed when it succeeds; a forms argv reads it to say rebuild failed instead of building, and ignores it once a dep of the head moved after it")
fn failMark cache: String root: String -> String
  (str cache "/formsFail" (stringReplace root "/" "_"))

fn pinKey dir: String -> String
  (let [(name (optionOr (listLast (stringSplit dir "/")) ""))
        (bare (if (stringStartsWith? name "cli-") (optionOr (stringSlice name 4 (stringLength name)) "") name))]
    (optionOr (stringSlice bare 0 12) bare))

; (:m :ref FORMS-PINNED-CLI :do "a forms-only argv whose head is stale because the toolchain moved is served by that last known-good CLI: one detached rebuild is started (single flight by the build lock, not again while a failed mark is newer than every dep of the head), one stderr row says why, and exit 0 leaves the head on that CLI so bin/asl runs it (FOREIGN-GROWTH-MAIN: no launcher exit code to decode); a content hit still wins, and every other verb takes refreshLocked! and waits or fails as before")
; (:m :ref PARSE-PREFLIGHT :do "the sources changed against HEAD (git diff plus untracked, .asl and .asn, the negative paths of asl-gates/dyck negativePath? exempt as they are broken on purpose) are read-parsed before anything is built or run: a file whose delimiters do not balance or whose .asl does not parse is one path:line:col: ERR_PARSE row and its (:indentFix) hint, in seconds; a tree git cannot list, or a git that does not answer in 30 s, prints one skipped row when loud")
fn ! gitLines! root: String args: (List String) -> (Result (List String) String)
  (match (sys/captureBounded! (listAppend (list "git" "-C" root) args) (none) 30000)
    ((err e) (err e))
    ((ok c) (if (= c.exitCode 0)
              (ok (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (map stringTrim (stringLines c.stdout))))
              (err (stringTrim c.stderr)))))

fn sourceFile? rel: String -> Bool
  (or (stringEndsWith? rel ".asl") (stringEndsWith? rel ".asn"))

fn ! changedSources! root: String -> (Result (List String) String)
  (match (gitLines! root (list "diff" "--name-only" "--relative" "HEAD"))
    ((err e) (err e))
    ((ok tracked)
      (match (gitLines! root (list "ls-files" "--others" "--exclude-standard"))
        ((err e) (err e))
        ((ok fresh)
          (ok (filter (fn [(r String)] -> Bool (and (sourceFile? r) (and (not (dyck/negativePath? r)) (fileExists? (str root "/" r))))) (listAppend tracked fresh)))))))

fn ! preflightFile! root: String rel: String -> (List String)
  (let [(full (str root "/" rel))]
    (match (dyck/checkFile! full)
      ((err e) (list (str rel ":0:0: ERR_IO " e)))
      ((ok found)
        (match found
          ((some u)
            (let [(lc (dyck/lineCol (resultOr (fileReadBytes full) (stringToBytes "")) (pairFirst u)))
                  (fields (ind/indentFields! rel full))]
              (listAppend (list (str rel ":" (stringFromInt64 (pairFirst lc)) ":" (stringFromInt64 (pairSecond lc)) ": ERR_PARSE " (pairSecond u)))
                          (if (stringEmpty? fields) (list) (list (str "(:indentFix :file \"" (dyck/esc rel) "\"" fields ")"))))))
          ((none)
            (if (stringEndsWith? rel ".asl")
              (match (fileReadString full)
                ((err e) (list (str rel ":0:0: ERR_IO " e)))
                ((ok text) (match (ast/parseForChecker text)
                  ((err pe) (list (str rel ":" (stringFromInt64 pe.line) ":" (stringFromInt64 pe.col) ": ERR_PARSE " pe.msg)))
                  ((ok _) (list)))))
              (list)))))))

fn ! parsePreflightWith! root: String loud: Bool -> (List String)
  (match (changedSources! root)
    ((err e) (do (if loud (eprintln (str "(:parsePreflight :status :skipped :why \"" (escaped e) "\")")) ()) (list)))
    ((ok files) (fold (fn [(acc (List String)) (r String)] -> (List String) (listAppend acc (preflightFile! root r))) (list) files)))

fn ! reportPreflight! rows: (List String) -> Bool
  (listAll? (fn [(l String)] -> Bool (do (eprintln l) true)) rows)

fn ! preflightExit rows: (List String) -> Int64
  (do (println (str "(:asl :status :failed :error ERR_PARSE_PREFLIGHT :rows " (stringFromInt64 (listLength rows)) " :message \"a changed source does not parse; nothing was built or run\")"))
      2)

; (:m :ref PARSE-PREFLIGHT :do "the gate asl test, run and check call first: no rows is 0, otherwise the rows go to stderr, one ERR_PARSE_PREFLIGHT receipt to stdout and the exit is 2")
fn ! preflightGate! root: String loud: Bool -> Int64
  (let [(rows (parsePreflightWith! root loud))]
    (if (listEmpty? rows) 0 (do (reportPreflight! rows) (preflightExit rows))))

fn ! realStart cache: String root: String -> String
  (nc/startBuild! (sys/Context :root root :scriptDir "" :argv0 "" :hostBin "") cache 2 "")

fn ! pinFallbackWith! root: String cache: String cmd: (List String) noBuild: Bool start: (fn [String] -> String) -> Int64
  (let [(dir (headDir cache root))
        (mark (failMark cache root))
        (deps (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines (resultOr (fileReadString (str dir "/deps")) ""))))
        (failed (and (fileExists? mark) (not (depSuspect? root (mtime mark) deps 0))))
        (_ (if (or failed noBuild) "" (start cache)))]
    (do (eprintln (str "(:cli :pinned " (pinKey dir) " :why \"sources mid-edit: " (if noBuild "unparsable, no build started" (if failed "rebuild failed" "building")) "\" :fresh false)")) 0))

fn ! refreshKeyed! root: String cache: String cmd: (List String) lookup: (fn [String String] -> (Pair String String)) build: (fn [String String] -> Int64) -> Int64
  (let [(bad (parsePreflightWith! root true))
        (_ (reportPreflight! bad))]
    (cond
      ((and (not (listEmpty? bad)) (not (or (nc/formsOnly? cmd) (nc/readOnly? cmd)))) (preflightExit bad))
      ((and (not (nc/kept? root (headDir cache root) (nc/headPath cache root) cmd))
            (and (nc/formsFallback? root (headDir cache root) cmd) (stringEmpty? (pairFirst (lookup root cache)))))
        (pinFallbackWith! root cache cmd (not (listEmpty? bad)) (fn [(c String)] -> String (realStart c root))))
      (else (refreshLocked! root cache cmd lookup build))))

fn ! refresh! root: String cache: String cmd: (List String) lookup: (fn [String String] -> (Pair String String)) build: (fn [String String] -> Int64) -> Int64
  (let [(head (nc/headPath cache root))
        (pinned (or (nc/pinned? root (headDir cache root) head cmd) (or (nc/relayPinned? root (headDir cache root) head cmd) (nc/testPinned? root (headDir cache root) head cmd))))
        (refused (if pinned 0 (guard! root)))]
    (if (!= refused 0) refused (refreshKeyed! root cache cmd lookup build)))
