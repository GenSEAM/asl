(module asl-tools/fleet/jobserver
  :x [Grant Row reserveOf rootDir snapshot startOf tokenCount classRank want wantWith wantCached acquire acquireProc dropTicket psCommand maxHoldNs bind releaseIdxs releasePid heldCount backoffMs waitRow alive? zombieStat? zombie? holdersOf tokenWaitMsg waitToken]
  :i [])

; (:m :ref MACHINE-JOBSERVER :do "a machine-wide CPU token pool: N token files under <dir>/tokens claimed with fileCreateExclusive, a dead owner's token reclaimed by pid liveness, and one waiting ticket per waiter under <dir>/wait ordered by class rank then arrival, so a higher class gets the next free token first; the dir is a call argument or ~/.asl/run/jobserver, N is the :tokens row of <dir>/config.asn or half the cores (FABLE-GATE-ADMIT), never env")
(schema Grant
  (:f state String)
  (:f idxs (List Int64))
  (:f startNs Int64))

fn ! rootDir dir: String -> String
  (if (stringEmpty? dir) (str (resultOr (getHomeDir) ".") "/.asl/run/jobserver") dir)

fn ! fieldInt text: String key: String -> (Option Int64)
  (match (stringIndexOf text key)
    ((none) (none))
    ((some i) (let [(rest (stringTrim (optionOr (stringSlice text (+ i (stringLength key)) (stringLength text)) "")))
                    (tok (stringReplace (optionOr (listHead (stringSplit rest " ")) "") ")" ""))]
                (stringToInt64 tok))))

fn ! tokenCount dir: String -> Int64
  (let [(cfg (resultOr (fileReadString (str (rootDir dir) "/config.asn")) ""))]
    (match (fieldInt cfg ":tokens ")
      ((some n) (if (> n 0) n 1))
      ((none) (defaultTokens (resultOr (cpuCount) 1)))))

; (:m :ref FABLE-GATE-ADMIT :do "without a :tokens row the pool is half the cores, at least 1 (adopted 2026-11-13: load 20-166 on 10 cores with a token per core); the row (:jobserver :tokens N) in <dir>/config.asn is read at every claim, so a change reaches every running session at its next claim")
fn defaultTokens cores: Int64 -> Int64
  (if (> cores 1) (/ cores 2) 1)

; (:m :ref FABLE-GATE-ADMIT :do "the slot ledger <dir>/slots.log: one row per claim, release and reclaim of a token with the monotonic time, appended by whoever did it; a claim row is written after the exclusive create and a release or reclaim row carries the time before the token file goes, so the rows of one token never overlap while claims are exclusive and the peak of open claims over the rows sorted by :ns is the peak concurrency; past 4 MB the file moves to slots.log.1")
fn ! slotRow root: String ev: String i: Int64 owner: Int64 ns: Int64 -> Bool
  (let [(path (str root "/slots.log"))
        (_ (if (> (resultOr (fileSize path) 0) 4194304) (ok? (pathRename path (str path ".1"))) false))]
    (ok? (fileAppend path (str "(:slot :ev :" ev " :tok " i " :owner " owner " :ns " ns ")\n"))))

fn idxOfName f: String -> Int64
  (optionOr (stringToInt64 (stringReplace (optionOr (listLast (stringSplit f "/")) f) "tok" "")) -1)

; (:m :ref ADMIT-BUILD-PRIORITY :do "deploy outranks merge outranks admit (train is its legacy name, same rank) outranks audit outranks writer outranks background; exclusive (bench) queues at audit rank and takes every token; \"\" opts out. The ranks are the ticket order of every pool, so a deploy prebuild is served before the merge train, the train before an admission and an admission before any writer")
fn classRank cls: String -> Int64
  (cond ((= cls "deploy") 0) ((= cls "merge") 1) ((= cls "train") 2) ((= cls "admit") 2) ((= cls "audit") 3) ((= cls "exclusive") 3) ((= cls "writer") 4) ((= cls "background") 5) (else -1))

; (:m :ref JOBSERVER-DEAD-HOLDER :do "the state letter of a /proc/PID/stat text (the first word after the last closing parenthesis of the command name) is Z or X: a SIGKILLed holder whose parent never reaps it still answers kill 0, so a pid check alone kept its token for as long as the parent lived and a deploy prebuild waited 25 min behind one (node2 2026-12-04)")
fn zombieStat? text: String -> Bool
  (let [(tail (match (listLast (stringSplit text ")")) ((some t) t) ((none) "")))
        (st (optionOr (listHead (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit tail " "))) ""))]
    (or (= st "Z") (= st "X")))

fn ! zombie? pid: Int64 -> Bool
  (zombieStat? (resultOr (fileReadString (str "/proc/" (stringFromInt64 pid) "/stat")) ""))

