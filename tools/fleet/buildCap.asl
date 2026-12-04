(module asl-tools/fleet/buildCap
  :x [Cap capLimit capPool takeBuild! takeBuildAs! takeBuildUnlessHit! pruneHolders! capClassOk classOfRoot classOf releaseBuild! holderRows defaultLimit prepare! waitMs foreignHolders ancestorsOf]
  :i [(asl-tools/fleet/jobserver :a js)])

; (:m :ref BUILD-CONCURRENCY-CAP :do "a node-wide cap on whole native builds, apart from the per-clang build pool: node2 ran 21 CLI builds a day at 1.6 to 1.8 GB each and a conductor run peaked at 10.6 GB RAM plus 6.3 GB swap with several builds at once. One pool per kind under <jobserver root>/cap-<kind>: cold (the native CLI, default 1) and obj (test objects, default 2), limits from the row (:buildCap :cold N :obj N) of <jobserver root>/buildCap.asn, each claimed with the jobserver tokens (exclusive file create, fair ticket queue, dead owner reclaimed). A waiter prints one row naming the live holders; past waitMs the take answers ok false and prints an (:err :code buildCapTimeout ...) row naming them, never proceeds without the slot")
(schema Cap
  (:f ok Bool)
  (:f state String)
  (:f idxs (List Int64))
  (:f why String))

fn defaultLimit kind: String -> Int64
  (if (= kind "cold") 1 2)

fn ! rowInt text: String key: String -> (Option Int64)
  (match (stringIndexOf text key)
    ((none) (none))
    ((some i) (let [(rest (stringTrim (optionOr (stringSlice text (+ i (stringLength key)) (stringLength text)) "")))]
                (stringToInt64 (stringReplace (optionOr (listHead (stringSplit rest " ")) "") ")" ""))))) 

; (:m :ref BUILD-CONCURRENCY-CAP :do "the limit of one kind from the config text; a missing, non-numeric or below-one row is the default, so a typo never lifts the cap")
fn capLimit text: String kind: String -> Int64
  (match (rowInt text (str ":" kind " "))
    ((some n) (if (>= n 1) n (defaultLimit kind)))
    ((none) (defaultLimit kind)))

; (:m :ref BUILD-CONCURRENCY-CAP :do "how long a build waits for its slot: the :waitS row of buildCap.asn, 1800 s when absent or below one (the old cold-lock stall window), in ms")
fn ! waitMs root: String -> Int64
  (match (rowInt (resultOr (fileReadString (str (js/rootDir root) "/buildCap.asn")) "") ":waitS ")
    ((some n) (if (>= n 1) (* n 1000) 1800000))
    ((none) 1800000))

fn ! capPool root: String kind: String -> String
  (str (js/rootDir root) "/cap-" kind)

fn ! prepare! root: String kind: String -> Bool
  (let [(pool (capPool root kind))
        (n (capLimit (resultOr (fileReadString (str (js/rootDir root) "/buildCap.asn")) "") kind))
        (want (str "(:jobserver :tokens " (stringFromInt64 n) ")\n"))
        (cfg (str pool "/config.asn"))
        (_ (dirCreate (js/rootDir root)))
        (_ (dirCreate pool))
        (_ (dirCreate (str pool "/holders")))
        (_ (pruneHolders! root kind))]
    (if (= (resultOr (fileReadString cfg) "") want) true (ok? (fileWrite cfg want))))

; (:m :ref ADMIT-BUILD-PRIORITY :do "the holders dir of a cap pool is pruned of dead pids at every take: a SIGKILLed builder never ran its release, and node2 kept 13 holder files of dead builders in cap-cold/holders. Returns how many it removed; a name that is no pid is left alone")
fn ! pruneHolders! root: String kind: String -> Int64
  (let [(dir (str (capPool root kind) "/holders"))]
    (fold (fn [(n Int64) (f String)] -> Int64
            (let [(pid (optionOr (stringToInt64 f) 0))]
              (if (and (> pid 0) (not (js/alive? pid)))
                (match (pathRemove (str dir "/" f)) ((ok _) (+ n 1)) ((err _) n))
                n)))
          0 (resultOr (dirList dir) (list))))

; (:m :ref BUILD-CONCURRENCY-CAP :do "the holders a waiter names: the holder files whose pid still runs, a dead one is skipped so a SIGKILLed builder is not blamed")
fn ! holderRows root: String kind: String -> (List String)
  (let [(dir (str (capPool root kind) "/holders"))]
    (filter (fn [(r String)] -> Bool (not (stringEmpty? r)))
      (map (fn [(f String)] -> String
             (let [(pid (optionOr (stringToInt64 f) 0))]
               (if (and (> pid 0) (js/alive? pid))
                 (stringTrim (resultOr (fileReadString (str dir "/" f)) ""))
                 "")))
           (resultOr (dirList dir) (list)))))

fn ! holderPath root: String kind: String -> String
  (str (capPool root kind) "/holders/" (stringFromInt64 (procSelf)))

