(module asl-gates/auditGates
  :x [importsOutsideAsl? boundaryCheck! suiteGateChecks! vcsDirectCheck! vcsDirectCheckIn! cacheMode vcsErrCode allowAbsentCheck! coreSweepArgv Check AuditRun fmtCheck emit passCheck failCheck notComputedCheck skippedCheck perItem
      syntaxCheck! remoteCheck! ssotCheck! ssotCheckWith! procErrText emojiCheck! conflictMarkerCheck! coreCheck!
      manifestCheck! groundingCheck! grammarChecks! skillCheck! installerChecks! storageChecks!
      lineHasPlaceholder? staticGateChecks! recordCheck! recordRefused? writeRecord! fullGreenDir cmdGates! cmdGatesAt! spawnFullJob! snapshotFault cmdClosure! cmdSteps! cmdCheck! cmdBuild! cmdConsistency!
      agentSurfaceCheck! coverageCheck!
      esc isFile! isLink? readText! readBytes! git! gitOk! discoverRoot! itos basename dirname holdsLedger! ledgerStoreDir!]
  :i [(asl-gates/dyck :a dyck)
      (asl-gates/runnerMain :a rm)
      (asl-gates/runnerLedger :a rl)
      (asl-gates/suiteRunner :a sr)
      (asl-gates/auditForeign :a af)
      (asl-gates/vcsDirectAudit :a vda)
      (asl-proc/coreProcess :a p)
      (asl-proc/gitFixture :a gf)
      (asl-tools/agentSurfaceAudit :a asa)
      (asl-tools/coverageRatchet :a cov)
      (asl-gates/metaAudit :a ma)
      (asl-gates/strictRows :a srw)])

(schema Check
  (:f id String)
  (:f status String)
  (:f err String)
  (:f ev String)
  (:f n (Option Int64))
  (:f trust (Option String)))

(schema AuditRun
  (:f receipt String)
  (:f summary String)
  (:f exitCode Int64))

fn itos k: Int64 -> String
  (stringFromInt64 k)

fn cut s: String a: Int64 b: Int64 -> String
  (optionOr (stringSlice s a b) "")

fn escByte b: Int64 -> String
  (cond
    ((= b 92) "\\\\")
    ((= b 34) "\\\"")
    ((= b 13) "")
    ((= b 10) "\\n")
    ((and (>= b 32) (<= b 126)) (cut (printable) (- b 32) (- b 31)))
    (else "?"))

fn printable -> String
  " !\"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~"

fn escLoop bs: Bytes n: Int64 i: Int64 acc: (List String) -> String
  (if (>= i n)
    (stringJoin (listReverse acc) "")
    (let [(b (bytesGet bs i))]
      (cond
        ((and (>= b 128) (< b 192)) (escLoop bs n (+ i 1) acc))
        ((>= b 192) (escLoop bs n (+ i 1) (cons "?" acc)))
        (else (escLoop bs n (+ i 1) (cons (escByte b) acc))))))

fn esc text: String limit: Int64 -> String
  (let [(bs (stringToBytes text)) (s (escLoop bs (bytesLength bs) 0 (list)))]
    (if (> (stringLength s) limit) (cut s 0 limit) s))

fn fmtCheck c: Check -> String
  (let [(parts0 (list (str "(:check :id " c.id " :status " c.status)))
        (parts1 (match c.n ((some num) (listAppend parts0 (list (str ":n " (itos num))))) ((none) parts0)))
        (parts2 (match c.trust ((some t) (listAppend parts1 (list (str ":trust " t)))) ((none) parts1)))
        (parts3 (if (stringEmpty? c.err) parts2 (listAppend parts2 (list (str ":err " c.err)))))
        (parts4 (if (stringEmpty? c.ev) parts3 (listAppend parts3 (list (str ":ev \"" (esc c.ev 400) "\"")))))]
    (str (stringJoin parts4 " ") ")"))

fn passCheck id: String n: (Option Int64) trust: (Option String) -> Check
  (Check :id id :status ":passed" :err "" :ev "" :n n :trust trust)

fn failCheck id: String err: String ev: String n: (Option Int64) trust: (Option String) -> Check
  (Check :id id :status ":failed" :err err :ev ev :n n :trust trust)

fn notComputedCheck id: String ev: String -> Check
  (Check :id id :status ":notComputed" :err "ERR_NOT_COMPUTED" :ev ev :n (none) :trust (none))

fn skippedCheck id: String ev: String -> Check
  (Check :id id :status ":skipped" :err "" :ev ev :n (none) :trust (none))

fn failedOf checks: (List Check) -> (List Check)
  (filter (fn [(c Check)] -> Bool (and (!= c.status ":passed") (!= c.status ":skipped"))) checks)

fn emit sub: String checks: (List Check) head: String tail: String pending: Bool -> AuditRun
  (let [(failed (failedOf checks))
        (status (if (and pending (listEmpty? failed))
                  ":pending"
                  (if (or (not (listEmpty? failed)) (listEmpty? checks)) ":failed" ":passed")))
        (statusWord (cut status 1 (stringLength status)))
        (parts0 (cons (str "(:audit :sub " sub " :status " status) (if (stringEmpty? head) (list) (list head))))
        (parts1 (listAppend parts0 (map fmtCheck checks)))
        (parts2 (if (stringEmpty? tail) parts1 (listAppend parts1 (list tail))))
        (summary (str "audit " sub ": " statusWord ", " (itos (listLength checks)) " checks, " (itos (listLength failed)) " not passed"
                      (stringJoin (map (fn [(c Check)] -> String (str "; " c.id " " c.err)) (listTake failed 5)) "")))]
    (AuditRun :receipt (str (stringJoin parts2 " ") ")") :summary summary :exitCode (if (= status ":passed") 0 1)))

fn perItem cid: String bad: (List String) err: String n: (Option Int64) -> (List Check)
  (if (listEmpty? bad)
    (list (passCheck cid n (none)))
    (let [(cap 50)
          (taken (listTake bad cap))
          (firstItem (optionOr (listHead taken) ""))
          (restTaken (optionOr (listTail taken) (list)))
          (firstCheck (Check :id cid :status ":failed" :err err :ev firstItem :n n :trust (none)))
          (restChecks (map (fn [(b String)] -> Check (failCheck cid err b (none) (none))) restTaken))
          (baseChecks (cons firstCheck restChecks))]
      (if (> (listLength bad) cap)
        (listAppend baseChecks (list (failCheck cid err (str (itos (- (listLength bad) cap)) " more not listed") (none) (none))))
        baseChecks)))

fn isFile! path: String -> Bool
  (match (fileReadBytes path) ((ok _) true) ((err _) false))

fn ! isLink? path: String -> Bool
  (match (p/exec! (p/withTimeout (p/cmd "/bin/sh" (list "-c" "test -L \"$1\"" "sh" path)) 5000))
    ((err _) false)
    ((ok o) (= o.exitCode 0)))

fn readText! path: String -> (Option String)
  (match (fileReadString path) ((ok s) (some s)) ((err _) (none)))

fn readBytes! path: String -> (Option Bytes)
  (match (fileReadBytes path) ((ok b) (some b)) ((err _) (none)))

fn basename path: String -> String
  (let [(parts (stringSplit path "/"))]
    (optionOr (listLast parts) path))

fn dirname path: String -> String
  (let [(parts (stringSplit path "/"))]
    (if (<= (listLength parts) 1)
      "."
      (stringJoin (listTake parts (- (listLength parts) 1)) "/")))

; (:m :ref SSOT-ERR-LOUD :do "a child that did not run, named by what happened and never by a made-up exit code or an OS errno of another path: a timeout is (:timeout :afterS N), a missing binary, a refused permission or a failed spawn carry the program and the text the spawn gave")
fn procErrText e: p/ProcessError -> String
  (match e
    ((p/timeout ms) (str "(:timeout :afterS " (itos (/ ms 1000)) ")"))
    ((p/notFound b) (str "spawn error: command not found: " b))
    ((p/permissionDenied b) (str "spawn error: permission denied: " b))
    ((p/executionFailed code m) (str "spawn error: " m " (code " (itos code) ")")))

fn ! gitCmd! root: String args: (List String) -> p/ProcessCmd
  (p/withEnv (p/withTimeout (p/withCwd (p/cmd "git" (listAppend (list "-C" root) args)) root) 600000)
             "GIT_CEILING_DIRECTORIES" (gf/ceilingFor! root))

fn ! discoverRoot! cwd: String -> (Result String String)
  (match (p/exec! (p/withTimeout (p/withCwd (p/cmd "git" (list "rev-parse" "--show-toplevel")) cwd) 600000))
    ((err e) (err (str "git rev-parse --show-toplevel could not run: " (procErrText e))))
    ((ok o) (if (= o.exitCode 0) (ok (stringTrim o.stdout)) (err (str "git rev-parse --show-toplevel: " (stringTrim o.stderr))))))