; (:m :ref JOBSERVER-DEAD-HOLDER :do "a holder is alive when its pid answers a signal and is no zombie; every claim, ticket prune and held count asks this, so a dead holder is reclaimed at the next wait tick")
fn ! alive? pid: Int64 -> Bool
  (and (resultOr (procAlive? pid) false) (not (zombie? pid)))

(schema Row
  (:f pid Int64)
  (:f ppid Int64)
  (:f start String))

fn rowOf acc: (List Row) line: String -> (List Row)
  (let [(ws (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit (stringTrim line) " ")))
        (pid (stringToInt64 (optionOr (listGet ws 0) "")))
        (ppid (stringToInt64 (optionOr (listGet ws 1) "")))]
    (match pid
      ((none) acc)
      ((some p) (match ppid
                  ((none) acc)
                  ((some pp) (cons (Row :pid p :ppid pp :start (stringJoin (listDrop ws 2) " ")) acc))))))

; (:m :ref MACHINE-JOBSERVER :do "one ps snapshot of every process with its parent and start time; it answers ancestry, owner liveness and pid reuse in one spawn. An empty list means ps failed, and callers then reclaim nothing")
fn psCommand -> String
  "env LC_ALL=C ps -A -o pid=,ppid=,lstart="

fn ! snapshot -> (List Row)
  (match (processSpawn (psCommand))
    ((err _) (list))
    ((ok h) (match (processWait h 15000)
              ((err _) (list))
              ((ok o) (fold rowOf (list) (stringLines o.stdout))))))

fn startIn snap: (List Row) pid: Int64 -> String
  (match (listFind (fn [(r Row)] -> Bool (= r.pid pid)) snap)
    ((some r) r.start)
    ((none) ""))

fn ! startOf pid: Int64 -> String
  (startIn (snapshot) pid)

fn ancestorsOf snap: (List Row) pid: Int64 depth: Int64 -> (List Int64)
  (if (<= depth 0) (list)
    (match (listFind (fn [(r Row)] -> Bool (= r.pid pid)) snap)
      ((none) (list))
      ((some r) (if (<= r.ppid 1) (list) (cons r.ppid (ancestorsOf snap r.ppid (- depth 1)))))))

fn fieldStr text: String key: String -> String
  (match (stringIndexOf text key)
    ((none) "")
    ((some i) (let [(rest (optionOr (stringSlice text (+ i (stringLength key)) (stringLength text)) ""))]
                (optionOr (listHead (stringSplit rest "\"")) ""))))

fn ! tokPath root: String i: Int64 -> String
  (str root "/tokens/tok" i)

fn tokText owner: Int64 child: Int64 startNs: Int64 cls: String ost: String -> String
  (str "(:tok :ownerPid " owner " :ownerStart \"" ost "\" :childPid " child " :startNs " startNs " :class \"" cls "\")\n")

; (:m :ref JOBSERVER-DEAD-HOLDER :do "every reclaim of a dead holder's token is reported as (:reclaim :pool P :pid N) on stderr and in reclaim.log, whichever path found it")
fn ! reclaimRow root: String pid: Int64 -> Bool
  (let [(row (str "(:reclaim :pool \"" root "\" :pid " pid ")"))
        (_ (eprintln row))]
    (ok? (fileAppend (str root "/reclaim.log") (str row "\n"))))

fn ! breakToken root: String path: String deadPid: Int64 -> Unit
  (let [(stale (str path ".stale." (procSelf)))
        (before (monotonicNs))]
    (match (pathRename path stale)
      ((err _) ())
      ((ok _)
       (let [(moved (resultOr (fileReadString stale) ""))]
         (do (if (= (fieldInt moved ":ownerPid ") (some deadPid))
               (let [(_ (slotRow root "reclaim" (idxOfName path) deadPid before))
                     (_ (reclaimRow root deadPid))] ())
               (match (fileCreateExclusive path moved) ((ok _) ()) ((err _) ())))
             (match (pathRemove stale) ((ok _) ()) ((err _) ())))))))

fn ! takeToken root: String i: Int64 owner: Int64 cls: String ost: String startNs: Int64 tries: Int64 -> Bool
  (let [(path (tokPath root i))]
    (match (fileCreateExclusive path (tokText owner 0 startNs cls ost))
      ((ok _) (let [(_ (slotRow root "claim" i owner (monotonicNs)))] true))
      ((err _) (if (<= tries 0) false
                 (match (fileReadString path)
                   ((err _) false)
                   ((ok t) (match (fieldInt t ":ownerPid ")
                             ((none) false)
                             ((some p) (if (alive? p) false
                                         (do (breakToken root path p) (takeToken root i owner cls ost startNs (- tries 1))))))))))))

