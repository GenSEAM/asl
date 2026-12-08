(module asl-tools/coord/opsView
  :x [buildRows! pageRows main]
  :i [(asl-tools/coord/automation :a au)
      (asl-tools/coord/journal :a cj)
      (asl-tools/coord/store :a st)
      (asl-tools/coord/heal :a hl)
      (asl-tools/fleet/run :a fr)
      (asl-syntax/asl/asn :a asn)])

; (:m :ref OPS-STATUS-VIEW :do "one page over the conductor store: automation state, holds by owner, thresholds with source, lands per lane, written->landed p50, load, blocked, watchers, deploy lag")
(schema Cond
  (:f id String) (:f st String) (:f await String) (:f sig String) (:f since Int64) (:f lane String))

fn n i: Int64 -> String
  (stringFromInt64 i)

fn nowMs -> Int64
  (/ (nowNs) 1000000)

fn after s: String key: String -> String
  (match (stringIndexOf s key)
    ((none) "")
    ((some i) (optionOr (stringSlice s (+ i (stringLength key)) (stringLength s)) "")))

fn tokAfter s: String key: String -> String
  (match (stringIndexOf s (str key " "))
    ((none) "")
    ((some i)
      (let [(rest (optionOr (stringSlice s (+ i (stringLength key) 1) (stringLength s)) ""))]
        (stringReplace (optionOr (listHead (stringSplit rest " ")) "") ")" ""))))

fn quotedAfter s: String key: String -> String
  (let [(rest (after s (str key " \"")))]
    (optionOr (listHead (stringSplit rest "\"")) ""))

fn stripColon k: String -> String
  (if (stringStartsWith? k ":") (optionOr (stringSlice k 1 (stringLength k)) "") k)

fn shellQuote s: String -> String
  (str "'" (stringReplace s "'" "'\\''") "'")

fn ageS at: Int64 now: Int64 -> Int64
  (if (<= at 0) -1 (/ (- now at) 1000))

fn centiText c: Int64 -> String
  (if (< c 0) "unknown" (str (n (/ c 100)) "." (n (mod c 100))))

fn rankOf xs: (List Int64) percent: Int64 -> Int64
  (let [(sorted (listSort xs)) (count (listLength sorted))]
    (if (= count 0) 0 (optionOr (listGet sorted (max 0 (- (/ (+ (* count percent) 99) 100) 1))) 0)))

fn parseCond raw: String -> (Option Cond)
  (match (st/rowFields raw "cu")
    ((err _) (none))
    ((ok fs)
      (let [(id (st/textField fs "id"))]
        (if (stringEmpty? id) (none)
          (some (Cond :id id :st (st/textField fs "st") :await (st/textField fs "await")
                      :sig (st/textField fs "sig") :since (st/intField fs "since") :lane (st/textField fs "lane")))))))

fn ! readCond dir: String name: String -> (List Cond)
  (if (stringEndsWith? name ".asn")
    (match (parseCond (resultOr (fileReadString (str dir "/cond/" name)) ""))
      ((some c) (list c))
      ((none) (list)))
    (list))

fn ! readConds! dir: String -> (List Cond)
  (match (dirList (str dir "/cond"))
    ((err _) (list))
    ((ok names) (listFlatMap (fn [(name String)] -> (List Cond) (readCond dir name)) (listSort names))))

fn ! journalLines! dir: String -> (List String)
  (cj/tolerant (resultOr (fileReadString (str dir "/journal.asn")) ""))

fn lastAuto lines: (List String) id: String -> (Option String)
  (listLast (filter (fn [(l String)] -> Bool (and (stringStartsWith? l "(:auto ") (stringContains? l (str " :id " (st/q id) " ")))) lines))

fn autoAct line: String -> String
  (quotedAfter line ":act")

fn autoAt line: String -> Int64
  (optionOr (stringToInt64 (tokAfter line ":at")) -1)

fn stateOf r: au/AutoRow -> String
  (let [(d (au/decide? r))] (if (= d "act") "on" d))

