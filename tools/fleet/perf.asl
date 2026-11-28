(module asl-tools/fleet/perf
  :x [attachPage! viewFrom! pageAttach Measure Run measure! parseTime parseStats fieldOf pctText compareRows perfRow splitArgs Opts parseOpts timeFlag main]
  :i [(asl-tools/fleet/run :a fr)])

; (:m :ref PERF-REPORT :do "asl perf FILE [opts] [-- args]: builds FILE once through the cached asl build, runs the executable once under /usr/bin/time (-l on macOS, -v on linux) inside fleet/run's bounded guard, and prints one (:perf ...) ASN row; -1 marks a field this build cannot report; the exit code is the program's own")
(schema Measure
  (:f cpuMs Int64)
  (:f rssKb Int64)
  (:f instr Int64))

(schema Run
  (:f wallMs Int64)
  (:f m Measure)
  (:f stats (List Int64))
  (:f exit Int64)
  (:f out String)
  (:f err String))

(schema Opts
  (:f top Int64)
  (:f page Int64)
  (:f minPct Int64)
  (:f from String)
  (:f file String)
  (:f exe String)
  (:f timeoutS Int64)
  (:f show Bool)
  (:f forward (List String))
  (:f progArgs (List String))
  (:f compare (List String))
  (:f error String))

fn quoted s: String -> String
  (str "\"" (stringReplace (stringReplace s "\\" "\\\\") "\"" "\\\"") "\"")

fn words line: String -> (List String)
  (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit (stringReplace line "\t" " ") " "))

fn msOf text: String -> Int64
  (match (stringToFloat64 text)
    ((some f) (optionOr (float64ToInt64 (+ (* f 1000.0) 0.5)) -1))
    ((none) -1))

; (:m :ref PERF-REPORT :do "the word before the first word equal to tag on a line, as ms")
fn secondsBefore line: String tag: String -> Int64
  (let [(ws (words line))
        (at (fold (fn [(acc Int64) (p (Pair Int64 String))] -> Int64 (if (and (< acc 0) (= (pairSecond p) tag)) (pairFirst p) acc)) -1 (enumerate ws)))]
    (if (< at 1) -1 (msOf (optionOr (listGet ws (- at 1)) ""))))

fn firstInt line: String -> Int64
  (optionOr (stringToInt64 (optionOr (listHead (words line)) "")) -1)

fn lastInt line: String -> Int64
  (optionOr (stringToInt64 (stringTrim (optionOr (listLast (stringSplit line ":")) ""))) -1)

fn lastMs line: String -> Int64
  (msOf (stringTrim (optionOr (listLast (stringSplit line ":")) "")))

fn lineWith lines: (List String) needle: String -> String
  (optionOr (listHead (filter (fn [(l String)] -> Bool (stringContains? l needle)) lines)) "")

fn sumMs a: Int64 b: Int64 -> Int64
  (if (or (< a 0) (< b 0)) -1 (+ a b))

; (:m :ref PERF-REPORT :do "the time block of /usr/bin/time: macOS -l prints '0.52 real 0.40 user 0.05 sys', 'N maximum resident set size' in bytes and 'N instructions retired'; linux -v prints 'User time (seconds): S', 'System time (seconds): S' and 'Maximum resident set size (kbytes): N'")
fn parseTime text: String -> Measure
  (let [(lines (stringSplit text "\n"))]
    (if (stringContains? text "Maximum resident set size (kbytes)")
      (Measure :cpuMs (sumMs (lastMs (lineWith lines "User time (seconds)")) (lastMs (lineWith lines "System time (seconds)")))
               :rssKb (lastInt (lineWith lines "Maximum resident set size (kbytes)"))
               :instr -1)
      (let [(realLine (lineWith lines " real "))
            (rss (firstInt (lineWith lines "maximum resident set size")))]
        (Measure :cpuMs (sumMs (secondsBefore realLine "user") (secondsBefore realLine "sys"))
                 :rssKb (if (< rss 0) -1 (/ rss 1024))
                 :instr (firstInt (lineWith lines "instructions retired"))))))