fn git! root: String args: (List String) -> (Result String String)
  (match (p/exec! (gitCmd! root args))
    ((err e) (err (str "git " (stringJoin args " ") " could not run: " (procErrText e))))
    ((ok o) (if (= o.exitCode 0) (ok (stringTrim o.stdout)) (err (str "git " (stringJoin args " ") ": " (stringTrim o.stderr))))))

fn gitOk! root: String args: (List String) -> Bool
  (match (p/exec! (gitCmd! root args))
    ((ok o) (= o.exitCode 0))
    ((err _) false))

fn trackedRoot! root: String args: (List String) -> (List String)
  (let [(cmdArgs (listAppend (list "ls-files" "-z" "--") args))]
    (match (p/exec! (gitCmd! root cmdArgs))
      ((err _) (list))
      ((ok o) (filter (fn [(s String)] -> Bool (not (stringEmpty? s))) (stringSplit o.stdout "\x00")))))

fn linkRelative path: String -> String
  (if (stringStartsWith? path "./") (cut path 2 (stringLength path)) path)

fn symlinks! root: String -> (Option (List String))
  (match (p/exec! (p/withTimeout (p/withCwd (p/cmd "find" (list "." "-type" "l" "-print0")) root) 600000))
    ((err _) (none))
    ((ok o)
     (if (!= o.exitCode 0)
       (none)
       (some (map linkRelative
                  (filter (fn [(path String)] -> Bool (stringStartsWith? path "./"))
                          (stringSplit o.stdout "\x00")))))))

fn syntaxCheck! root: String cid: String -> (List Check)
  (let [(files (filter (fn [(p String)] -> Bool (not (dyck/invalidPath? p))) (trackedRoot! root (list "*.asl" "*.asn"))))
        (links (symlinks! root))
        (checked (fold (fn [(acc (Pair (List String) (List String))) (p String)] -> (Pair (List String) (List String))
                         (let [(full (str root "/" p))]
                           (if (match links ((some paths) (listContains? paths p)) ((none) (isLink? full)))
                             acc
                             (match (readBytes! full)
                               ((none) (pair (pairFirst acc) (cons (str p " is tracked but missing from the worktree") (pairSecond acc))))
                               ((some bs)
                                (match (dyck/check bs (not (stringEndsWith? p ".asl")))
                                  ((none) acc)
                                  ((some pairRes)
                                   (pair (cons (str p " byte " (itos (pairFirst pairRes)) " " (pairSecond pairRes)) (pairFirst acc)) (pairSecond acc)))))))))
                       (pair (list) (list))
                       files))
        (bad (listReverse (pairFirst checked)))
        (missing (listReverse (pairSecond checked)))
        (mainChecks (perItem cid bad "ERR_UNBALANCED" (some (listLength files))))]
    (if (listEmpty? missing)
      mainChecks
      (listAppend mainChecks (perItem cid missing "ERR_TRACKED_MISSING" (none)))))

fn remoteCheck! root: String -> Check
  (let [(remotes (match (git! root (list "remote"))
                   ((ok out) (filter (fn [(s String)] -> Bool (not (stringEmpty? s))) (stringSplit out "\n")))
                   ((err _) (list))))
        (url (match (git! root (list "remote" "get-url" "github"))
               ((ok out) (stringTrim out))
               ((err _) "")))
        (ok1 (or (listEmpty? remotes)
                 (and (= (listLength remotes) 1)
                      (and (= (optionOr (listGet remotes 0) "") "github")
                           (= url "git@github.com:xilnick/asex.git")))))]
    (if ok1
      (passCheck "workspaceIsolation" (none) (none))
      (failCheck "workspaceIsolation" "ERR_WORKSPACE_REMOTE" (str "git remote lists " (stringJoin remotes " ") ", urls " url ", expected no remote or one github at git@github.com:xilnick/asex.git") (none) (none))))

fn ssotTail out: String err: String -> String
  (let [(rest (filter (fn [(l String)] -> Bool (not (or (stringEmpty? (stringTrim l)) (stringStartsWith? (stringTrim l) "ok ")))) (stringSplit (str out err) "\n")))
        (t (stringJoin (map stringTrim rest) " | "))]
    (if (stringEmpty? t) "" (str " out: " (cut t 0 (min 600 (stringLength t))))))

fn ssotCheck! root: String -> Check
  (ssotCheckWith! root 600000 1800000)

; (:m :ref SSOT-ERR-LOUD :do "the rules check with its two budgets: the CLI build (bin/asl --fresh version, which waits behind the node-wide build locks) first under its own, then install.sh --check-rules under the rules budget, so the 600 s counts from after the build; a missing install.sh names the path, a build that does not finish or start says so")
fn ssotCheckWith! root: String ruleMs: Int64 buildMs: Int64 -> Check
  (let [(installPath (str root "/scripts/install.sh"))]
    (if (not (isFile! installPath))
      (failCheck "ssot" "ERR_SSOT_DRIFT" (str "scripts/install.sh is missing at " installPath) (none) (none))
      (match (ssotWarm! root buildMs)
        ((some why) (failCheck "ssot" "ERR_SSOT_DRIFT" (str "cli build before the rules check: " why) (none) (none)))
        ((none) (ssotAttempt! root installPath 3 ruleMs)))))

fn ssotWarm! root: String buildMs: Int64 -> (Option String)
  (let [(aslBin (str root "/bin/asl"))]
    (if (not (isFile! aslBin)) (none)
      (match (p/exec! (p/withTimeout (p/withCwd (p/cmd aslBin (list "--fresh" "version")) root) buildMs))
        ((err e) (some (procErrText e)))
        ((ok _) (none)))))

fn ssotAttempt! root: String installPath: String left: Int64 ruleMs: Int64 -> Check
  (match (p/exec! (p/withTimeout (p/withCwd (p/cmd installPath (list "--check-rules")) root) ruleMs))
    ((err e) (failCheck "ssot" "ERR_SSOT_DRIFT" (str "install.sh --check-rules did not finish: " (procErrText e)) (none) (none)))
    ((ok o)
     (let [(lines (stringSplit (str o.stdout o.stderr) "\n"))
           (drift (fold (fn [(acc (List String)) (l String)] -> (List String)
                          (if (stringContains? l "DRIFT")
                            (cons (stringTrim l) acc)
                            acc))
                        (list)
                        lines))]
       (cond
         ((and (= o.exitCode 0) (listEmpty? drift)) (passCheck "ssot" (none) (none)))
         ((> left 1) (ssotAttempt! root installPath (- left 1) ruleMs))
         (else (failCheck "ssot" "ERR_SSOT_DRIFT" (str "exit " (itos o.exitCode) "; " (stringJoin (listTake (listReverse drift) 6) "; ") (if (listEmpty? drift) (ssotTail o.stdout o.stderr) "")) (none) (none)))))))

fn hasEmoji? line: String -> Bool
  (let [(bs (stringToBytes line)) (n (bytesLength bs))]
    (emojiLoop bs n 0))

fn emojiLoop bs: Bytes n: Int64 i: Int64 -> Bool
  (if (>= i n)
    false
    (let [(b (bytesGet bs i))]
      (cond
        ((and (= b 239) (< (+ i 2) n))
         (if (and (= (bytesGet bs (+ i 1)) 184) (= (bytesGet bs (+ i 2)) 143))
           true
           (emojiLoop bs n (+ i 3))))
        ((and (= b 240) (< (+ i 3) n))
         (let [(b1 (bytesGet bs (+ i 1))) (b2 (bytesGet bs (+ i 2)))]
           (if (and (= b1 159) (and (>= b2 128) (<= b2 171)))
             true
             (emojiLoop bs n (+ i 4)))))
        ((>= b 240) (emojiLoop bs n (+ i 4)))
        ((>= b 224) (emojiLoop bs n (+ i 3)))
        ((>= b 192) (emojiLoop bs n (+ i 2)))
        (else (emojiLoop bs n (+ i 1))))))

fn fileHasEmoji! root: String p: String -> (Option String)
  (let [(full (str root "/" p))]
    (match (readText! full)
      ((none) (none))
      ((some text)
       (let [(lines (stringSplit text "\n"))]
         (findEmojiLine p lines 1)))))

fn findEmojiLine p: String lines: (List String) n: Int64 -> (Option String)
  (match (listHead lines)
    ((none) (none))
    ((some l)
     (if (hasEmoji? l)
       (some (str p " line " (itos n)))
       (findEmojiLine p (optionOr (listTail lines) (list)) (+ n 1)))))

; (:m :do "tracked asn and asl files outside .asl/mem/, which is workspace memory: its notes quote text and commands and are not code, so emoji there are not a violation; syntax still covers it")
fn emojiCheck! root: String -> (List Check)
  (let [(files (filter (fn [(p String)] -> Bool (not (stringStartsWith? p ".asl/mem/"))) (trackedRoot! root (list "*.asn" "*.asl"))))
        (bad (fold (fn [(acc (List String)) (p String)] -> (List String)
                     (match (fileHasEmoji! root p)
                       ((some b) (cons b acc))
                       ((none) acc)))
                   (list)
                   files))]
    (perItem "c2Emoji" (listReverse bad) "ERR_EMOJI" (some (listLength files))))