; (:m :ref MACHINE-JOBSERVER :do "a token is removed only while its file still names this process as owner, so a release after a reclaim and re-take by someone else cannot free the new holder's token")
fn ! dropIdxs root: String idxs: (List Int64) -> Int64
  (fold (fn [(n Int64) (i Int64)] -> Int64
          (let [(t (resultOr (fileReadString (tokPath root i)) ""))]
            (if (= (fieldInt t ":ownerPid ") (some (procSelf)))
              (let [(_ (slotRow root "release" i (procSelf) (monotonicNs)))]
                (match (pathRemove (tokPath root i)) ((ok _) (+ n 1)) ((err _) n)))
              n)))
        0 idxs)

fn ! firstFree root: String n: Int64 i: Int64 owner: Int64 cls: String ost: String startNs: Int64 -> (List Int64)
  (if (>= i n) (list)
    (if (takeToken root i owner cls ost startNs 2) (list i) (firstFree root n (+ i 1) owner cls ost startNs)))

fn ! takeAll root: String n: Int64 i: Int64 owner: Int64 cls: String ost: String startNs: Int64 taken: (List Int64) -> (List Int64)
  (if (>= i n) taken
    (if (takeToken root i owner cls ost startNs 2)
      (takeAll root n (+ i 1) owner cls ost startNs (listAppend taken (list i)))
      (do (dropIdxs root taken) (list))))

; (:m :ref MACHINE-JOBSERVER :do "a token is stale when its owner is gone from the snapshot or runs under a different start time than the one recorded, i.e. the pid was reused; stale tokens are broken so the next take succeeds")
fn ! reapStale root: String snap: (List Row) names: (List String) maxHold: Int64 -> Int64
  (if (listEmpty? snap) 0
    (fold (fn [(n Int64) (f String)] -> Int64
            (let [(path (str root "/tokens/" f))
                  (t (resultOr (fileReadString path) ""))
                  (ost (fieldStr t ":ownerStart \""))]
              (match (fieldInt t ":ownerPid ")
                ((none) n)
                ((some o) (let [(now (startIn snap o))
                                (born (optionOr (fieldInt t ":startNs ") 0))
                                (age (- (monotonicNs) born))
                                (old (and (> maxHold 0) (and (> born 0) (> age maxHold))))]
                            (if (or old (or (stringEmpty? now) (or (zombie? o) (and (not (stringEmpty? ost)) (!= now ost)))))
                              (let [(_ (breakToken root path o))
                                    (_ (reclaimNote root f o (if old "age" "owner") (/ age 1000000000)))]
                                (+ n 1))
                              n))))))
          0 names))

fn ! reclaimNote root: String f: String owner: Int64 reason: String ageS: Int64 -> Bool
  (let [(row (str "(:jobserver :reclaimed " f " :ownerPid " owner " :reason :" reason " :ageS " ageS ")"))
        (_ (eprintln row))]
    (ok? (fileAppend (str root "/reclaim.log") (str row "\n"))))

; (:m :ref MACHINE-JOBSERVER :do "a token this very process took for its whole life (asl test, asl build) counts as held for the process's own later calls, which is what keeps a reexec into the same pid from queueing behind itself; pool tokens bound per job do not count, so one process can still hold several")
fn ! holdsSelf root: String snap: (List Row) owner: Int64 names: (List String) -> Bool
  (listAny? (fn [(f String)] -> Bool
              (let [(t (resultOr (fileReadString (str root "/tokens/" f)) ""))
                    (ost (fieldStr t ":ownerStart \""))]
                (and (stringContains? t ":kind \"proc\"")
                     (and (= (fieldInt t ":ownerPid ") (some owner))
                          (or (stringEmpty? ost) (= ost (startIn snap owner)))))))
            names)

fn ! holdsAny root: String snap: (List Row) ancestors: (List Int64) names: (List String) -> Bool
  (listAny? (fn [(f String)] -> Bool
              (let [(t (resultOr (fileReadString (str root "/tokens/" f)) ""))
                    (ost (fieldStr t ":ownerStart \""))]
                (match (fieldInt t ":ownerPid ")
                  ((none) false)
                  ((some o) (and (listContains? ancestors o)
                                 (or (stringEmpty? ost) (= ost (startIn snap o))))))))
            names)

fn ! tokenNames root: String -> (List String)
  (filter (fn [(f String)] -> Bool (and (stringStartsWith? f "tok") (not (stringContains? f ".stale."))))
          (resultOr (dirList (str root "/tokens")) (list)))

fn ! heldCount dir: String -> Int64
  (let [(root (rootDir dir))]
    (fold (fn [(n Int64) (f String)] -> Int64
            (let [(t (resultOr (fileReadString (str root "/tokens/" f)) ""))]
              (match (fieldInt t ":ownerPid ")
                ((some p) (if (alive? p) (+ n 1) n))
                ((none) (+ n 1)))))
          0 (tokenNames root)))

fn ticketName rank: Int64 owner: Int64 key: String -> String
  (str rank "-" owner "-" key)