fn automationRows reg: au/Registry lines: (List String) now: Int64 -> (List String)
  (map (fn [(r au/AutoRow)] -> String
         (let [(last (lastAuto lines r.id))]
           (str "(:automation :id " (st/q r.id) " :state " (stateOf r)
                " :last " (match last ((some l) (st/q (autoAct l))) ((none) "none"))
                " :age " (match last ((some l) (n (ageS (autoAt l) now))) ((none) "-1")) ")")))
       reg.rows)

fn registryErrorRows reg: au/Registry -> (List String)
  (map (fn [(e au/Err)] -> String
         (str "(:registryError :kind " (st/q e.kind) " :file " (st/q e.file) " :key " (st/q e.key) " :msg " (st/q e.msg) ")"))
       reg.errs)

fn holdRest sig: String -> String
  (after sig "hold: ")

fn holdOwner sig: String -> String
  (match (stringIndexOf (holdRest sig) ": ")
    ((none) (holdRest sig))
    ((some i) (optionOr (stringSlice (holdRest sig) 0 i) "")))

fn holdWhy sig: String -> String
  (match (stringIndexOf (holdRest sig) ": ")
    ((none) "")
    ((some i) (optionOr (stringSlice (holdRest sig) (+ i 2) (stringLength (holdRest sig))) "")))

fn explained? lines: (List String) id: String -> Bool
  (listAny? (fn [(l String)] -> Bool (stringStartsWith? l (str "(:hold :unit " (st/q id) " "))) lines)

fn holdRows conds: (List Cond) lines: (List String) now: Int64 -> (List String)
  (listFlatMap (fn [(c Cond)] -> (List String)
                 (if (and (= c.st "blocked") (= c.await "hold"))
                   (if (explained? lines c.id)
                     (list (str "(:hold :unit " (st/q c.id) " :owner " (st/q (holdOwner c.sig)) " :why " (st/q (holdWhy c.sig))
                                " :since " (n c.since) " :ageS " (n (ageS c.since now)) ")"))
                     (list (str "(:unexplainedHold :unit " (st/q c.id) ")")))
                   (list)))
               conds)

fn automationThresholds reg: au/Registry -> (List String)
  (listFlatMap (fn [(r au/AutoRow)] -> (List String)
                 (map (fn [(p (Pair String String))] -> String
                        (str "(:threshold :name " (st/q (str r.id "." (stripColon (pairFirst p)))) " :value " (st/q (pairSecond p)) " :source \"automation.asn\")"))
                      r.thresholds))
               reg.rows)

fn numericField? f: asn/AsnField -> Bool
  (match f.val
    ((asn/asnInt _) true)
    ((asn/asnFloat _) true)
    (_ false))

fn numText v: asn/AsnValue -> String
  (match v
    ((asn/asnInt lex) lex)
    ((asn/asnFloat lex) lex)
    (_ ""))

fn thresholdName tag: String key: String -> String
  (if (stringEmpty? tag) (stripColon key) (str tag "." (stripColon key)))

fn thresholdRow tag: String f: asn/AsnField -> String
  (str "(:threshold :name " (st/q (thresholdName tag f.key)) " :value " (st/q (numText f.val)) " :source \"ladder.asn\")")

fn ladderFormThresholds v: asn/AsnValue -> (List String)
  (match v
    ((asn/asnTagged tag fields _) (map (fn [(f asn/AsnField)] -> String (thresholdRow (stripColon tag) f)) (filter numericField? fields)))
    ((asn/asnRec fields) (map (fn [(f asn/AsnField)] -> String (thresholdRow "" f)) (filter numericField? fields)))
    (_ (list)))

fn ! ladderThresholds! dir: String -> (List String)
  (match (asn/asnReadForms (resultOr (fileReadString (str dir "/ladder.asn")) ""))
    ((err e) (list (str "(:ladderError :why " (st/q e) ")")))
    ((ok forms) (listFlatMap ladderFormThresholds forms)))

