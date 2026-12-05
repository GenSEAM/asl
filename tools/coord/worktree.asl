(module asl-tools/coord/worktree
  :x [terminalGc! cwdHeld? Cfg Wt Entry Act safeUnit? wtPath parseWorktrees listWt! addWt! saveAheadBranch! saveDiscardedBranch! newestLost! aheadOf! rescueBranch! isWorktreeOf! secretUntracked! outsideUntracked! wipCommitOwned! wipCommitAt! wipCommit! pinFile removeWt! protectedUnit? ageSec! gcWt! auditWt! main linkHit! pathBlock!]
  :i [(asl-tools/fleet/run :a fr) (asl-tools/coord/egress :a eg) (asl-tools/vcs/git :a gv)])

(schema Cfg
  (:f repo String)
  (:f base String)
  (:f prefix String)
  (:f archive String)
  (:f mainRef String)
  (:f home String :default ""))

(schema Entry
  (:f path String)
  (:f head String)
  (:f branch String)
  (:f detached Bool))

(schema Wt
  (:f unit String)
  (:f path String)
  (:f head String)
  (:f branch String)
  (:f detached Bool)
  (:f dirty Int64)
  (:f ignored Int64)
  (:f merged Bool)
  (:f lease String))

; (:m :ref FK-WORKTREE :do "node-local worktree lifecycle: every git call is an argv under the fleet run bound, units live only at base/prefixUNIT, so worktrees of other projects are never listed or touched; config comes from Cfg, never from env")
fn ! git! dir: String args: (List String) -> fr/Done
  (fr/runOneLimited (fr/job (cons "git" (listAppend (list "-C" dir "-c" "core.fsmonitor=") args)) dir (fr/childEnv (list))) (fr/limits 120 16))

fn ! run! argv: (List String) -> fr/Done
  (fr/runOneLimited (fr/job argv "." (fr/childEnv (list))) (fr/limits 120 16))

fn unitChar? c: String -> Bool
  (stringContains? "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-" c)

fn safeUnit? unit: String -> Bool
  (and (not (stringEmpty? unit))
    (and (not (stringStartsWith? unit "."))
      (and (not (stringStartsWith? unit "-"))
        (and (not (stringContains? unit ".."))
          (and (not (stringEndsWith? unit ".lock"))
            (listAll? (fn [(c String)] -> Bool (unitChar? c)) (stringChars unit)))))))

fn wtPath cfg: Cfg unit: String -> String
  (str cfg.base "/" cfg.prefix unit)

fn baseName p: String -> String
  (optionOr (listLast (stringSplit p "/")) "")

fn flushEntry acc: (List Entry) cur: (Option Entry) -> (List Entry)
  (match cur ((none) acc) ((some e) (listAppend acc (list e))))

fn entryStep st: (Pair (List Entry) (Option Entry)) line: String -> (Pair (List Entry) (Option Entry))
  (let [(acc (pairFirst st))
        (cur (pairSecond st))]
    (cond
      ((stringStartsWith? line "worktree ")
        (pair (flushEntry acc cur) (some (Entry :path (optionOr (stringSlice line 9 (stringLength line)) "") :head "" :branch "" :detached false))))
      ((stringStartsWith? line "HEAD ")
        (pair acc (match cur ((some e) (some (Entry :path e.path :head (optionOr (stringSlice line 5 (stringLength line)) "") :branch e.branch :detached e.detached))) ((none) (none)))))
      ((stringStartsWith? line "branch ")
        (pair acc (match cur ((some e) (some (Entry :path e.path :head e.head :branch (stringReplace (optionOr (stringSlice line 7 (stringLength line)) "") "refs/heads/" "") :detached e.detached))) ((none) (none)))))
      ((= line "detached")
        (pair acc (match cur ((some e) (some (Entry :path e.path :head e.head :branch "" :detached true))) ((none) (none)))))
      (else st)))

fn parseWorktrees text: String -> (List Entry)
  (let [(st (fold entryStep (pair (list) (none)) (stringLines text)))]
    (flushEntry (pairFirst st) (pairSecond st)))

fn ! realPath! p: String -> String
  (resultOr (realPath p) "")

fn countLines text: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (not (stringEmpty? (stringTrim l)))) (stringLines text)))

fn ! mergedInto! cfg: Cfg head: String -> Bool
  (= (git! cfg.repo (list "merge-base" "--is-ancestor" head cfg.mainRef)).exit 0)

fn ! statusCounts! path: String -> (Pair Int64 Int64)
  (let [(s (git! path (list "status" "--porcelain" "--ignored")))
        (rows (filter (fn [(l String)] -> Bool (not (stringEmpty? (stringTrim l)))) (stringLines s.out)))
        (ign (filter (fn [(l String)] -> Bool (stringStartsWith? l "!! ")) rows))]
    (pair (- (listLength rows) (listLength ign)) (listLength ign)))