; (:m :ref JOBSERVER-ABANDONED-TICKET :do "a ticket is live only while its owner keeps calling want for its key: every want refreshes :beatNs, and liveTickets prunes a ticket whose beat is older than :ticketStaleMs of config.asn (default 30000: a waiting pool loop returns to want only after its onDone callbacks and judge pass, which are unbounded, so 5 s would prune live waiters); chosen over pruning the older of one owner's tickets because a nested pool in an onDone callback legitimately waits for two keys of one owner, and a pruned live waiter only re-files, losing its place")
fn staleNs root: String -> Int64
  (* 1000000 (optionOr (fieldInt (resultOr (fileReadString (str root "/config.asn")) "") ":ticketStaleMs ") 30000))

fn ticketText rank: Int64 owner: Int64 start: Int64 deadline: Int64 beat: Int64 -> String
  (str "(:tk :rank " rank " :ownerPid " owner " :startNs " start " :deadlineNs " deadline " :beatNs " beat ")\n")

fn ! ensureTicket root: String rank: Int64 owner: Int64 key: String timeoutMs: Int64 -> Int64
  (let [(path (str root "/wait/" (ticketName rank owner key)))
        (_ (dirCreate (str root "/wait")))
        (_ (dirCreate (str root "/tokens")))
        (now (monotonicNs))]
    (match (fileReadString path)
      ((ok t)
       (let [(start (optionOr (fieldInt t ":startNs ") now))
             (beat (optionOr (fieldInt t ":beatNs ") start))
             (tmp (str root "/beat-" (ticketName rank owner key)))
             (_ (if (> (- now beat) (min 200000000 (/ (staleNs root) 4)))
                  (if (ok? (fileWrite tmp (ticketText rank owner start (optionOr (fieldInt t ":deadlineNs ") 0) now)))
                    (match (pathRename tmp path) ((ok _) true) ((err _) (let [(_ (pathRemove tmp))] false)))
                    (let [(_ (pathRemove tmp))] false))
                  true))]
         start))
      ((err _) (let [(span (* (if (> timeoutMs 0) timeoutMs 3600000) 1000000))
                     (_ (fileWrite path (ticketText rank owner now (+ now span) now)))]
                 now))))

; (:m :ref JOBSERVER-ABANDONED-TICKET :do "this process cannot poll two keys at once: while it runs a nested call (an onDone pool) an own ticket not refreshed for 1 s is skipped, not removed, so the nested wait is not queued behind its own outer waiter, which regains its place on its next want")
; (:m :ref MACHINE-JOBSERVER :do "a ticket of a dead owner or without a beat for :ticketStaleMs is pruned; the rest sort by rank, arrival, name")
; (:m :ref NODE-DEPLOY-POOL-HANG :do "a ticket past its deadline whose owner lives and beats is skipped, not removed: a peer that removed it made the owner's next want file a fresh ticket with a fresh start, so its wait never expired (node2 2026-11-27, a verify hours past its bound); the owner expires it itself on its next want")
fn ! liveTickets root: String -> (List (Pair Int64 String))
  (let [(now (monotonicNs))
        (stale (staleNs root))
        (me (procSelf))]
    (fold (fn [(acc (List (Pair Int64 String))) (f String)] -> (List (Pair Int64 String))
            (let [(path (str root "/wait/" f))
                  (t (resultOr (fileReadString path) ""))]
              (match (fieldInt t ":startNs ")
                ((none) acc)
                ((some start)
                 (let [(rank (optionOr (fieldInt t ":rank ") 5))
                       (owner (optionOr (fieldInt t ":ownerPid ") 0))
                       (deadline (optionOr (fieldInt t ":deadlineNs ") 0))
                       (beat (optionOr (fieldInt t ":beatNs ") start))]
                   (cond
                     ((or (not (alive? owner)) (> (- now beat) stale)) (let [(_ (pathRemove path))] acc))
                     ((and (> deadline 0) (> now deadline)) acc)
                     ((and (= owner me) (> (- now beat) (min stale 1000000000))) acc)
                     (else (cons (pair (+ (* rank 100000000000000000) start) f) acc))))))))
          (list) (resultOr (dirList (str root "/wait")) (list))))

fn ownerOfName name: String -> Int64
  (optionOr (stringToInt64 (optionOr (listGet (stringSplit name "-") 1) "")) 0)

fn ! tokenOwners root: String names: (List String) -> (List Int64)
  (fold (fn [(acc (List Int64)) (f String)] -> (List Int64)
          (match (fieldInt (resultOr (fileReadString (str root "/tokens/" f)) "") ":ownerPid ")
            ((some o) (cons o acc))
            ((none) acc)))
        (list) names)

; (:m :ref JOBSERVER-FAIR :do "a holder is the outermost ancestor of a pid that itself holds a token or waits with a ticket, else the pid: one compare or train with many pool processes counts once, so a holder with 20 queued jobs cannot outweigh a second client")
fn holderOf snap: (List Row) actives: (List Int64) pid: Int64 -> Int64
  (optionOr (listLast (filter (fn [(a Int64)] -> Bool (listContains? actives a)) (ancestorsOf snap pid 64))) pid)