fn inWindow? line: String now: Int64 -> Bool
  (match (stringToInt64 (tokAfter line ":at"))
    ((none) false)
    ((some t) (and (> t 0) (>= t (- now (* 24 3600 1000))))))

fn landRows lines: (List String) now: Int64 -> (List String)
  (let [(win (filter (fn [(l String)] -> Bool (inWindow? l now)) lines))
        (train (listCount (fn [(l String)] -> Bool (and (stringStartsWith? l "(:t ") (stringContains? l " :to merged "))) win))
        (batch (listCount (fn [(l String)] -> Bool (stringStartsWith? l "(:batchLand :unit ")) win))
        (operator (listCount (fn [(l String)] -> Bool (stringStartsWith? l "(:operatorLand ")) win))]
    (list (str "(:lands :lane train :n " (n train) ")")
          (str "(:lands :lane batch :n " (n batch) ")")
          (str "(:lands :lane operator :n " (n operator) ")")))

fn lastWriteBefore lines: (List String) id: String before: Int64 -> (Option Int64)
  (let [(writes (filter (fn [(l String)] -> Bool
                          (and (stringStartsWith? l (str "(:t :unit " (st/q id) " "))
                               (and (stringContains? l " :stage write ")
                                    (and (stringContains? l " :to gating ")
                                         (match (stringToInt64 (tokAfter l ":at"))
                                           ((some t) (< t before))
                                           ((none) false))))))
                        lines))]
    (match (listLast writes)
      ((none) (none))
      ((some l) (stringToInt64 (tokAfter l ":at")))))

fn writtenToLanded lines: (List String) now: Int64 -> String
  (let [(merged (filter (fn [(l String)] -> Bool (and (stringStartsWith? l "(:t ") (and (stringContains? l " :to merged ") (inWindow? l now)))) lines))
        (deltas (listFlatMap (fn [(l String)] -> (List Int64)
                               (let [(id (quotedAfter l ":unit"))]
                                 (match (stringToInt64 (tokAfter l ":at"))
                                   ((none) (list))
                                   ((some t)
                                     (match (lastWriteBefore lines id t)
                                       ((none) (list))
                                       ((some w) (list (- t w))))))))
                             merged))]
    (str "(:writtenToLanded :p50 " (n (rankOf deltas 50)) " :n " (n (listLength deltas)) ")"))

fn ! loadRow -> String
  (let [(text (cond ((fileExists? "/proc/loadavg") (resultOr (fileReadString "/proc/loadavg") ""))
                    (else (resultOr (fr/shellOut "sysctl -n vm.loadavg" 5000) ""))))
        (centi (fr/loadCenti text))
        (cores (resultOr (cpuCount) 0))]
    (str "(:load :load1 " (centiText centi) " :cores " (n cores) ")"))

fn blockedRows conds: (List Cond) now: Int64 -> (List String)
  (listFlatMap (fn [(c Cond)] -> (List String)
                 (if (and (= c.st "blocked") (and (> c.since 0) (> (- now c.since) (* 30 60 1000))))
                   (list (str "(:blocked :unit " (st/q c.id) " :class " (st/q (hl/classOf c.st c.await c.sig)) " :ageS " (n (ageS c.since now)) ")"))
                   (list)))
               conds)

fn ! watchersRow -> String
  (match (fr/shellOut "pgrep -f '[n]2doc-' || true" 5000)
    ((err e) (str "(:watchers :n unknown :why " (st/q e) ")"))
    ((ok out) (str "(:watchers :n " (n (listLength (filter (fn [(l String)] -> Bool (not (stringEmpty? (stringTrim l)))) (stringLines out)))) ")")))

fn ! gitHead repo: String -> String
  (match (fr/shellOut (str "git -C " (shellQuote repo) " rev-parse HEAD") 5000)
    ((err _) "")
    ((ok out) (stringTrim out)))

fn ! gitBehind dev: String csha: String dsha: String -> Int64
  (match (fr/shellOut (str "git -C " (shellQuote dev) " rev-list --count " (shellQuote (str csha ".." dsha))) 5000)
    ((err _) -1)
    ((ok out) (optionOr (stringToInt64 (stringTrim out)) -1)))

