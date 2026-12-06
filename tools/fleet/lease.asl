(module asl-tools/fleet/lease
  :x [Row rowText rowOf! staleWhy staleOf! holderOf! claim! claimWith! takeOver! putBack! release! acquire! reclaimRow]
  :i [(asl-tools/fleet/run :a fr)])

; (:m :do "the one exclusive lease of the fleet: a directory made by rename, so exactly one claimant wins and the lease is never visible without its row; the row names the owner pid, the owner's start time (a pid alone is not an identity once pids wrap), the wall start and a deadline; a lease is stale when its owner is dead, is another process now (same pid, other start time) or is past its deadline; a stale lease is reclaimed under a claim of its own and the reclaim is a journal row, never silent")
(schema Row
  (:f ownerPid Int64)
  (:f ownerBorn Int64)
  (:f startNs Int64)
  (:f deadlineNs Int64))

fn quoted s: String -> String
  (str "\"" (stringReplace (stringReplace (stringReplace s "\\" "\\\\") "\"" "\\\"") "\n" " ") "\"")

fn rowText ownerPid: Int64 ownerBorn: Int64 startNs: Int64 deadlineNs: Int64 why: String -> String
  (str "(:lease :ownerPid " (stringFromInt64 ownerPid) " :ownerBorn " (stringFromInt64 ownerBorn) " :startNs " (stringFromInt64 startNs) " :deadlineNs " (stringFromInt64 deadlineNs) " :why " (quoted why) ")\n")

fn digitsOf chars: (List String) acc: String -> String
  (match (listHead chars)
    ((none) acc)
    ((some c) (if (stringContains? "0123456789" c) (digitsOf (optionOr (listTail chars) (list)) (str acc c)) acc)))

fn intField text: String key: String -> Int64
  (match (stringIndexOf text key)
    ((none) 0)
    ((some at) (optionOr (stringToInt64 (digitsOf (stringChars (optionOr (stringSlice text (+ at (stringLength key)) (stringLength text)) "")) "")) 0)))

fn parentDir path: String -> String
  (let [(parts (stringSplit path "/"))]
    (stringJoin (listTake parts (- (listLength parts) 1)) "/"))

fn rowPath dir: String -> String
  (str dir "/lease")

; (:m :do "the row a lease directory holds; none when the directory or its row is missing or names no owner")
fn ! rowOf! dir: String -> (Option Row)
  (match (fileReadString (rowPath dir))
    ((err _) (none))
    ((ok text)
      (let [(pid (intField text ":ownerPid "))]
        (if (<= pid 1) (none)
          (some (Row :ownerPid pid :ownerBorn (intField text ":ownerBorn ") :startNs (intField text ":startNs ") :deadlineNs (intField text ":deadlineNs ")))))))

fn ! holderOf! dir: String -> Int64
  (match (rowOf! dir) ((some r) r.ownerPid) ((none) -1))

; (:m :do "why a lease is stale, empty when it is live: dead (owner gone), reused (the pid lives with another start time than the row recorded), expired (live owner past the row's deadline); a deadline of 0 never expires. A live start time of 0 means the process table could not be read: an owner that is alive then is live, never reused, because a failed ps must not hand a held lease to a second holder")
fn staleWhy row: Row alive: Bool liveBorn: Int64 now: Int64 -> String
  (cond
    ((not alive) "dead")
    ((and (> row.ownerBorn 0) (and (> liveBorn 0) (not (fr/sameStart? row.ownerBorn liveBorn)))) "reused")
    ((and (> row.deadlineNs 0) (> now row.deadlineNs)) "expired")
    (else ""))

; (:m :do "a lease directory without a readable row is stale once older than 30 s; with a row it is judged by staleWhy")
fn ! staleOf! dir: String -> String
  (match (rowOf! dir)
    ((some row)
      (let [(alive (resultOr (procAlive? row.ownerPid) true))
            (born (if alive (fr/bornIn (fr/procSnapshot) row.ownerPid) 0))]
        (staleWhy row alive born (nowNs))))
    ((none)
      (match (fileStat dir)
        ((ok st) (if (> (- (/ (nowNs) 1000000000) st.mtime) 30) "norow" ""))
        ((err _) ""))))