; (:m :ref BUILD-CONCURRENCY-CAP :do "no ps and no spawn: the parent of a pid from /proc/PID/stat (the text after the last closing parenthesis of the command name, third word), 0 where there is no /proc; so a holder that is an ancestor of the waiter is found even when the jobserver cannot spawn ps")
fn ! parentOf pid: Int64 -> Int64
  (let [(text (resultOr (fileReadString (str "/proc/" (stringFromInt64 pid) "/stat")) ""))
        (tail (match (listLast (stringSplit text ")")) ((some t) t) ((none) "")))]
    (optionOr (stringToInt64 (optionOr (listGet (stringSplit (stringTrim tail) " ") 1) "")) 0))

fn ! ancestorsOf pid: Int64 depth: Int64 -> (List Int64)
  (let [(p (parentOf pid))]
    (if (or (<= p 1) (<= depth 0)) (list) (cons p (ancestorsOf p (- depth 1)))))

; (:m :ref BUILD-CONCURRENCY-CAP :do "the live holders other than this process and its ancestors: what an open grant (the jobserver could not run ps, which a node under a task limit or a saturated process table does) must still wait for")
fn ! foreignHolders root: String kind: String -> (List Int64)
  (let [(me (procSelf))
        (up (ancestorsOf me 64))
        (dir (str (capPool root kind) "/holders"))]
    (filter (fn [(pid Int64)] -> Bool (and (> pid 0) (and (!= pid me) (and (not (listContains? up pid)) (js/alive? pid)))))
            (map (fn [(f String)] -> Int64 (optionOr (stringToInt64 f) 0)) (resultOr (dirList dir) (list)))))

fn ! waitRow! root: String kind: String key: String -> Bool
  (let [(_ (eprintln (str "(:buildCap :wait :kind \"" kind "\" :label \"" key "\" :holders (" (stringJoin (holderRows root kind) " ") ") :limit " (stringFromInt64 (capLimit (resultOr (fileReadString (str (js/rootDir root) "/buildCap.asn")) "") kind)) ")")))]
    true)

; (:m :ref BUILD-CONCURRENCY-CAP :do "the jobserver answers open when its ps snapshot failed, and then grants nothing: the e2e of two real cold builds on node2 (2026-12-03, in a systemd slice, a clang tree running) let the second build through while the first held the slot. An open answer waits for the live holders that are not ancestors (a process-liveness check, no spawn) and proceeds with a printed note only when there are none for 2 s, so the cap holds exactly when the machine is too loaded to run ps")
fn ! waitLoop! root: String kind: String key: String cls: String waitMs: Int64 t0: Int64 said: Bool -> js/Grant
  (let [(g (js/want (capPool root kind) cls key waitMs))
        (elapsed (/ (- (monotonicNs) t0) 1000000))
        (late (and (> waitMs 0) (> elapsed waitMs)))
        (foreign (if (= g.state "open") (foreignHolders root kind) (list)))]
    (cond
      ((and (= g.state "open") (listEmpty? foreign) (> elapsed 2000)) g)
      ((= g.state "open")
       (if (and late (not (listEmpty? foreign)))
         (js/Grant :state "expired" :idxs (list) :startNs t0)
         (let [(_ (if (or said (listEmpty? foreign)) true (waitRow! root kind key)))
               (_ (sleepMs (if (listEmpty? foreign) 500 1000)))]
           (waitLoop! root kind key cls waitMs t0 (or said (not (listEmpty? foreign)))))))
      ((!= g.state "wait") g)
      (late
       (let [(_ (js/dropTicket (capPool root kind) cls key))] (js/Grant :state "expired" :idxs (list) :startNs t0)))
      (else
       (let [(_ (if said true (waitRow! root kind key)))
             (_ (sleepMs (js/backoffMs t0)))]
         (waitLoop! root kind key cls waitMs t0 true))))); (:m :ref BUILD-CONCURRENCY-CAP :do "ok true only with a slot (ready), under an ancestor that holds one (inherit: a nested build never queues behind its own parent) or after the jobserver itself said it cannot be used (open, printed by the jobserver); expired and an unwritable pool are ok false")
fn ! takeBuildAs! root: String kind: String label: String cls: String waitMs: Int64 -> Cap
  (if (not (prepare! root kind))
    (let [(_ (eprintln (str "(:buildCap :note poolUnwritable :kind \"" kind "\" :pool \"" (capPool root kind) "\" :proceeding true)")))]
      (Cap :ok false :state "unwritable" :idxs (list) :why "the cap pool is not writable"))
    (let [(g (waitLoop! root kind label cls waitMs (monotonicNs) false))]
      (cond
        ((= g.state "expired")
         (let [(holders (stringJoin (holderRows root kind) " "))
               (_ (eprintln (str "(:err :code buildCapTimeout :kind \"" kind "\" :label \"" label "\" :waitMs " (stringFromInt64 waitMs) " :holders (" holders "))")))]
           (Cap :ok false :state "expired" :idxs (list) :why (str "waited " (stringFromInt64 waitMs) " ms for a " kind " build slot held by " holders))))
        (else
         (let [(_ (if (= g.state "open") (eprintln (str "(:buildCap :note jobserverOpen :kind \"" kind "\" :proceeding true)")) ()))
               (_ (if (or (= g.state "ready") (= g.state "open"))
                    (fileWrite (holderPath root kind) (str "(:holder :pid " (stringFromInt64 (procSelf)) " :label \"" label "\" :ns " (stringFromInt64 (monotonicNs)) ")"))
                    (ok ())))]
           (Cap :ok true :state g.state :idxs g.idxs :why ""))))))