fn unitOfEntry cfg: Cfg realBase: String e: Entry -> (Option String)
  (let [(parent (stringReplace e.path (str "/" (baseName e.path)) ""))
        (name (baseName e.path))]
    (if (and (= parent realBase) (stringStartsWith? name cfg.prefix))
      (let [(u (optionOr (stringSlice name (stringLength cfg.prefix) (stringLength name)) ""))]
        (if (safeUnit? u) (some u) (none)))
      (none)))

; (:m :ref FK-WORKTREE :do "list shows only worktrees directly under base named prefixUNIT; dirty counts non-ignored paths, ignored build output is counted apart; merged means the head is an ancestor of mainRef; lease stays unknown until the coord store is on the base")
fn ! listWt! cfg: Cfg -> (Result (List Wt) String)
  (let [(rb (realPath! cfg.base))
        (g (git! cfg.repo (list "worktree" "list" "--porcelain")))]
    (cond
      ((!= g.exit 0) (err (str "git worktree list failed: " (stringTrim g.out))))
      ((stringEmpty? rb) (ok (list)))
      (else
        (ok (fold (fn [(acc (List Wt)) (e Entry)] -> (List Wt)
                    (match (unitOfEntry cfg rb e)
                      ((none) acc)
                      ((some u)
                        (let [(c (statusCounts! e.path))]
                          (listAppend acc (list (Wt :unit u :path e.path :head e.head :branch e.branch :detached e.detached
                                                    :dirty (pairFirst c) :ignored (pairSecond c)
                                                    :merged (mergedInto! cfg e.head) :lease "unknown")))))))
                  (list) (parseWorktrees g.out))))))

fn ! findWt! cfg: Cfg unit: String -> (Result Wt String)
  (cond
    ((not (safeUnit? unit)) (err (str "unsafe unit name " unit)))
    (else
      (match (listWt! cfg)
        ((err e) (err e))
        ((ok ws) (match (listHead (filter (fn [(w Wt)] -> Bool (= w.unit unit)) ws))
                   ((some w) (ok w))
                   ((none) (err (str "no worktree for unit " unit))))))))

; (:m :ref BRANCH-RESET-GUARD :do "true when head has a commit that neither refs/heads/dev, refs/heads/main nor any of extras holds; an unreadable answer counts as ahead, so the guard saves rather than loses")
fn ! aheadOf! repo: String head: String extras: (List String) -> Bool
  (let [(refs (filter (fn [(r String)] -> Bool (= (git! repo (list "rev-parse" "-q" "--verify" (str r "^{commit}"))).exit 0))
                      (listAppend (list "refs/heads/dev" "refs/heads/main") extras)))
        (g (git! repo (listAppend (list "rev-list" "-n" "1" head) (map (fn [(r String)] -> String (str "^" r)) refs))))]
    (or (!= g.exit 0) (not (stringEmpty? (stringTrim g.out)))))

; (:m :ref BRANCH-RESET-GUARD :do "the newest saved head of a unit: refs/lost/UNIT/<utc stamp> sorts by name, empty when none")
fn ! newestLost! repo: String unit: String -> String
  (let [(g (git! repo (list "for-each-ref" "--sort=-refname" "--count=1" "--format=%(objectname)" (str "refs/lost/" unit "/"))))]
    (if (= g.exit 0) (stringTrim g.out) ""))

fn ! lostStamp! secs: Bool -> String
  (stringTrim (run! (list "date" "-u" (if secs "+%Y%m%d%H%M%S" "+%Y%m%d%H%M"))).out)

fn ! lostRefFor! repo: String unit: String head: String ns: String -> String
  (let [(plain (str "refs/lost/" ns unit "/" (lostStamp! false)))
        (have (git! repo (list "rev-parse" "-q" "--verify" plain)))]
    (if (or (!= have.exit 0) (= (stringTrim have.out) head)) plain (str "refs/lost/" ns unit "/" (lostStamp! true))))

