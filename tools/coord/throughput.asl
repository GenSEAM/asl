(module asl-tools/coord/throughput
  :x [ProviderDay dailyByProvider renderProviderDay cacheShareOf UnitDay unitsByDay renderUnitDay run errorRow main]
  :i [(aslGateway/usageLedger :a ul) (asl-tools/coord/store :a st)])

; (:m :ref THROUGHPUT-DAILY :do "one row per UTC day and provider, read from the gateway ledger without writing it: calls, ok, 429s, token sums and the cached share of input tokens")
(schema ProviderDay
  (:f day String)
  (:f provider String)
  (:f calls Int64)
  (:f ok Int64)
  (:f rate429 Int64)
  (:f inTokens Int64)
  (:f cachedTokens Int64)
  (:f outTokens Int64)
  (:f cacheShare Float64))

fn cacheShareOf inTok: Int64 cached: Int64 -> Float64
  (if (= inTok 0) 0.0 (/ (int64ToFloat64 cached) (int64ToFloat64 inTok)))

fn okOutcome? outcome: String -> Bool
  (= outcome "ok")

fn rate429Outcome? outcome: String -> Bool
  (or (stringContains? outcome "429") (stringContains? (stringLower outcome) "rate"))

fn keyOf r: ul/CallRow -> String
  (str (ul/dayKeyOf r.atMs) "|" r.provider)

fn bumpRow r: ul/CallRow d: ProviderDay -> ProviderDay
  (with d
    :calls (+ d.calls 1)
    :ok (+ d.ok (if (okOutcome? r.outcome) 1 0))
    :rate429 (+ d.rate429 (if (rate429Outcome? r.outcome) 1 0))
    :inTokens (+ d.inTokens r.inTokens)
    :cachedTokens (+ d.cachedTokens r.cachedTokens)
    :outTokens (+ d.outTokens r.outTokens)
    :cacheShare (cacheShareOf (+ d.inTokens r.inTokens) (+ d.cachedTokens r.cachedTokens)))

fn indexOfKey rows: (List ProviderDay) key: String i: Int64 -> (Option Int64)
  (match (listHead rows)
    ((none) (none))
    ((some x) (if (= (str x.day "|" x.provider) key) (some i) (indexOfKey (optionOr (listTail rows) (list)) key (+ i 1)))))

fn replaceAt rows: (List ProviderDay) idx: Int64 i: Int64 row: ProviderDay -> (List ProviderDay)
  (match (listHead rows)
    ((none) (list))
    ((some x) (cons (if (= i idx) row x) (replaceAt (optionOr (listTail rows) (list)) idx (+ i 1) row))))

fn freshDay r: ul/CallRow -> ProviderDay
  (ProviderDay :day (ul/dayKeyOf r.atMs) :provider r.provider :calls 0 :ok 0 :rate429 0
    :inTokens 0 :cachedTokens 0 :outTokens 0 :cacheShare 0.0)

fn step acc: (List ProviderDay) r: ul/CallRow -> (List ProviderDay)
  (let [(key (keyOf r))]
    (match (indexOfKey acc key 0)
      ((some i) (replaceAt acc i 0 (bumpRow r (optionOr (listGet acc i) (freshDay r)))))
      ((none) (listAppend acc (list (bumpRow r (freshDay r)))))))

; (:m :ref THROUGHPUT-DAILY :do "rows grouped by ul/dayKeyOf atMs and provider, sorted by day then provider")
fn dailyByProvider rows: (List ul/CallRow) -> (List ProviderDay)
  (listSortBy (fn [(d ProviderDay)] -> String (str d.day "|" d.provider)) (fold step (list) rows))

fn asnStr s: String -> String
  (str "\"" (stringReplace (stringReplace s "\\" "\\\\") "\"" "\\\"") "\"")