fn ! heldBy root: String snap: (List Row) actives: (List Int64) names: (List String) holder: Int64 -> Int64
  (listLength (filter (fn [(o Int64)] -> Bool (= (holderOf snap actives o) holder)) (tokenOwners root names)))

; (:m :ref JOBSERVER-FAIR :do "one want resolves each distinct owner to its holder once (a ps snapshot walk per owner), then every ticket comparison is a lookup: 50 wants with 5 tokens and 40 tickets cost 10.7 ms each when the holder was resolved per comparison against 2.4 ms before fairness (mac 2026-11-29)")
fn holderTable snap: (List Row) owners: (List Int64) -> (List (Pair Int64 Int64))
  (let [(distinct (fold (fn [(acc (List Int64)) (o Int64)] -> (List Int64) (if (listContains? acc o) acc (cons o acc))) (list) owners))]
    (map (fn [(o Int64)] -> (Pair Int64 Int64) (pair o (holderOf snap distinct o))) distinct))

fn holderIn tab: (List (Pair Int64 Int64)) o: Int64 -> Int64
  (match (listFind (fn [(p (Pair Int64 Int64))] -> Bool (= (pairFirst p) o)) tab)
    ((some p) (pairSecond p))
    ((none) o))

fn heldIn holders: (List Int64) h: Int64 -> Int64
  (listLength (filter (fn [(x Int64)] -> Bool (= x h)) holders))

; (:m :ref JOBSERVER-FAIR :do "max-min grant: a ticket is ahead of mine when its holder holds fewer tokens, or equally many and its class rank, arrival and name sort first; so a freed token goes to the waiting holder with the fewest held tokens and no holder takes one while another waits with zero")
fn ! aheadOf root: String snap: (List Row) mine: String start: Int64 rank: Int64 -> (List (Pair Int64 String))
  (let [(names (tokenNames root))
        (tickets (liveTickets root))
        (actives (listAppend (tokenOwners root names) (map (fn [(p (Pair Int64 String))] -> Int64 (ownerOfName (pairSecond p))) tickets)))
        (toks (tokenOwners root names))
        (tab (holderTable snap (listAppend actives (list (ownerOfName mine)))))
        (tokHolders (map (fn [(o Int64)] -> Int64 (holderIn tab o)) toks))
        (myHeld (heldIn tokHolders (holderIn tab (ownerOfName mine))))
        (myKey (+ (* rank 100000000000000000) start))]
    (filter (fn [(p (Pair Int64 String))] -> Bool
              (let [(h (heldIn tokHolders (holderIn tab (ownerOfName (pairSecond p)))))]
                (or (< h myHeld)
                    (and (= h myHeld)
                         (or (< (pairFirst p) myKey)
                             (and (= (pairFirst p) myKey) (< (pairSecond p) mine)))))))
            tickets))

fn ! head? root: String snap: (List Row) mine: String start: Int64 rank: Int64 -> Bool
  (listEmpty? (aheadOf root snap mine start rank))

; (:m :ref JOBSERVER-FAIR :do "the wait row names the queue position and every holder with its class and held tokens; a waiter prints it when it first files a ticket and again every 120 s")
fn ! waitRow root: String snap: (List Row) mine: String start: Int64 rank: Int64 -> String
  (let [(names (tokenNames root))
        (tickets (liveTickets root))
        (actives (listAppend (tokenOwners root names) (map (fn [(p (Pair Int64 String))] -> Int64 (ownerOfName (pairSecond p))) tickets)))
        (hs (fold (fn [(acc (List Int64)) (o Int64)] -> (List Int64)
                    (let [(h (holderOf snap actives o))] (if (listContains? acc h) acc (cons h acc))))
                  (list) (tokenOwners root names)))
        (pos (+ 1 (listLength (aheadOf root snap mine start rank))))]
    (str "(:jobWait :pos " pos " :holders ("
         (stringJoin (map (fn [(h Int64)] -> String (str "(:pid " h " :cls " (stringFromInt64 (heldRankOf root names h snap actives)) " :n " (heldBy root snap actives names h) ")")) hs) " ")
         "))"))

fn ! heldRankOf root: String names: (List String) h: Int64 snap: (List Row) actives: (List Int64) -> Int64
  (fold (fn [(r Int64) (f String)] -> Int64
          (let [(t (resultOr (fileReadString (str root "/tokens/" f)) ""))]
            (match (fieldInt t ":ownerPid ")
              ((some o) (if (= (holderOf snap actives o) h)
                          (let [(c (classRank (fieldStr t ":class \"")))] (if (or (< r 0) (< c r)) c r))
                          r))
              ((none) r))))
        -1 names)