; (:m :ref PERF-REPORT :do "the runtime's counter line, as the rc soak tests read it: ':key N' anywhere in the text; -1 when absent")
fn fieldOf text: String key: String -> Int64
  (match (stringIndexOf text (str ":" key " "))
    ((none) -1)
    ((some at) (let [(rest (optionOr (stringSlice text (+ at (+ (stringLength key) 2)) (stringLength text)) ""))
                     (digits (optionOr (listHead (stringSplit (optionOr (listHead (stringSplit rest ")")) rest) " ")) ""))]
                 (optionOr (stringToInt64 (stringTrim (optionOr (listHead (stringSplit digits "\n")) ""))) -1))))

; (:m :ref PERF-REPORT :do "allocs, bytes, live-at-exit of an rc stats build: allocs = fresh + reused + large, live = fresh + reused - freed")
fn parseStats text: String -> (List Int64)
  (let [(fresh (fieldOf text "fresh"))
        (reused (max 0 (fieldOf text "reused")))
        (large (max 0 (fieldOf text "large")))
        (freed (max 0 (fieldOf text "freed")))
        (bytes (fieldOf text "bytes"))]
    (if (< fresh 0)
      (list -1 -1 -1)
      (list (+ fresh (+ reused large)) bytes (- (+ fresh reused) freed))))

fn num n: Int64 -> String
  (stringFromInt64 n)

fn perfRow file: String wallMs: Int64 m: Measure stats: (List Int64) exit: Int64 -> String
  (str "(:perf :file " (quoted file) " :wallMs " (num wallMs) " :cpuMs " (num m.cpuMs) " :rssKb " (num m.rssKb) " :instr " (num m.instr)
       " :allocs " (num (optionOr (listGet stats 0) -1)) " :bytes " (num (optionOr (listGet stats 1) -1)) " :liveAtExit " (num (optionOr (listGet stats 2) -1))
       " :exit " (num exit) ")")

fn timeFlag -> String
  (if (fileExists? "/proc/self/status") "-v" "-l")

fn splitArgs args: (List String) -> (Pair (List String) (List String))
  (let [(at (fold (fn [(acc Int64) (p (Pair Int64 String))] -> Int64 (if (and (< acc 0) (= (pairSecond p) "--")) (pairFirst p) acc)) -1 (enumerate args)))]
    (if (< at 0) (pair args (list)) (pair (listTake args at) (listDrop args (+ at 1)))))

; (:m :ref PERF-REPORT-FIX :do "a numeric flag whose value is missing or not a number is a usage error naming the flag, never a silent default")
fn numOpt a: String more: (List String) o: Opts set: (fn [Opts Int64] -> Opts) -> Opts
  (match (stringToInt64 (optionOr (listHead more) ""))
    ((some n) (parseOpts (listDrop more 1) (set o n)))
    ((none) (with o :error (str a " needs a number, got " (optionOr (listHead more) "(nothing)")))))

fn parseOpts args: (List String) o: Opts -> Opts
  (match (listHead args)
    ((none) o)
    ((some a)
      (let [(more (optionOr (listTail args) (list)))]
        (cond
          ((= a "--timeout") (numOpt a more o (fn [(o2 Opts) (n Int64)] -> Opts (with o2 :timeoutS n))))
          ((= a "--exe") (parseOpts (listDrop more 1) (with o :exe (optionOr (listHead more) ""))))
          ((= a "--top") (numOpt a more o (fn [(o2 Opts) (n Int64)] -> Opts (with o2 :top n))))
          ((= a "--page") (numOpt a more o (fn [(o2 Opts) (n Int64)] -> Opts (with o2 :page n))))
          ((= a "--min-pct") (numOpt a more o (fn [(o2 Opts) (n Int64)] -> Opts (with o2 :minPct n))))
          ((= a "--from") (parseOpts (listDrop more 1) (with o :from (optionOr (listHead more) ""))))
          ((= a "--show") (parseOpts more (with o :show true)))
          ((= a "--compare") (with o :compare more))
          ((= a "--profile") (parseOpts (listDrop more 1) (with o :forward (listAppend o.forward (list a (optionOr (listHead more) ""))))))
          ((stringStartsWith? a "--alloc-profile") (parseOpts more (with o :forward (listAppend o.forward (list a)))))
          ((stringStartsWith? a "--profile=") (parseOpts more (with o :forward (listAppend o.forward (list a)))))
          ((stringStartsWith? a "-") (with o :error (str "unknown option " a)))
          ((stringEmpty? o.file) (parseOpts more (with o :file a)))
          (else (with o :error (str "unexpected argument " a)))))))