; (:m :ref BRANCH-RESET-GUARD :do "the one guard every path that moves or deletes a sh/ branch calls first: when the branch has commits not reachable from dev or main, its head is saved to refs/lost/UNIT/<UTC yyyymmddHHMM> and one row (:branchSaved :unit :head :ref :by) goes to branchSaved.asn in the repo's common git dir; ok is the saved ref, or empty when there was nothing to save; an err means the head is not safe and the caller must not move or delete the branch")
fn ! saveAheadIn! repo: String branch: String by: String ns: String -> (Result String String)
  (if (not (stringStartsWith? branch "sh/")) (ok "")
    (let [(h (git! repo (list "rev-parse" "-q" "--verify" (str "refs/heads/" branch "^{commit}"))))
          (head (stringTrim h.out))
          (unit (optionOr (stringSlice branch 3 (stringLength branch)) branch))]
      (cond
        ((!= h.exit 0) (ok ""))
        ((not (aheadOf! repo head (list))) (ok ""))
        ((not (safeUnit? unit)) (err (str "branch guard: unsafe unit name in " branch)))
        (else
          (let [(ref (lostRefFor! repo unit head ns))
                (pre (git! repo (list "rev-parse" "-q" "--verify" ref)))
                (pinned (if (= (stringTrim pre.out) head) true (gv/pinRef! repo ref head)))
                (cd (git! repo (list "rev-parse" "--path-format=absolute" "--git-common-dir")))]
            (cond
              ((not pinned) (err (str "branch guard: saving " branch " to " ref " failed")))
              ((!= cd.exit 0) (err (str "branch guard: no git dir for " repo)))
              ((= (stringTrim pre.out) head) (ok ref))
              (else
                (match (fileAppend (str (stringTrim cd.out) "/branchSaved.asn")
                                   (stringToBytes (str "(:branchSaved :unit \"" unit "\" :head \"" head "\" :ref \"" ref "\" :by \"" by "\")\n")))
                  ((ok _) (ok ref))
                  ((err e) (err (str "branch guard: journal row not written: " e)))))))))))

; (:m :ref BRANCH-RESET-GUARD :do "saveAheadBranch! for a move or delete a claim may undo: the head lands under refs/lost/UNIT/<stamp>, which addWt! re-attaches")
fn ! saveAheadBranch! repo: String branch: String by: String -> (Result String String)
  (saveAheadIn! repo branch by "")

; (:m :ref BRANCH-RESET-GUARD :do "saveDiscardedBranch! for a deliberate discard (a trial forgetting an attempt): the head is still pinned and journalled, under refs/lost/discarded/UNIT/<stamp>, which the claim restore never reads")
fn ! saveDiscardedBranch! repo: String branch: String by: String -> (Result String String)
  (saveAheadIn! repo branch by "discarded/")

; (:m :ref BRANCH-RESET-GUARD :do "add makes branch sh/UNIT at rev (default mainRef) in base/prefixUNIT; an existing path or branch is refused; when sh/UNIT is missing and the newest refs/lost/UNIT head is still ahead of rev, dev and main, the branch is re-attached at that head instead of at rev")
fn ! addWt! cfg: Cfg unit: String rev: String -> (Result String String)
  (let [(path (wtPath cfg unit))
        (r (if (stringEmpty? rev) cfg.mainRef rev))]
    (cond
      ((not (safeUnit? unit)) (err (str "unsafe unit name " unit)))
      ((fileExists? path) (err (str "the worktree path exists: " path)))
      (else
        (let [(m (dirCreate cfg.base))
              (has (git! cfg.repo (list "rev-parse" "-q" "--verify" (str "refs/heads/sh/" unit))))
              (lost (if (= has.exit 0) "" (newestLost! cfg.repo unit)))
              (start (if (and (not (stringEmpty? lost)) (aheadOf! cfg.repo lost (list r))) lost r))
              (a (git! cfg.repo (list "worktree" "add" "-b" (str "sh/" unit) path start)))]
          (if (and (ok? m) (= a.exit 0)) (ok path) (err (str "worktree add failed: " (stringTrim a.out))))))))

; (:m :ref FK-WORKTREE :do "a detached head gets branch rescue/UNIT-short so its commits stay reachable; an existing rescue branch is reused only when it already points at the head")
fn ! rescueBranch! cfg: Cfg w: Wt -> (Result String String)
  (let [(name (str "rescue/" w.unit "-" (optionOr (stringSlice w.head 0 8) w.head)))
        (have (git! cfg.repo (list "rev-parse" "-q" "--verify" (str "refs/heads/" name))))]
    (cond
      ((= have.exit 0) (if (= (stringTrim have.out) w.head) (ok name) (err (str "rescue branch " name " exists at another commit"))))
      (else
        (let [(b (git! cfg.repo (list "branch" name w.head)))]
          (if (= b.exit 0) (ok name) (err (str "rescue branch failed: " (stringTrim b.out))))))))

; (:m :ref COORD-WIP-RESCUE :do "a path is a linked worktree of the repo when its real path is one of the repo's git worktree list entries and is not the repo's own checkout, which is never a wip or grade target")
fn ! isWorktreeOf! cfg: Cfg path: String -> Bool
  (let [(rp (realPath! path))
        (g (git! cfg.repo (list "worktree" "list" "--porcelain")))]
    (and (not (stringEmpty? rp))
         (and (!= rp (realPath! cfg.repo))
              (and (= g.exit 0) (listAny? (fn [(e Entry)] -> Bool (= (realPath! e.path) rp)) (parseWorktrees g.out))))))