fn checkConflictLines p: String lines: (List String) n: Int64 state: Int64 start: Int64 fence: Bool isMd: Bool acc: (List String) -> (List String)
  (match (listHead lines)
    ((none)
     (if (!= state 0)
       (cons (str "unresolved merge conflict in " p " line " (itos start) " unterminated marker") acc)
       acc))
    ((some line)
     (let [(rest (optionOr (listTail lines) (list)))
           (trimmed (stringTrim line))
           (newFence (if (and isMd (stringStartsWith? trimmed "```")) (not fence) fence))]
       (if newFence
         (checkConflictLines p rest (+ n 1) state start newFence isMd acc)
         (cond
           ((and (= state 0) (stringStartsWith? line "<<<<<<< "))
            (checkConflictLines p rest (+ n 1) 1 n newFence isMd acc))
           ((and (= state 1) (= line "======="))
            (checkConflictLines p rest (+ n 1) 2 start newFence isMd acc))
           ((and (= state 2) (stringStartsWith? line ">>>>>>> "))
            (checkConflictLines p rest (+ n 1) 0 0 newFence isMd
                                (cons (str "unresolved merge conflict in " p " lines " (itos start) "-" (itos n)) acc)))
           ((or (stringStartsWith? line ">>>>>>> ") (and (= state 0) (= line "=======")))
            (checkConflictLines p rest (+ n 1) state start newFence isMd
                                (cons (str "unresolved merge conflict in " p " line " (itos n) " stray marker") acc)))
           (else
            (checkConflictLines p rest (+ n 1) state start newFence isMd acc)))))))

fn fileConflictMarkers! root: String p: String -> (List String)
  (let [(full (str root "/" p))]
    (match (readBytes! full)
      ((none) (list))
      ((some bs)
       (let [(n (bytesLength bs))
             (hasNull (nullInHead bs (min n 8192) 0))]
         (if hasNull
           (list)
           (match (readText! full)
             ((none) (list))
             ((some text)
              (let [(lines (stringSplit text "\n"))
                    (isMd (stringEndsWith? p ".md"))]
                (listReverse (checkConflictLines p lines 1 0 0 false isMd (list)))))))))))

fn nullInHead bs: Bytes n: Int64 i: Int64 -> Bool
  (if (>= i n)
    false
    (if (= (bytesGet bs i) 0) true (nullInHead bs n (+ i 1))))

fn conflictMarkerCheck! root: String -> (List Check)
  (let [(files (trackedRoot! root (list)))
        (bad (fold (fn [(acc (List String)) (p String)] -> (List String)
                     (listAppend acc (fileConflictMarkers! root p)))
                   (list)
                   files))]
    (perItem "conflictMarkers" bad "ERR_CONFLICT_MARKER" (some (listLength files))))

; (:m :ref TASK-LEDGER :do "every tracked .asl/mem ledger is read by the strict ASN reader per row: a file may fail only up to the count in .asl/mem/strictRowsKnown.asn, which may only shrink; this is syntax, not schema (legacy rows without :p or :state stay legal)")
fn strictRowCheck! root: String -> (List Check)
  (let [(files (trackedRoot! root (list ".asl/mem/*.asn")))
        (known (match (readText! (str root "/.asl/mem/strictRowsKnown.asn")) ((some t) t) ((none) "")))
        (bad (fold (fn [(acc (List String)) (p String)] -> (List String)
                     (match (readText! (str root "/" p))
                       ((some text) (listAppend acc (srw/strictFindings p text known)))
                       ((none) acc)))
                   (list)
                   files))]
    (perItem "strictRows" bad "ERR_STRICT_ROW" (some (listLength files))))

; (:m :ref RED-AT-GATE :do "a package source under asl/packages/PKG/src imports only modules that ship with asl/ (GenSEAM/asl is a git archive of asl/ alone, so an import rooted at tools/, tests/, harness/ or bench/ does not resolve there); pre-existing importers are frozen in boundaryAllowed and a row whose file no longer imports outside leaves the list")
fn boundaryAllowed -> (List String)
  (list)

fn importsOutsideAsl? text: String -> Bool
  (let [(header (optionOr (listHead (stringSplit text "\n\n")) text))]
    (listAny? (fn [(m String)] -> Bool (stringContains? header m)) (list "(tools/" "(tests/" "(harness/" "(bench/")))

fn boundaryCheck! root: String -> (List Check)
  (let [(files (trackedRoot! root (list "asl/packages/*/src/*.asl")))
        (outside (filter (fn [(p String)] -> Bool (importsOutsideAsl? (optionOr (readText! (str root "/" p)) ""))) files))
        (bad (filter (fn [(p String)] -> Bool (not (listContains? (boundaryAllowed) p))) outside))
        (stale (filter (fn [(p String)] -> Bool (and (listContains? files p) (not (listContains? outside p)))) (boundaryAllowed)))
        (found (listAppend (map (fn [(p String)] -> String (str "package source imports a module outside asl/: " p)) bad)
                           (map (fn [(p String)] -> String (str "boundaryAllowed row no longer imports outside asl/, remove it: " p)) stale)))]
    (perItem "packageBoundary" found "ERR_PACKAGE_BOUNDARY" (some (listLength files))))

; (:m :do "bin/asl-core is a committed Mach-O binary; a host of another format cannot run it, so the check is not computed there with that reason, and a Mach-O core on a Darwin host still runs and fails on a real inconsistency")
fn machOCore? bs: Bytes -> Bool
  (and (= (bytesGet bs 0) 207) (= (bytesGet bs 1) 250) (= (bytesGet bs 2) 237) (= (bytesGet bs 3) 254))

fn hostKernel! root: String -> String
  (match (p/exec! (p/withTimeout (p/withCwd (p/cmd "uname" (list "-s")) root) 10000))
    ((ok o) (stringTrim o.stdout))
    ((err _) "unknown"))

fn foreignCore! root: String corePath: String -> Bool
  (match (fileReadBytes corePath)
    ((ok bs) (and (machOCore? bs) (!= (hostKernel! root) "Darwin")))
    ((err _) false))

fn isMetaArgs? args: (List String) -> Bool
  (match (listHead args)
    ((none) false)
    ((some a)
      (if (= a "audit")
        (match (listHead (optionOr (listTail args) (list)))
          ((none) false)
          ((some b) (= b "meta")))
        false)))

fn ! metaLsFiles! root: String pathspec: (List String) -> (Result (List String) String)
  (match (git! root (listAppend (list "ls-files" "--") pathspec))
    ((err e) (err e))
    ((ok out) (ok (stringLines out))))

fn ! metaTreePaths! root: String -> (Result (List String) String)
  (match (metaLsFiles! root (list "asl/packages" "asl/tools" "tools"))
    ((err e) (err e))
    ((ok fs) (ok (filter (fn [(f String)] -> Bool (stringEndsWith? f ".asl")) fs))))

fn ! metaMemPaths! root: String -> (Result (List String) String)
  (metaLsFiles! root (list ".asl/mem"))

fn hasIgnoredLedger! base: String dir: String tracked: (List String) -> Bool
  (listAny? (fn [(p String)] -> Bool (not (listContains? tracked (stringReplace p (str base "/") "")))) (ma/storeLedgerFiles! dir))

; (:m :ref STORE-OWN-BEFORE-SHARED :do "a directory that exists and holds .asn files is a ledger store whether or not git tracks those files: in a linked worktree every store file is tracked, so requiring an untracked one made the resolver skip the worktree's own store and read the dev checkout, where a branch-only row never resolves and audit meta reported passed with n 0")
fn ! holdsLedger! dir: String -> Bool
  (not (listEmpty? (ma/storeLedgerFiles! dir)))

fn ! ledgerStoreDir! root: String tracked: (List String) -> (Option String)
  (let [(own (str root "/.asl/mem/work"))
        (main (match (git! root (list "rev-parse" "--path-format=absolute" "--git-common-dir"))
                ((err _) "")
                ((ok c) (let [(parts (stringSplit c "/"))] (stringJoin (listTake parts (- (listLength parts) 1)) "/")))))
        (shared (str main "/.asl/mem/work"))]
    (cond
      ((holdsLedger! own) (some own))
      ((and (not (stringEmpty? main)) (holdsLedger! shared)) (some shared))
      ((hasIgnoredLedger! root own tracked) (some own))
      ((and (not (stringEmpty? main)) (hasIgnoredLedger! main shared tracked)) (some shared))
      (else (none))))

; (:m :ref META-STORE-IN-ADMIT :do "--store DIR names the ledger store the ref check reads when the tree's own git common dir has none (an admit stage tree: the store lives in the dev clone, config devRepo.path); given and absent is a loud ERR_META_STORE, never a skipped ref check; without the flag the tree and common-dir lookup stays")
fn metaCheck! root: String paths: (List String) -> Check
  (match (listIndexOf paths "--store")
    ((none) (metaCheckIn! root paths ""))
    ((some i)
      (let [(given (optionOr (listGet paths (+ i 1)) ""))]
        (if (or (stringEmpty? given) (not (fileExists? given)))
          (failCheck "meta" "ERR_META_STORE" (str "--store ledger store absent: " (if (stringEmpty? given) "(no path)" given)) (none) (none))
          (metaCheckIn! root (listAppend (listTake paths i) (listDrop paths (+ i 2))) given)))))

