(module aslGateway/usageLedger
  :x [CallRow
      CallParams
      defaultCallParams
      Stat
      maxLedgerBytes
      defaultLedgerPath
      legacyLedgerPath
      defaultSharedUsagePath
      callRowLine
      callRowParse
      rotateIfNeeded!
      failBodiesDir
      captureFailBody!
      failBodiesKeep
      defaultLedgerKeep
      generations!
      rotateWith!
      appendCallRow!
      appendCallRowWith!
      appendCallRowRolled!
      rotateRolled!
      sentOutcome?
      DayRow
      Rollup
      noRollup
      defaultRollupKeepDays
      defaultRollupPath
      dayRowLine
      dayRowParse
      foldCalls
      keptDays
      daysThrough
      readDays!
      dayRowsOf
      generationThrough
      pruneGenerations!
      writeDays!
      readRows!
      readRowsSince!
      windowReadNewest!
      windowRead!
      redactReason
      rowsInWindow
      filterByTag
      paramNames
      keyByParam
      keyByParamNamed
      keyByProvider
      keyByModel
      keyByAlias
      dayKeyOf
      keyByDayProviderModel
      keyFor
      windowMsOf
      computeStats
      computeDailyStats
      profileTokensToday
      statLine
      statsAsn]
  :i [(aslGateway/usage :a g)
      (aslGateway/wire :a wire)
      (aslGateway/config :a c)
      (aslGateway/localTime :a lt)
      (asl-parser/reader :a rd)
      (asl-text/string :a ts)])

; (:m one append-only row per gateway upstream attempt: at/profile/intent/alias/provider/model/in/cached/out/ttftMs/ms/outcome/charge, plus a caller tag for joining with calibration runs and the effective request parameters applied after profile/model defaults; ttftMs, ms and the optional params are absent when the caller never measured or set them)
(schema CallRow
  (:f atMs Int64)
  (:f profile String)
  (:f intent String)
  (:f alias String)
  (:f provider String)
  (:f model String)
  (:f inTokens Int64)
  (:f cachedTokens Int64)
  (:f outTokens Int64)
  (:f reasoningTokens Int64)
  (:f ttftMs (Option Int64))
  (:f ms (Option Int64))
  (:f outcome String)
  (:f charge Int64)
  (:f tag (Option String))
  (:f temperature (Option Float64))
  (:f topP (Option Float64))
  (:f maxTokens (Option Int64))
  (:f effort (Option String))
  (:f api String)
  (:f stream Bool)
  (:f toolCount Int64)
  (:f promptBytes Int64)
  (:f sysHash String)
  (:f session (Option String))
  (:f turn (Option Int64))
  (:f consumer (Option String))
  (:f cacheWriteTokens (Option Int64))
  ; (:m :ref GW-LEDGER-ROTATION-WINDOW :do "the HTTP status the upstream answered (0 when there was no answer: a skip, a timeout, a transport error) and, for a failed attempt, the upstream's own reason, redacted by callRowLine; both optional on read so older rows still parse")
  (:f status Int64)
  (:f reason (Option String)))

; (:m the effective request parameters actually sent upstream, read back out of the outgoing request body rather than guessed from config, so a parameter the provider ignored is still recorded as sent)
(schema CallParams
  (:f temperature (Option Float64))
  (:f topP (Option Float64))
  (:f maxTokens (Option Int64))
  (:f effort (Option String))
  (:f api String)
  (:f stream Bool)
  (:f toolCount Int64)
  (:f promptBytes Int64)
  (:f sysHash String))

fn defaultCallParams -> CallParams
  (CallParams :temperature none :topP none :maxTokens none :effort none :api "chat" :stream false :toolCount 0 :promptBytes 0 :sysHash "")

(schema Stat
  (:f key String)
  (:f calls Int64)
  (:f ok Int64)
  (:f inTokens Int64)
  (:f cachedTokens Int64)
  (:f outTokens Int64)
  (:f reasoningTokens Int64)
  (:f meanMs (Option Float64))
  (:f p50Ms (Option Int64))
  (:f p90Ms (Option Int64))
  (:f outputTps (Option Float64))
  (:f tpsBasis String)
  (:f charge Int64))

fn maxLedgerBytes -> Int64
  10485760

; (:m :ref SUBPACE :do "one ledger: the stats ledger and the shared accounting ledger are the same file (usage/gatewayCalls.asn), so every reader sees every call; before this the server appended each row to two files that started on different days and counted differently (4947 against 1852 rows on the Mac); legacyLedgerPath is the old stats file, folded in once by subs ledgerMerge")
fn defaultLedgerPath home: String -> String
  (g/posixJoin home ".asl/run/usage/gatewayCalls.asn")

fn legacyLedgerPath home: String -> String
  (g/posixJoin home ".asl/run/gatewayCalls.asn")

; (:m :ref GW-USAGE-ACCOUNTING-20261017 :do "distinct from defaultLedgerPath above: this is the shared accounting ledger every gateway call appends to regardless of HOME, meant to survive a scratch HOME's deletion; the default here is still home-derived (same as defaultLedgerPath) because a process with no override genuinely has no other home to use -- gatewaySharedUsagePathOverride (asl-gateway/config) is what actually makes this survive a scratch HOME, by carrying an absolute path verbatim into every copy of the real gateway.asn")
fn defaultSharedUsagePath home: String -> String
  (g/posixJoin home ".asl/run/usage/gatewayCalls.asn")

fn asnStr s: String -> String
  (str "\"" (wire/asnEscape s) "\"")

fn optIntAsn v: (Option Int64) -> String
  (match v ((some n) (stringFromInt64 n)) ((none) "absent"))

fn optFloatAsn v: (Option Float64) -> String
  (match v ((some f) (stringFromFloat64 f)) ((none) "absent"))

fn optStrAsn v: (Option String) -> String
  (match v ((some s) (asnStr s)) ((none) "absent"))

; (:m a grouping key is a raw value, never ASN-quoted: statLine/statsAsn quote the whole key once when rendering a Stat, so a key built from an already-quoted string would double-quote on display)
fn optStrGroup v: (Option String) -> String
  (match v ((some s) s) ((none) "absent"))