; (:m :ref COORD-WIP-RESCUE :do "untracked files at path that the egress filter calls secret by path (.env, id_rsa, keys, memory); a wip commit leaves them where they are")
fn ! secretUntracked! path: String -> (List String)
  (let [(u (git! path (list "ls-files" "-o" "--exclude-standard")))]
    (filter (fn [(f String)] -> Bool (and (not (stringEmpty? f)) (eg/secretPath? f))) (map stringTrim (stringLines u.out))))

; (:m :ref WIP-OUTSIDE-OWNS :do "untracked, non-ignored files at path outside the unit's :owns (git pathspecs, globs included) and not already counted as secret; empty owns means every path is owned; a wip commit leaves them where they are")
fn ! outsideUntracked! path: String owns: (List String) -> (List String)
  (if (listEmpty? owns) (list)
    (let [(all (git! path (list "ls-files" "-o" "--exclude-standard")))
          (inside (git! path (listAppend (list "ls-files" "-o" "--exclude-standard" "--") owns)))
          (in (map stringTrim (stringLines inside.out)))]
      (if (or (!= all.exit 0) (!= inside.exit 0)) (list)
        (filter (fn [(f String)] -> Bool (and (not (stringEmpty? f)) (and (not (listContains? in f)) (and (!= f (pinFile)) (not (eg/secretPath? f)))))) (map stringTrim (stringLines all.out))))))

; (:m :ref COORD-WIP-RESCUE :do "a unit whose writer stopped without landing keeps its edits: a dirty worktree at path (non-ignored paths) is committed as one wip commit on its own branch, ASN message naming the unit and the stop reason, and a detached head is then given a rescue branch; untracked files the egress filter flags as secret by path and the grades ledger .asl/mem/grades.asn (only the conductor commits that) are left uncommitted; returns the new short sha, or empty when there was nothing to commit; a path that is not a worktree of the repo (or is its own checkout) is an error and nothing is touched; never discards, never touches ignored build output")
fn ! wipCommitAt! cfg: Cfg unit: String path: String reason: String -> (Result String String)
  (wipCommitOwned! cfg unit path reason (list))

; (:m :ref WIP-OUTSIDE-OWNS :do "wipCommitAt! with the unit's :owns: tracked changes are committed wherever they are, untracked files are committed only inside :owns and the others stay in the tree; empty owns commits every untracked file")
fn ! wipCommitOwned! cfg: Cfg unit: String path: String reason: String owns: (List String) -> (Result String String)
  (if (not (isWorktreeOf! cfg path)) (err (str "not a worktree of the repo: " path))
    (let [(counts (statusCounts! path))
          (br (git! path (list "symbolic-ref" "-q" "--short" "HEAD")))]
      (if (= (pairFirst counts) 0) (ok "")
        (let [(left (listAppend (secretUntracked! path) (outsideUntracked! path owns)))
              (a (git! path (list "add" "-A")))
              (_ (if (listEmpty? left) () (let [(_ (git! path (listAppend (list "reset" "-q" "--") left)))] ())))
              ; (:m :ref COND-TRAIN-PIN-WEAK :do "the gateway profile pin is this worktree's run state, not the unit's work: it stays out of the wip commit, added or changed (node2 2026-11-19: the pin of one merged branch is tracked in dev and the trains of other branches end at the merge on an add/add conflict in it)")
              (_ (git! path (list "reset" "-q" "--" ".asl/mem/grades.asn" (pinFile))))
              (nothing (= (git! path (list "diff" "--cached" "--quiet")).exit 0))
              (msg (str "(:c :a wip :do " (q (str "unit " unit " stopped: " reason)) " :g none :ev (" unit "))"))
              (c (if (!= a.exit 0) a
                   (git! path (list "-c" "user.name=conductor" "-c" "user.email=conductor@localhost" "-c" "commit.gpgsign=false" "commit" "-q" "--no-verify" "-m" msg))))
              (h (git! path (list "rev-parse" "HEAD")))
              (head (stringTrim h.out))]
          (cond
            (nothing (ok ""))
            ((!= c.exit 0) (err (str "wip commit failed: " (stringTrim c.out))))
            ((!= h.exit 0) (err "wip commit unreadable"))
            (else
              (let [(rb (if (!= br.exit 0)
                          (rescueBranch! cfg (Wt :unit unit :path path :head head :branch "" :detached true :dirty 0 :ignored 0 :merged false :lease ""))
                          (ok "")))]
                (match rb ((err e) (err e)) ((ok _) (ok (optionOr (stringSlice head 0 9) head)))))))))))

fn pinFile -> String
  ".asl/gatewayProfilePin.asn"