fn metaCheckIn! root: String paths: (List String) given: String -> Check
  (match (fileReadString (str root "/asl/grammar/meta.asn"))
    ((err _) (if (fileExists? (str root "/asl/grammar/meta.asn"))
               (failCheck "meta" "ERR_META_SPEC" "cannot read asl/grammar/meta.asn" (none) (none))
               (skippedCheck "meta" (str "(:meta :skipped :reason \"no meta spec at " root "/asl/grammar/meta.asn\")"))))
    ((ok metaText)
      (match (ma/loadSpec metaText)
        ((err e) (failCheck "meta" "ERR_META_SPEC" (esc e 400) (none) (none)))
        ((ok spec) (metaCheckSpec! root paths spec given)))))

fn ! metaCheckSpec! root: String paths: (List String) spec: ma/MetaSpec given: String -> Check
  (let [(bpath (str root "/scripts/audit/metaBaseline.asn"))
        (vpath (str root "/scripts/audit/metaViolationBaseline.asn"))
        (rowsR (match (fileReadString bpath) ((ok t) (ma/parseBaseline t)) ((err _) (ok (list)))))
        (vrowsR (match (fileReadString vpath) ((ok t) (ma/parseViolationBaseline t)) ((err _) (ok (mapEmpty)))))
        (flags (list "--sync" "--seed"))
        (explicit (filter (fn [(a String)] -> Bool (not (listContains? flags a))) paths))
        (scoped (listEmpty? explicit))
        (memR (match (metaMemPaths! root) ((err e) (if scoped (err e) (ok (list)))) ((ok m) (ok m))))
        (treeR (if scoped (metaTreePaths! root) (ok (list))))]
    (match rowsR
      ((err e) (failCheck "meta" "ERR_META_BASELINE" (esc e 400) (none) (none)))
      ((ok rows)
        (match vrowsR
          ((err e) (failCheck "meta" "ERR_META_BASELINE" (esc e 400) (none) (none)))
          ((ok vrows)
            (match memR
              ((err e) (failCheck "meta" "ERR_META_GIT" (esc e 400) (none) (none)))
              ((ok mem)
                (match treeR
                  ((err e) (failCheck "meta" "ERR_META_GIT" (esc e 400) (none) (none)))
                  ((ok tree) (metaRun! root paths spec rows vrows mem tree scoped explicit vpath given))))))))))

fn ! metaRun! root: String paths: (List String) spec: ma/MetaSpec rows: (List (Pair String Int64)) vrows: (Map String Int64) mem: (List String) tree: (List String) scoped: Bool explicit: (List String) vpath: String given: String -> Check
  (let [(store (if (stringEmpty? given) (ledgerStoreDir! root mem) (some given)))
        (storeFiles (match store ((some d) (ma/storeLedgerFiles! d)) ((none) (list))))
        (ctx (ma/loadCtxStore! root spec (list) mem storeFiles))
        (raw (if scoped (ma/auditPathsAt! ctx rows root tree) (ma/auditPaths! ctx rows explicit)))
        (skipped (match store ((some _) false) ((none) true)))
        (scan (if skipped (ma/withoutKind raw "refUnresolved") raw))
        (note (if skipped (str "(:meta :refs :skipped :reason \"ledger store absent at " root "/.asl/mem/work\")") ""))
        (audit (if scoped (ma/applyViolationBaseline scan vrows) scan))
        (wanted (cond ((not scoped) "") (skipped "") ((listContains? paths "--seed") (ma/seedViolationBaseline scan)) ((listContains? paths "--sync") (ma/syncViolationBaseline scan vrows)) (else "")))
        (synced (if (stringEmpty? wanted) true (match (fileWrite vpath wanted) ((ok _) true) ((err _) false))))
        (n (listLength audit.violations))]
    (cond
      ((and skipped (listContains? paths "--seed")) (failCheck "meta" "ERR_META_SYNC" (str "refusing --seed: " note) (none) (none)))
      ((and skipped (listContains? paths "--sync")) (failCheck "meta" "ERR_META_SYNC" (str "refusing --sync: " note) (none) (none)))
      ((not synced) (failCheck "meta" "ERR_META_SYNC" (str "cannot write " vpath) (none) (none)))
      ((= n 0) (Check :id "meta" :status ":passed" :err "" :ev note :n (some 0) :trust (none)))
      (else (failCheck "meta" "ERR_META_VIOLATION" (esc (str note (ma/receipt audit)) 400) (some n) (none)))))

fn cmdMeta! root: String argv: (List String) -> AuditRun
  (let [(check (metaCheck! root argv))]
    (emit "meta" (list check) "" "" false))

fn coreCheck! root: String cid: String args: (List String) -> Check
  (if (isMetaArgs? args)
    (metaCheck! root (optionOr (listTail (optionOr (listTail args) (list))) (list)))
    (coreSpawnCheck! root cid args))

; (:m :ref workspaceIsolation :do "bin/asl-core is a Sep-2026 prebuilt whose C source no longer exists; its audit still encodes the superseded zero-remote invariant, so a run whose only FAILED line is 'Workspace root has git remotes attached' is skipped with that reason instead of failing, while any other core failure stays red")
fn coreStaleRemoteOnly? out: String -> Bool
  (let [(failed (filter (fn [(l String)] -> Bool (stringContains? l "FAILED:")) (stringSplit out "\n")))]
    (if (= (listLength failed) 1)
      (stringContains? (optionOr (listHead failed) "") "Workspace root has git remotes attached")
      false))

fn coreSpawnCheck! root: String cid: String args: (List String) -> Check
  (let [(corePath (str root "/bin/asl-core"))]
    (if (not (isFile! corePath))
      (notComputedCheck cid "bin/asl-core absent")
      (if (foreignCore! root corePath)
        (skippedCheck cid (str "bin/asl-core is a Mach-O binary this " (hostKernel! root) " host cannot run"))
      (match (p/exec! (p/withTimeout (p/withCwd (p/cmd corePath args) root) 600000))
        ((err e) (failCheck cid "ERR_CORE_FAILED" (str "bin/asl-core " (stringJoin args " ") " could not run: " (procErrText e)) (none) (some ":unverifiedCore")))
        ((ok o)
         (cond
           ((= o.exitCode 0) (passCheck cid (none) (some ":unverifiedCore")))
           ((coreStaleRemoteOnly? (str o.stdout o.stderr)) (skippedCheck cid "bin/asl-core predates the workspaceIsolation rule: its only failure is the superseded zero-remote invariant, owned now by the ASL remoteCheck"))
           (else (failCheck cid "ERR_CORE_FAILED" (str "bin/asl-core " (stringJoin args " ") " exit " (itos o.exitCode)) (none) (some ":unverifiedCore")))))))))

fn manifestCheck! root: String -> (List Check)
  (let [(files (filter (fn [(p String)] -> Bool (= (basename p) "manifest.asn")) (trackedRoot! root (list "*manifest.asn"))))
        (checked (fold (fn [(acc (Pair (List String) (List String))) (p String)] -> (Pair (List String) (List String))
                         (let [(full (str root "/" p))]
                           (match (readBytes! full)
                             ((none) (pair (pairFirst acc) (cons (str p " is tracked but missing from the worktree") (pairSecond acc))))
                             ((some bs)
                              (match (dyck/check bs true)
                                ((none) acc)
                                ((some pairRes)
                                 (pair (cons (str p " byte " (itos (pairFirst pairRes)) " " (pairSecond pairRes)) (pairFirst acc)) (pairSecond acc))))))))
                       (pair (list) (list))
                       files))
        (bad (listReverse (pairFirst checked)))
        (missing (listReverse (pairSecond checked)))
        (parseErrors (pairSecond (rm/packagesAt root)))
        (checks0 (perItem "gate1Manifests" bad "ERR_MANIFEST" (some (listLength files))))
        (checks1 (if (listEmpty? missing) checks0 (listAppend checks0 (perItem "gate1Manifests" missing "ERR_TRACKED_MISSING" (none)))))]
    (if (listEmpty? parseErrors)
      checks1
      (listAppend checks1 (perItem "gate1Dependencies" parseErrors "ERR_MANIFEST_PARSE" (none)))))