; (:m :ref THROUGHPUT-DAILY :do "one ASN line a reader or a parser can take back")
fn renderProviderDay d: ProviderDay -> String
  (str "(:providerDay :day " (asnStr d.day)
       " :provider " (asnStr d.provider)
       " :calls " (stringFromInt64 d.calls)
       " :ok " (stringFromInt64 d.ok)
       " :rate429 " (stringFromInt64 d.rate429)
       " :inTokens " (stringFromInt64 d.inTokens)
       " :cachedTokens " (stringFromInt64 d.cachedTokens)
       " :outTokens " (stringFromInt64 d.outTokens)
       " :cacheShare " (stringFromFloat64 d.cacheShare) ")")

; (:m :ref THROUGHPUT-DAILY :do "the Task.st values conductor.asl writes for a unit that landed, failed or was escalated; blocked is the state escalate! and parkModelEscalated! move a unit to")
fn mergedStates -> (List String)
  (list "merged")

fn failedStates -> (List String)
  (list "failed")

fn escalatedStates -> (List String)
  (list "blocked")

(schema UnitDay
  (:f day String)
  (:f channel String)
  (:f merged Int64)
  (:f failed Int64)
  (:f escalated Int64))

fn stIn? sts: (List String) s: String -> Bool
  (listContains? sts s)

fn dayOf days: (List (Pair String String)) id: String -> (Option String)
  (match (listHead days)
    ((none) (none))
    ((some p) (if (= (pairFirst p) id) (some (pairSecond p)) (dayOf (optionOr (listTail days) (list)) id))))

fn unitRow u: st/Task days: (List (Pair String String)) -> UnitDay
  (UnitDay :day (optionOr (dayOf days u.id) "")
    :channel u.channel
    :merged (if (stIn? (mergedStates) u.st) 1 0)
    :failed (if (stIn? (failedStates) u.st) 1 0)
    :escalated (if (stIn? (escalatedStates) u.st) 1 0))

fn counted? d: UnitDay -> Bool
  (> (+ d.merged (+ d.failed d.escalated)) 0)

fn dayKeyOf d: UnitDay -> String
  (str d.day "|" d.channel)

fn bumpDay d: UnitDay x: UnitDay -> UnitDay
  (with d
    :merged (+ d.merged x.merged)
    :failed (+ d.failed x.failed)
    :escalated (+ d.escalated x.escalated))

fn indexOfDay rows: (List UnitDay) key: String i: Int64 -> (Option Int64)
  (match (listHead rows)
    ((none) (none))
    ((some x) (if (= (dayKeyOf x) key) (some i) (indexOfDay (optionOr (listTail rows) (list)) key (+ i 1)))))

fn replaceDay rows: (List UnitDay) idx: Int64 i: Int64 row: UnitDay -> (List UnitDay)
  (match (listHead rows)
    ((none) (list))
    ((some x) (cons (if (= i idx) row x) (replaceDay (optionOr (listTail rows) (list)) idx (+ i 1) row))))

fn stepUnit acc: (List UnitDay) u: st/Task days: (List (Pair String String)) -> (List UnitDay)
  (let [(x (unitRow u days))]
    (if (counted? x)
      (match (indexOfDay acc (dayKeyOf x) 0)
        ((some i) (replaceDay acc i 0 (bumpDay (optionOr (listGet acc i) x) x)))
        ((none) (listAppend acc (list x))))
      acc))

fn unitsByDayLoop units: (List st/Task) days: (List (Pair String String)) acc: (List UnitDay) -> (List UnitDay)
  (match (listHead units)
    ((none) acc)
    ((some u) (unitsByDayLoop (optionOr (listTail units) (list)) days (stepUnit acc u days))))

; (:m :ref THROUGHPUT-DAILY :do "accepted units per UTC day and channel: days maps unit id to its day, merged/failed/escalated come from Task.st, queued and in-flight units are ignored, rows sorted by day then channel")
fn unitsByDay units: (List st/Task) days: (List (Pair String String)) -> (List UnitDay)
  (listSortBy dayKeyOf (unitsByDayLoop units days (list)))