; (:m :ref COORD-WIP-RESCUE :do "wipCommit! is wipCommitAt! on the unit's own path base/prefixUNIT; an absent path commits nothing")
fn ! wipCommit! cfg: Cfg unit: String reason: String -> (Result String String)
  (if (fileExists? (wtPath cfg unit)) (wipCommitAt! cfg unit (wtPath cfg unit) reason) (ok ""))

fn ! archiveDirty! cfg: Cfg w: Wt -> Result String String
  (let [(out (str cfg.archive "/" w.unit "-" (stringFromInt64 (/ (nowNs) 1000000))))
        (mk (dirCreate cfg.archive))
        (df (git! w.path (list "diff" "HEAD" "--binary" (str "--output=" out ".diff"))))
        (un (git! w.path (list "ls-files" "-o" "--exclude-standard" "-z")))
        (names un.out)]
    (cond
      ((or (not (ok? mk)) (!= df.exit 0) (!= un.exit 0)) (err (str "archive failed: " (stringTrim df.out))))
      ((not (fileExists? (str out ".diff"))) (err "archive failed: diff not written"))
      ((stringEmpty? names) (ok out))
      (else
        (match (fileWrite (str out ".untracked.list") names)
          ((err e) (err (str "archive failed: " e)))
          ((ok _)
            (let [(t (run! (list "tar" "-cf" (str out ".untracked.tar") "-C" w.path "--null" "-T" (str out ".untracked.list"))))
                  (rm (run! (list "rm" "-f" (str out ".untracked.list"))))]
              (if (and (= t.exit 0) (fileExists? (str out ".untracked.tar"))) (ok out) (err (str "archive failed: tar exit " t.exit)))))))))

fn kept unit: String reason: String -> String
  (str "(:wtKept :unit " unit " :reason " reason ")")

fn underDir? root: String p: String -> Bool
  (and (not (stringEmpty? root)) (or (= p root) (stringStartsWith? p (str root "/"))))

; (:m :ref WT-SWEEP-LINK-GUARD :do "incident 2026-12-03: a sweep removed the worktree the system asl symlinked to while another session used it; the link entries are home/.asl/bin/asl, home/.local/bin/asl and every home/.asl/releases entry, resolved to real paths, and a tree holding any target is never removed")
fn ! linkEntries! home: String -> (List String)
  (listAppend (list (str home "/.asl/bin/asl") (str home "/.local/bin/asl"))
    (map (fn [(n String)] -> String (str home "/.asl/releases/" n)) (resultOr (dirList (str home "/.asl/releases")) (list))))

fn ! linkHit! home: String wtReal: String -> String
  (optionOr (listHead (filter (fn [(l String)] -> Bool (not (stringEmpty? l)))
    (map (fn [(e String)] -> String
           (let [(t (resultOr (realPath e) ""))]
             (if (underDir? wtReal t) (str "link " e " target " t) "")))
         (linkEntries! home)))) "")

; (:m :ref WT-SWEEP-LINK-GUARD :do "right before each removal: no home known or an unresolvable tree is a refusal, a link target inside the tree is a refusal, and a process holding the tree (lsof -t +D, own pid excluded) is a refusal; lsof absent or failing refuses too, never guesses")
fn ! pathBlock! home: String path: String -> String
  (let [(wtReal (realPath! path))]
    (cond
      ((stringEmpty? home) "noHome")
      ((stringEmpty? wtReal) "unresolvedPath")
      (else
        (let [(hit (linkHit! home wtReal))]
          (if (not (stringEmpty? hit)) (str "linkTarget " hit)
            (let [(r (run! (list "lsof" "-t" "+D" wtReal)))
                  (me (stringFromInt64 (procSelf)))
                  (pids (filter (fn [(l String)] -> Bool (and (not (stringEmpty? l)) (!= l me))) (map stringTrim (stringLines r.out))))]
              (cond
                ((not (listEmpty? pids)) (str "heldByProcess " (stringJoin pids ",")))
                ((or (= r.exit 0) (= r.exit 1)) "")
                (else (str "lsofFailed exit " r.exit)))))))))

fn ! removeBlock! cfg: Cfg w: Wt -> String
  (pathBlock! (if (stringEmpty? cfg.home) (optionOr (envGet "HOME") "") cfg.home) w.path)

fn ! dropWt! cfg: Cfg w: Wt force: Bool archived: String rescued: String -> Result String String
  (let [(block (removeBlock! cfg w))
        (r (if (stringEmpty? block) (git! cfg.repo (if force (list "worktree" "remove" "--force" w.path) (list "worktree" "remove" w.path))) (fr/Done :idx 0 :exit 99 :out (str "blocked " block) :ms 0 :verdict "blocked")))
        (_ (if (stringEmpty? block) () (eprintln (str "(:wtSkip :unit " w.unit " :path \"" w.path "\" :reason " block ")"))))]
    (if (= r.exit 0)
      (ok (str "(:wtRemoved :unit " w.unit " :dirty " w.dirty " :forced " (if force "true" "false")
               (if (stringEmpty? archived) "" (str " :archive \"" archived "\""))
               (if (stringEmpty? rescued) "" (str " :rescue " rescued)) ")"))
      (err (str "worktree remove failed: " (stringTrim r.out)))))