fn groundingCheck! root: String -> Check
  (let [(claimsPath (str root "/asl/bench/publishedClaims.asn"))
        (ssotPath (str root "/asl/packages/asl-gates/src/siteClaims.asl"))]
    (if (or (not (isFile! claimsPath)) (not (isFile! ssotPath)))
      (failCheck "gate3Grounding" "ERR_UNGROUNDED" "claims registry or siteClaims.asl missing" (none) (none))
      (let [(published (optionOr (readText! claimsPath) ""))
            (ssot (optionOr (readText! ssotPath) ""))
            (metrics (extractMatches published ":metric \"" "\""))
            (registry (extractRegistry ssot))]
        (if (listEmpty? registry)
          (failCheck "gate3Grounding" "ERR_UNGROUNDED" "standardClaims registry not parseable in siteClaims.asl" (none) (none))
          (let [(bad0 (map (fn [(x String)] -> String (str "ungrounded metric " x))
                           (filter (fn [(x String)] -> Bool (not (listContains? registry x))) metrics)))
                (bad1 (listAppend bad0 (map (fn [(x String)] -> String (str "registry metric missing " x))
                                            (filter (fn [(x String)] -> Bool (not (listContains? metrics x))) registry))))
                (bad2 (if (< (listLength registry) 12) (cons (str "standardClaims implausibly small (" (itos (listLength registry)) ")") bad1) bad1))
                (bad (if (listEmpty? metrics) (cons "no :metric claims in asl/bench/publishedClaims.asn" bad2) bad2))]
            (if (listEmpty? bad)
              (passCheck "gate3Grounding" (some (listLength metrics)) (none))
              (failCheck "gate3Grounding" "ERR_UNGROUNDED" (stringJoin (listTake bad 8) "; ") (some (listLength metrics)) (none))))))))

fn stringIndexOfFrom s: String needle: String from: Int64 -> (Option Int64)
  (let [(n (stringLength s))]
    (if (or (< from 0) (> from n))
      (none)
      (match (stringSlice s from n)
        ((none) (none))
        ((some sliced)
         (match (stringIndexOf sliced needle)
           ((none) (none))
           ((some idx) (some (+ from idx))))))))

fn extractMatches text: String prefix: String suffix: String -> (List String)
  (let [(k (stringLength prefix))]
    (findMatchesLoop text prefix suffix k 0 (list)))

fn findMatchesLoop text: String prefix: String suffix: String k: Int64 i: Int64 acc: (List String) -> (List String)
  (match (stringIndexOfFrom text prefix i)
    ((none) (listReverse acc))
    ((some start)
     (let [(vStart (+ start k))]
       (match (stringIndexOfFrom text suffix vStart)
         ((none) (listReverse acc))
         ((some end)
          (let [(val (cut text vStart end))]
            (findMatchesLoop text prefix suffix k (+ end 1) (cons val acc))))))))

fn extractRegistry text: String -> (List String)
  (let [(marker "fn standardClaims")]
    (match (stringIndexOf text marker)
      ((none) (list))
      ((some idx)
       (match (stringIndexOfFrom text "(list" idx)
         ((none) (list))
         ((some lStart)
          (match (stringIndexOfFrom text ")" lStart)
            ((none) (list))
            ((some lEnd)
             (let [(body (cut text (+ lStart 5) lEnd))]
               (extractMatches body "\"" "\"")))))))))

fn grammarChecks! root: String -> (List Check)
  (let [(path (str root "/asl/grammar/grammar.asn"))]
    (if (not (isFile! path))
      (list (failCheck "gate6GrammarCount" "ERR_GRAMMAR_COUNT" "asl/grammar/grammar.asn absent" (none) (none)))
      (let [(text (optionOr (readText! path) ""))
            (symCount (listLength (extractMatches text "(:sym " " ")))
            (over (findOverBudget text))]
        (list
          (if (= symCount 48)
            (passCheck "gate6GrammarCount" (some symCount) (none))
            (failCheck "gate6GrammarCount" "ERR_GRAMMAR_COUNT" (str "asl/grammar/grammar.asn declares " (itos symCount) " symbols, bin/asl-core requires 48") (some symCount) (none)))
          (if (listEmpty? over)
            (passCheck "gate6C4" (none) (none))
            (failCheck "gate6C4" "ERR_C4" (str "over-budget symbols without :rationale in asl/grammar/grammar.asn: " (stringJoin (listTake over 8) " ")) (none) (none)))))))

fn findOverBudget text: String -> (List String)
  (let [(symBlocks (extractMatches text "(:sym :name \"" ")"))]
    (fold (fn [(acc (List String)) (blk String)] -> (List String)
            (let [(nameEnd (optionOr (stringIndexOf blk "\"") 0))
                  (name (cut blk 0 nameEnd))
                  (tokIdx (stringIndexOf blk ":tokens "))]
              (match tokIdx
                ((none) acc)
                ((some ti)
                 (let [(rest (cut blk (+ ti 8) (stringLength blk)))
                       (sp (optionOr (stringIndexOf rest " ") (stringLength rest)))
                       (tokStr (cut rest 0 sp))
                       (tokVal (optionOr (stringToInt64 tokStr) 0))]
                   (if (and (> tokVal 2) (not (stringContains? blk ":rationale")))
                     (cons name acc)
                     acc))))))
          (list)
          symBlocks))

fn skillCheck! root: String -> (List Check)
  (let [(files (filter (fn [(p String)] -> Bool (= (basename p) "SKILL.md")) (trackedRoot! root (list "*SKILL.md"))))
        (bad (fold (fn [(acc (List String)) (p String)] -> (List String)
                     (let [(full (str root "/" p))]
                       (match (readText! full)
                         ((none) acc)
                         ((some text)
                          (if (validFrontmatter? text) acc (cons p acc))))))
                   (list)
                   files))]
    (perItem "gate7Skill" (map (fn [(b String)] -> String (str "missing YAML frontmatter with name and description " b)) (listReverse bad)) "ERR_SKILL" (some (listLength files))))

fn validFrontmatter? text: String -> Bool
  (let [(lines (stringSplit text "\n"))]
    (if (or (listEmpty? lines) (!= (stringTrim (optionOr (listHead lines) "")) "---"))
      false
      (findFrontmatterEnd (optionOr (listTail lines) (list)) false false)))

fn findFrontmatterEnd lines: (List String) hasName: Bool hasDesc: Bool -> Bool
  (match (listHead lines)
    ((none) false)
    ((some l)
     (let [(t (stringTrim l))]
       (if (= t "---")
         (and hasName hasDesc)
         (let [(nName (or hasName (stringStartsWith? t "name:")))
               (nDesc (or hasDesc (stringStartsWith? t "description:")))]
           (findFrontmatterEnd (optionOr (listTail lines) (list)) nName nDesc))))))

fn installerChecks! root: String -> (List Check)
  (let [(rulesPath (str root "/asl/grammar/rules.asn"))
        (srcPath (str root "/scripts/install.sh"))
        (rulesOk (and (isFile! rulesPath) (> (bytesLength (optionOr (readBytes! rulesPath) (bytesAlloc 0))) 0)))
        (c1 (if rulesOk (passCheck "gate7Rules" (none) (none)) (failCheck "gate7Rules" "ERR_RULES" "asl/grammar/rules.asn unreadable or empty" (none) (none))))
        (srcOk (isFile! srcPath))
        (c2 (if srcOk (passCheck "gate7Installer" (none) (none)) (failCheck "gate7Installer" "ERR_INSTALLER_DRIFT" "scripts/install.sh absent" (none) (none))))]
    (if (not srcOk)
      (list c1 c2)
      (let [(srcBytes (optionOr (readBytes! srcPath) (bytesAlloc 0)))
            (copies (list "asl/dist/install.sh" "asl/web/dist/install.sh" "asl/web/public/install.sh"))
            (drift (fold (fn [(acc (List String)) (p String)] -> (List String)
                           (let [(full (str root "/" p))]
                             (match (readBytes! full)
                               ((none) (cons p acc))
                               ((some cb) (if (= cb srcBytes) acc (cons p acc))))))
                         (list)
                         copies))
            (c3 (if (listEmpty? drift)
                  (passCheck "gate7InstallerIdentity" (some (listLength copies)) (none))
                  (failCheck "gate7InstallerIdentity" "ERR_INSTALLER_DRIFT" (str "differs from scripts/install.sh: " (stringJoin (listReverse drift) " ")) (some (listLength copies)) (none))))]
        (list c1 c2 c3))))

fn storageChecks! root: String -> (List Check)
  (let [(files (trackedRoot! root (list ".asl/mem/tasks/*.asn")))
        (bad (fold (fn [(acc (List String)) (p String)] -> (List String)
                     (let [(full (str root "/" p))]
                       (match (readText! full)
                         ((none) acc)
                         ((some text)
                          (listAppend acc (findPlaceholderLines p (stringSplit text "\n") 1))))))
                   (list)
                   files))]
    (perItem "receiptDigests" (map (fn [(b String)] -> String (str "placeholder :digest in " b)) bad) "ERR_PLACEHOLDER_DIGEST" (some (listLength files))))

fn findPlaceholderLines p: String lines: (List String) n: Int64 -> (List String)
  (match (listHead lines)
    ((none) (list))
    ((some l)
     (let [(rest (findPlaceholderLines p (optionOr (listTail lines) (list)) (+ n 1)))]
       (if (lineHasPlaceholder? l)
         (cons (str p " line " (itos n)) rest)
         rest))))