fn ! deployLagRow dir: String -> String
  (let [(repo (stringTrim (resultOr (fileReadString (str dir "/repo.path")) "")))
        (dev (stringTrim (resultOr (fileReadString (str dir "/devRepo.path")) "")))]
    (if (or (stringEmpty? repo) (stringEmpty? dev))
      "(:deployLag :known false)"
      (let [(csha (gitHead repo)) (dsha (gitHead dev))]
        (if (or (stringEmpty? csha) (stringEmpty? dsha))
          "(:deployLag :known false)"
          (str "(:deployLag :conductorSha " (st/q csha) " :devSha " (st/q dsha) " :behind " (n (gitBehind dev csha dsha)) ")")))))

fn ! buildRows! dir: String now: Int64 -> (List String)
  (let [(lines (journalLines! dir))
        (conds (readConds! dir))
        (reg (au/load (str dir "/automation.asn") (resultOr (fileReadString (str dir "/automation.asn")) "")))]
    (listAppend
      (listAppend
        (listAppend
          (listAppend (automationRows reg lines now) (registryErrorRows reg))
          (holdRows conds lines now))
        (listAppend (automationThresholds reg) (ladderThresholds! dir)))
      (listAppend
        (listAppend
          (landRows lines now)
          (list (writtenToLanded lines now)))
        (listAppend
          (list (loadRow))
          (listAppend
            (blockedRows conds now)
            (listAppend
              (list (watchersRow))
              (list (deployLagRow dir))))))))

fn pageRows rows: (List String) top: Int64 page: Int64 saved: String -> (List String)
  (let [(size (if (> top 0) top 20))
        (pg (if (> page 0) page 1))
        (total (listLength rows))
        (pages (max 1 (/ (+ total (- size 1)) size)))
        (shown (listTake (listDrop rows (* (- pg 1) size)) size))
        (hidden (- total (listLength shown)))
        (hiddenPct (if (= total 0) 0 (/ (* 100 hidden) total)))
        (nextCmd (if (< pg pages)
                   (str "asl run asl/tools/coord/opsView.asl --from " saved " --page " (n (+ pg 1)) " --top " (n size))
                   ""))]
    (listAppend shown
      (list (str "(:opsView :shown " (n (listLength shown)) " :total " (n total) " :page " (n pg) " :pages " (n pages)
                 " :hidden " (n hidden) " :hiddenPct " (n hiddenPct)
                 (if (stringEmpty? nextCmd) "" (str " :next " (st/q nextCmd))) ")"))))

fn ! printLines! lines: (List String) -> Unit
  (match (listHead lines)
    ((none) ())
    ((some l) (do (println l) (printLines! (optionOr (listTail lines) (list))))))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(store (st/opt args "store" ""))
        (from (st/opt args "from" ""))
        (top (st/intOpt args "top" 20))
        (page (st/intOpt args "page" 1))]
    (cond
      ((not (stringEmpty? from))
        (match (fileReadString from)
          ((err e) (do (eprintln (str "(:opsView :error :why " (st/q (str "from " from ": " e)) ")")) (ok 2)))
          ((ok text)
            (let [(rows (filter (fn [(l String)] -> Bool (not (stringEmpty? (stringTrim l)))) (stringLines text)))]
              (do (printLines! (pageRows rows top page from)) (ok 0))))))
      ((stringEmpty? store)
        (do (eprintln "usage: asl run asl/tools/coord/opsView.asl --store DIR [--top N] [--page K] | --from FILE [--top N] [--page K]") (ok 2)))
      (else
        (let [(rows (buildRows! store (nowMs)))
              (saved (str store "/opsView.asn"))]
          (match (fileWrite saved (str (stringJoin rows "\n") "\n"))
            ((err e) (do (eprintln (str "(:opsView :error :why " (st/q (str "write " saved ": " e)) ")")) (ok 2)))
            ((ok _) (do (printLines! (pageRows rows top page saved)) (ok 0))))))))