; (:m :ref FK-WORKTREE :do "remove order: a detached head is rescued to a branch first; a dirty tree is kept unless force, and with force its tracked diff and untracked files are archived and the archive checked before removal; a clean tree whose head is not merged into mainRef is kept unless force; the checkout the repo itself lives in is never a unit path")
fn ! removeWt! cfg: Cfg unit: String force: Bool -> (Result String String)
  (match (findWt! cfg unit)
    ((err e) (err e))
    ((ok w)
      (let [(rescue (if w.detached (rescueBranch! cfg w) (ok "")))]
        (match rescue
          ((err e) (err e))
          ((ok rb)
            (cond
              ((and (> w.dirty 0) (not force)) (ok (str (kept unit "dirty") " :dirty " w.dirty)))
              ((and (not w.merged) (not force)) (ok (kept unit "unmerged")))
              ((> w.dirty 0)
                (match (archiveDirty! cfg w)
                  ((err e) (err e))
                  ((ok a) (dropWt! cfg w force a rb))))
              (else (dropWt! cfg w force "" rb))))))))

(schema Act
  (:f w Wt)
  (:f age Int64)
  (:f verdict String))

fn q s: String -> String
  (str "\"" (stringReplace (stringReplace s "\\" "\\\\") "\"" "\\\"") "\"")

; (:m :ref WTGC :do "units that are never collected: the repo's main worktree, the train scratch, and names of other projects; the branch named like mainRef is protected too, so a VPS base/main checkout survives")
fn protectedUnit? unit: String -> Bool
  (or (= unit "main")
    (or (= unit "train")
      (or (stringEndsWith? unit "-train")
        (or (stringContains? unit "-train-") (or (stringStartsWith? unit "dev-") (stringStartsWith? unit "vtbot-"))))))

fn mtimeOf! p: String -> Int64
  (match (fileStat p) ((ok s) s.mtime) ((err _) 0))

; (:m :ref WTGC :do "age is seconds since the newest of the worktree admin HEAD and index mtimes (checkout, add, commit and status refresh touch them), so a fresh worktree at the main tip is young, not as old as its head commit")
fn ! ageSec! w: Wt -> Int64
  (let [(gd (stringTrim (git! w.path (list "rev-parse" "--absolute-git-dir")).out))
        (a (mtimeOf! (str gd "/HEAD")))
        (b (mtimeOf! (str gd "/index")))
        (newest (if (> a b) a b))
        (age (- (/ (nowNs) 1000000000) newest))]
    (if (or (= newest 0) (< age 0)) 0 age))

fn ! classify! cfg: Cfg keep: (List String) w: Wt -> String
  (cond
    ((or (protectedUnit? w.unit) (or (listContains? keep w.unit) (or (= w.branch "main") (= w.branch cfg.mainRef)))) "protected")
    ((= (realPath! w.path) (realPath! cfg.repo)) "protected")
    ((not w.merged) "unmerged")
    ((> w.dirty 0) "dirtyMerged")
    (else "merged"))

fn actRow a: Act -> String
  (str "(:wtAged :unit " a.w.unit " :ageSec " a.age " :dirty " a.w.dirty " :branch " (q a.w.branch) ")")

fn ! applyOne! cfg: Cfg a: Act -> (Pair String String)
  (cond
    ((= a.verdict "merged")
      (match (dropWt! cfg a.w false "" "")
        ((ok _) (pair "removed" (str "(:wtRemoved :unit " a.w.unit " :ageSec " a.age ")")))
        ((err e) (pair "kept" (str "(:wtKept :unit " a.w.unit " :reason removeFailed :err " (q e) ")"))))) 
    ((= a.verdict "dirtyMerged")
      (match (archiveDirty! cfg a.w)
        ((ok p) (pair "kept" (str "(:wtKept :unit " a.w.unit " :reason dirtyMerged :dirty " a.w.dirty " :archive " (q p) ")")))
        ((err e) (pair "kept" (str "(:wtKept :unit " a.w.unit " :reason archiveFailed :err " (q e) ")")))))
    (else (pair "kept" (kept a.w.unit a.verdict))))

fn ! actsOf! cfg: Cfg keep: (List String) only: (List String) -> (Result (List Act) String)
  (match (listWt! cfg)
    ((err e) (err e))
    ((ok ws) (ok (map (fn [(w Wt)] -> Act (Act :w w :age (ageSec! w) :verdict (classify! cfg keep w)))
                      (filter (fn [(w Wt)] -> Bool (or (listEmpty? only) (listContains? only w.branch))) ws)))))