; (:m :do "exclusive create with the claimant's own start time given: refused (false, nothing created) when that start time is 0, because a row without an identity could never be told from a reused pid; otherwise a private directory that already holds the row is renamed to the lease path in one step, rename(2) onto an existing non-empty directory fails, so one claimant wins; an existing path is refused first. holdS bounds how long the row says the holder may keep it")
fn ! claimWith! dir: String holdS: Int64 why: String born: Int64 -> Bool
  (let [(_ (dirCreate (parentDir dir)))
        (priv (str dir ".new." (stringFromInt64 (procSelf)) "." (stringFromInt64 (nowNs))))
        (now (nowNs))]
    (if (or (<= born 0) (ok? (fileStat dir)))
      false
      (if (and (ok? (dirCreate priv)) (and (ok? (fileWrite (rowPath priv) (rowText (procSelf) born now (if (> holdS 0) (+ now (* holdS 1000000000)) 0) why))) (ok? (pathRename priv dir))))
        true
        (do (pathRemove priv) false))))

; (:m :do "claimWith! with the start time read from the process table")
fn ! claim! dir: String holdS: Int64 why: String -> Bool
  (claimWith! dir holdS why (fr/bornIn (fr/procSnapshot) (procSelf)))

; (:m :do "the journal row of a reclaim, one line")
fn reclaimRow dir: String dead: Int64 reason: String -> String
  (str "(:leaseReclaim :dir " (quoted dir) " :deadPid " (stringFromInt64 dead) " :why " (quoted reason) " :by " (stringFromInt64 (procSelf)) " :atNs " (stringFromInt64 (nowNs)) ")\n")

; (:m :do "a takeover is serialised by its own claim dir.takeover: while held no other taker touches the lease, the stale owner re-read under the claim must be the one the taker saw, and the lease is renamed away to a private name and removed; a live lease or another owner leaves it alone; a takeover claim whose owner is stale is removed. journal names a file that gets the reclaim row, empty for none")
fn ! takeOver! dir: String owner: Int64 journal: String -> Bool
  (let [(guard (str dir ".takeover"))]
    (if (not (claim! guard 60 "takeover"))
      (let [(why (staleOf! guard))
            (dead (holderOf! guard))
            (removed (if (stringEmpty? why) false (ok? (pathRemove guard))))
            (_ (if (and removed (not (stringEmpty? journal))) (fileAppend journal (reclaimRow guard dead why)) (ok ())))]
        false)
      (let [(reason (staleOf! dir))
            (same (= (holderOf! dir) owner))
            (mine (str dir ".stale." (stringFromInt64 (procSelf)) "." (stringFromInt64 (nowNs))))
            (took (and (not (stringEmpty? reason)) (and same (ok? (pathRename dir mine)))))
            (_ (if took (pathRemove mine) (ok ())))
            (_ (if (and took (not (stringEmpty? journal))) (fileAppend journal (reclaimRow dir owner reason)) (ok ())))
            (_ (release! guard))]
        took)))

; (:m :do "return a lease that turned out to name another holder: renamed back to its place; when that fails the lease is another holder's and is never removed here, it stays under its private name and the failure is printed, so it is found and reclaimed by the stale rule instead of vanishing")
fn ! putBack! mine: String dir: String -> Bool
  (if (ok? (pathRename mine dir)) true
    (do (eprintln (str "lease release: another holder owns " dir " and the put-back failed; its lease stays at " mine ", never removed here"))
        false))

; (:m :do "release removes the lease only when its row names this process: the owner is checked before anything moves, so a non-owner never makes a held lease vanish for a moment; then the directory is renamed away, the owner verified again, and removed; a lease that turned out to name someone else is put back")
fn ! release! dir: String -> Bool
  (let [(mine (str dir ".rel." (stringFromInt64 (procSelf)) "." (stringFromInt64 (nowNs))))]
    (if (!= (holderOf! dir) (procSelf)) false
     (if (not (ok? (pathRename dir mine))) false
      (if (= (holderOf! mine) (procSelf))
        (do (pathRemove mine) true)
        (do (putBack! mine dir)
            false)))))

; (:m :do "wait until the monotonic deadline for the lease: claim, else reclaim a stale one (journalled), else sleep and retry; false on timeout, so a caller never proceeds without the lease")
fn ! acquireUntil! dir: String holdS: Int64 why: String journal: String until: Int64 -> Bool
  (if (claim! dir holdS why) true
    (let [(reason (staleOf! dir))]
      (cond
        ((>= (monotonicNs) until) false)
        ((not (stringEmpty? reason))
          (do (takeOver! dir (holderOf! dir) journal)
              (sleepMs 20)
              (acquireUntil! dir holdS why journal until)))
        (else (do (sleepMs 200) (acquireUntil! dir holdS why journal until))))))

; (:m :do "acquire with a wait of waitS seconds; the lease is held until release! or the row's deadline holdS seconds from now, after which any taker reclaims it")
fn ! acquire! dir: String holdS: Int64 why: String waitS: Int64 journal: String -> Bool
  (acquireUntil! dir holdS why journal (+ (monotonicNs) (* waitS 1000000000)))