; (:m :ref JOBSERVER-FAIR :do "the row goes to stderr once per 120 s per ticket, paced by a .note stamp beside the ticket that removeTicket deletes")
fn ! noteWait root: String snap: (List Row) name: String start: Int64 rank: Int64 -> Unit
  (let [(stamp (str root "/wait/" name ".note"))
        (now (monotonicNs))
        (last (optionOr (stringToInt64 (stringTrim (resultOr (fileReadString stamp) ""))) 0))]
    (if (and (> last 0) (< (- now last) 120000000000)) ()
      (let [(_ (fileWrite stamp (stringFromInt64 now)))
            (_ (eprintln (waitRow root snap name start rank)))]
        ())))

fn ! removeTicket root: String name: String -> Unit
  (let [(_ (pathRemove (str root "/wait/" name ".note")))]
    (match (pathRemove (str root "/wait/" name)) ((ok _) ()) ((err _) ())))

; (:m :ref JOBSERVER-ABANDONED-TICKET :do "a caller that stops waiting for a key removes that key's ticket so it never heads the queue")
fn ! dropTicket dir: String cls: String key: String -> Unit
  (let [(rank (classRank cls))]
    (if (< rank 0) () (removeTicket (rootDir dir) (ticketName rank (procSelf) key))))

fn backoffMs startNs: Int64 -> Int64
  (let [(waited (/ (- (monotonicNs) startNs) 1000000))
        (ms (+ 25 (/ waited 20)))]
    (if (> ms 500) 500 ms))

; (:m :ref MACHINE-JOBSERVER :do "one non-blocking attempt: state \"none\" for an opted-out class, \"ready\" with the held token indices, \"wait\" while a better or equal ticket is ahead or no token is free, \"expired\" once the wait used the whole timeout")
fn ! takeFor cls: String root: String n: Int64 owner: Int64 ost: String now: Int64 -> (List Int64)
  (if (= cls "exclusive") (takeAll root n 0 owner cls ost now (list)) (firstFree root n 0 owner cls ost now))

; (:m :ref MERGE-TOKEN-RESERVE :do "config row (:jobserver :tokens 5 :reserve (:rankMax 1 :n 2)): a request of a class ranked above rankMax waits unless more than n minus the tokens held by classes at rank <= rankMax are free, so low classes never take the last n tokens while merge or deploy has none; a held token is never preempted, the reserve only stops the pool filling with low classes (node2 2026-12-06: 3 writers and an admit held 4 of 5 and the merge train ran on 1 token for 10 min). No :reserve row = no cap; a malformed row or unknown key traps ERR_JOBSERVER_RESERVE naming the key")
fn reserveOf cfg: String -> (List Int64)
  (match (stringIndexOf cfg ":reserve")
    ((none) (list))
    ((some i)
     (let [(rest (stringTrim (optionOr (stringSlice cfg (+ i 8) (stringLength cfg)) "")))
           (body (optionOr (listHead (stringSplit rest ")")) ""))
           (words (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit (stringReplace body "(" " ") " ")))
           (bad (listAny? (fn [(w String)] -> Bool (and (stringStartsWith? w ":") (and (!= w ":rankMax") (!= w ":n")))) words))
           (rm (fieldInt body ":rankMax "))
           (n (fieldInt body ":n "))]
       (if (not (stringStartsWith? rest "(")) (trap "ERR_JOBSERVER_RESERVE" ":reserve must be (:rankMax R :n N)")
       (if bad (trap "ERR_JOBSERVER_RESERVE" (str "unknown key in :reserve row: " body))
       (match rm
         ((none) (trap "ERR_JOBSERVER_RESERVE" ":reserve needs integer :rankMax"))
         ((some r) (match n
                     ((none) (trap "ERR_JOBSERVER_RESERVE" ":reserve needs integer :n"))
                     ((some k) (if (or (< r 0) (or (> r 5) (< k 1))) (trap "ERR_JOBSERVER_RESERVE" ":reserve :rankMax must be 0..5 and :n >= 1") (list r k)))))))))))

fn ! tokenAlive? root: String f: String -> Bool
  (match (fieldInt (resultOr (fileReadString (str root "/tokens/" f)) "") ":ownerPid ") ((some p) (alive? p)) ((none) true))

fn ! heldAtOrAbove root: String names: (List String) rankMax: Int64 -> Int64
  (listLength (filter (fn [(f String)] -> Bool
                        (let [(rk (classRank (fieldStr (resultOr (fileReadString (str root "/tokens/" f)) "") ":class \"")))]
                          (and (>= rk 0) (and (<= rk rankMax) (tokenAlive? root f)))))
                      names))

fn ! reserveBlocks? root: String names: (List String) n: Int64 rank: Int64 -> Bool
  (let [(r (reserveOf (resultOr (fileReadString (str root "/config.asn")) "")))]
    (if (listEmpty? r) false
      (let [(rankMax (optionOr (listGet r 0) 0))
            (keep (optionOr (listGet r 1) 0))
            (free (- n (listLength (filter (fn [(f String)] -> Bool (tokenAlive? root f)) names))))]
        (and (> rank rankMax) (<= free (- keep (heldAtOrAbove root names rankMax)))))))