; (:m :ref WTGC :do "gc removes only worktrees that are clean and merged into mainRef; a dirty merged one is archived and kept; unmerged, protected and out-of-base ones are never touched; dry unless apply, which also runs git worktree prune; only restricts the pass to worktrees on those branches")
fn ! gcWt! cfg: Cfg keep: (List String) only: (List String) apply: Bool -> (Result String String)
  (match (actsOf! cfg keep only)
    ((err e) (err e))
    ((ok acts)
      (let [(of (fn [(v String)] -> (List Act) (filter (fn [(a Act)] -> Bool (= a.verdict v)) acts)))
            (outs (if apply (map (fn [(a Act)] -> (Pair String String) (applyOne! cfg a)) (filter (fn [(a Act)] -> Bool (or (= a.verdict "merged") (= a.verdict "dirtyMerged"))) acts)) (list)))
            (pr (if apply (git! cfg.repo (list "worktree" "prune")) (git! cfg.repo (list "worktree" "list"))))
            (sel (fn [(k String)] -> String (stringJoin (map pairSecond (filter (fn [(o (Pair String String))] -> Bool (= (pairFirst o) k)) outs)) " ")))
            (prot (stringJoin (map (fn [(a Act)] -> String (kept a.w.unit "protected")) (of "protected")) " "))]
        (if (!= pr.exit 0)
          (err (str "worktree prune failed: " (stringTrim pr.out)))
          (ok (str "(:wtGc :apply " (if apply "true" "false")
                   " :merged (" (stringJoin (map actRow (of "merged")) " ") ")"
                   " :dirtyMerged (" (stringJoin (map actRow (of "dirtyMerged")) " ") ")"
                   " :unmerged " (listLength (of "unmerged"))
                   " :removed (" (sel "removed") ")"
                   " :kept (" (if (stringEmpty? prot) (sel "kept") (str prot " " (sel "kept"))) "))"))))))

; (:m :ref WTGC :do "audit lists every worktree merged into mainRef, still present and older than olderSec; exit 1 when any, else 0; protected units are never listed")
fn ! auditWt! cfg: Cfg keep: (List String) olderSec: Int64 -> (Result (Pair Int64 String) String)
  (match (actsOf! cfg keep (list))
    ((err e) (err e))
    ((ok acts)
      (let [(stale (filter (fn [(a Act)] -> Bool (and (or (= a.verdict "merged") (= a.verdict "dirtyMerged")) (> a.age olderSec))) acts))]
        (ok (pair (if (listEmpty? stale) 0 1)
                  (str "(:wtAudit :olderSec " olderSec " :stale (" (stringJoin (map actRow stale) " ") ") :count " (listLength stale) ")"))))))

; (:m :ref WT-GC-TERMINAL :do "node2 2026-12-05: 90 percent disk, 45 GB in 98 unit worktrees; a merge removes its worktree but a close as closedUnmerged or superseded never did, and gcWt! ran only from the CLI. cwdHeld? is true when any process has its working directory inside path, read from /proc, so a live shell or writer keeps its tree")
fn ! cwdHeld? path: String -> Bool
  (let [(real (realPath! path))]
    (and (not (stringEmpty? real))
      (listAny? (fn [(p String)] -> Bool
                  (and (listAll? (fn [(c String)] -> Bool (stringContains? "0123456789" c)) (stringChars p))
                       (underDir? real (realPath! (str "/proc/" p "/cwd")))))
                (resultOr (dirList "/proc") (list)))))

fn ! bytesOf! path: String -> Int64
  (let [(r (run! (list "du" "-sk" path)))
        (kb (optionOr (stringToInt64 (optionOr (listHead (stringSplit (stringTrim r.out) "\t")) "")) 0))]
    (* kb 1024))

; (:m :ref WT-GC-TERMINAL :do "a unit branch whose head neither dev nor main holds is saved as refs/rescue/UNIT (another name with the short sha when that ref sits at another commit) before its worktree goes; the branch itself is never deleted")
fn ! saveRescueRef! cfg: Cfg unit: String path: String -> (Result String String)
  (let [(b (git! cfg.repo (list "rev-parse" "-q" "--verify" (str "refs/heads/sh/" unit "^{commit}"))))
        (h (git! path (list "rev-parse" "HEAD")))
        (sha (stringTrim (if (= b.exit 0) b.out h.out)))]
    (cond
      ((stringEmpty? sha) (err "head unreadable"))
      ((not (aheadOf! cfg.repo sha (list))) (ok ""))
      (else
        (let [(have (git! cfg.repo (list "rev-parse" "-q" "--verify" (str "refs/rescue/" unit))))
              (name (if (or (!= have.exit 0) (= (stringTrim have.out) sha)) (str "refs/rescue/" unit) (str "refs/rescue/" unit "-" (optionOr (stringSlice sha 0 8) sha))))
              (u (gv/pinRef! cfg.repo name sha))]
          (if u (ok name) (err (str "pinRef failed: " name)))))))