fn boolAsn b: Bool -> String
  (if b "true" "false")

; (:m :ref LEON-ATTRIB-20261028 :do "the attribution fields are written only when the caller supplied them, never as absent or a default: a row with no session, turn, consumer or cache-write figure is byte-identical to one written before the fields existed")
fn attribAsn row: CallRow -> String
  (str (match row.session ((some s) (str " :session " (asnStr s))) ((none) ""))
       (match row.turn ((some n) (str " :turn " (stringFromInt64 n))) ((none) ""))
       (match row.consumer ((some c) (str " :consumer " (asnStr c))) ((none) ""))
       (match row.cacheWriteTokens ((some n) (str " :cacheWrite " (stringFromInt64 n))) ((none) ""))
       (if (> row.status 0) (str " :status " (stringFromInt64 row.status)) "")
       (match row.reason ((some r) (str " :reason " (asnStr (redactReason r)))) ((none) "")))

fn redactChar? c: String -> Bool
  (stringContains? "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_." c)

fn keyShaped? run: String -> Bool
  (let [(n (stringLength run))
        (letter (fn [(c String)] -> Bool (stringContains? "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz" c)))
        (digit (fn [(c String)] -> Bool (stringContains? "0123456789" c)))
        (chars (map (fn [(i Int64)] -> String (optionOr (stringSlice run i (+ i 1)) "")) (range 0 n)))]
    (or (and (stringStartsWith? run "sk-") (>= n 12))
        (and (>= n 24) (and (listAny? letter chars) (listAny? digit chars)))))

fn labelRun? run: String -> Bool
  (let [(u (stringUpper run))]
    (listAny? (fn [(l String)] -> Bool (stringEndsWith? u l)) (list "KEY" "TOKEN" "SECRET" "AUTHORIZATION" "PASSWORD")))

; (:m :ref GW-LEDGER-ROTATION-WINDOW :tags (secrets) :do "a reason is upstream text and may echo a credential: the run after Bearer, the run after a key, token, secret, authorization or password label joined by : or =, and every key-shaped run (24 or more letters, digits, dash, underscore or dot holding a letter and a digit, or sk- and 9 more) become [redacted]; newlines become spaces and the result keeps at most 200 characters")
fn redactReason text: String -> String
  (let [(flat (stringReplace (stringReplace (stringReplace (ts/stringClipUtf8 text 600) "\n" " ") "\r" " ") "\t" " "))
        (n (stringLength flat))
        (flush (fn [(st (List String))] -> (List String)
                 (let [(out (optionOr (listGet st 0) "")) (run (optionOr (listGet st 1) "")) (pending (optionOr (listGet st 2) "")) (sep (optionOr (listGet st 3) ""))]
                   (if (stringEmpty? run)
                     st
                     (let [(hide (or (keyShaped? run) (or (= pending "bearer") (and (= pending "label") (or (stringContains? sep ":") (stringContains? sep "="))))))
                           (next (cond ((= (stringUpper run) "BEARER") "bearer") ((labelRun? run) "label") (else "")))]
                       (list (str out (if hide "[redacted]" run)) "" next ""))))))
        (step (fn [(st (List String)) (i Int64)] -> (List String)
                (let [(c (optionOr (stringSlice flat i (+ i 1)) ""))]
                  (if (redactChar? c)
                    (list (optionOr (listGet st 0) "") (str (optionOr (listGet st 1) "") c) (optionOr (listGet st 2) "") (optionOr (listGet st 3) ""))
                    (let [(f (flush st))]
                      (list (str (optionOr (listGet f 0) "") c) "" (optionOr (listGet f 2) "") (str (optionOr (listGet f 3) "") c)))))))
        (done (flush (fold step (list "" "" "" "") (range 0 n))))
        (out (optionOr (listGet done 0) ""))]
    (ts/stringClipUtf8 out 200))

fn callRowLine row: CallRow -> String
  (str "(:call :at " (stringFromInt64 row.atMs)
       " :profile " (asnStr row.profile)
       " :intent " (asnStr row.intent)
       " :alias " (asnStr row.alias)
       " :provider " (asnStr row.provider)
       " :model " (asnStr row.model)
       " :in " (stringFromInt64 row.inTokens)
       " :cached " (stringFromInt64 row.cachedTokens)
       " :out " (stringFromInt64 row.outTokens)
       " :reasoning " (stringFromInt64 row.reasoningTokens)
       " :ttftMs " (optIntAsn row.ttftMs)
       " :ms " (optIntAsn row.ms)
       " :outcome " (asnStr row.outcome)
       " :charge " (stringFromInt64 row.charge)
       " :tag " (optStrAsn row.tag)
       " :temperature " (optFloatAsn row.temperature)
       " :topP " (optFloatAsn row.topP)
       " :maxTokens " (optIntAsn row.maxTokens)
       " :effort " (optStrAsn row.effort)
       " :api " (asnStr row.api)
       " :stream " (boolAsn row.stream)
       " :toolCount " (stringFromInt64 row.toolCount)
       " :promptBytes " (stringFromInt64 row.promptBytes)
       " :sysHash " (asnStr row.sysHash) (attribAsn row) ")\n")

fn fieldInt props: (Map String rd/SExpr) key: String -> (Option Int64)
  (match (mapGet props key)
    ((none) none)
    ((some e) (match (c/asnScalar e) ((c/scalarInt n) (some n)) (_ none))))

fn fieldStr props: (Map String rd/SExpr) key: String -> (Option String)
  (match (mapGet props key)
    ((none) none)
    ((some e) (match (c/asnScalar e) ((c/scalarStr s) (some s)) (_ none))))

fn fieldOptInt props: (Map String rd/SExpr) key: String -> (Option (Option Int64))
  (match (mapGet props key)
    ((none) none)
    ((some e)
     (match (c/asnScalar e)
       ((c/scalarInt n) (some (some n)))
       ((c/scalarStr s) (if (= s "absent") (some none) none))
       (_ none))))