fn maxHoldNs dir: String -> Int64
  (* 1000000000 (optionOr (fieldInt (resultOr (fileReadString (str (rootDir dir) "/config.asn")) "") ":maxHoldS ") 14400))

fn ! want dir: String cls: String key: String timeoutMs: Int64 -> Grant
  (if (< (classRank cls) 0) (Grant :state "none" :idxs (list) :startNs 0)
    (wantWith (snapshot) dir cls key timeoutMs))

; (:m :ref MACHINE-JOBSERVER :do "an empty ps snapshot means ps itself failed (process table exhausted): proceed without a token and say so, never queue behind tokens the caller's own parent may hold")
fn ! wantWith snap: (List Row) dir: String cls: String key: String timeoutMs: Int64 -> Grant
  (wantAt snap false dir cls key timeoutMs)

; (:m :ref POOL-JOB-OVERHEAD :do "a pool takes one ps snapshot for the whole run and asks every job from it: what want reads of a snapshot (this process own start time and its ancestors) cannot change while the pool runs, and one ps -A cost 76 ms at load 14 against 1 ms for the rest of a want (mac 2026-11-28), 90 of the 100 ms each job paid. Only the stale-token reap needs a current table (a token owner forked after the snapshot would look dead): it takes a fresh ps, and at most once per reapEveryNs across processes (a stamp beside the tokens), so waiting loops never spawn ps per tick. An empty cached snapshot is retaken")
fn ! wantCached snap: (List Row) dir: String cls: String key: String timeoutMs: Int64 -> Grant
  (wantAt snap true dir cls key timeoutMs)

fn ! reapNow? root: String cached: Bool -> Bool
  (if (not cached) true
    (let [(stamp (str root "/reap.stamp"))
          (now (nowNs))
          (last (optionOr (stringToInt64 (stringTrim (resultOr (fileReadString stamp) ""))) 0))]
      (if (< (- now last) 2000000000) false
        (let [(_ (fileWrite stamp (stringFromInt64 now)))] true))))

fn ! wantAt snap0: (List Row) cached: Bool dir: String cls: String key: String timeoutMs: Int64 -> Grant
  (let [(rank (classRank cls))
        (snap (if (and cached (>= rank 0) (listEmpty? snap0)) (snapshot) snap0))]
    (if (< rank 0) (Grant :state "none" :idxs (list) :startNs 0)
      (let [(root (rootDir dir))
            (owner (procSelf))
            (usable (and (ok? (dirCreate (str root "/tokens"))) (ok? (dirCreate (str root "/wait")))))
            (names (tokenNames root))]
        (if (not usable)
          (let [(_ (eprintln "(:jobserver :note rootUnwritable :proceeding true)"))] (Grant :state "open" :idxs (list) :startNs 0))
        (if (listEmpty? snap)
          (let [(_ (eprintln "(:jobserver :note psFailed :proceeding true)"))] (Grant :state "open" :idxs (list) :startNs 0))
        (if (or (holdsAny root snap (ancestorsOf snap owner 64) names) (holdsSelf root snap owner names))
          (Grant :state "inherit" :idxs (list) :startNs 0)
          (let [(name (ticketName rank owner key))
                (start (ensureTicket root rank owner key timeoutMs))
                (now (monotonicNs))
                (n (tokenCount dir))
                (ost (startIn snap owner))]
            (cond
              ((and (> timeoutMs 0) (> (/ (- now start) 1000000) timeoutMs))
               (let [(_ (removeTicket root name))] (Grant :state "expired" :idxs (list) :startNs start)))
              ((not (head? root snap name start rank)) (let [(_ (noteWait root snap name start rank))] (Grant :state "wait" :idxs (list) :startNs start)))
              ((reserveBlocks? root names n rank) (let [(_ (noteWait root snap name start rank))] (Grant :state "wait" :idxs (list) :startNs start)))
              (else
               (let [(first (takeFor cls root n owner ost now))
                     (idxs (if (and (listEmpty? first) (reapNow? root cached) (> (reapStale root (if cached (snapshot) snap) names (maxHoldNs dir)) 0)) (takeFor cls root n owner ost now) first))]
                 (if (listEmpty? idxs)
                   (let [(_ (noteWait root snap name start rank))] (Grant :state "wait" :idxs (list) :startNs start))
                   (let [(_ (removeTicket root name))] (Grant :state "ready" :idxs idxs :startNs start)))))))))))))

fn ! acquire dir: String cls: String key: String timeoutMs: Int64 -> Grant
  (acquireFrom dir cls key timeoutMs (monotonicNs))