fn ! gcOne! cfg: Cfg unit: String -> String
  (let [(path (wtPath cfg unit))
        (bytes (bytesOf! path))]
    (match (saveRescueRef! cfg unit path)
      ((err e) (str "(:wtGcFail :unit " unit " :step rescue :err " (q e) ")"))
      ((ok _)
        (match (removeWt! cfg unit true)
          ((err e) (str "(:wtGcFail :unit " unit " :step remove :err " (q e) ")"))
          ((ok r) (if (stringStartsWith? r "(:wtRemoved")
                    (str "(:wtGc :unit " unit " :path " (q path) " :bytes " (stringFromInt64 bytes) ")")
                    (str "(:wtGcFail :unit " unit " :step remove :err " (q r) ")")))))))

; (:m :ref WT-GC-TERMINAL :do "the worktrees of the given terminal units (merged, closedUnmerged, superseded), at most max a call: a registered worktree of the repo at base/prefixUNIT, protected units and trees a process stands in are left; the branch stays, a head dev and main lack is saved as refs/rescue first; one (:wtGc :unit :path :bytes) row per removal, one (:wtGcFail ...) per failure; already removed units cost one stat")
fn ! terminalGc! cfg: Cfg ids: (List String) max: Int64 -> (List String)
  (let [(cands (listTake (filter (fn [(u String)] -> Bool
                                    (and (safeUnit? u)
                                      (and (not (protectedUnit? u))
                                        (and (fileExists? (wtPath cfg u))
                                          (and (not (cwdHeld? (wtPath cfg u))) (isWorktreeOf! cfg (wtPath cfg u)))))))
                                  ids) max))]
    (map (fn [(u String)] -> String (gcOne! cfg u)) cands))

fn flagArg args: (List String) name: String -> (Option String)
  (match (listHead args)
    ((none) (none))
    ((some a) (let [(rest (optionOr (listTail args) (list)))]
                (if (= a name) (listHead rest) (flagArg rest name)))))

fn csv s: String -> (List String)
  (filter (fn [(p String)] -> Bool (not (stringEmpty? p))) (map stringTrim (stringSplit s ",")))

fn ! cfgFromArgs! args: (List String) -> (Result Cfg String)
  (let [(repoArg (optionOr (flagArg args "--repo") "."))
        (repo (resultOr (realPath repoArg) repoArg))
        (up (stringReplace repo (str "/" (baseName repo)) ""))
        (base (optionOr (flagArg args "--base") (str up "/worktrees")))]
    (if (not (fileExists? base))
      (err (str "no worktree base " base))
      (ok (Cfg :repo repo :base base :prefix (optionOr (flagArg args "--prefix") "asex-")
               :archive (optionOr (flagArg args "--archive") (str base "/.archive"))
               :mainRef (optionOr (flagArg args "--main") "main")
               :home (optionOr (flagArg args "--home") (optionOr (envGet "HOME") ""))))))

; (:m :ref WTGC :do "asl run asl/tools/coord/worktree.asl gc|audit [--repo DIR] [--base DIR] [--prefix P] [--archive DIR] [--main REF] [--keep UNIT,..] [--only BRANCH,..] [--apply] [--older SEC]; the VPS passes --repo ~/asex --base ~/wt --prefix ''")
fn ! main args: (List String) -> (Result Int64 String)
  (let [(verb (optionOr (listHead args) ""))
        (keep (csv (optionOr (flagArg args "--keep") "")))
        (only (csv (optionOr (flagArg args "--only") "")))
        (older (optionOr (stringToInt64 (optionOr (flagArg args "--older") "7200")) 7200))]
    (match (cfgFromArgs! args)
      ((err e) (do (println (str "(:wtGc :status :failed :error " (q e) ")")) (ok 2)))
      ((ok cfg)
        (cond
          ((= verb "gc")
            (match (gcWt! cfg keep only (listContains? args "--apply"))
              ((ok r) (do (println r) (ok 0)))
              ((err e) (do (println (str "(:wtGc :status :failed :error " (q e) ")")) (ok 2)))))
          ((= verb "audit")
            (match (auditWt! cfg keep older)
              ((ok r) (do (println (pairSecond r)) (ok (pairFirst r))))
              ((err e) (do (println (str "(:wtAudit :status :failed :error " (q e) ")")) (ok 2)))))
          (else (do (println "(:wt :error \"verb is gc or audit\")") (ok 2)))))))