fn fieldOptFloat props: (Map String rd/SExpr) key: String -> (Option (Option Float64))
  (match (mapGet props key)
    ((none) none)
    ((some e)
     (match (c/asnScalar e)
       ((c/scalarFloat f) (some (some f)))
       ((c/scalarInt n) (some (some (int64ToFloat64 n))))
       ((c/scalarStr s) (if (= s "absent") (some none) none))
       (_ none))))

fn fieldOptStr props: (Map String rd/SExpr) key: String -> (Option (Option String))
  (match (mapGet props key)
    ((none) none)
    ((some e)
     (match (c/asnScalar e)
       ((c/scalarStr s) (if (= s "absent") (some none) (some (some s))))
       (_ none))))

fn fieldBool props: (Map String rd/SExpr) key: String -> (Option Bool)
  (match (mapGet props key)
    ((none) none)
    ((some e) (match (c/asnScalar e) ((c/scalarBool b) (some b)) (_ none))))

fn callRowParse line: String -> (Result CallRow String)
  (let [(trimmed (stringTrim line))]
    (if (stringEmpty? trimmed)
      (err "corrupt call row: empty line")
      (match (c/asnProps (rd/parseSexpr trimmed) (some ":call"))
        ((err e) (err (str "corrupt call row: " e)))
        ((ok props)
         (let [(at (fieldInt props "at")) (profile (fieldStr props "profile")) (intent (fieldStr props "intent"))
               (alias (fieldStr props "alias")) (provider (fieldStr props "provider")) (model (fieldStr props "model"))
               (inTok (fieldInt props "in")) (cachedTok (fieldInt props "cached")) (outTok (fieldInt props "out"))
               ; (:m :ref GW-USAGE-ACCOUNTING-20261017 :do ":reasoning is read as optional, never added to allOk below: every row written before this field existed has none, and callRowParse must keep reading a ledger a gateway wrote yesterday")
               (reasoningTok (fieldInt props "reasoning"))
               (ttft (fieldOptInt props "ttftMs")) (ms (fieldOptInt props "ms")) (outcome (fieldStr props "outcome"))
               (charge (fieldInt props "charge")) (tag (fieldOptStr props "tag"))
               (temperature (fieldOptFloat props "temperature")) (topP (fieldOptFloat props "topP"))
               (maxTokens (fieldOptInt props "maxTokens")) (effort (fieldOptStr props "effort"))
               (api (fieldStr props "api")) (stream (fieldBool props "stream"))
               (toolCount (fieldInt props "toolCount")) (promptBytes (fieldInt props "promptBytes"))
               (sysHash (fieldStr props "sysHash"))
               (allOk (listAll? (fn [(b Bool)] -> Bool b)
                        (list (some? at) (some? profile) (some? intent) (some? alias) (some? provider) (some? model)
                              (some? inTok) (some? cachedTok) (some? outTok) (some? ttft) (some? ms) (some? outcome) (some? charge)
                              (some? tag) (some? temperature) (some? topP) (some? maxTokens) (some? effort)
                              (some? api) (some? stream) (some? toolCount) (some? promptBytes) (some? sysHash))))]
           (if (not allOk)
             (err (str "corrupt call row: missing or mistyped field in " trimmed))
             (ok (CallRow :atMs (optionOr at 0) :profile (optionOr profile "") :intent (optionOr intent "") :alias (optionOr alias "")
                   :provider (optionOr provider "") :model (optionOr model "") :inTokens (optionOr inTok 0) :cachedTokens (optionOr cachedTok 0)
                   :outTokens (optionOr outTok 0) :reasoningTokens (optionOr reasoningTok 0) :ttftMs (optionOr ttft none) :ms (optionOr ms none) :outcome (optionOr outcome "")
                   :charge (optionOr charge 0) :tag (optionOr tag none)
                   :temperature (optionOr temperature none) :topP (optionOr topP none) :maxTokens (optionOr maxTokens none)
                   :effort (optionOr effort none) :api (optionOr api "") :stream (optionOr stream false)
                   :toolCount (optionOr toolCount 0) :promptBytes (optionOr promptBytes 0) :sysHash (optionOr sysHash "")
                   :session (optionOr (fieldOptStr props "session") none) :turn (optionOr (fieldOptInt props "turn") none)
                   :consumer (optionOr (fieldOptStr props "consumer") none) :cacheWriteTokens (optionOr (fieldOptInt props "cacheWrite") none)
                   :status (optionOr (fieldInt props "status") 0) :reason (optionOr (fieldOptStr props "reason") none)))))))))

; (:m :ref GW-LEDGER-ROTATION-WINDOW :do "a full ledger is renamed to path.N with N one above the highest kept generation, so a generation keeps its name until it is pruned and a reader never sees a file change name under it; only the newest keep generations survive (default 8, (:gateway :ledgerKeep N)); the rename and prune run under path.rotate's lock, re-checking the size, so two writers never rotate twice nor overwrite a generation; before, path.1 was overwritten on every rotation and a 24 h window lost everything older than one 10 MB file")
fn defaultLedgerKeep -> Int64
  8

fn generationSeq base: String name: String -> (Option Int64)
  (if (and (stringStartsWith? name (str base ".")) (> (stringLength name) (+ (stringLength base) 1)))
    (let [(rest (optionOr (stringSlice name (+ (stringLength base) 1) (stringLength name)) ""))]
      (match (stringToInt64 rest) ((some k) (if (= (stringFromInt64 k) rest) (some k) none)) ((none) none)))
    none)

fn ! generations! path: String -> (List Int64)
  (let [(base (optionOr (listLast (stringSplit path "/")) path))]
    (listSort (fold (fn [(acc (List Int64)) (name String)] -> (List Int64) (match (generationSeq base name) ((some k) (cons k acc)) ((none) acc)))
                    (list) (resultOr (dirList (g/posixDirname path)) (list)))))

; (:m :ref GW-LIMIT-LONG-WINDOW :do "a call reached the provider unless the gateway answered it itself (open breaker, skipped member, daily cap, a limit or pace skip, a local bucket throttle); only those calls count against a limit or a day row")
fn sentOutcome? o: String -> Bool
  (not (or (stringStartsWith? o "breaker") (or (stringStartsWith? o "skipped") (or (stringStartsWith? o "daily") (or (stringStartsWith? o "limit") (or (stringStartsWith? o "pace") (= o "throttled")))))))