fn pctText a: Int64 b: Int64 -> String
  (cond
    ((or (< a 0) (< b 0)) "n/a")
    ((= a 0) (if (= b 0) "0.0%" "n/a"))
    (else
      (let [(diff (- b a))
            (mag (/ (* (if (< diff 0) (- 0 diff) diff) 1000) a))]
        (str (if (< diff 0) "-" "+") (num (/ mag 10)) "." (num (mod mag 10)) "%"))))

fn rowText text: String -> String
  (optionOr (listHead (filter (fn [(l String)] -> Bool (stringStartsWith? (stringTrim l) "(:perf ")) (stringSplit text "\n"))) "")

fn compareRows a: String b: String aName: String bName: String -> String
  (let [(keys (list "wallMs" "cpuMs" "rssKb" "instr" "allocs" "bytes" "liveAtExit"))]
    (str "(:perfCompare :a " (quoted aName) " :b " (quoted bName)
         (stringJoin (map (fn [(k String)] -> String (str " :" k " " (quoted (pctText (fieldOf a k) (fieldOf b k))))) keys) "")
         ")"))

fn ! compareFiles! files: (List String) -> (Result Int64 String)
  (let [(an (optionOr (listGet files 0) "")) (bn (optionOr (listGet files 1) ""))]
    (if (or (stringEmpty? an) (stringEmpty? bn))
      (err "(:perf :status :failed :error ERR_USAGE :message \"usage: asl perf --compare A.asn B.asn\")")
      (match (fileReadString an)
        ((err e) (err (str "(:perf :status :failed :error ERR_IO :message " (quoted e) ")")))
        ((ok at) (match (fileReadString bn)
                   ((err e) (err (str "(:perf :status :failed :error ERR_IO :message " (quoted e) ")")))
                   ((ok bt) (let [(ra (rowText at)) (rb (rowText bt))]
                              (if (or (stringEmpty? ra) (stringEmpty? rb))
                                (err "(:perf :status :failed :error ERR_NOROW :message \"a compared file holds no (:perf ...) row\")")
                                (do (println (compareRows ra rb an bn)) (ok 0))))))))))

fn rows text: String prefix: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringStartsWith? (stringTrim l) prefix)) (stringSplit text "\n"))

; (:m :ref PERF-REPORT :do "attached profile rows page like asl lint --perf: rows below minPct (a row without :pct is kept) are hidden, the rest sort by :pct descending, top rows per page, and a (:perfAttach :shown :total :page :pages :hidden :hiddenPct) footer closes the page, its :next naming the saved table so page 2 needs no rerun; nothing is printed when no row was attached")
fn pageAttach attached: (List String) top: Int64 page: Int64 minPct: Int64 saved: String -> (List String)
  (if (listEmpty? attached)
    (list)
    (let [(size (if (> top 0) top 20))
          (pg (if (> page 0) page 1))
          (kept (filter (fn [(l String)] -> Bool (let [(p (fieldOf l "pct"))] (or (< p 0) (>= p minPct)))) attached))
          (sorted (listSortBy (fn [(l String)] -> Int64 (- 0 (fieldOf l "pct"))) kept))
          (pages (max 1 (/ (+ (listLength sorted) (- size 1)) size)))
          (shown (listTake (listDrop sorted (* (- pg 1) size)) size))]
      (listAppend shown (list (str "(:perfAttach :shown " (num (listLength shown)) " :total " (num (listLength sorted)) " :page " (num pg) " :pages " (num pages) " :hidden " (num (- (listLength attached) (listLength sorted))) " :hiddenPct " (num (/ (* 100 (- (listLength attached) (listLength sorted))) (listLength attached)))
                                   (if (< pg pages) (str " :next \"asl perf --from " saved " --page " (num (+ pg 1)) " --top " (num size) " --min-pct " (num minPct) "\"") "") ")")))))

fn attachRows text: String -> (List String)
  (map stringTrim (listAppend (rows text "(:allocProfile") (rows text "(:profile")))

fn ioErr e: String -> String
  (str "(:perf :status :failed :error ERR_IO :message " (quoted e) ")")

fn ! printPage! lines: (List String) -> Int64
  (fold (fn [(n Int64) (l String)] -> Int64 (do (println l) (+ n 1))) 0 lines)

; (:m :ref PERF-REPORT-FIX :do "the attached rows are saved whole before the first page prints, so --from FILE pages the same table without a rerun; a failed save is an error, not a page whose :next points nowhere")
fn ! attach! text: String o: Opts -> (Result Int64 String)
  (match (attachPage! text o)
    ((err e) (err e))
    ((ok lines) (ok (printPage! lines))))