fn lineHasPlaceholder? l: String -> Bool
  (or (stringContains? l ":digest \"placeholder\"")
      (or (stringContains? l ":digest \"PLACEHOLDER\"")
          (or (stringContains? l ":digest \"TODO\"")
              (or (stringContains? l ":digest \"\"")
                  (hasZeroDigest? l)))))

fn hasZeroDigest? line: String -> Bool
  (zeroDigestFrom? line 0)

fn zeroDigestFrom? line: String from: Int64 -> Bool
  (match (stringIndexOfFrom line ":digest \"" from)
    ((none) false)
    ((some marker) (let [(start (+ marker 9))]
      (match (stringIndexOfFrom line "\"" start)
        ((none) false)
        ((some end) (let [(digest (cut line start end))
                          (bytes (stringToBytes digest))]
          (or (and (>= (stringLength digest) 16)
                   (allZeroBytes bytes (bytesLength bytes) 0))
              (zeroDigestFrom? line (+ end 1)))))))))

fn allZeroBytes bytes: Bytes n: Int64 i: Int64 -> Bool
  (if (>= i n) true
    (and (= (bytesGet bytes i) 48) (allZeroBytes bytes n (+ i 1))))

fn staticGateChecks! root: String -> (List Check)
  (let [(c1 (manifestCheck! root))
        (c2 (syntaxCheck! root "gate2Syntax"))
        (c3 (list (groundingCheck! root)))
        (fa (af/foreignAudit! root false ""))
        (c4 (match fa ((ok a) (map (fn [(fc af/Check)] -> Check (Check :id fc.id :status fc.status :err fc.err :ev fc.ev :n fc.n :trust (none))) a.checks)) ((err _) (list (failCheck "gate4Foreign" "ERR_FOREIGN" "foreign audit error" (none) (none))))))
        (c5 (list (remoteCheck! root)))
        (c6 (grammarChecks! root))
        (c7 (emojiCheck! root))
        (c8 (skillCheck! root))
        (c9 (installerChecks! root))
        (c10 (list (coreCheck! root "core67" (list "audit" "gates" "--only=6,7"))))]
    (listAppend c1 (listAppend c2 (listAppend c3 (listAppend c4 (listAppend c5 (listAppend c6 (listAppend c7 (listAppend c8 (listAppend c9 c10))))))))))

fn ! recordRefused? root: String scope: String -> Bool
  (let [(status (resultOr (git! root (list "status" "--porcelain")) ""))
        (tree (resultOr (git! root (list "write-tree")) ""))
        (head (resultOr (git! root (list "rev-parse" "HEAD^{tree}")) ""))]
    (or (!= scope ":full") (or (not (stringEmpty? status)) (or (stringEmpty? tree) (!= tree head)))))

fn recordCheck! root: String scope: String -> Check
  (if (recordRefused? root scope)
    (failCheck "fullGreenRecord" "ERR_RECORD_REFUSED" "record needs --full, a clean worktree and write-tree equal to HEAD^{tree}" (none) (none))
    (passCheck "fullGreenRecord" (none) (none)))

fn fullGreenDir -> String
  ".asl/mem/benchmarks/fullGreen/"

fn recordLine! root: String r: sr/SuiteResult -> (Result String String)
  (let [(path r.suite)]
    (match (fileReadBytes (str root "/" path))
      ((err e) (err (str "cannot read suite " path ": " e)))
      ((ok bs)
       (let [(nul "\u0000")
             (key (str path nul (bytesSha256 bs) nul (itos r.asserts) nul (itos r.refutes) nul r.cause))]
         (ok (str "  (:suite :path \"" path "\" :digest \"" (bytesSha256 (stringToBytes key)) "\")\n"))))))

fn recordBody! root: String results: (List sr/SuiteResult) -> (Result String String)
  (fold (fn [(acc (Result String String)) (r sr/SuiteResult)] -> (Result String String)
          (match acc
            ((err e) (err e))
            ((ok text) (resultMap (recordLine! root r) (fn [(l String)] -> String (str text l))))))
        (ok "")
        (listSortBy (fn [(r sr/SuiteResult)] -> String r.suite) results))

fn writeRecord! root: String results: (List sr/SuiteResult) -> (Result String String)
  (match (git! root (list "rev-parse" "HEAD"))
    ((err e) (err e))
    ((ok head)
     (match (git! root (list "rev-parse" "HEAD^{tree}"))
       ((err e) (err e))
       ((ok tree)
        (match (recordBody! root results)
          ((err e) (err e))
          ((ok lines)
           (let [(body (str lines ")\n"))
                 (rel (str (fullGreenDir) head ".asn"))
                 (first (str "(:fullGreen :v 1 :sha \"" head "\" :tree \"" tree "\" :origin :runner :suites " (itos (listLength results)) (let [(k (listLength (filter (fn [(r sr/SuiteResult)] -> Bool (= r.cause "SKIPPED")) results)))] (if (> k 0) (str " :skipped " (itos k)) ""))
                             " :receiptDigest \"" (bytesSha256 (stringToBytes body)) "\"\n"))]
             (match (dirCreate (str root "/" (fullGreenDir)))
               ((err e) (err (str "cannot create " (fullGreenDir) ": " e)))
               ((ok _)
                (match (fileWrite (str root "/" rel) (stringToBytes (str first body)))
                  ((err e) (err (str "cannot write " rel ": " e)))
                  ((ok _) (ok rel))))))))))))

fn tier name: String cs: (List Check) -> Check
  (let [(bad (filter (fn [(c Check)] -> Bool (!= c.status ":passed")) cs))
        (anyNotComputed (listAny? (fn [(c Check)] -> Bool (= c.status ":notComputed")) cs))
        (capName (str "tier" (stringUpper (cut name 0 1)) (cut name 1 (stringLength name))))]
    (if anyNotComputed
      (notComputedCheck capName (stringJoin (map (fn [(c Check)] -> String c.ev) cs) "; "))
      (if (listEmpty? bad)
        (passCheck capName (none) (none))
        (failCheck capName "ERR_TIER_FAILED" (esc (stringJoin (map (fn [(c Check)] -> String (str c.id " " c.err " " c.ev)) bad) "; ") 400) (none) (none)))))

fn jobsValue jobs: (List String) -> (Option String)
  (match (listLast jobs)
    ((none) (none))
    ((some j) (some (cut j 7 (stringLength j)))))

fn shellQuote s: String -> String
  (str "'" (stringReplace s "'" "'\\''") "'")

fn spawnFullJob! root: String argv: (List String) -> (Result String String)
  (let [(id (str "auditGates" (stringFromInt64 (nowNs))))
        (forwarded (filter (fn [(a String)] -> Bool (!= a "--sync")) argv))
        (jobCmd (str "cd " (shellQuote root) " && bin/asl audit gates --sync"
                     (if (listEmpty? forwarded) "" (str " " (stringJoin forwarded " ")))))
        (form (str "(:manage :action :spawn :id \"" id "\" :cmd \"" (esc jobCmd 5000) "\")"))
        (aslBin (str root "/bin/asl"))]
    (match (p/exec! (p/withTimeout (p/withCwd (p/cmd aslBin (list form)) root) 60000))
      ((err e) (err (str "manage spawn failed: " e)))
      ((ok o)
       (if (and (= o.exitCode 0) (stringContains? o.stdout ":status :ok"))
         (ok id)
         (let [(out (str o.stdout o.stderr)) (n (stringLength out))]
           (err (if (> n 300) (cut out (- n 300) n) out)))))))

fn suiteGateChecks! id: String results: (List sr/SuiteResult) ledger: (List rl/LedgerEntry) root: String -> (List Check)
  (let [(rec (rl/reconcile! results ledger root))
        (bad (map (fn [(c rl/ReconcileCheck)] -> Check
                    (failCheck id c.err (str c.suite ": " c.ev) (none) (none))) rec.checks))]
    (cond
      ((listEmpty? results) (list (failCheck id "ERR_NO_SUITES" "no suite discovered in scope" (none) (none))))
      ((listAll? (fn [(r sr/SuiteResult)] -> Bool (= r.cause "SKIPPED")) results) (list (failCheck id "ERR_ALL_SKIPPED" "every suite in scope skipped, nothing executed" (none) (none))))
      (else (if (listEmpty? bad) (list (passCheck id (some (listLength results)) (none))) bad))))

fn snapshotFault id: String f: sr/Fault -> Check
  (if (= f.kind "terminated")
    (failCheck "internal" "ERR_AUDIT_INTERNAL" f.msg (none) (none))
    (failCheck id "ERR_RUNNER" (str f.kind ": " f.msg) (none) (none)))

fn countAsserts results: (List sr/SuiteResult) -> Int64
  (fold (fn [(n Int64) (r sr/SuiteResult)] -> Int64 (+ n (sr/countedAsserts r))) 0 results)

fn countRefutes results: (List sr/SuiteResult) -> Int64
  (fold (fn [(n Int64) (r sr/SuiteResult)] -> Int64 (+ n (sr/countedRefutes r))) 0 results)