; (:m :ref GW-LIMIT-LONG-WINDOW :do "the ledger keeps a few generations of maxLedgerBytes, about 80 h at the 2026-10-31 volume, so a week or month limit could not count its window from it; before a generation is pruned its sent calls fold into one row per UTC day, provider and alias, and :last is the newest call folded in, so a reader counts live rows only after it")
(schema DayRow
  (:f day Int64)
  (:f provider String)
  (:f alias String)
  (:f calls Int64)
  (:f inTokens Int64)
  (:f outTokens Int64)
  (:f cachedTokens Int64)
  (:f lastMs Int64))

(schema Rollup
  (:f path String)
  (:f keepDays Int64))

fn noRollup -> Rollup
  (Rollup :path "" :keepDays 0)

fn defaultRollupKeepDays -> Int64
  62

fn defaultRollupPath ledgerPath: String -> String
  (str ledgerPath ".days")

fn dayRowLine d: DayRow -> String
  (str "(:day :day " (stringFromInt64 d.day) " :provider " (asnStr d.provider) " :alias " (asnStr d.alias)
       " :calls " (stringFromInt64 d.calls) " :in " (stringFromInt64 d.inTokens) " :out " (stringFromInt64 d.outTokens)
       " :cached " (stringFromInt64 d.cachedTokens) " :last " (stringFromInt64 d.lastMs) ")\n")

fn dayRowParse line: String -> (Option DayRow)
  (match (c/asnProps (rd/parseSexpr (stringTrim line)) (some ":day"))
    ((err _) none)
    ((ok p)
     (let [(day (optionOr (fieldInt p "day") (- 0 1)))
           (provider (optionOr (fieldStr p "provider") ""))]
       (if (or (< day 0) (stringEmpty? provider))
         none
         (some (DayRow :day day :provider provider :alias (optionOr (fieldStr p "alias") "")
                       :calls (optionOr (fieldInt p "calls") 0) :inTokens (optionOr (fieldInt p "in") 0)
                       :outTokens (optionOr (fieldInt p "out") 0) :cachedTokens (optionOr (fieldInt p "cached") 0)
                       :lastMs (optionOr (fieldInt p "last") 0)))))))

fn sameDayRow? d: DayRow day: Int64 r: CallRow -> Bool
  (and (= d.day day) (and (= d.provider r.provider) (= d.alias r.alias)))

fn addCall days: (List DayRow) r: CallRow -> (List DayRow)
  (let [(day (/ r.atMs 86400000))]
    (if (listAny? (fn [(d DayRow)] -> Bool (sameDayRow? d day r)) days)
      (map (fn [(d DayRow)] -> DayRow
             (if (sameDayRow? d day r)
               (with d :calls (+ d.calls 1) :inTokens (+ d.inTokens r.inTokens) :outTokens (+ d.outTokens r.outTokens)
                       :cachedTokens (+ d.cachedTokens r.cachedTokens) :lastMs (max d.lastMs r.atMs))
               d))
           days)
      (listAppend days (list (DayRow :day day :provider r.provider :alias r.alias :calls 1 :inTokens r.inTokens
                                     :outTokens r.outTokens :cachedTokens r.cachedTokens :lastMs r.atMs)))))

fn foldCalls days: (List DayRow) rows: (List CallRow) -> (List DayRow)
  (fold (fn [(acc (List DayRow)) (r CallRow)] -> (List DayRow) (if (sentOutcome? r.outcome) (addCall acc r) acc)) days rows)

; (:m :ref GW-LIMIT-LONG-WINDOW :do "day rows older than keepDays before the newest one are dropped; the newest day, not the clock, anchors it, so folding the same generation gives the same file")
fn keptDays days: (List DayRow) keepDays: Int64 -> (List DayRow)
  (let [(newest (fold (fn [(m Int64) (d DayRow)] -> Int64 (max m d.day)) 0 days))]
    (filter (fn [(d DayRow)] -> Bool (> d.day (- newest keepDays))) days))

fn daysThrough days: (List DayRow) -> Int64
  (fold (fn [(m Int64) (d DayRow)] -> Int64 (max m d.lastMs)) 0 days)

; (:m :ref GW-LIMIT-LONG-WINDOW :do "the day rows of a rollup text and how many non-empty lines were not day rows")
fn dayRowsOf raw: String -> (Pair (List DayRow) Int64)
  (fold (fn [(acc (Pair (List DayRow) Int64)) (l String)] -> (Pair (List DayRow) Int64)
          (match (dayRowParse l) ((some d) (pair (listAppend (pairFirst acc) (list d)) (pairSecond acc))) ((none) (pair (pairFirst acc) (+ (pairSecond acc) 1)))))
        (pair (list) 0) (nonEmptyLines raw))

; (:m :ref GW-LIMIT-LONG-WINDOW :do "a rollup line that is not a day row is left out and named in one (:gwLedger :status :dayRowsDropped ...) row per read, never dropped silently")
fn ! readDays! path: String -> (Result (List DayRow) String)
  (if (stringEmpty? path)
    (ok (list))
    (match (fileStat path)
      ((err _) (ok (list)))
      ((ok _)
       (match (fileReadString path)
         ((err e) (err (str "read " path ": " e)))
         ((ok raw)
          (let [(read (dayRowsOf raw))]
            (do (if (> (pairSecond read) 0) (eprintln (str "(:gwLedger :status :dayRowsDropped :path " (asnStr path) " :count " (stringFromInt64 (pairSecond read)) ")")) ())
                (ok (pairFirst read)))))))))

fn ! writeDays! path: String days: (List DayRow) -> (Result Bool String)
  (let [(tmp (str path ".tmp"))]
    (match (fileWrite tmp (stringJoin (map dayRowLine days) ""))
      ((err e) (err (str "rollup write " tmp ": " e)))
      ((ok _)
       (match (pathRename tmp path)
         ((err e) (err (str "rollup rename " path ": " e)))
         ((ok _) (ok true))))))