; (:m :ref THROUGHPUT-DAILY :do "one ASN line per unit day row, the UnitDay counterpart of renderProviderDay")
fn renderUnitDay d: UnitDay -> String
  (str "(:unitDay :day " (asnStr d.day)
       " :channel " (asnStr d.channel)
       " :merged " (stringFromInt64 d.merged)
       " :failed " (stringFromInt64 d.failed)
       " :escalated " (stringFromInt64 d.escalated) ")")

fn errorRow why: String -> String
  (str "(:throughput :error :why " (asnStr why) ")")

; (:m :ref THROUGHPUT-DAILY :do "the last N UTC days as [lower, upper) ms bounds: today is included, future days are not")
fn ! windowBounds daysN: Int64 -> (Pair Int64 Int64)
  (let [(today (/ (nowNs) 86400000000000))
        (n (max 1 daysN))]
    (pair (* (- today (- n 1)) 86400000) (* (+ today 1) 86400000)))

fn inWindow? atMs: Int64 w: (Pair Int64 Int64) -> Bool
  (and (>= atMs (pairFirst w)) (< atMs (pairSecond w)))

fn ! unitWindow! dir: String units: (List st/Task) w: (Pair Int64 Int64) accU: (List st/Task) accD: (List (Pair String String)) -> (Pair (List st/Task) (List (Pair String String)))
  (match (listHead units)
    ((none) (pair accU accD))
    ((some u)
     (let [(rest (optionOr (listTail units) (list)))
           (ms (match (fileStat (st/unitPath dir u.id))
                 ((ok s) (* s.mtime 1000))
                 ((err _) 0)))]
       (if (inWindow? ms w)
         (unitWindow! dir rest w (listAppend accU (list u)) (listAppend accD (list (pair u.id (ul/dayKeyOf ms)))))
         (unitWindow! dir rest w accU accD)))))

; (:m :ref THROUGHPUT-DAILY :do "the CLI body: ProviderDay lines then UnitDay lines for the last N UTC days, both bounds applied; an unreadable ledger or store is an error, never an empty report")
fn ! run ledger: String storeDir: String daysN: Int64 -> (Result (List String) String)
  (if (or (stringEmpty? ledger) (stringEmpty? storeDir))
    (err "usage: throughput --ledger PATH --store DIR [--days N]")
    (match (fileStat ledger)
      ((err e) (err (str "ledger " ledger ": " e)))
      ((ok s)
       (if s.isDir
         (err (str ledger " is a directory"))
         (match (ul/readRows! ledger)
           ((err e) (err e))
           ((ok rows)
            (match (st/readUnits! storeDir)
              ((err e) (err (str "store " storeDir ": " e)))
              ((ok units)
               (let [(w (windowBounds daysN))
                     (kept (filter (fn [(r ul/CallRow)] -> Bool (inWindow? r.atMs w)) rows))
                     (uw (unitWindow! storeDir units w (list) (list)))
                     (pLines (map renderProviderDay (dailyByProvider kept)))
                     (uLines (map renderUnitDay (unitsByDay (pairFirst uw) (pairSecond uw))))]
                 (ok (listAppend pLines uLines)))))))))))

fn ! printLines! lines: (List String) -> Unit
  (match (listHead lines)
    ((none) ())
    ((some l) (do (println l) (printLines! (optionOr (listTail lines) (list))))))

; (:m :ref THROUGHPUT-DAILY :do "throughput --ledger PATH --store DIR [--days N]: prints the run lines, or one (:throughput :error ...) line and exit 2; no default paths, so an omitted flag never reads ~/.asl")
fn ! main args: (List String) -> (Result Int64 String)
  (match (run (st/opt args "ledger" "") (st/opt args "store" "") (st/intOpt args "days" 7))
    ((err e) (do (println (errorRow e)) (ok 2)))
    ((ok lines) (do (printLines! lines) (ok 0))))