fn countDeclared results: (List sr/SuiteResult) -> Int64
  (fold (fn [(n Int64) (r sr/SuiteResult)] -> Int64 (+ n (sr/countedDeclared r))) 0 results)

fn countPassed results: (List sr/SuiteResult) -> Int64
  (fold (fn [(n Int64) (r sr/SuiteResult)] -> Int64 (if (= r.cause "OK") (+ n 1) n)) 0 results)

fn closureTests! root: String -> Check
  (let [(basePair (rm/chooseBaseAt! root))
        (baseOpt (pairFirst basePair))
        (problems (pairSecond basePair))]
    (match baseOpt
      ((none) (notComputedCheck "tierTests" "suite scope is :full; run audit gates --full"))
      ((some base)
       (if (not (listEmpty? problems))
         (notComputedCheck "tierTests" (str "suite scope is :full; run audit gates --full: " (stringJoin (listTake problems 4) "; ")))
         (let [(affected (rm/affectedAt! root base.sha))
               (scope (pairFirst affected))
               (info (pairSecond affected))
               (suites (pairFirst info))
               (why (pairSecond info))]
           (if (= scope ":full")
             (notComputedCheck "tierTests" (str "suite scope is :full; run audit gates --full: " why))
             (match (sr/snapRun root suites (sr/workerCount (none)) 0)
               ((err f) (tier "tests" (list (snapshotFault "tests" f))))
               ((ok snap)
                (match (rl/ledgerAt root (none))
                  ((err e) (tier "tests" (list (failCheck "tests" "ERR_LEDGER_READ" e (none) (none)))))
                  ((ok ledger) (tier "tests" (suiteGateChecks! "tests" snap.results ledger root))))))))))))

fn cmdSteps! root: String argv: (List String) -> AuditRun
  (emit "steps" (storageChecks! root) "" "" false)

fn cmdBuild! root: String argv: (List String) -> AuditRun
  (let [(aslBin (str root "/bin/asl"))]
    (if (not (isFile! aslBin))
      (emit "build" (list (failCheck "build" "ERR_BUILD_FAILED" (str "bin/asl is missing at " aslBin) (none) (none))) "" "" false)
      (match (p/exec! (p/withTimeout (p/withCwd (p/cmd aslBin (cons "build" argv)) root) 600000))
        ((err e) (emit "build" (list (failCheck "build" "ERR_BUILD_FAILED" (str "bin/asl build did not run: " (procErrText e)) (none) (none))) "" "" false))
        ((ok o)
         (let [(rc o.exitCode)
               (sOut o.stdout)
               (sErr o.stderr)
               (out (stringTrim (if (and (not (stringEmpty? sOut)) (not (stringEmpty? sErr)))
                                  (str sOut "\n" sErr)
                                  (str sOut sErr))))]
           (if (= rc 0)
             (emit "build" (list (passCheck "build" (none) (none))) "" "" false)
             (emit "build" (list (failCheck "build" "ERR_BUILD_FAILED" out (none) (none))) "" "" false)))))))

fn checkOneFile! root: String a: String -> (List Check)
  (let [(full (if (stringStartsWith? a "/") a (str root "/" a)))]
    (if (not (isFile! full))
      (list (failCheck "file" "ERR_NO_FILE" a (none) (none)))
      (let [(bs (optionOr (readBytes! full) (bytesAlloc 0)))
            (res (dyck/check bs (not (stringEndsWith? a ".asl"))))
            (cBal (match res
                    ((some pairRes) (failCheck "balance" "ERR_UNBALANCED" (str a " byte " (itos (pairFirst pairRes)) " " (pairSecond pairRes)) (none) (none)))
                    ((none) (passCheck "balance" (none) (none)))))
            (cCore (coreCheck! root "coreCheck" (list "check" full)))
            (cCoreFixed (Check :id cCore.id :status cCore.status :err cCore.err :ev (str a " " cCore.ev) :n cCore.n :trust cCore.trust))]
        (list cBal cCoreFixed))))

; (:m :ref VCS-AUDIT-WIRE :do "the explicit sweep argv of the core check: a bare check is an error once ASL-TEST-EMPTY-ARG lands, and asl-core accepts --all today")
fn coreSweepArgv -> (List String)
  (list "check" "--all")

fn cmdCheck! root: String argv: (List String) -> AuditRun
  (if (listEmpty? argv)
    (let [(checks (listAppend (syntaxCheck! root "syntax") (list (coreCheck! root "coreCheck" (coreSweepArgv)))))]
      (emit "check" checks "" "" false))
    (let [(checks (fold (fn [(acc (List Check)) (a String)] -> (List Check)
                          (listAppend acc (checkOneFile! root a)))
                        (list)
                        argv))]
      (emit "check" checks "" "" false)))

; (:m :ref VCS-AUDIT-WIRE :do "an allowlist missing from the tree is a skip only when it is also absent at HEAD and at the merge base with main; present at either means it was deleted, so the check fails closed with ERR_VCS_ALLOW_DELETED")
fn allowAbsentCheck! root: String -> Check
  (let [(rel ".asl/mem/vcsDirectAllow.asn")
        (at (fn [(rev String)] -> Bool
              (match (git! root (list "ls-tree" "--name-only" rev "--" rel))
                ((ok listed) (not (stringEmpty? listed)))
                ((err _) false))))
        (base (git! root (list "merge-base" "HEAD" "main")))]
    (cond
      ((err? base) (failCheck "vcsDirect" "ERR_VCS_NO_MAIN" "the allowlist is absent and there is no main branch to compare with (or this is not a git work tree), so a deletion cannot be ruled out" (none) (none)))
      ((or (at "HEAD") (at (resultOr base "HEAD")))
       (failCheck "vcsDirect" "ERR_VCS_ALLOW_DELETED" (str rel " is gone from the tree but exists at HEAD or the merge base with main") (none) (none)))
      (else (skippedCheck "vcsDirect" (str rel " absent")))))

; (:m :do "the error code of a vcsDirect audit failure: the ERR_VCS_ code the audit named, else ERR_VCS_DIRECT_AUDIT")
fn vcsErrCode e: String -> String
  (cond ((stringContains? e "ERR_VCS_NO_MAIN") "ERR_VCS_NO_MAIN") ((stringContains? e "ERR_VCS_CACHE_TRACKED") "ERR_VCS_CACHE_TRACKED") (else "ERR_VCS_DIRECT_AUDIT"))

; (:m :ref VCS-AUDIT-WIRE :do "vcsDirectAudit as one consistency check: a git commit, add, push, update-ref or checkout site outside the allowlist (.asl/mem/vcsDirectAllow.asn, compared with the merge base with main) fails it and the evidence names the sites; a tree without the allowlist skips it, an audit error fails it")
fn vcsDirectCheck! root: String noCache: Bool -> Check
  (vcsDirectCheckIn! root (if noCache "off" ""))

; (:m :do "mode is empty for the runner store, off for no cache, else a cache dir; audit consistency passes --no-cache or --cache-dir D")
fn vcsDirectCheckIn! root: String mode: String -> Check
  (let [(allow (str root "/.asl/mem/vcsDirectAllow.asn"))]
    (if (not (isFile! allow))
      (allowAbsentCheck! root)
      (match (vda/auditWith! root allow "" mode)
        ((err e) (failCheck "vcsDirect" (vcsErrCode e) e (none) (none)))
        ((ok receipt)
          (if (stringContains? receipt ":status :ok")
            (passCheck "vcsDirect" (none) (none))
            (failCheck "vcsDirect" "ERR_VCS_DIRECT" receipt (none) (none)))))))

fn cacheMode argv: (List String) -> String
  (if (listContains? argv "--no-cache") "off" (optionOr (listGet argv (+ 1 (optionOr (listIndexOf argv "--cache-dir") -2))) ""))

fn storeArgs argv: (List String) -> (List String)
  (match (listIndexOf argv "--store")
    ((none) (list))
    ((some i) (list "--store" (optionOr (listGet argv (+ i 1)) ""))))

fn cmdConsistency! root: String argv: (List String) -> AuditRun
  (let [(c1 (syntaxCheck! root "syntax"))
        (c2 (list (remoteCheck! root) (ssotCheck! root)))
        (c3 (emojiCheck! root))
        (c4 (listAppend (conflictMarkerCheck! root) (listAppend (boundaryCheck! root) (strictRowCheck! root))))
        (c5 (list (coreCheck! root "coreConsistency" (list "audit" "consistency"))))
        (c6 (list (agentSurfaceCheck! root) (coverageCheck! root) (vcsDirectCheckIn! root (cacheMode argv)) (metaCheck! root (storeArgs argv))))
        (checks (listAppend c1 (listAppend c2 (listAppend c3 (listAppend c4 (listAppend c5 c6))))))]
    (emit "consistency" checks "" "" false))

fn ! agentSurfaceCheck! root: String -> Check
  (let [(r (asa/auditAll! root))]
    (if r.ok
      (passCheck "gate8AgentSurface" (some r.totalRetired) (none))
      (failCheck "gate8AgentSurface" "ERR_AGENT_SURFACE" (str "retired forms " (itos r.totalRetired) " exceed the committed ratchet " (itos r.ratchet)) (none) (none))))