; (:m :ref GW-LIMIT-LONG-WINDOW :do "a generation is read whole and a row that does not parse is left out of the day rows, the way a reader already skips it, so one bad line never keeps a generation from being pruned")
fn ! generationCalls! file: String -> (Result (List CallRow) String)
  (match (fileReadString file)
    ((err e) (err (str "read " file ": " e)))
    ((ok raw) (ok (fold (fn [(acc (List CallRow)) (l String)] -> (List CallRow) (match (callRowParse l) ((ok r) (cons r acc)) ((err _) acc)))
                        (list) (nonEmptyLines raw)))))

; (:m :ref GW-LIMIT-LONG-WINDOW :do "the newest sent call of a generation, 0 when it has none: the mark a rollup compares with the day rows' :last")
fn generationThrough rows: (List CallRow) -> Int64
  (fold (fn [(m Int64) (r CallRow)] -> Int64 (if (sentOutcome? r.outcome) (max m r.atMs) m)) 0 rows)

; (:m :ref GW-LIMIT-LONG-WINDOW :do "a generation whose newest sent call is at or before the day rows' :last was folded already (its removal failed after the rollup was written) and is not folded again, so a retried prune never counts it twice")
fn ! rollUp! file: String ru: Rollup -> (Result Bool String)
  (if (stringEmpty? ru.path)
    (ok true)
    (match (generationCalls! file)
      ((err e) (err e))
      ((ok rows)
       (match (readDays! ru.path)
         ((err e) (err e))
         ((ok days)
          (let [(mark (generationThrough rows))]
            (if (and (> mark 0) (<= mark (daysThrough days)))
              (ok true)
              (writeDays! ru.path (keptDays (foldCalls days rows) ru.keepDays)))))))))

; (:m :ref GW-LIMIT-LONG-WINDOW :do "a generation is removed only after its calls are in the day rows; one that cannot be rolled up stays on disk, is retried at the next rotation and its error is returned")
fn ! pruneGenerations! path: String gens: (List Int64) keep: Int64 ru: Rollup -> (Result Bool String)
  (fold (fn [(acc (Result Bool String)) (k Int64)] -> (Result Bool String)
          (match acc
            ((err e) (err e))
            ((ok _)
             (let [(file (str path "." (stringFromInt64 k)))]
               (match (rollUp! file ru)
                 ((err e) (err e))
                 ((ok _) (match (pathRemove file) ((err e) (err (str "prune " file ": " e))) ((ok _) (ok true)))))))))
        (ok true) (listTake gens (max 0 (- (listLength gens) (max 1 keep)))))

fn ! shiftUnderLock! path: String maxBytes: Int64 keep: Int64 ru: Rollup -> (Result Bool String)
  (match (fileStat path)
    ((err _) (ok false))
    ((ok st)
     (if (or (not st.isFile) (< st.size maxBytes))
       (ok false)
       (let [(gens (generations! path))
             (next (+ (fold (fn [(a Int64) (b Int64)] -> Int64 (max a b)) 0 gens) 1))]
         (match (pathRename path (str path "." (stringFromInt64 next)))
           ((err e) (err (str "rotate " path ": " e)))
           ((ok _) (pruneGenerations! path (listAppend gens (list next)) keep ru)))))))

fn ! rotateRolled! path: String maxBytes: Int64 keep: Int64 ru: Rollup -> (Result Bool String)
  (match (fileStat path)
    ((err _) (ok false))
    ((ok st)
     (if (not (and st.isFile (>= st.size maxBytes)))
       (ok false)
       (match (fileLock (str path ".rotate") true)
         ((err e) (if (= e "busy") (ok false) (err (str "rotate lock " path ": " e))))
         ((ok fd)
          (let [(res (shiftUnderLock! path maxBytes keep ru))
                (closed (fdClose fd))]
            res))))))

fn ! rotateWith! path: String maxBytes: Int64 keep: Int64 -> (Result Bool String)
  (rotateRolled! path maxBytes keep (noRollup))

fn failBodiesKeep -> Int64
  50

fn failBodiesDir home: String -> String
  (g/posixJoin home ".asl/run/usage/failBodies")

; (:m :ref GW-FAIL-CAPTURE :do "keeps the request body (JSON only, never headers or keys) of a failed call, emptyLength or 5xx, in failBodiesDir as <ns>-<alias>-<outcome> so the failure can be replayed exactly; only the newest keep files stay, older ones are removed in name order (the name starts with a fixed-width ns stamp); a write or rotation error is returned for the caller to log, never dropped; stored plain, no compressor exists in the gateway and 50 files stay small")
fn ! captureFailBody! home: String alias: String outcome: String data: String keep: Int64 -> (Result Bool String)
  (let [(dir (failBodiesDir home))
        (_1 (dirCreate (g/posixJoin home ".asl")))
        (_2 (dirCreate (g/posixJoin home ".asl/run")))
        (_3 (dirCreate (g/posixJoin home ".asl/run/usage")))
        (_4 (dirCreate dir))
        (ms (stringFromInt64 (nowNs)))
        (safe (fn [(s String)] -> String (stringReplace (stringReplace (stringReplace s "/" "_") " " "_") ":" "_")))
        (name (str (stringRepeat "0" (max 0 (- 19 (stringLength ms)))) ms "-" (safe alias) "-" (safe outcome)))]
    (match (fileWrite (g/posixJoin dir name) data)
      ((err e) (err (str "failBody write " name ": " e)))
      ((ok _)
        (match (dirList dir)
          ((err e) (err (str "failBody list " dir ": " e)))
          ((ok names)
            (let [(files (listSort (filter (fn [(n String)] -> Bool (and (!= n ".") (!= n ".."))) names)))
                  (drop (max 0 (- (listLength files) keep)))
                  (gone (map (fn [(n String)] -> Bool (ok? (pathRemove (g/posixJoin dir n)))) (listTake files drop)))]
              (if (listAny? (fn [(b Bool)] -> Bool (not b)) gone)
                (err (str "failBody rotation left files in " dir))
                (ok true))))))))

