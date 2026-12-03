(module asl-tools/fleet/buildCap
  :x [Cap capLimit capPool takeBuild! releaseBuild! holderRows defaultLimit prepare! waitMs]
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
        (_ (dirCreate (str pool "/holders")))]
    (if (= (resultOr (fileReadString cfg) "") want) true (ok? (fileWrite cfg want))))

; (:m :ref BUILD-CONCURRENCY-CAP :do "the holders a waiter names: the holder files whose pid still runs, a dead one is skipped so a SIGKILLed builder is not blamed")
fn ! holderRows root: String kind: String -> (List String)
  (let [(dir (str (capPool root kind) "/holders"))]
    (filter (fn [(r String)] -> Bool (not (stringEmpty? r)))
      (map (fn [(f String)] -> String
             (let [(pid (optionOr (stringToInt64 f) 0))]
               (if (and (> pid 0) (resultOr (procAlive? pid) false))
                 (stringTrim (resultOr (fileReadString (str dir "/" f)) ""))
                 "")))
           (resultOr (dirList dir) (list)))))

fn ! holderPath root: String kind: String -> String
  (str (capPool root kind) "/holders/" (stringFromInt64 (procSelf)))

fn ! waitLoop! root: String kind: String key: String waitMs: Int64 t0: Int64 said: Bool -> js/Grant
  (let [(g (js/want (capPool root kind) "writer" key waitMs))]
    (cond
      ((!= g.state "wait") g)
      ((and (> waitMs 0) (> (/ (- (monotonicNs) t0) 1000000) waitMs))
       (let [(_ (js/dropTicket (capPool root kind) "writer" key))] (js/Grant :state "expired" :idxs (list) :startNs t0)))
      (else
       (let [(_ (if said () (eprintln (str "(:buildCap :wait :kind \"" kind "\" :label \"" key "\" :holders (" (stringJoin (holderRows root kind) " ") ") :limit " (stringFromInt64 (capLimit (resultOr (fileReadString (str (js/rootDir root) "/buildCap.asn")) "") kind)) ")"))))
             (_ (sleepMs (js/backoffMs t0)))]
         (waitLoop! root kind key waitMs t0 true)))))

; (:m :ref BUILD-CONCURRENCY-CAP :do "ok true only with a slot (ready), under an ancestor that holds one (inherit: a nested build never queues behind its own parent) or after the jobserver itself said it cannot be used (open, printed by the jobserver); expired and an unwritable pool are ok false")
fn ! takeBuild! root: String kind: String label: String waitMs: Int64 -> Cap
  (if (not (prepare! root kind))
    (let [(_ (eprintln (str "(:buildCap :note poolUnwritable :kind \"" kind "\" :pool \"" (capPool root kind) "\" :proceeding true)")))]
      (Cap :ok false :state "unwritable" :idxs (list) :why "the cap pool is not writable"))
    (let [(g (waitLoop! root kind label waitMs (monotonicNs) false))]
      (cond
        ((= g.state "expired")
         (let [(holders (stringJoin (holderRows root kind) " "))
               (_ (eprintln (str "(:err :code buildCapTimeout :kind \"" kind "\" :label \"" label "\" :waitMs " (stringFromInt64 waitMs) " :holders (" holders "))")))]
           (Cap :ok false :state "expired" :idxs (list) :why (str "waited " (stringFromInt64 waitMs) " ms for a " kind " build slot held by " holders))))
        (else
         (let [(_ (if (= g.state "ready")
                    (fileWrite (holderPath root kind) (str "(:holder :pid " (stringFromInt64 (procSelf)) " :label \"" label "\" :ns " (stringFromInt64 (monotonicNs)) ")"))
                    (ok ())))]
           (Cap :ok true :state g.state :idxs g.idxs :why ""))))))

fn ! releaseBuild! root: String kind: String c: Cap -> Bool
  (let [(_ (pathRemove (holderPath root kind)))
        (_ (js/releaseIdxs (capPool root kind) c.idxs))]
    true)