fn cmdClosure! root: String argv: (List String) -> AuditRun
  (let [(tSyntax (tier "syntax" (syntaxCheck! root "syntax")))
        (tTypes (notComputedCheck "tierTypes" "no type-check audit is computed"))
        (tBounds (tier "bounds" (optionOr (listTail (grammarChecks! root)) (list))))
        (tClaims (tier "claims" (list (groundingCheck! root))))
        (tRules (tier "rules" (list (ssotCheck! root) (remoteCheck! root))))
        (tTests (closureTests! root))
        (tStorage (tier "storage" (storageChecks! root)))
        (tWasm (notComputedCheck "tierWasm" "no checker exists for tier wasm"))
        (tStage2 (notComputedCheck "tierStage2" "no checker exists for tier stage2"))
        (tMesh (notComputedCheck "tierMesh" "no checker exists for tier mesh"))
        (tiers (list tSyntax tTypes tTests tBounds tClaims tWasm tStage2 tMesh tStorage tRules))]
    (emit "closure" tiers "" "" false))

fn validJobs? a: String -> Bool
  (let [(parts (stringSplit a "="))]
    (if (!= (listLength parts) 2)
      false
      (match (stringToInt64 (optionOr (listLast parts) ""))
        ((none) false)
        ((some n) (>= n 1)))))

fn unverifiedBaseProblem? p: String -> Bool
  (or (stringContains? p "re-hash")
      (or (stringContains? p "named for") (stringContains? p ":tree")))

fn cmdGatesAt! root: String argv: (List String) inRunner: Bool -> AuditRun
  (let [(full (listContains? argv "--full"))
        (record (listContains? argv "--record"))
        (sync (listContains? argv "--sync"))
        (static (listContains? argv "--static"))
        (jobs (filter (fn [(a String)] -> Bool (stringStartsWith? a "--jobs=")) argv))
        (knownFlags (list "--full" "--record" "--sync" "--static"))
        (unknown0 (filter (fn [(a String)] -> Bool (and (not (listContains? knownFlags a)) (not (stringStartsWith? a "--jobs=")))) argv))
        (hasConflict (and static (or full (or record sync))))
        (unknown (if hasConflict (cons "--static with --full, --record or --sync" unknown0) unknown0))
        (badJobs (listAny? (fn [(a String)] -> Bool (not (validJobs? a))) jobs))]
    (if (or (not (listEmpty? unknown)) badJobs)
      (let [(reason (str "unknown argument " (stringJoin (listAppend unknown jobs) " ")))]
        (emit "gates" (list (failCheck "usage" "ERR_USAGE" reason (none) (none))) "" "" false))
      (if (and inRunner (not static))
        (emit "gates" (list (failCheck "gate5Suites" "ERR_NESTED" "audit gates called from inside a runner snapshot; suites are not run" (none) (none))) "" "" false)
        (let [(staticChecks (staticGateChecks! root))]
        (if static
          (emit "gates" staticChecks ":scope :static :suitesRun :no" "" false)
          (let [(basePair (rm/chooseBaseAt! root))
                (baseOpt (pairFirst basePair))
                (problems (pairSecond basePair))
                (baseFailed (or (and (not full) (not (listEmpty? problems)))
                                (listAny? unverifiedBaseProblem? problems)))
                (checks (if baseFailed (listAppend staticChecks (list (failCheck "fullGreenBase" "ERR_BASE_UNVERIFIED" (stringJoin (listTake problems 6) "; ") (none) (none)))) staticChecks))
                (baseSha (match baseOpt ((some r) r.sha) ((none) "none")))
                (allSuites (resultOr (sr/discover root (list)) (list)))
                (baseLedger (if (none? baseOpt) (list) (resultOr (rl/ledgerAt root (some baseSha)) (list))))
                (ledger (resultOr (rl/ledgerAt root (none)) (list)))
                (deltaForm (rl/delta baseLedger ledger))
                (excluded (resultOr (sr/getExcludedForm root) ""))
                (staticRed (listAny? (fn [(c Check)] -> Bool (!= c.status ":passed")) checks))
                (scopeInfo (if (or full (none? baseOpt) (not (listEmpty? problems)))
                             (pair ":full" (pair allSuites (if full "--full" (if (none? baseOpt) "no verified fullGreen base" "base unverified"))))
                             (rm/affectedAt! root baseSha)))
                (scope (pairFirst scopeInfo))
                (scopeData (pairSecond scopeInfo))
                (suites (pairFirst scopeData))
                (reason (pairSecond scopeData))
                (frozen (if (= scope ":full")
                          (resultOr (sr/frozenCount root (list)) 0)
                          (match (rm/affectedPrefixesAt! root baseSha)
                            ((err _) 0)
                            ((ok pr) (resultOr (sr/frozenCount root (pairFirst pr)) 0)))))
                (head (str ":scope " scope " :base \"" baseSha "\" :scopeReason \"" (esc reason 400) "\" :frozen " (itos frozen)))
                (skipRed (and staticRed (= scope ":full") (not sync)))]
            (cond
              (skipRed
               (emit "gates" checks (str head " :suites " (itos (listLength suites)) " :suitesRun :no") (str deltaForm " " excluded) false))
              ((and (= scope ":full") (not full) (not sync))
               (emit "gates" checks (str head " :suites " (itos (listLength suites)) " :suitesRun :no :needs \"--full\"") (str deltaForm " " excluded) true))
              ((and (= scope ":full") full (not sync))
               (match (spawnFullJob! root argv)
                 ((err e)
                  (emit "gates" (listAppend checks (list (failCheck "gate5Job" "ERR_JOB_SPAWN" e (none) (none)))) head (str deltaForm " " excluded) false))
                 ((ok job)
                  (emit "gates" checks (str head " :job \"" job "\" :suites " (itos (listLength suites))) (str deltaForm " " excluded) true))))
              (else
               (match (sr/snapRun root suites (sr/workerCount (jobsValue jobs)) 0)
                 ((err f)
                  (if (= f.kind "busy")
                    (emit "gates" (list (failCheck "runnerLock" "ERR_BUSY" f.msg (none) (none))) "" "" false)
                    (emit "gates" (listAppend checks (list (snapshotFault "gate5Suites" f))) head (str deltaForm " " excluded) false)))
                 ((ok snap)
                  (match (rl/ledgerAt root (none))
                    ((err e)
                     (emit "gates" (listAppend checks (list (failCheck "knownRed" "ERR_LEDGER_READ" e (none) (none)))) head (str deltaForm " " excluded) false))
                    ((ok liveLedger)
                     (let [(results snap.results)
                           (reconciled (rl/reconcile! results liveLedger root))
                           (runChecks (suiteGateChecks! "gate5Suites" results liveLedger root))
                           (refused (and record (recordRefused? root scope)))
                           (recordChecks (if refused (list (recordCheck! root scope)) (list)))
                           (allChecks (listAppend checks (listAppend runChecks recordChecks)))
                           (allPassed (listAll? (fn [(c Check)] -> Bool (= c.status ":passed")) allChecks))
                           (written (if (and record (not refused) allPassed) (writeRecord! root results) (ok "")))
                           (finalChecks (match written
                                          ((err e) (listAppend allChecks (list (failCheck "fullGreenRecord" "ERR_RECORD_WRITE" (esc e 400) (none) (none)))))
                                          ((ok _) allChecks)))
                           (recordedForm (match written
                                           ((ok rel) (if (stringEmpty? rel) "" (str " :recorded \"" rel "\"")))
                                           ((err _) "")))
                           (runHead (str head " :suites " (itos (listLength results))
                                          " :skippedSuites " (itos (listLength (filter (fn [(r sr/SuiteResult)] -> Bool (= r.cause "SKIPPED")) results)))
                                          " :notEvaluated " (itos reconciled.notEvaluated)
                                          " :knownRedHeld " (itos reconciled.held)
                                          " :executedAsserts " (itos (countAsserts results))
                                          " :executedRefutes " (itos (countRefutes results))
                                          " :wallMs " (itos snap.wallMs) recordedForm))]
               (emit "gates" finalChecks runHead (str deltaForm " " excluded) false))))))))))))))

fn cmdGates! root: String argv: (List String) -> AuditRun
  (cmdGatesAt! root argv (not (stringEmpty? (optionOr (envGet "ASL_IN_RUNNER") ""))))

fn ! coverageCheck! root: String -> Check
  (let [(v (cov/verdict! root (str root "/tools/coverageBaseline.asn")))]
    (if (listEmpty? v.violations)
      (Check :id "gate9CoverageRatchet" :status ":passed" :err "" :ev (stringJoin v.deltas " ") :n (some v.covered) :trust (none))
      (failCheck "gate9CoverageRatchet" "ERR_COVERAGE_RATCHET" (stringJoin (listAppend v.violations v.deltas) "; ") (none) (none))))