fn ! rotateIfNeeded! path: String -> (Result Bool String)
  (rotateWith! path (maxLedgerBytes) (defaultLedgerKeep))

; (:m :ref GW-LIMIT-LONG-WINDOW :do "a rotation or rollup error no longer drops the row: it is appended to the live file and the error is returned for the caller to log")
fn ! appendCallRowRolled! path: String row: CallRow maxBytes: Int64 keep: Int64 ru: Rollup -> (Result Bool String)
  (match (dirCreate (g/posixDirname path))
    ((err e) (err (str "ledger dir " (g/posixDirname path) ": " e)))
    ((ok _)
     (match (rotateRolled! path maxBytes keep ru)
       ((err e) (match (g/appendFile! path (callRowLine row) 200) ((ok _) (err e)) ((err e2) (err (str e "; " e2)))))
       ((ok _) (g/appendFile! path (callRowLine row) 200)))))

fn ! appendCallRowWith! path: String row: CallRow maxBytes: Int64 keep: Int64 -> (Result Bool String)
  (appendCallRowRolled! path row maxBytes keep (noRollup))

fn ! appendCallRow! path: String row: CallRow -> (Result Bool String)
  (appendCallRowWith! path row (maxLedgerBytes) (defaultLedgerKeep))

fn nonEmptyLines text: String -> (List String)
  (filter (fn [(l String)] -> Bool (not (stringEmpty? (stringTrim l)))) (stringSplit text "\n"))

; (:m :ref GW-LEDGER-ROTATION-WINDOW :do "a reader does not take the append lock, so the last row may be half written; only text up to the last newline counts and the cut row is read on the next pass, never as a corrupt file")
fn completeLines text: String -> (List String)
  (let [(parts (stringSplit text "\n"))]
    (filter (fn [(l String)] -> Bool (not (stringEmpty? (stringTrim l)))) (listTake parts (max 0 (- (listLength parts) 1)))))

; (:m :ref LEON-ZONE-FIX :do "a rotated generation is immutable history that a gateway of an older build may have torn (two writers interleaved before the append lock), so it can never be repaired and must not stop every reader for good: with strict false a row that does not parse is skipped and one (:gwLedger :status :callRowsSkipped :file F :count N :firstRow L) row is printed per read, never silently; the live file stays strict so a fresh corruption still fails loudly")
fn parseRowsLoop file: String lines: (List String) acc: (List CallRow) strict: Bool idx: Int64 skipped: Int64 firstBad: Int64 -> (Result (List CallRow) String)
  (match (listHead lines)
    ((none)
     (do (if (> skipped 0) (eprintln (str "(:gwLedger :status :callRowsSkipped :file " (asnStr file) " :count " (stringFromInt64 skipped) " :firstRow " (stringFromInt64 firstBad) ")")) ())
         (ok (listReverse acc))))
    ((some l)
     (let [(rest (optionOr (listTail lines) (list)))]
       (match (callRowParse l)
         ((err e) (if strict (err e) (parseRowsLoop file rest acc strict (+ idx 1) (+ skipped 1) (if (= skipped 0) idx firstBad))))
         ((ok row) (parseRowsLoop file rest (cons row acc) strict (+ idx 1) skipped firstBad))))))

fn ! fileRows! file: String strict: Bool -> (Result (List CallRow) String)
  (match (fileStat file)
    ((err _) (ok (list)))
    ((ok st)
     (if st.isDir
       (err (str file " is a directory"))
       (match (fileReadString file)
         ((err e) (err (str "read " file ": " e)))
         ((ok raw) (parseRowsLoop file (completeLines raw) (list) strict 1 0 0))))))


; (:m :ref GW-LEDGER-ROTATION-WINDOW :do "the live file read between two listings of the generations: when a rotation renamed it in between, the read repeats, so a row is never counted both in the live text and in the generation it moved to")
fn ! liveSnapshot! path: String tries: Int64 -> (Result (Pair (List Int64) (List CallRow)) String)
  (let [(before (generations! path))
        (live (fileRows! path true))
        (after (generations! path))]
    (if (and (not (= before after)) (> tries 0))
      (liveSnapshot! path (- tries 1))
      (match live ((err e) (err e)) ((ok rows) (ok (pair after rows))))))

fn reachesBack? rows: (List CallRow) sinceMs: Int64 -> Bool
  (match (listHead rows) ((some r) (<= r.atMs sinceMs)) ((none) false))

fn ! olderUntil! path: String newestFirst: (List Int64) sinceMs: Int64 files: (List String) rows: (List CallRow) -> (Result (Pair (List String) (List CallRow)) String)
  (match (listHead newestFirst)
    ((none) (ok (pair files rows)))
    ((some k)
     (if (reachesBack? rows sinceMs)
       (ok (pair files rows))
       (let [(file (str path "." (stringFromInt64 k)))]
         (match (fileRows! file false)
           ((err e) (err e))
           ((ok older) (olderUntil! path (optionOr (listTail newestFirst) (list)) sinceMs (listAppend files (list file)) (listAppend older rows))))))))

; (:m :ref GW-LEDGER-ROTATION-WINDOW :do "rows at or after sinceMs and the files read for them: the live file always, then generations newest first only until a file's first row is at or before sinceMs, so a minute window opens the live file alone and only a day, week or month window reaches older generations")
fn ! windowRead! path: String sinceMs: Int64 -> (Result (Pair (List String) (List CallRow)) String)
  (match (liveSnapshot! path 3)
    ((err e) (err e))
    ((ok snap)
     (match (olderUntil! path (listReverse (pairFirst snap)) sinceMs (list path) (pairSecond snap))
       ((err e) (err e))
       ((ok got) (ok (pair (pairFirst got) (filter (fn [(r CallRow)] -> Bool (>= r.atMs sinceMs)) (pairSecond got))))))))

fn ! newestNonEmpty! path: String gens: (List Int64) files: (List String) rows: (List CallRow) -> (Result (Pair (List Int64) (Pair (List String) (List CallRow))) String)
  (if (or (not (listEmpty? rows)) (listEmpty? gens))
    (ok (pair gens (pair files rows)))
    (let [(file (str path "." (stringFromInt64 (optionOr (listHead gens) 0))))]
      (match (fileRows! file false)
        ((err e) (err e))
        ((ok older) (newestNonEmpty! path (optionOr (listTail gens) (list)) (listAppend files (list file)) older)))))