; (:m :ref NODE-DEPLOY-POOL-HANG :do "the wait is timed by the caller's own clock from its first want, never only by the ticket's start, which restarts whenever the ticket file is lost; past timeoutMs it drops its ticket and answers expired")
fn ! acquireFrom dir: String cls: String key: String timeoutMs: Int64 t0: Int64 -> Grant
  (let [(g (want dir cls key timeoutMs))]
    (cond
      ((!= g.state "wait") g)
      ((and (> timeoutMs 0) (> (/ (- (monotonicNs) t0) 1000000) timeoutMs))
       (let [(_ (dropTicket dir cls key))] (Grant :state "expired" :idxs (list) :startNs t0)))
      (else (do (sleepMs (backoffMs t0)) (acquireFrom dir cls key timeoutMs t0)))))

; (:m :ref MACHINE-JOBSERVER :do "acquire for the whole life of this process: the token file is marked :kind proc so later calls by this pid, including after an execv, find it as held")
fn ! acquireProc dir: String cls: String key: String timeoutMs: Int64 -> Grant
  (let [(g (acquire dir cls key timeoutMs))
        (root (rootDir dir))
        (_ (if (= g.state "ready") (markProc root g.idxs) 0))]
    g)

fn ! markProc root: String idxs: (List Int64) -> Int64
  (fold (fn [(n Int64) (i Int64)] -> Int64
          (let [(t (resultOr (fileReadString (tokPath root i)) ""))]
            (match (fileWrite (tokPath root i) (stringReplace t "(:tok " "(:tok :kind \"proc\" ")) ((ok _) (+ n 1)) ((err _) n))))
        0 idxs)

; (:m :ref JOBSERVER-TIMEOUT :do "the owner pids of the tokens held in a pool, for the timeout error; a token file without an ownerPid shows as ? (reuses tokenNames + fieldInt, the one parser of the token wire format)")
fn ! holdersOf dir: String -> (List String)
  (let [(root (rootDir dir))]
    (map (fn [(f String)] -> String
           (match (fieldInt (resultOr (fileReadString (str root "/tokens/" f)) "") ":ownerPid ")
             ((some o) (stringFromInt64 o))
             ((none) "?")))
         (tokenNames root)))

; (:m :ref JOBSERVER-TIMEOUT :do "one wire row for an expired token wait: the verb, the pool, its token and held counts, the holder pids and the waited bound; the grant state names how the wait ended")
fn ! tokenWaitMsg verb: String dir: String timeoutMs: Int64 state: String -> String
  (str "(:jobserver :err ERR_JOBSERVER_TIMEOUT :verb " verb " :pool " (rootDir dir)
       " :tokens " (stringFromInt64 (tokenCount dir))
       " :held " (stringFromInt64 (heldCount dir))
       " :holders (" (stringJoin (holdersOf dir) " ") ") :waitedMs " (stringFromInt64 timeoutMs) " :grant " state ")")

; (:m :ref JOBSERVER-TIMEOUT :do "wait up to timeoutMs for a machine CPU token: only ready grants a token, expired is an error naming the pool and its holders, and none/open/inherit pass without a token but say so in the result row, never a silent run that looks tokened")
fn ! waitToken verb: String dir: String cls: String timeoutMs: Int64 -> (Result String String)
  (let [(g (acquireProc dir cls "cli" timeoutMs))]
    (cond
      ((= g.state "expired") (err (tokenWaitMsg verb dir timeoutMs g.state)))
      ((= g.state "ready") (ok "ready"))
      (else (ok g.state))))


fn ! bind dir: String idxs: (List Int64) child: Int64 cls: String startNs: Int64 -> Int64
  (let [(root (rootDir dir))]
    (fold (fn [(n Int64) (i Int64)] -> Int64
            (let [(old (resultOr (fileReadString (tokPath root i)) ""))]
              (match (fileWrite (tokPath root i) (tokText (procSelf) child startNs cls (fieldStr old ":ownerStart \""))) ((ok _) (+ n 1)) ((err _) n))))
          0 idxs))

fn ! releaseIdxs dir: String idxs: (List Int64) -> Int64
  (dropIdxs (rootDir dir) idxs)

; (:m :ref MACHINE-JOBSERVER :do "frees every token this process bound to the finished child")
fn ! releasePid dir: String cls: String pid: Int64 -> Int64
  (if (< (classRank cls) 0) 0
    (let [(root (rootDir dir))
          (me (procSelf))]
      (fold (fn [(n Int64) (f String)] -> Int64
              (let [(path (str root "/tokens/" f))
                    (t (resultOr (fileReadString path) ""))]
                (if (and (= (fieldInt t ":childPid ") (some pid)) (= (fieldInt t ":ownerPid ") (some me)))
                  (let [(_ (slotRow root "release" (idxOfName f) me (monotonicNs)))]
                    (match (pathRemove path) ((ok _) (+ n 1)) ((err _) n)))
                  n)))
            0 (tokenNames root))))