fn ! releaseBuild! root: String kind: String c: Cap -> Bool
  (if (= c.state "adopt") true
   (let [(_ (pathRemove (holderPath root kind)))
        (_ (js/releaseIdxs (capPool root kind) c.idxs))]
    true))


; (:m :ref CAPCOLD-AFTER-KEY :do "a build whose content key is already in the store adopts it in seconds and builds nothing, so it must not queue behind a cold build: hit is asked first and only a miss claims the slot. A hit answers ok true state adopt with no token and no holder file, and releaseBuild! of it frees nothing; claiming first made an adopting build wait 25 min for a token it never needed")
fn ! takeBuildUnlessHit! root: String kind: String label: String cls: String waitMs: Int64 hit: (fn [] -> Bool) -> Cap
  (if (hit)
    (Cap :ok true :state "adopt" :idxs (list) :why "")
    (takeBuildAs! root kind label cls waitMs))

fn ! takeBuild! root: String kind: String label: String waitMs: Int64 -> Cap
  (takeBuildAs! root kind label "writer" waitMs)

; (:m :ref COLD-LOCK-MERGE-FIRST :do "the queue class of a build waiting for its slot: train outranks writer in the jobserver ticket order, so the merge train and the admissions are served before the builds of writers and workers (a waiter is never preempted, a holder runs to its end). Only train, writer and background are classes; anything else is writer, so a typo never lifts a build above the rest")
fn capClassOk cls: String -> String
  (if (listContains? (list "deploy" "merge" "admit" "train" "writer" "background") cls) cls "writer")

; (:m :ref ADMIT-BUILD-PRIORITY :do "a path segment of the root: /a/b/ contains /b/ whole, so admit worktrees under .../conductor/admit/ match and admitted does not")
fn segIn root: String seg: String -> Bool
  (stringContains? (str root "/") (str "/" seg "/"))

; (:m :ref ADMIT-BUILD-PRIORITY :do "the class of a build tree without any config: the deploy prebuild trees (basename deploy*, ~/wt/deploypre), the merge train worktree (basename asex-dev-train*) and the admission scratch trees (under conductor/admit/) are class deploy, merge and admit; any other root is writer. Workers and writers therefore queue behind all three for a cold slot, which node2 saw as every cap-cold token row class writer on 2026-12-04")
fn classByPath root: String -> String
  (let [(base (optionOr (listLast (stringSplit root "/")) ""))]
    (cond
      ((stringEmpty? root) "writer")
      ((stringStartsWith? base "deploy") "deploy")
      ((stringStartsWith? base "asex-dev-train") "merge")
      ((segIn root "admit") "admit")
      (else "writer")))

; (:m :ref COLD-LOCK-MERGE-FIRST :do "the class of a tree from buildCap.asn, no environment: the row (:buildCap :trainRoots (\"/p\" ...)) names the trees whose builds are merge or admit work (the dev clone and its admission scratch dirs) and every build whose root is one of them or below one is class train; a root outside the list, an empty root and a missing row are writer. A path matches whole segments, so /a/b never claims /a/bc")
fn classByRoots text: String root: String -> String
  (match (stringIndexOf text ":trainRoots")
    ((none) "writer")
    ((some i)
      (let [(rest (optionOr (stringSlice text i (stringLength text)) ""))
            (open (optionOr (stringIndexOf rest "(") (- 0 1)))
            (close (optionOr (stringIndexOf rest ")") (- 0 1)))
            (body (if (and (>= open 0) (> close open)) (optionOr (stringSlice rest (+ open 1) close) "") ""))
            (roots (filter (fn [(p String)] -> Bool (not (stringEmpty? p))) (map (fn [(p String)] -> String (stringReplace (stringTrim p) "\"" "")) (stringSplit body " "))))]
        (if (and (not (stringEmpty? root))
                 (not (listEmpty? (filter (fn [(p String)] -> Bool (or (= root p) (stringStartsWith? root (str p "/")))) roots))))
          "train"
          "writer"))))

; (:m :ref ADMIT-BUILD-PRIORITY :do "the path class (deploy, merge, admit) wins, then the configured :trainRoots, then writer: the class is derivable with no config row, so a node without buildCap.asn still ranks deploy over merge over admit over writer")
fn classOfRoot text: String root: String -> String
  (let [(p (classByPath root))]
    (if (= p "writer") (classByRoots text root) p))

fn ! classOf root: String tree: String -> String
  (classOfRoot (resultOr (fileReadString (str (js/rootDir root) "/buildCap.asn")) "") tree)