; (:m :ref GW-LEDGER-READ-COST :do "a window whose start depends on the newest call rather than a clock: the live file is read (or, right after a shift, the newest generation holding rows), sinceOf maps the newest atMs to the window start, and older generations are opened only until one reaches back to it")
fn ! windowReadNewest! path: String sinceOf: (fn [Int64] -> Int64) -> (Result (Pair (List String) (List CallRow)) String)
  (match (liveSnapshot! path 3)
    ((err e) (err e))
    ((ok snap)
     (match (newestNonEmpty! path (listReverse (pairFirst snap)) (list path) (pairSecond snap))
       ((err e) (err e))
       ((ok got)
        (let [(rows (pairSecond (pairSecond got)))
              (since (if (listEmpty? rows) 0 (sinceOf (fold (fn [(m Int64) (r CallRow)] -> Int64 (max m r.atMs)) 0 rows))))]
          (match (olderUntil! path (pairFirst got) since (pairFirst (pairSecond got)) rows)
            ((err e) (err e))
            ((ok all) (ok (pair (pairFirst all) (filter (fn [(r CallRow)] -> Bool (>= r.atMs since)) (pairSecond all)))))))))))

fn ! readRowsSince! path: String sinceMs: Int64 -> (Result (List CallRow) String)
  (match (windowRead! path sinceMs) ((ok got) (ok (pairSecond got))) ((err e) (err e)))

; (:m :ref GW-LEDGER-ROTATION-WINDOW :do "every kept row, oldest generation first then the live file; before, only the live file was read, so after a rotation a 24 h window came back empty")
fn ! readRows! path: String -> (Result (List CallRow) String)
  (match (windowRead! path (- 0 1)) ((ok got) (ok (pairSecond got))) ((err e) (err e)))

fn windowMsOf text: String -> (Result Int64 String)
  (cond
    ((= text "1h") (ok 3600000))
    ((= text "24h") (ok 86400000))
    ((= text "7d") (ok 604800000))
    (else (err (str "unknown window " (asnStr text) ": use 1h, 24h or 7d"))))

fn rowsInWindow rows: (List CallRow) nowMs: Int64 windowMs: Int64 -> (List CallRow)
  (let [(since (- nowMs windowMs))]
    (filter (fn [(r CallRow)] -> Bool (>= r.atMs since)) rows))

; (:m an empty tag filters nothing, since the ledger's caller tag is itself optional; a non-empty tag matches only rows whose tag equals it exactly, calibration joins a run's outcome to its calls this way)
fn filterByTag rows: (List CallRow) tag: String -> (List CallRow)
  (if (stringEmpty? tag) rows (filter (fn [(r CallRow)] -> Bool (= (optionOr r.tag "") tag)) rows))

fn keyByProvider r: CallRow -> String
  r.provider

fn keyByModel r: CallRow -> String
  r.model

fn keyByAlias r: CallRow -> String
  r.alias

fn pad2 n: Int64 -> String
  (if (< n 10) (str "0" (stringFromInt64 n)) (stringFromInt64 n))

; (:m :ref GW-USAGE-ACCOUNTING-20261017 :do "calendar day in UTC from a row's :atMs, for the per-day per-provider per-model total command; UTC rather than local time keeps the bucketing stable across machines and avoids pulling in zone data for pure accounting")
fn dayKeyOf atMs: Int64 -> String
  (let [(days (/ atMs 86400000))
        (ymd (lt/civilFromDays days))
        (y (optionOr (listGet ymd 0) 1970)) (m (optionOr (listGet ymd 1) 1)) (d (optionOr (listGet ymd 2) 1))]
    (str (stringFromInt64 y) "-" (pad2 m) "-" (pad2 d)))

fn keyByDayProviderModel r: CallRow -> String
  (str (dayKeyOf r.atMs) "|" r.provider "|" r.model)

fn paramNames -> (List String)
  (list "temperature" "topP" "maxTokens" "effort" "api" "stream" "toolCount" "promptBytes" "sysHash" "tag")

fn keyByParam name: String r: CallRow -> String
  (cond
    ((= name "temperature") (optFloatAsn r.temperature))
    ((= name "topP") (optFloatAsn r.topP))
    ((= name "maxTokens") (optIntAsn r.maxTokens))
    ((= name "effort") (optStrGroup r.effort))
    ((= name "api") r.api)
    ((= name "stream") (boolAsn r.stream))
    ((= name "toolCount") (stringFromInt64 r.toolCount))
    ((= name "promptBytes") (stringFromInt64 r.promptBytes))
    ((= name "sysHash") r.sysHash)
    ((= name "tag") (optStrGroup r.tag))
    (else ""))

fn keyByParamNamed name: String -> (fn [CallRow] -> String)
  (fn [(r CallRow)] -> String (keyByParam name r))

fn keyFor by: String -> (Result (fn [CallRow] -> String) String)
  (cond
    ((= by "provider") (ok keyByProvider))
    ((= by "model") (ok keyByModel))
    ((= by "alias") (ok keyByAlias))
    ((= by "dayProviderModel") (ok keyByDayProviderModel))
    ((stringStartsWith? by "param:")
     (let [(name (optionOr (stringSlice by 6 (stringLength by)) ""))]
       (if (listContains? (paramNames) name)
         (ok (keyByParamNamed name))
         (err (str "unknown --by param:" (asnStr name) ": use one of " (stringJoin (paramNames) ", "))))))
    (else (err (str "unknown --by " (asnStr by) ": use provider, model, alias, dayProviderModel or param:NAME"))))

fn groupRows rows: (List CallRow) keyFn: (fn [CallRow] -> String) -> (Map String (List CallRow))
  (fold (fn [(m (Map String (List CallRow))) (r CallRow)] -> (Map String (List CallRow))
          (let [(k (keyFn r))] (mapSet m k (cons r (optionOr (mapGet m k) (list))))))
        (mapEmpty) rows)