fn ! attachPage! text: String o: Opts -> (Result (List String) String)
  (let [(all (attachRows text))
        (saved (str ".asl/cache/perf/" (stringReplace (if (stringEmpty? o.file) o.exe o.file) "/" "_") ".attach.asn"))]
    (if (listEmpty? all)
      (ok (list))
      (match (dirCreate ".asl/cache/perf")
        ((err e) (err (ioErr e)))
        ((ok _) (match (fileWrite saved (str (stringJoin all "\n") "\n"))
                  ((err e) (err (ioErr e)))
                  ((ok _) (ok (pageAttach all o.top o.page o.minPct saved))))))))

fn ! viewFrom! o: Opts -> (Result Int64 String)
  (match (fileReadString o.from)
    ((err e) (err (ioErr e)))
    ((ok text) (let [(all (attachRows text))]
                 (if (listEmpty? all)
                   (err (str "(:perf :status :failed :error ERR_NOROW :message " (quoted (str o.from " holds no (:profile ...) or (:allocProfile ...) row")) ")"))
                   (ok (printPage! (pageAttach all o.top o.page o.minPct o.from)))))))

fn ! buildExe! file: String -> (Result String String)
  (let [(out (str ".asl/cache/perf/" (stringReplace file "/" "_") ".bin"))
        (_ (dirCreate ".asl/cache/perf"))
        (cli (fr/nativeCli!))
        (d (fr/runOneLimited (fr/job (list cli "build" file "-o" out) "." (fr/childEnv (list))) (fr/limits 1800 64)))]
    (if (= d.exit 0) (ok out) (err (str "(:perf :status :failed :error ERR_BUILD :exit " (num d.exit) " :message " (quoted d.out) ")"))))

; (:m :ref PERF-REPORT :do "one bounded run of exe under /usr/bin/time: wall from the monotonic clock around the spawn, cpu and rss from the time block, allocs from the runtime counter line when the build prints it")
fn ! measure! exe: String args: (List String) timeoutS: Int64 -> Run
  (let [(t0 (monotonicNs))
        (r (fr/runGuarded (listAppend (list "/usr/bin/time" (timeFlag) exe) args) "." (fr/childEnv (list "ASL_RC_STATS=1")) (fr/limits timeoutS 64)))
        (wall (/ (- (monotonicNs) t0) 1000000))]
    (Run :wallMs wall :m (parseTime r.stderr) :stats (parseStats (str r.stdout "\n" r.stderr)) :exit r.exitCode :out r.stdout :err r.stderr))

fn ! runOnce! o: Opts exe: String -> (Result Int64 String)
  (let [(r (measure! exe (listAppend o.forward o.progArgs) o.timeoutS))]
    (do (if o.show (do (print r.out) (eprintln r.err)) ())
        (println (perfRow o.file r.wallMs r.m r.stats r.exit))
        (match (attach! (str r.out "\n" r.err) o)
          ((err e) (err e))
          ((ok _) (ok r.exit)))))


fn ! main args: (List String) -> (Result Int64 String)
  (let [(sp (splitArgs args))
        (o (parseOpts (pairFirst sp) (Opts :top 20 :page 1 :minPct 0 :from "" :file "" :exe "" :timeoutS 600 :show false :forward (list) :progArgs (pairSecond sp) :compare (list) :error "")))]
    (cond
      ((!= (listLength o.compare) 0) (compareFiles! o.compare))
      ((and (stringEmpty? o.error) (not (stringEmpty? o.from))) (viewFrom! o))
      ((not (stringEmpty? o.error)) (err (str "(:perf :status :failed :error ERR_USAGE :message " (quoted o.error) ")")))
      ((and (stringEmpty? o.file) (stringEmpty? o.exe)) (err "(:perf :status :failed :error ERR_USAGE :message \"usage: asl perf FILE [--timeout S] [--exe PATH] [--show] [-- args] | asl perf --compare A.asn B.asn\")"))
      ((not (stringEmpty? o.exe)) (runOnce! (with o :file (if (stringEmpty? o.file) o.exe o.file)) o.exe))
      (else (match (buildExe! o.file)
              ((err e) (err e))
              ((ok exe) (runOnce! o exe))))))