fn latenciesOf rows: (List CallRow) -> (List Int64)
  (listSort (fold (fn [(acc (List Int64)) (r CallRow)] -> (List Int64) (match r.ms ((some m) (cons m acc)) ((none) acc))) (list) rows))

fn genMs r: CallRow -> (Option Int64)
  (match r.ms
    ((none) none)
    ((some m) (match r.ttftMs ((some t) (some (max 0 (- m t)))) ((none) (some m)))))

fn hasTtft? rows: (List CallRow) -> Bool
  (listAny? (fn [(r CallRow)] -> Bool (some? r.ttftMs)) rows)

fn sumGen rows: (List CallRow) -> (Pair Int64 Int64)
  (fold (fn [(acc (Pair Int64 Int64)) (r CallRow)] -> (Pair Int64 Int64)
          (match (genMs r)
            ((none) acc)
            ((some gm) (pair (+ (pairFirst acc) r.outTokens) (+ (pairSecond acc) gm)))))
        (pair 0 0) rows)

fn percentile sorted: (List Int64) p: Float64 -> Int64
  (let [(n (listLength sorted))]
    (if (<= n 0)
      0
      (let [(idx (optionOr (float64ToInt64 (* p (int64ToFloat64 (- n 1)))) 0))]
        (optionOr (listGet sorted idx) 0))))

fn statFor key: String rows: (List CallRow) -> Stat
  (let [(n (listLength rows))
        (okN (listLength (filter (fn [(r CallRow)] -> Bool (= r.outcome "ok")) rows)))
        (inSum (listSum (map (fn [(r CallRow)] -> Int64 r.inTokens) rows)))
        (cachedSum (listSum (map (fn [(r CallRow)] -> Int64 r.cachedTokens) rows)))
        (outSum (listSum (map (fn [(r CallRow)] -> Int64 r.outTokens) rows)))
        (reasoningSum (listSum (map (fn [(r CallRow)] -> Int64 r.reasoningTokens) rows)))
        (chargeSum (listSum (map (fn [(r CallRow)] -> Int64 r.charge) rows)))
        (lats (latenciesOf rows))
        (meanMs (if (listEmpty? lats) none (some (g/pyRound3 (/ (int64ToFloat64 (listSum lats)) (int64ToFloat64 (listLength lats)))))))
        (p50 (if (listEmpty? lats) none (some (percentile lats 0.5))))
        (p90 (if (listEmpty? lats) none (some (percentile lats 0.9))))
        (gen (sumGen rows))
        (tps (if (= (pairSecond gen) 0) none (some (g/pyRound3 (/ (int64ToFloat64 (pairFirst gen)) (/ (int64ToFloat64 (pairSecond gen)) 1000.0))))))
        (basis (if (hasTtft? rows) "ttft" "ms"))]
    (Stat :key key :calls n :ok okN :inTokens inSum :cachedTokens cachedSum :outTokens outSum :reasoningTokens reasoningSum
          :meanMs meanMs :p50Ms p50 :p90Ms p90 :outputTps tps :tpsBasis basis :charge chargeSum))

fn computeStats rows: (List CallRow) nowMs: Int64 windowMs: Int64 keyFn: (fn [CallRow] -> String) -> (List Stat)
  (let [(windowed (rowsInWindow rows nowMs windowMs))
        (groups (groupRows windowed keyFn))]
    (listSortBy (fn [(s Stat)] -> Int64 (- 0 s.calls)) (map (fn [(k String)] -> Stat (statFor k (optionOr (mapGet groups k) (list)))) (mapKeys groups))))

; (:m :ref GW-USAGE-ACCOUNTING-20261017 :do "the per-day per-provider per-model total: every row, no 'now'-relative window, grouped by keyByDayProviderModel; a report rather than a live window, since a day in the past is still a day worth totalling after it ends")
fn computeDailyStats rows: (List CallRow) -> (List Stat)
  (let [(groups (groupRows rows keyByDayProviderModel))]
    (listSortBy (fn [(s Stat)] -> Int64 (- 0 s.calls)) (map (fn [(k String)] -> Stat (statFor k (optionOr (mapGet groups k) (list)))) (mapKeys groups))))

; (:m :ref GW-BUDGET-ENFORCE-20261018 :do "today's total tokens (in+cached+out+reasoning) for one profile, across every provider/model/outcome; feeds the pre-dispatch budget refusal, a single filter+sum rather than another keyFor grouping since enforcement needs one number, not a report")
fn profileTokensToday rows: (List CallRow) day: String profile: String -> Int64
  (listSum (map (fn [(r CallRow)] -> Int64 (+ r.inTokens (+ r.cachedTokens (+ r.outTokens r.reasoningTokens))))
             (filter (fn [(r CallRow)] -> Bool (and (= (dayKeyOf r.atMs) day) (= r.profile profile))) rows)))

fn pct part: Int64 whole: Int64 -> Float64
  (if (= whole 0) 0.0 (g/pyRound3 (* 100.0 (/ (int64ToFloat64 part) (int64ToFloat64 whole)))))

fn statLine s: Stat -> String
  (str "(:stats :key " (asnStr s.key) " :calls " (stringFromInt64 s.calls) " :ok " (stringFromInt64 s.ok)
       " :okPct " (stringFromFloat64 (pct s.ok s.calls))
       " :inTokens " (stringFromInt64 s.inTokens) " :cachedTokens " (stringFromInt64 s.cachedTokens) " :outTokens " (stringFromInt64 s.outTokens)
       " :reasoningTokens " (stringFromInt64 s.reasoningTokens)
       " :cachedSharePct " (stringFromFloat64 (pct s.cachedTokens s.inTokens))
       " :meanMs " (optFloatAsn s.meanMs) " :p50Ms " (optIntAsn s.p50Ms) " :p90Ms " (optIntAsn s.p90Ms)
       " :outputTps " (optFloatAsn s.outputTps) " :tpsBasis " (asnStr s.tpsBasis) " :charge " (stringFromInt64 s.charge) ")")

fn statsAsn stats: (List Stat) -> String
  (stringJoin (map statLine stats) "\n")
