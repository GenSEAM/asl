(module aslAgent/main
  :x [withRemote knownParams acceptedKeys nearestKey! liveTxnTargets tokenizeAsn Invocation paramGet parseInvocation
      ResumeTurn ResumeState RunArgs resumeReport journalResume journalModeHint
      NeedsConfirm OwnsRejection Usage Batching LoopResult formatReceipt stopCause lastStepIn readsIn unnamedOnly? shapeRow repairedIn streakIn readAtOf opRowAt readsTop readsKeyChars receiptFieldsIn receiptFieldNames
      formatDryRun MainResult supportedBackends defaultModel liveAdvisor liveReviewer liveHooks! liveOwnsItems liveUsage livePlan
      providerUsageLine liveJournalUsage! liveProviderRetry! liveProviderWait! providerWaitSleep! liveBody! attractorProvider validPrefix? prefixDrop focusTail parentWatch! parentUnwatch! loopResultOf toolRootOr resumed runArgsOf toolRootUsable? nextReadStreakOf opKey readOnlyOps worktreeDigest! reuseGateDigest? readOnlyEntry? refusedWriteEntry? readOnlyTail redBefore? baselineRan? baselineVerdicts? baselineRanWith? nextFormLine heldRounds rereadEntry? opRowText dedupeReadOps modelEscalationReason modelEscalationReceipt escalateUnread escalateRefusal writeAttempt? servedAlias servedLine servedIn Checked Valid valid invalid checkInvocation liveTurn! appendRetryLines! paramHas LiveAsk LiveSession LivePrep prepared prepRejected liveSetup! liveResult liveAsk! liveApply! liveGone! parentGone? wallLeft graderWall runArgsOf servedContextTokensIn main mainCli mainWithRoots effectiveAttractor attractorTurnNames repairCardTail! syntaxRepair?]
  :i [(aslAgent/core :a c) (asl-text/string :a ts)
      (aslAgent/gateLimit :a gl)
      (aslAgent/diff :a diff)
      (aslAgent/providers :a pv)
      (aslAgent/attractor :a at) (aslAgent/nativeTools :a nt)
      (aslAgent/context :a ctx) (aslAgent/reply :a rp) (aslAgent/dedupe :a dd) (aslAgent/finishGate :a fg)
      (aslAgent/journal :a jr)
      (aslAgent/gitOps :a go)
      (aslAgent/runLoop :a rl) (aslAgent/pathResolve :a pres)
      (aslAgent/loopState :a ls)
      (aslAgent/turn :a tr)
      (aslAgent/exec :a ex)
      (aslAgent/gates :a g)
      (aslAgent/aslOps :a ao)
      (aslAgent/txn :a tx)
      (aslAgent/retry :a rt)
      (aslAgent/plan :a pl)
      (aslAgent/gateIntegrity :a gi)
      (aslAgent/claims :a cl)
      (aslAgent/claimBacking :a cb)
      (aslGateway/bus :a bus)
      (aslAgent/agentConfig :a ac)
      (aslAgent/poolOps :a po)
      (aslGateway/codeRoute :a cr)
      (aslGateway/config :a gc)
      (asl-tools/fleet/run :a fr)
      (asl-json/json :a j)
      (aslAgent/grounding :a gr)
      (aslAgent/knowWiring :a kw) (aslAgent/readPolicy :a rdp)])

(schema Invocation
  (:f params (List (Pair String j/Json)))
  (:f unknownOps (List String))
  (:f syntaxError (Option String))
  (:f contextFileError (Option (Pair String String))))

(schema ResumeTurn
  (:f turn Int64)
  (:f sent String)
  (:f got String))

(schema ResumeState
  (:f session String)
  (:f journal String)
  (:f task String)
  (:f modeHint (Option String))
  (:f intent (Option String))
  (:f owns (List String))
  (:f gates (List String))
  (:f base String)
  (:f contextTokens (Option Int64))
  (:f note String)
  (:f result (Option String))
  (:f history (List ResumeTurn))
  (:f turn Int64)
  (:f reply String)
  (:f plan (Option pl/Plan)))

(schema NeedsConfirm
  (:f op String)
  (:f error String))

(schema OwnsRejection
  (:f turn Int64)
  (:f op String)
  (:f file String))

(schema Usage
  (:f input Int64)
  (:f cached Int64)
  (:f output Int64))

(schema Batching
  (:f turns Int64)
  (:f ops Int64)
  (:f single Int64))

(schema LoopResult
  (:f status String)
  (:f modeHint (Option String))
  (:f deliver (Option String))
  (:f phases (List String))
  (:f session (Option String))
  (:f journal (Option String))
  (:f unbacked Int64)
  (:f unbackedClaims (List String))
  (:f contextTokens (Option Int64))
  (:f turns (Option Int64))
  (:f gates (List j/Json))
  (:f escalate (Option String))
  (:f patch (Option String))
  (:f restored (List String))
  (:f written (List String))
  (:f needsConfirm (List NeedsConfirm))
  (:f ownsRejected (List OwnsRejection))
  (:f error (Option String))
  (:f gatePreflight (List (List (Pair String go/RVal))))
  (:f parseDefect Bool)
  (:f parseDefectTurn (Option Int64))
  (:f findings (Option (List String)))
  (:f queueWaitSec (Option Float64))
  (:f execSec (Option Float64))
  (:f usage (Option Usage))
  (:f batching (Option Batching))
  (:f plan (Option pl/PlanSummary))
  (:f vacuousGates (List String))
  (:f specCheck (Option ls/SpecVerdict))
  (:f stop (Option String))
  (:f lastStep (Option String))
  (:f servedAlias (Option String))
  (:f servedModel (Option String))
  (:f reads String :default "")
  (:f streak Int64 :default 0)
  (:f repaired String :default ""))

(schema MainResult
  (:f stdout String)
  (:f exitCode Int64))

(schema RunArgs
  (:f task String)
  (:f modeHint (Option String))
  (:f owns (List String))
  (:f gates (List String))
  (:f backend String)
  (:f model String)
  (:f timeout Int64)
  (:f timeoutSet Bool)
  (:f queueTimeout Int64)
  (:f budget Int64)
  (:f inputTokenBudget Int64)
  (:f gateTimeout Int64)
  (:f gateParallelism Int64)
  (:f wallBudget (Option Int64))
  (:f intent (Option String))
  (:f base String)
  (:f toolRoot String)
  (:f remote String)
  (:f contextTokens (Option Int64))
  (:f plan Bool)
  (:f commit Bool :default false)
  (:f net Bool :default false)
  (:f inheritedBase String :default "")
  (:f attractor String :default "")
  (:f nativeTools String :default "")
  (:f prefix String :default "")
  (:f resume (Option ResumeState))
  (:f pool (Option po/PoolSelf))
  (:f parentPid (Option Int64))
  (:f route (Option RouteSetup))
  (:f unit String :default "")
  (:f unitTask String :default ""))

fn knownParams -> (List String)
  (list "agent" "task" "mode" "intent" "root" "owns" "gates" "backend" "budget" "inputTokenBudget" "dryRun" "resume" "answer" "role"
        "model" "timeout" "contextFile" "base" "toolRoot" "queueTimeout" "contextTokens" "gateTimeout" "gateParallelism" "wallBudget" "plan" "attractor" "nativeTools" "prefix" "poolChan" "poolIdx" "parentPid" "remote" "commit" "unit" "unitTask" "events" "inheritedBase" "net")

fn acceptedKeys -> (List String)
  (listSortBy (fn [k] k) (filter (fn [k] (not (listContains? (list "agent" "mode" "role" "poolChan" "poolIdx" "parentPid") k))) (knownParams)))

fn keywordValued -> (List String)
  (list "intent" "mode" "role")

fn nearestLoop! unknown: String keys: (List String) best: String bestRatio: Float64 -> String
  (if (listEmpty? keys)
    best
    (let [k (c/firstOf keys)
          r (diff/ratio k unknown)
          better (or (> r bestRatio) (and (= r bestRatio) (> k best)))]
      (nearestLoop! unknown (c/restOf keys) (if better k best) (if better r bestRatio))))

fn nearestKey! unknown: String -> String
  (let [keys (acceptedKeys)]
    (nearestLoop! unknown (c/restOf keys) (c/firstOf keys) (diff/ratio (c/firstOf keys) unknown)))


fn byteAt bs: Bytes n: Int64 i: Int64 -> Int64
  (if (and (>= i 0) (< i n)) (bytesGet bs i) -1)

fn spaceWidth bs: Bytes n: Int64 i: Int64 -> Int64
  (let [b (byteAt bs n i)
        b1 (byteAt bs n (+ i 1))
        b2 (byteAt bs n (+ i 2))]
    (cond
      ((or (and (>= b 9) (<= b 13)) (and (>= b 28) (<= b 32))) 1)
      ((and (= b 194) (or (= b1 133) (= b1 160))) 2)
      ((and (= b 225) (= b1 154) (= b2 128)) 3)
      ((and (= b 226) (= b1 128) (or (and (>= b2 128) (<= b2 138)) (= b2 168) (= b2 169) (= b2 175))) 3)
      ((and (= b 226) (= b1 129) (= b2 159)) 3)
      ((and (= b 227) (= b1 128) (= b2 128)) 3)
      (else 0)))

fn spacesEnd bs: Bytes n: Int64 i: Int64 -> Int64
  (let [w (spaceWidth bs n i)]
    (if (> w 0) (spacesEnd bs n (+ i w)) i))

fn charWidth b: Int64 -> Int64
  (cond ((>= b 240) 4) ((>= b 224) 3) ((>= b 192) 2) (else 1))

fn isDigitByte b: Int64 -> Bool
  (and (>= b 48) (<= b 57))

fn isAlphaByte b: Int64 -> Bool
  (or (and (>= b 65) (<= b 90)) (and (>= b 97) (<= b 122)))

fn isWordByte b: Int64 -> Bool
  (or (isAlphaByte b) (isDigitByte b) (= b 95))

fn runEnd bs: Bytes n: Int64 i: Int64 test: (fn [Int64] -> Bool) -> Int64
  (if (and (< i n) (test (bytesGet bs i))) (runEnd bs n (+ i 1) test) i)

fn dropFirst s: String -> String
  (c/sliceOf s 1 (stringLength s))

fn lstripColons s: String -> String
  (if (stringStartsWith? s ":") (lstripColons (dropFirst s)) s)

fn underscoreDigits bs: Bytes n: Int64 i: Int64 acc: (List String) -> (Option String)
  (cond
    ((>= i n) (some (stringJoin (listReverse acc) "")))
    ((isDigitByte (bytesGet bs i)) (underscoreDigits bs n (+ i 1) (cons (stringFromInt64 (- (bytesGet bs i) 48)) acc)))
    ((and (= (bytesGet bs i) 95) (> i 0) (isDigitByte (byteAt bs n (- i 1))) (isDigitByte (byteAt bs n (+ i 1))))
      (underscoreDigits bs n (+ i 1) acc))
    (else none))

fn pyIntText s: String -> (Option Int64)
  (let [t (pv/pyStrip s)
        signed (or (stringStartsWith? t "-") (stringStartsWith? t "+"))
        sign (if (stringStartsWith? t "-") "-" "")
        body (if signed (dropFirst t) t)
        bs (stringToBytes body)
        n (bytesLength bs)]
    (if (= n 0)
      none
      (match (underscoreDigits bs n 0 (list))
        ((some digits) (stringToInt64 (str sign digits)))
        ((none) none))))

fn truthy v: j/Json -> Bool
  (match v
    ((j/jnull) false)
    ((j/jbool b) b)
    ((j/jint i) (!= i 0))
    ((j/jfloat f) (!= f 0.0))
    ((j/jnum f) (!= f 0.0))
    ((j/jbig _) true)
    ((j/jstr s) (not (stringEmpty? s)))
    ((j/jarr xs) (not (listEmpty? xs)))
    ((j/jobj kvs) (not (listEmpty? kvs))))

fn pyIntOf v: j/Json -> (Option Int64)
  (match v
    ((j/jint i) (some i))
    ((j/jbool b) (some (if b 1 0)))
    ((j/jstr s) (pyIntText s))
    (_ none))

fn intValue v: j/Json -> (Option Int64)
  (match v ((j/jint i) (some i)) (_ none))

fn textValue v: j/Json -> String
  (pv/pyStr v)

fn listValue v: j/Json -> (List String)
  (match v
    ((j/jarr xs) (map (fn [x] (pv/pyStr x)) xs))
    (_ (list)))


fn isDelimByte b: Int64 -> Bool
  (or (= b 40) (= b 41) (= b 91) (= b 93) (= b 34) (= b 59))

fn stringTokenEnd bs: Bytes n: Int64 i: Int64 esc: Bool -> (Option Int64)
  (cond
    ((>= i n) none)
    (esc (stringTokenEnd bs n (+ i 1) false))
    ((= (bytesGet bs i) 92) (stringTokenEnd bs n (+ i 1) true))
    ((= (bytesGet bs i) 34) (some (+ i 1)))
    (else (stringTokenEnd bs n (+ i 1) false)))

fn atomEnd bs: Bytes n: Int64 i: Int64 -> Int64
  (if (or (>= i n) (> (spaceWidth bs n i) 0) (isDelimByte (bytesGet bs i))) i (atomEnd bs n (+ i 1)))

fn lineEnd bs: Bytes n: Int64 i: Int64 -> Int64
  (if (or (>= i n) (= (bytesGet bs i) 10)) i (lineEnd bs n (+ i 1)))

fn tokenScan s: String bs: Bytes n: Int64 i: Int64 acc: (List String) -> (Result (List String) String)
  (if (>= i n)
    (ok (listReverse acc))
    (let [w (spaceWidth bs n i)
          b (bytesGet bs i)]
      (cond
        ((> w 0) (tokenScan s bs n (+ i w) acc))
        ((= b 59) (tokenScan s bs n (lineEnd bs n i) acc))
        ((or (= b 40) (= b 41) (= b 91) (= b 93)) (tokenScan s bs n (+ i 1) (cons (c/sliceOf s i (+ i 1)) acc)))
        ((= b 34)
          (match (stringTokenEnd bs n (+ i 1) false)
            ((none) (err "Unclosed string in ASN form"))
            ((some e) (tokenScan s bs n e (cons (c/sliceOf s i e) acc)))))
        (else (let [e (atomEnd bs n i)] (tokenScan s bs n e (cons (c/sliceOf s i e) acc)))))))

fn tokenizeAsn text: String -> (Result (List String) String)
  (let [bs (stringToBytes text)]
    (tokenScan text bs (bytesLength bs) 0 (list)))

fn tokenUnescape s: String bs: Bytes n: Int64 i: Int64 start: Int64 acc: (List String) -> String
  (cond
    ((>= i n) (stringJoin (listReverse (cons (c/sliceOf s start n) acc)) ""))
    ((and (= (bytesGet bs i) 92) (< (+ i 1) n))
      (let [nx (bytesGet bs (+ i 1))
            w (charWidth nx)
            rep (cond ((= nx 110) "\n") ((= nx 116) "\t") ((= nx 114) "\r") (else (c/sliceOf s (+ i 1) (min n (+ i 1 w)))))]
        (tokenUnescape s bs n (+ i 1 w) (+ i 1 w) (cons rep (cons (c/sliceOf s start i) acc)))))
    (else (tokenUnescape s bs n (+ i 1) start acc)))

fn unescapeToken tok: String -> String
  (let [body (c/sliceOf tok 1 (- (stringLength tok) 1))
        bs (stringToBytes body)]
    (tokenUnescape body bs (bytesLength bs) 0 0 (list)))

fn parseItems toks: (List String) closing: String acc: (List j/Json) -> (Pair j/Json (List String))
  (cond
    ((listEmpty? toks) (pair (j/jarr (listReverse acc)) toks))
    ((= (c/firstOf toks) closing) (pair (j/jarr (listReverse acc)) (c/restOf toks)))
    (else (match (parseValue toks) ((pair v rest) (parseItems rest closing (cons v acc))))))

fn parseValue toks: (List String) -> (Pair j/Json (List String))
  (let [tok (c/firstOf toks)
        rest (c/restOf toks)]
    (cond
      ((or (= tok "(") (= tok "[")) (parseItems rest (if (= tok "(") ")" "]") (list)))
      ((and (stringStartsWith? tok "\"") (stringEndsWith? tok "\"")) (pair (j/jstr (unescapeToken tok)) rest))
      ((= tok "true") (pair (j/jbool true) rest))
      ((= tok "false") (pair (j/jbool false) rest))
      (else (match (pyIntText tok)
              ((some v) (pair (j/jint v) rest))
              ((none) (pair (j/jstr tok) rest))))))

fn paramGet ps: (List (Pair String j/Json)) key: String -> (Option j/Json)
  (match (listHead (filter (fn [p] (= (pairFirst p) key)) ps))
    ((some p) (some (pairSecond p)))
    ((none) none))

fn paramHas ps: (List (Pair String j/Json)) key: String -> Bool
  (some? (paramGet ps key))

fn paramOr ps: (List (Pair String j/Json)) key: String fallback: j/Json -> j/Json
  (optionOr (paramGet ps key) fallback)

fn paramSet ps: (List (Pair String j/Json)) key: String v: j/Json -> (List (Pair String j/Json))
  (listAppend (filter (fn [p] (!= (pairFirst p) key)) ps) (list (pair key v)))

fn listParam v: j/Json -> j/Json
  (match v
    ((j/jarr xs) (j/jarr (map (fn [x] (j/jstr (pv/pyStr x))) xs)))
    (_ (j/jarr (if (truthy v) (list (j/jstr (pv/pyStr v))) (list)))))

fn intParam v: j/Json fallback: Int64 -> j/Json
  (j/jint (optionOr (pyIntOf v) fallback))

fn intOrNull v: j/Json -> j/Json
  (match v ((j/jint i) (j/jint i)) (_ (j/jnull)))

fn strParam v: j/Json -> j/Json
  (j/jstr (pv/pyStr v))

fn applyKey ps: (List (Pair String j/Json)) key: String v: j/Json -> (Pair (List (Pair String j/Json)) (Option String))
  (cond
    ((listContains? (list "task" "root" "backend" "resume" "answer" "model" "contextFile" "base" "toolRoot" "poolChan" "remote" "unit" "unitTask" "events" "inheritedBase") key)
      (pair (paramSet ps key (strParam v)) none))
    ((= key "mode") (pair (paramSet ps "modeHint" (j/jstr (lstripColons (pv/pyStr v)))) none))
    ((or (= key "intent") (= key "role")) (pair (paramSet ps key (j/jstr (lstripColons (pv/pyStr v)))) none))
    ((or (= key "owns") (= key "gates")) (pair (paramSet ps key (listParam v)) none))
    ((= key "budget") (pair (paramSet ps key (intParam v 3000)) none))
    ((= key "poolIdx") (pair (paramSet ps key (intParam v -1)) none))
    ((= key "inputTokenBudget") (pair (paramSet ps key (intParam v 0)) none))
    ((= key "timeout") (pair (paramSet ps key (intParam v 600)) none))
    ((= key "queueTimeout") (pair (paramSet ps key (intParam v 1200)) none))
    ((or (= key "dryRun") (or (= key "commit") (= key "net")))
      (pair (paramSet ps key (j/jbool (match v ((j/jbool b) b) ((j/jstr s) (= s "true")) (_ false)))) none))
    ((= key "contextTokens")
      (pair (paramSet ps key (match (pyIntOf v) ((some i) (j/jint i)) ((none) (j/jnull)))) none))
    ((or (= key "gateTimeout") (or (= key "gateParallelism") (or (= key "wallBudget") (= key "parentPid")))) (pair (paramSet ps key (intOrNull v)) none))
    ((= key "plan") (pair (paramSet ps key (match v ((j/jbool b) (j/jbool b)) (_ (j/jnull)))) none))
    ((= key "attractor") (pair (paramSet ps key (j/jstr (lstripColons (pv/pyStr v)))) none))
    ((= key "nativeTools") (pair (paramSet ps key (j/jstr (lstripColons (pv/pyStr v)))) none))
    ((= key "prefix") (pair (paramSet ps key (j/jstr (lstripColons (pv/pyStr v)))) none))
    ((= key "agent") (pair ps none))
    (else (pair ps (some key))))

fn paramLoop toks: (List String) ps: (List (Pair String j/Json)) unknown: (List String) -> (Pair (List (Pair String j/Json)) (List String))
  (if (or (listEmpty? toks) (= (c/firstOf toks) ")"))
    (pair ps (listReverse unknown))
    (let [t (c/firstOf toks)
          rest (c/restOf toks)]
      (if (not (stringStartsWith? t ":"))
        (paramLoop rest ps unknown)
        (let [key (dropFirst t)
              taken (if (or (listEmpty? rest) (= (c/firstOf rest) ")"))
                      (pair (j/jbool true) rest)
                      (let [nx (c/firstOf rest)]
                        (if (and (stringStartsWith? nx ":") (listContains? (knownParams) (dropFirst nx))
                                 (not (listContains? (keywordValued) key)))
                          (pair (j/jbool true) rest)
                          (parseValue rest))))]
          (match taken
            ((pair v after)
              (match (applyKey ps key v)
                ((pair next unk)
                  (paramLoop after next (match unk ((some k) (cons k unknown)) ((none) unknown)))))))))))

fn ! isDir path: String -> Bool
  (match (fileStat path) ((ok st) st.isDir) ((err _) false))

fn ! isFile path: String -> Bool
  (match (fileStat path) ((ok st) st.isFile) ((err _) false))

fn pyJoin a: String b: String -> String
  (cond
    ((stringStartsWith? b "/") b)
    ((or (stringEmpty? a) (stringEndsWith? a "/")) (str a b))
    (else (str a "/" b)))

fn joinTask task: String content: String -> String
  (cond
    ((stringEmpty? task) content)
    ((stringEndsWith? task "\n\n") (str task content))
    ((stringEndsWith? task "\n") (str task "\n" content))
    (else (str task "\n\n" content)))

fn ! applyContextFile ps: (List (Pair String j/Json)) rootDir: String -> (Pair (List (Pair String j/Json)) (Option (Pair String String)))
  (let [cf (textValue (paramOr ps "contextFile" (j/jstr "")))
        root (if (and (not (stringEmpty? rootDir)) (isDir rootDir)) rootDir (resultOr (realPath ".") "."))
        full (go/pyNormpath (pyJoin root cf))
        rel (go/pyRelpath! (go/pyRealpath! full) (go/pyRealpath! root))]
    (cond
      ((stringEmpty? cf) (pair ps none))
      ((stringStartsWith? rel "..") (pair ps (some (pair "outside_repo" cf))))
      ((not (isFile full)) (pair ps (some (pair "not_found" cf))))
      (else
        (match (fileReadString full)
          ((err e) (pair ps (some (pair "read_error" e))))
          ((ok content)
            (pair (paramSet ps "task" (j/jstr (joinTask (textValue (paramOr ps "task" (j/jstr ""))) content))) none))))))

fn invocationOf ps: (List (Pair String j/Json)) unknown: (List String) syntax: (Option String) cfErr: (Option (Pair String String)) -> Invocation
  (Invocation :params ps :unknownOps unknown :syntaxError syntax :contextFileError cfErr)

fn ! parseInvocation formText: String rootDir: String -> Invocation
  (if (stringEmpty? (pv/pyStrip formText))
    (invocationOf (list) (list) none none)
    (match (tokenizeAsn formText)
      ((err e) (invocationOf (list) (list) (some e) none))
      ((ok toks)
        (if (or (listEmpty? toks) (!= (c/firstOf toks) "("))
          (invocationOf (list) (list) (some "invocation must be an ASN parenthesised form") none)
          (let [body (c/restOf toks)
                start (if (and (not (listEmpty? body)) (or (= (c/firstOf body) ":agent") (= (c/firstOf body) "agent")))
                        (c/restOf body)
                        body)]
            (match (paramLoop start (list) (list))
              ((pair ps unknown)
                (if (paramHas ps "contextFile")
                  (match (applyContextFile ps rootDir) ((pair ps2 cfErr) (invocationOf ps2 unknown none cfErr)))
                  (invocationOf ps unknown none none)))))))))


fn quotedEnd bs: Bytes n: Int64 i: Int64 -> (Option Int64)
  (cond
    ((>= i n) none)
    ((= (bytesGet bs i) 34) (some (+ i 1)))
    ((= (bytesGet bs i) 92)
      (if (or (>= (+ i 1) n) (= (bytesGet bs (+ i 1)) 10)) none (quotedEnd bs n (+ i 2))))
    (else (quotedEnd bs n (+ i 1))))

fn quotedAt s: String bs: Bytes n: Int64 i: Int64 -> (Option (Pair String Int64))
  (if (!= (byteAt bs n i) 34)
    none
    (match (quotedEnd bs n (+ i 1))
      ((some e) (some (pair (c/sliceOf s (+ i 1) (- e 1)) e)))
      ((none) none)))

fn gapEnd bs: Bytes n: Int64 i: Int64 anySpace: Bool -> (Option Int64)
  (if anySpace
    (let [e (spacesEnd bs n i)] (if (> e i) (some e) none))
    (if (= (byteAt bs n i) 32) (some (+ i 1)) none))

fn litAt s: String i: Int64 lit: String -> Bool
  (= (optionOr (stringSlice s i (+ i (stringLength lit))) "") lit)

fn searchFrom s: String lit: String start: Int64 matcher: (fn [Int64] -> (Option T)) -> (Option T)
  (match (stringIndexOf (c/sliceOf s start (stringLength s)) lit)
    ((none) none)
    ((some off)
      (let [p (+ start off)]
        (match (matcher p)
          ((some v) (some v))
          ((none) (searchFrom s lit (+ p 1) matcher))))))

fn quotedField s: String key: String anySpace: Bool -> (Option String)
  (let [bs (stringToBytes s)
        n (bytesLength bs)]
    (searchFrom s key 0
      (fn [p] (match (gapEnd bs n (+ p (stringLength key)) anySpace)
                ((none) none)
                ((some q) (match (quotedAt s bs n q) ((some hit) (some (pairFirst hit))) ((none) none)))))))

fn removeQuotedField s: String key: String anySpace: Bool -> String
  (let [bs (stringToBytes s)
        n (bytesLength bs)]
    (removeLoop s bs n key anySpace 0 0 (list)))

fn removeLoop s: String bs: Bytes n: Int64 key: String anySpace: Bool from: Int64 kept: Int64 acc: (List String) -> String
  (match (stringIndexOf (c/sliceOf s from n) key)
    ((none) (stringJoin (listReverse (cons (c/sliceOf s kept n) acc)) ""))
    ((some off)
      (let [p (+ from off)
            hit (match (gapEnd bs n (+ p (stringLength key)) anySpace)
                  ((none) none)
                  ((some q) (match (quotedAt s bs n q) ((some h) (some (pairSecond h))) ((none) none))))]
        (match hit
          ((some e) (removeLoop s bs n key anySpace e e (cons (c/sliceOf s kept p) acc)))
          ((none) (removeLoop s bs n key anySpace (+ p 1) kept acc))))))

fn keywordField s: String key: String -> (Option String)
  (let [bs (stringToBytes s)
        n (bytesLength bs)]
    (searchFrom s key 0
      (fn [p] (match (gapEnd bs n (+ p (stringLength key)) true)
                ((none) none)
                ((some q)
                  (if (!= (byteAt bs n q) 58)
                    none
                    (let [e (runEnd bs n (+ q 1) isWordByte)]
                      (if (> e (+ q 1)) (some (c/sliceOf s (+ q 1) e)) none))))))))

fn journalModeHint header: String -> (Option String)
  (let [head (removeQuotedField header ":task" true)]
    (match (quotedField head ":modeHint" true)
      ((some raw) (some (c/asnUnescape raw)))
      ((none)
        (match (keywordField head ":mode")
          ((some m) (if (= m "auto") none (some m)))
          ((none) none)))))

fn intDigits sign: String digits: String -> String
  (let [bs (stringToBytes digits)
        n (bytesLength bs)
        first (runEnd bs n 0 (fn [b] (= b 48)))
        body (if (= first n) "0" (c/sliceOf digits first n))]
    (if (or (= body "0") (stringEmpty? sign)) body (str sign body)))

fn turnAtStart s: String -> (Option Int64)
  (let [bs (stringToBytes s)
        n (bytesLength bs)]
    (if (not (litAt s 0 "(:turn"))
      none
      (match (gapEnd bs n 6 true)
        ((none) none)
        ((some q)
          (let [e (runEnd bs n q isDigitByte)]
            (if (> e q) (stringToInt64 (c/sliceOf s q e)) none))))))

fn noteLine s: String -> (Option String)
  (let [bs (stringToBytes s)
        n (bytesLength bs)]
    (if (not (litAt s 0 "(:turn"))
      none
      (match (gapEnd bs n 6 true)
        ((none) none)
        ((some q)
          (let [e (runEnd bs n q isDigitByte)]
            (if (= e q)
              none
              (match (gapEnd bs n e true)
                ((none) none)
                ((some k)
                  (if (not (litAt s k ":note"))
                    none
                    (match (gapEnd bs n (+ k 5) true)
                      ((none) none)
                      ((some v)
                        (match (quotedAt s bs n v)
                          ((some hit) (if (= (+ (pairSecond hit) 1) n) (if (litAt s (pairSecond hit) ")") (some (pairFirst hit)) none) none))
                          ((none) none)))))))))))))

fn gateLine s: String -> (Option (Pair String String))
  (let [bs (stringToBytes s)
        n (bytesLength bs)]
    (if (not (litAt s 0 "(:gate"))
      none
      (match (gapEnd bs n 6 true)
        ((none) none)
        ((some a)
          (if (not (litAt s a ":cmd"))
            none
            (match (gapEnd bs n (+ a 4) true)
              ((none) none)
              ((some b)
                (match (quotedAt s bs n b)
                  ((none) none)
                  ((some hit)
                    (match (gapEnd bs n (pairSecond hit) true)
                      ((none) none)
                      ((some k)
                        (if (not (litAt s k ":exit"))
                          none
                          (match (gapEnd bs n (+ k 5) true)
                            ((none) none)
                            ((some v)
                              (let [neg (= (byteAt bs n v) 45)
                                    d0 (if neg (+ v 1) v)
                                    e (runEnd bs n d0 isDigitByte)]
                                (if (= e d0)
                                  none
                                  (some (pair (pairFirst hit) (intDigits (if neg "-" "") (c/sliceOf s d0 e))))))))))))))))))))

fn statusField s: String -> (Option String)
  (let [bs (stringToBytes s)
        n (bytesLength bs)]
    (searchFrom s ":status" 0
      (fn [p] (match (gapEnd bs n (+ p 7) true)
                ((none) none)
                ((some q)
                  (if (!= (byteAt bs n q) 58)
                    none
                    (let [e (runEnd bs n (+ q 1) isAlphaByte)]
                      (if (> e (+ q 1)) (some (c/sliceOf s (+ q 1) e)) none))))))))


fn sessionChar b: Int64 -> Bool
  (or (isAlphaByte b) (isDigitByte b) (= b 46) (= b 95) (= b 45))

fn sessionOk session: String -> Bool
  (let [body (if (stringEndsWith? session "\n") (c/sliceOf session 0 (- (stringLength session) 1)) session)
        bs (stringToBytes body)
        n (bytesLength bs)]
    (and (> n 0)
         (or (isAlphaByte (bytesGet bs 0)) (isDigitByte (bytesGet bs 0)))
         (= (runEnd bs n 0 sessionChar) n)
         (not (stringContains? session ".."))))

fn noJournal session: String exit: Int64 -> MainResult
  (MainResult :stdout (str "(:agentReceipt :status :rejected :error ERR_NO_JOURNAL :session \"" (c/escapeAsn session)
                           "\" :message \"no journal at .asl/run/agentLoop/" (c/escapeAsn session) ".journal\")")
              :exitCode exit)

fn journalPathOf rootDir: String session: String -> String
  (pyJoin (pyJoin rootDir ".asl/run/agentLoop") (str session ".journal"))

(schema ReportState
  (:f task String)
  (:f hint (Option String))
  (:f lastTurn Int64)
  (:f note (Option String))
  (:f gates (List (Pair String String)))
  (:f prevGate Bool)
  (:f result (Option String)))

fn reportLine st: ReportState line: String -> ReportState
  (let [s (pv/pyStrip line)]
    (cond
      ((stringStartsWith? s "(:session ")
        (with st :task (optionOr (quotedField s ":task" true) st.task) :hint (journalModeHint s) :prevGate false))
      ((stringStartsWith? s "(:turn ")
        (with st :lastTurn (match (turnAtStart s) ((some t) (max t st.lastTurn)) ((none) st.lastTurn)) :note (match (noteLine s) ((some raw) (some raw)) ((none) st.note)) :prevGate false))
      ((stringStartsWith? s "(:gate ")
        (match (gateLine s)
          ((none) st)
          ((some g)
            (with st :gates (listAppend (if st.prevGate st.gates (list)) (list g)) :prevGate true))))
      ((stringStartsWith? s "(:result ")
        (with st :prevGate false :result (some (optionOr (statusField s) "unknown"))))
      (else st)))

fn ! stagedUnder dir: String rel: String -> (List String)
  (match (dirList dir)
    ((err _) (list))
    ((ok names)
      (let [kinds (map (fn [name]
                         (let [path (pyJoin dir name)
                               isLink (match (fileLstat path) ((ok ls) ls.isSymlink) ((err _) false))
                               dirLike (isDir path)]
                           (pair name (if dirLike (if isLink "skip" "dir") "file"))))
                       names)
            files (map (fn [k] (pyJoin rel (pairFirst k))) (filter (fn [k] (= (pairSecond k) "file")) kinds))
            dirs (filter (fn [k] (= (pairSecond k) "dir")) kinds)]
        (fold (fn [acc k] (listAppend acc (stagedUnder (pyJoin dir (pairFirst k)) (pyJoin rel (pairFirst k)))))
              files dirs))))

fn quoteEach xs: (List String) -> String
  (stringJoin (map (fn [x] (str "\"" (c/escapeAsn x) "\"")) xs) " ")

fn ! resumeReport session: String rootDir: String -> MainResult
  (let [path (journalPathOf rootDir session)]
    (if (or (not (sessionOk session)) (not (isFile path)))
      (noJournal session 1)
      (match (fileReadString path)
        ((err e)
          (MainResult :stdout (str "(:agentReceipt :status :rejected :error ERR_JOURNAL_READ :session \"" (c/escapeAsn session)
                                   "\" :message \"" (c/escapeAsn e) "\")")
                      :exitCode 1))
        ((ok text)
          (let [st (fold reportLine
                         (ReportState :task "" :hint none :lastTurn 0 :note none :gates (list) :prevGate false :result none)
                         (go/pySplitLines (pv/universalNewlines text) false))
                status (match st.result ((none) "resumable") ((some r) (if (= r "ok") "done" "escalated")))
                stageDir (pyJoin (pyJoin rootDir ".asl/vfs") session)
                staged (if (isDir stageDir) (stagedUnder stageDir "") (list))
                shown (listTake staged 20)]
            (MainResult
              :stdout (str "(:agentReceipt :status :" status " :session \"" (c/escapeAsn session) "\""
                           " :task \"" st.task "\""
                           (match st.hint ((some h) (if (stringEmpty? h) "" (str " :modeHint \"" (c/escapeAsn h) "\""))) ((none) ""))
                           " :lastTurn " (stringFromInt64 st.lastTurn)
                           (match st.note ((some raw) (str " :note \"" raw "\"")) ((none) ""))
                           " :lastGates (" (stringJoin (map (fn [g] (str "(:cmd \"" (pairFirst g) "\" :exit " (pairSecond g) ")")) st.gates) " ") ")"
                           " :result " (match st.result ((some r) (str ":" r)) ((none) "none"))
                           " :staged " (stringFromInt64 (listLength staged))
                           " :stagedPaths (" (quoteEach shown) ")"
                           " :more " (stringFromInt64 (- (listLength staged) (listLength shown))) ")")
              :exitCode 0))))))


(schema TurnSlot
  (:f turn Int64)
  (:f sent (Option String))
  (:f got (Option String)))

(schema ResumeScan
  (:f header (Option ResumeState))
  (:f malformed (Option String))
  (:f slots (List TurnSlot))
  (:f note String)
  (:f result (Option String))
  (:f text String))

fn turnEntry s: String -> (Option (Pair Int64 (Pair String String)))
  (let [bs (stringToBytes s)
        n (bytesLength bs)]
    (if (not (litAt s 0 "(:turn "))
      none
      (let [e (runEnd bs n 7 isDigitByte)]
        (if (or (= e 7) (not (litAt s e " :")))
          none
          (let [kindEnd (runEnd bs n (+ e 2) isAlphaByte)
                kind (c/sliceOf s (+ e 2) kindEnd)]
            (if (or (not (listContains? (list "reply" "observation" "retryBrief" "answer" "note") kind)) (not (litAt s kindEnd " ")))
              none
              (match (quotedAt s bs n (+ kindEnd 1))
                ((none) none)
                ((some hit)
                  (if (and (= (+ (pairSecond hit) 1) n) (litAt s (pairSecond hit) ")"))
                    (match (stringToInt64 (c/sliceOf s 7 e))
                      ((some t) (some (pair t (pair kind (pairFirst hit)))))
                      ((none) none))
                    none)))))))))

fn listStrings s: String bs: Bytes n: Int64 i: Int64 acc: (List String) -> (Option (List String))
  (let [k (spacesEnd bs n i)]
    (match (quotedAt s bs n k)
      ((some hit) (listStrings s bs n (pairSecond hit) (cons (pairFirst hit) acc)))
      ((none) (if (= (byteAt bs n k) 41) (some (listReverse acc)) none))))

fn listField s: String key: String -> (List String)
  (let [bs (stringToBytes s)
        n (bytesLength bs)
        lit (str key " (")]
    (map c/asnUnescape
      (optionOr (searchFrom s lit 0 (fn [p] (listStrings s bs n (+ p (stringLength lit)) (list)))) (list))))

fn contextTokensField s: String -> (Option Int64)
  (let [bs (stringToBytes s)
        n (bytesLength bs)]
    (searchFrom s ":contextTokens " 0
      (fn [p] (let [q (+ p 15) e (runEnd bs n q isDigitByte)]
                (if (> e q) (stringToInt64 (c/sliceOf s q e)) none)))))

fn headerOf session: String journal: String line: String text: String -> (Result ResumeState String)
  (match (quotedField line ":task" false)
    ((none) (err "the session header has no :task string"))
    ((some rawTask)
      (let [intent (quotedField (removeQuotedField line ":task" false) ":intent" false)]
        (ok (ResumeState :session session :journal journal :task (c/asnUnescape rawTask) :modeHint (journalModeHint line)
                         :intent (match intent ((some raw) (if (= raw "auto") none (some (c/asnUnescape raw)))) ((none) none))
                         :owns (listField line ":owns") :gates (listField line ":gates")
                         :base (match (quotedField line ":base" false) ((some raw) (c/asnUnescape raw)) ((none) ""))
                         :contextTokens (contextTokensField line) :note "" :result none :history (list) :turn 0 :reply ""
                         :plan (if (stringEndsWith? line " :plan true)") (some (pl/planReplay text)) none))))))

fn slotPut slots: (List TurnSlot) turn: Int64 kind: String text: String -> (List TurnSlot)
  (let [old (optionOr (listHead (filter (fn [t] (= t.turn turn)) slots)) (TurnSlot :turn turn :sent none :got none))
        slot (cond
               ((= kind "note") old)
               ((= kind "reply") (TurnSlot :turn turn :sent (some text) :got old.got))
               (else (TurnSlot :turn turn :sent old.sent :got (some text))))]
    (listAppend (filter (fn [t] (!= t.turn turn)) slots) (list slot)))

fn scanLine session: String journal: String sc: ResumeScan line: String -> ResumeScan
  (if (some? sc.malformed)
    sc
    (let [withHeader (if (and (stringStartsWith? line "(:session ") (none? sc.header))
                       (match (headerOf session journal line sc.text)
                         ((ok h) (with sc :header (some h) :malformed none))
                         ((err e) (with sc :header none :malformed (some e))))
                       sc)
          withTurn (match (turnEntry line)
                     ((none) withHeader)
                     ((some entry)
                       (let [turn (pairFirst entry)
                             kind (pairFirst (pairSecond entry))
                             text (c/asnUnescape (pairSecond (pairSecond entry)))]
                         (ResumeScan :header withHeader.header :malformed withHeader.malformed
                                     :slots (slotPut withHeader.slots turn kind text)
                                     :note (if (= kind "note") (str "(:note \"" (c/escapeAsn text) "\")") withHeader.note)
                                     :result withHeader.result :text text))))]
      (if (stringStartsWith? line "(:result ")
        (match (keywordField line ":status")
          ((some r) (ResumeScan :header withTurn.header :malformed withTurn.malformed :slots withTurn.slots
                                :note withTurn.note :result (some r) :text withTurn.text))
          ((none) (ResumeScan :header withTurn.header :malformed (some "a result line has no :status keyword") :slots withTurn.slots
                              :note withTurn.note :result withTurn.result :text withTurn.text)))
        withTurn)))

fn resumeError session: String message: String -> String
  (str "(:agentReceipt :status :rejected :error ERR_RESUME :session \"" (c/escapeAsn session) "\" :message \"" message "\")")

fn ! journalResume session: String rootDir: String -> (Result ResumeState String)
  (let [path (journalPathOf rootDir session)]
    (if (or (not (sessionOk session)) (not (isFile path)))
      (err (noJournal session 2).stdout)
      (match (fileReadString path)
        ((err e) (err (str "(:agentReceipt :status :rejected :error ERR_JOURNAL_READ :session \"" (c/escapeAsn session) "\" :message \"" (c/escapeAsn e) "\")")))
        ((ok raw)
          (let [text (pv/universalNewlines raw)
                sc (fold (fn [acc line] (scanLine session path acc line))
                         (ResumeScan :header none :malformed none :slots (list) :note "" :result none :text text)
                         (go/pySplitLines text false))
                replied (listSortBy (fn [t] t.turn) (filter (fn [t] (some? t.sent)) sc.slots))]
            (match sc.malformed
              ((some m) (err (str "(:agentReceipt :status :rejected :error ERR_JOURNAL_READ :session \"" (c/escapeAsn session) "\" :message \"" (c/escapeAsn m) "\")")))
              ((none)
                (match sc.header
                  ((none) (err (resumeError session "the journal holds no session header or no turn")))
                  ((some h)
                    (cond
                      ((listEmpty? replied) (err (resumeError session "the journal holds no session header or no turn")))
                      ((= sc.result (some "ok")) (err (resumeError session "the session ended :ok")))
                      (else
                        (let [last (optionOr (listLast replied) (c/firstOf replied))
                              older (listTake replied (- (listLength replied) 1))]
                          (ok (ResumeState :session session :journal path :task h.task :modeHint h.modeHint :intent h.intent
                                           :owns h.owns :gates h.gates :base h.base :contextTokens h.contextTokens
                                           :note sc.note :result sc.result
                                           :history (map (fn [t] (ResumeTurn :turn t.turn :sent (optionOr t.sent "") :got (optionOr t.got ""))) older)
                                           :turn last.turn :reply (optionOr last.sent "") :plan h.plan))))))))))))))


fn unbackedList texts: (List String) -> String
  (if (listEmpty? texts) "" (str " :unbackedClaims (" (quoteEach texts) ")"))

fn nonEmpty o: (Option String) -> (Option String)
  (match o ((some s) (if (stringEmpty? s) none (some s))) ((none) none))

fn gateCmd g: j/Json -> String
  (match (j/jsonGet g "cmd") ((some v) (pv/pyStr v)) ((none) ""))

fn keptFindings xs: (List String) -> (List String)
  (filter (fn [f] (not (stringEmpty? f))) (map pv/pyStrip xs))

fn unavailableSpecText reasons: (List String) -> String
  (str " :specCheck (:verdict unavailable :reviewer unavailable :reasons ("
       (stringJoin (map (fn [x] (str "\"" (c/escapeAsn x) "\"")) reasons) " ") "))")

; (:m :ref LEON-WRITE-FAIL-CLASSIFY :do "why the run stopped, for a receipt the conductor journal cuts short: the loop signal that ended it (turnBudget wallBudget tokenBudget readStreak modelEscalated noWrite doneNoWrite malformedReply parseDefect repeatFailure provider noReply gateIntegrity), else error for a run that failed with an error, gateVacuous for a failed run whose declared gates were green before any write, done for ok, and the status otherwise")
fn stopCause status: String signal: (Option String) error: (Option String) vacuous: (List String) -> String
  (match (nonEmpty signal)
    ((some s) s)
    ((none)
      (cond
        ((some? (nonEmpty error)) "error")
        ((= status "ok") "done")
        ((and (= status "failed") (not (listEmpty? vacuous))) "gateVacuous")
        (else status))))

fn replyOp reply: String -> String
  (match (stringIndexOf reply ":op \\\"")
    ((some at)
      (let [rest (c/sliceOf reply (+ at 6) (stringLength reply))]
        (c/sliceOf rest 0 (optionOr (stringIndexOf rest "\\") (stringLength rest)))))
    ((none)
      (cond
        ((stringEmpty? (stringTrim reply)) "empty")
        ((stringStartsWith? reply "(:")
          (let [rest (c/sliceOf reply 2 (stringLength reply))
                ends (map (fn [o] (optionOr o 0)) (filter (fn [o] (some? o)) (list (stringIndexOf rest " ") (stringIndexOf rest ")"))))]
            (c/sliceOf rest 0 (optionOr (listMin ends) (stringLength rest)))))
        (else "prose"))))

; (:m :ref LEON-WRITE-FAIL-CLASSIFY :do "the last reply the journal holds, as (:turn N :op name): the op of a (:step :op ...) reply, else the head of its first form, empty or prose")
fn lastStepIn text: String -> (Option String)
  (let [replies (filter (fn [l] (and (stringStartsWith? l "(:turn ") (stringContains? l " :reply \""))) (stringSplit text "\n"))]
    (match (listLast replies)
      ((none) none)
      ((some l)
        (let [at (optionOr (stringIndexOf l " :reply \"") 0)
              body (c/sliceOf l (+ at 9) (max (+ at 9) (- (stringLength l) 2)))]
          (some (str "(:turn " (c/sliceOf l 7 at) " :op \"" (c/escapeAsn (replyOp body)) "\")"))))))

fn ! liveLastStep! rootDir: String journal: (Option String) -> (Option String)
  (match journal
    ((some p) (match (fileReadString (pyJoin rootDir p)) ((ok text) (lastStepIn text)) ((err _) none)))
    ((none) none))

fn formatReceipt r: LoopResult -> String
  (str "(:agentReceipt :status :" r.status
       (match (nonEmpty r.stop) ((some s) (str " :stop " s)) ((none) ""))
       (match (nonEmpty r.lastStep) ((some l) (str " :lastStep " l)) ((none) ""))
       (if (> r.streak 0) (str " :streak " (stringFromInt64 r.streak)) "")
       r.repaired
       r.reads
       (match (nonEmpty r.servedAlias) ((some a) (str " :servedAlias \"" (c/escapeAsn a) "\"")) ((none) ""))
       (match (nonEmpty r.servedModel) ((some m) (str " :servedModel \"" (c/escapeAsn m) "\"")) ((none) ""))
       (match (nonEmpty r.modeHint) ((some m) (str " :modeHint \"" (c/escapeAsn m) "\"")) ((none) ""))
       (match (nonEmpty r.deliver) ((some d) (str " :deliver :" d)) ((none) ""))
       " :phases (" (stringJoin r.phases " ") ")"
       (match (nonEmpty r.session) ((some s) (str " :session \"" s "\"")) ((none) ""))
       (match (nonEmpty r.journal) ((some p) (str " :journal \"" p "\"")) ((none) ""))
       " :unbacked " (stringFromInt64 r.unbacked) (unbackedList r.unbackedClaims)
       (match r.contextTokens ((some t) (if (= t 0) "" (str " :contextTokens " (stringFromInt64 t)))) ((none) ""))
       (match r.turns ((some t) (str " :turns " (stringFromInt64 t))) ((none) ""))
       (if (listEmpty? r.gates)
         ""
         (str " :gates (" (stringJoin (map (fn [g] (str "(:cmd \"" (c/escapeAsn (gateCmd g)) "\" " (ctx/gateOutcome g) ")")) r.gates) " ") ")"))
       (match (nonEmpty r.escalate) ((some e) (str " :escalate (" e ")")) ((none) ""))
       (jr/handBackFields (nonEmpty r.patch) r.restored) (jr/writtenField r.written)
       (if (listEmpty? r.needsConfirm)
         ""
         (let [items (stringJoin (map (fn [x] (if (stringEmpty? x.error)
                                                (str "(:op \"" x.op "\" :blocked true)")
                                                (str "(:op \"" x.op "\" :error " x.error ")")))
                                      r.needsConfirm)
                                 " ")]
           (str " :needsConfirm (" items ")")))
       (if (listEmpty? r.ownsRejected)
         ""
         (str " :ownsRejected ("
              (stringJoin (map (fn [o] (str "(:turn " (stringFromInt64 o.turn) " :op \"" (c/escapeAsn o.op)
                                            "\" :file \"" (c/escapeAsn o.file) "\" :error ERR_OWNS)"))
                               r.ownsRejected)
                          " ")
              ")"))
       (match (nonEmpty r.error) ((some e) (str " :error " e)) ((none) ""))
       (if (listEmpty? r.gatePreflight) "" (str " :gatePreflight (" (go/formatGatePreflight r.gatePreflight) ")"))
       (if r.parseDefect
         (str " :turn " (stringFromInt64 (match r.parseDefectTurn ((some t) (if (= t 0) 1 t)) ((none) 1))) " :parse-defect true")
         "")
       (match r.findings ((some fs) (str " :findings (" (stringJoin (keptFindings fs) " ") ")")) ((none) ""))
       (match r.queueWaitSec ((some q) (str " :queueWaitSec " (stringFromFloat64 q))) ((none) ""))
       (match r.execSec ((some e) (str " :execSec " (stringFromFloat64 e))) ((none) ""))
       (match r.usage
         ((some u) (str " :usage (:input " (stringFromInt64 u.input) " :cached " (stringFromInt64 u.cached)
                        " :output " (stringFromInt64 u.output) ")"))
         ((none) ""))
       (match r.batching
         ((some b)
           (let [rates (rt/batchingRates b.turns b.ops b.single)]
             (str " :batching (:opsPerTurn " (stringFromFloat64 (pairFirst rates)) " :singleOpShare " (stringFromFloat64 (pairSecond rates))
                  " :opTurns " (stringFromInt64 b.turns) ")")))
         ((none) ""))
       (match r.plan ((some p) (pl/planField p)) ((none) ""))
       (if (listEmpty? r.vacuousGates) "" (str " :vacuousGates (" (stringJoin (map (fn [g] (str "\"" (c/escapeAsn g) "\"")) r.vacuousGates) " ") ")"))
       (match r.specCheck
         ((some v) (cond
                     ((= v.verdict "skipped") (str " :specCheck (:verdict skipped :reason " (optionOr (listHead v.reasons) "noGrader") ")"))
                     ((= v.verdict "unavailable") (unavailableSpecText v.reasons))
                     (else (str " :specCheck (:verdict " v.verdict " :model \"" (c/escapeAsn v.model) "\" :reasons ("
                        (stringJoin (map (fn [x] (str "\"" (c/escapeAsn x) "\"")) v.reasons) " ") "))"))))
         ((none) ""))
       ")")


fn blockEnd source: String from: Int64 -> Int64
  (let [tail (c/sliceOf source from (stringLength source))
        ends (map (fn [o] (optionOr o 0)) (filter (fn [o] (some? o)) (map (fn [m] (stringIndexOf tail m)) (list "\nfn " "\n(schema " "\nenum "))))]
    (match (listMin ends)
      ((some e) (+ from e))
      ((none) (stringLength source))))

fn fnBody source: String name: String -> (Option String)
  (let [src (str "\n" source)]
    (match (stringIndexOf src (str "\nfn " name " "))
      ((none) none)
      ((some at) (some (c/sliceOf src (+ at 1) (blockEnd src (+ at 1)))))))

fn literalsIn s: String bs: Bytes n: Int64 i: Int64 acc: (List String) -> (List String)
  (cond
    ((>= i n) (listReverse acc))
    ((= (bytesGet bs i) 59) (literalsIn s bs n (lineEnd bs n i) acc))
    ((= (bytesGet bs i) 34)
      (match (stringTokenEnd bs n (+ i 1) false)
        ((some e) (literalsIn s bs n e (cons (c/sliceOf s (+ i 1) (- e 1)) acc)))
        ((none) (listReverse acc))))
    (else (literalsIn s bs n (+ i 1) acc)))

fn keyByte b: Int64 -> Bool
  (or (isWordByte b) (= b 45))

fn keysIn s: String bs: Bytes n: Int64 i: Int64 acc: (List String) -> (List String)
  (cond
    ((>= i n) (listReverse acc))
    ((and (= (bytesGet bs i) 58) (isAlphaByte (byteAt bs n (+ i 1))))
      (let [e (runEnd bs n (+ i 1) keyByte)]
        (keysIn s bs n e (cons (c/sliceOf s (+ i 1) e) acc))))
    (else (keysIn s bs n (+ i 1) acc)))

fn keysOf s: String -> (List String)
  (let [bs (stringToBytes s)] (keysIn s bs (bytesLength bs) 0 (list)))

fn dedupe xs: (List String) acc: (List String) -> (List String)
  (cond
    ((listEmpty? xs) (listReverse acc))
    ((listContains? acc (c/firstOf xs)) (dedupe (c/restOf xs) acc))
    (else (dedupe (c/restOf xs) (cons (c/firstOf xs) acc))))

fn afterHead keys: (List String) -> (Option (List String))
  (cond
    ((listEmpty? keys) none)
    ((= (c/firstOf keys) "agentReceipt") (some (c/restOf keys)))
    (else (afterHead (c/restOf keys))))

fn receiptFieldsIn source: String -> (Result (List String) String)
  (match (fnBody source "formatReceipt")
    ((none) (err "asl/packages/asl-agent/src/main.asl has no fn formatReceipt"))
    ((some body)
      (let [bs (stringToBytes body)
            keys (fold (fn [acc lit] (listAppend acc (keysOf lit))) (list) (literalsIn body bs (bytesLength bs) 0 (list)))]
        (match (afterHead keys)
          ((none) (err "formatReceipt writes no (:agentReceipt form"))
          ((some fields) (ok (dedupe (filter (fn [k] (not (listContains? (list "cmd" "exit" "op" "blocked") k))) fields) (list))))))))

fn ! receiptFieldNames rootDir: String -> (Result (List String) String)
  (match (fileReadString (pyJoin rootDir "asl/packages/asl-agent/src/main.asl"))
    ((err e) (err e))
    ((ok source) (receiptFieldsIn source)))


fn infoText info: j/Json key: String -> String
  (match (j/jsonGet info key) ((some v) (pv/pyStr v)) ((none) ""))

fn infoItems v: (Option j/Json) -> (List j/Json)
  (match v ((some x) (match x ((j/jarr xs) xs) (_ (list)))) ((none) (list)))

fn infoFlag info: j/Json key: String -> String
  (match (j/jsonGet info key)
    ((some v) (if (truthy v) (str " :" key " \"" (pv/pyStr v) "\"") ""))
    ((none) ""))

fn formatDryRun info: j/Json systemPrompt: String owns: (List String) -> String
  (str "(:dryRunReceipt :vendor \"" (infoText info "vendor") "\" :owns (" (quoteEach owns) ")"
       " :cwd \"" (infoText info "cwd") "\""
       (match (j/jsonGet info "request")
         ((some req)
           (str " :request (:url \"" (infoText req "url") "\" :model \"" (infoText req "model") "\" :agent \"" (infoText req "agent") "\""
                " :addDirs (" (stringJoin (map (fn [d] (str "\"" (pv/pyStr d) "\"")) (infoItems (j/jsonGet req "addDirs"))) " ") ")"
                " :workspace \"" (infoText req "workspace") "\" :timeout " (infoText req "timeout")
                " :queue_timeout " (infoText req "queue_timeout") ")"
                " :note \"gateway replaces --agent aslLoop --print-timeout --output-format json\""))
         ((none)
           (match (j/jsonGet info "argv")
             ((some a) (if (truthy a) (str " :argv \"" (c/escapeAsn (stringJoin (map pv/pyStr (infoItems (some a))) " ")) "\"") ""))
             ((none) ""))))
       (infoFlag info "agentFile") (infoFlag info "agentFrontmatter") (infoFlag info "modelInstructionsFile")
       (match (j/jsonGet info "stdinRedirected") ((some v) (if (truthy v) " :stdinRedirected true" "")) ((none) ""))
       " :systemPrompt \"" (c/escapeAsn systemPrompt) "\")")


fn rejectWith fields: String exit: Int64 -> MainResult
  (MainResult :stdout (str "(:agentReceipt :status :rejected " fields ")") :exitCode exit)

fn unknownArg! uop: String -> MainResult
  (rejectWith (str ":error ERR_UNKNOWN_ARG :key \"" uop "\" :nearest \"" (nearestKey! uop) "\""
                   " :accepted (" (stringJoin (map (fn [k] (str "\"" k "\"")) (acceptedKeys)) " ") ")"
                   " :message \"" (c/escapeAsn (str "unknown argument '" uop "' is not a recognised parameter (not an op; see ERR_EFFECT_UNDECLARED for ops inside the loop)")) "\"")
              2)

fn contextFileRejection kind: String path: String -> MainResult
  (let [message (cond
                  ((= kind "outside_repo") (str "contextFile outside repository: " path))
                  ((= kind "not_found") (str "contextFile not found: " path))
                  (else (str "contextFile could not be read: " path)))]
    (rejectWith (str ":error ERR_CONTEXT_FILE :path \"" (c/escapeAsn path) "\" :message \"" (c/escapeAsn message) "\"") 2))

fn inRange o: (Option Int64) lo: Int64 hi: Int64 -> Bool
  (match o ((some v) (and (>= v lo) (<= v hi))) ((none) false))

fn rstripSlash s: String -> String
  (if (and (stringEndsWith? s "/") (> (stringLength s) 0)) (rstripSlash (c/sliceOf s 0 (- (stringLength s) 1))) s)

fn ! expandUser p: String -> String
  (if (not (stringStartsWith? p "~"))
    p
    (let [cut (match (stringIndexOf (c/sliceOf p 1 (stringLength p)) "/") ((some off) (+ off 1)) ((none) (stringLength p)))]
      (if (!= cut 1)
        p
        (match (envGet "HOME")
          ((some home) (let [r (str (rstripSlash home) (c/sliceOf p cut (stringLength p)))] (if (stringEmpty? r) "/" r)))
          ((none) p)))))

fn supportedBackends -> (List String)
  (list "agy" "codex" "claude")

fn defaultModel backend: String -> String
  (if (= backend "agy") "gemini-3.8-flash" backend)

fn optText v: (Option j/Json) -> (Option String)
  (match v ((some x) (some (textValue x))) ((none) none))

fn modeOf hint: (Option String) -> (Option String)
  (match hint ((some m) (if (or (= m "auto") (= m "")) none (some m))) ((none) none))

fn hexByte b: Int64 -> String
  (str (c/sliceOf "0123456789abcdef" (/ b 16) (+ (/ b 16) 1)) (c/sliceOf "0123456789abcdef" (mod b 16) (+ (mod b 16) 1)))

fn ! newSessionId -> (Result String String)
  (match (fileReadRange "/dev/urandom" 0 8)
    ((err e) (err e))
    ((ok bs)
      (if (= (bytesLength bs) 8)
        (ok (stringJoin (map (fn [i] (hexByte (bytesGet bs i))) (list 0 1 2 3 4 5 6 7)) ""))
        (err "/dev/urandom gave fewer than 8 bytes"))))

; (:m :ref LEON-REPEAT-OP :do "a turn whose op receipts include a rejected, error or failed one and that persisted nothing is a failed turn; the same reply failing on failureCap consecutive turns escalates instead of repeating to the wall budget")
fn withCounts st: ls/LoopState counts: (Map String Int64) -> ls/LoopState
  (with st :failureCounts counts)

fn repeatFailureCap -> Int64
  3

; (:m :ref LEON-DONE-LOOP :do "a turn that sent only done, wrote nothing and left the run not terminal counts toward the doneNoWrite stop; the count lives in the LoopState doneNoWriteStreak field")
; (:m :ref LEON-MALFORMED-TOOLTEXT :do "node2 stalls.asn, 8 rows: a model sent a broken tool-call wrapper such as <:step<</arg_value>>>> that holds no parseable step; the first such reply is answered with the expected shape, the second in a row ends the run with stop cause malformedReply, counted in the LoopState malformedStreak field")
fn brokenWrapper? text: String -> Bool
  (or (stringContains? text "<:step") (or (stringContains? text "arg_value>") (or (stringContains? text "<arg_key") (or (stringContains? text "tool_call>") (stringContains? text "<step")))))

fn malformedHint -> String
  "(:malformed :error ERR_NO_STEP :message \"no (:step ...) in that reply; the tool wrapper is not part of the protocol\" :expect \"(:step :op \\\"read\\\" :file \\\"path\\\")\")"

; (:m :ref LEON-WRITE-FAIL-TOP :do "node2 2026-11-17: readStreak stops with 12 turns and 2 reads; a turn whose every step names no op (only ERR_NO_OP receipts) read nothing, so it holds the read streak like a broken wrapper, gets the expected shape back once and the second such turn in a row ends the run as malformedReply")
fn unnamedStep? op: (List (Pair String c/KvVal)) -> Bool
  (and (stringEmpty? (liveOpName op))
    (match (c/dictGet op "type") ((some v) (match v ((c/kvStr t) (= t "step")) (_ false))) ((none) false)))

fn unnamedOnly? ops: (List (List (Pair String c/KvVal))) -> Bool
  (and (not (listEmpty? ops)) (listAll? unnamedStep? ops))

fn unnamedHint -> String
  "(:malformed :error ERR_NO_OP :message \"no step in that reply names an op; the op is a double-quoted name right after :op, every argument a :key value pair\" :expect \"(:step :op \\\"read\\\" :file \\\"path\\\")\")"

; (:m :ref LEON-STEP-BODY-LOST :do "the reply as the provider path handed it over, before prefill, untagging, raw binding and repair, for a turn that named no op or whose step shapes were rewritten or left: node2 kept only the repaired text, so a lost call could not be traced; at most rawReplyCap chars, with :chars the full length")
fn rawReplyCap -> Int64
  2000

; (:m :ref LEON-STEP-BODY-LOST :do "the cut point moved back off UTF-8 continuation bytes, so a capped raw row never splits a character")
fn charCut bs: Bytes k: Int64 -> Int64
  (if (and (> k 0) (and (< k (bytesLength bs)) (let [b (bytesGet bs k)] (and (>= b 128) (< b 192))))) (charCut bs (- k 1)) k)

fn rawReplyRow turn: Int64 raw: String due: Bool -> (Option String)
  (if (not due) none
    (some (str "(:turn " (stringFromInt64 turn) " :rawReply \"" (c/escapeAsn (c/sliceOf raw 0 (charCut (stringToBytes raw) (min (stringLength raw) (rawReplyCap))))) "\" :chars " (stringFromInt64 (stringLength raw)) ")\n")))

; (:m :ref LEON-WRITE-FAIL-TOP :do "one (:turn N :shape :repaired (K ...) :left (K ...)) journal row for a reply whose step forms were rewritten or left unrepaired by tc/canonSteps; none when both are empty")
fn shapeRow turn: Int64 repaired: (List String) left: (List String) -> (Option String)
  (if (and (listEmpty? repaired) (listEmpty? left))
    none
    (some (str "(:turn " (stringFromInt64 turn) " :shape :repaired (" (stringJoin repaired " ") ") :left (" (stringJoin left " ") "))\n")))

fn shapeKinds rows: (List String) key: String -> (List String)
  (fold (fn [acc l] (match (stringIndexOf l (str key " ("))
      ((none) acc)
      ((some k) (let [rest (c/sliceOf l (+ k (stringLength key) 2) (stringLength l))
                      body (c/sliceOf rest 0 (optionOr (stringIndexOf rest ")") (stringLength rest)))]
        (listAppend acc (filter (fn [w] (not (stringEmpty? w))) (stringSplit body " ")))))))
    (list) rows)

fn tallyKinds kinds: (List String) -> String
  (stringJoin (map (fn [k] (str "(:" k " " (stringFromInt64 (listLength (filter (fn [x] (= x k)) kinds))) ")")) (dedupeStrings kinds (list))) " ")

fn dedupeStrings xs: (List String) acc: (List String) -> (List String)
  (if (listEmpty? xs) acc
    (dedupeStrings (c/restOf xs) (if (listContains? acc (c/firstOf xs)) acc (listAppend acc (list (c/firstOf xs))))))

; (:m :ref LEON-WRITE-FAIL-TOP :do "the receipt's :repaired field from the journal's shape rows: :turns that had a rewritten or unrepaired step form, then each kind with its count under :kinds and :left; empty when no row")
fn repairedIn text: String -> String
  (let [rows (filter (fn [l] (and (stringStartsWith? l "(:turn ") (stringContains? l " :shape :repaired ("))) (stringSplit text "\n"))
        rep (shapeKinds rows ":repaired")
        left (shapeKinds rows ":left")]
    (if (listEmpty? rows) ""
      (str " :repaired (:turns " (stringFromInt64 (listLength rows)) " :kinds (" (tallyKinds rep) ") :left (" (tallyKinds left) "))")))

fn malformedStreakOf st: ls/LoopState -> Int64
  st.malformedStreak

fn withMalformedStreak st: ls/LoopState n: Int64 -> ls/LoopState
  (with st :malformedStreak n)

fn doneStreakOf st: ls/LoopState -> Int64
  st.doneNoWriteStreak

fn withDoneStreak st: ls/LoopState n: Int64 -> ls/LoopState
  (with st :doneNoWriteStreak n)

fn failedReceipts? receipts: String -> Bool
  (or (stringContains? receipts ":status :rejected") (or (stringContains? receipts ":status :error") (stringContains? receipts ":status :failed")))

; (:m :ref AGENT-AUDIT-FIX :do "K9 (180426873) answers a read of an owned file that does not exist yet as ok with the write shape, no error code, so such turns counted as plain reads again and the run ended in readStreak (ownedMissingTest red since then); the read is known by its note and still extends the streak at most notFoundStreakCap turns")
fn notFoundReceipts? receipts: String -> Bool
  (or (stringContains? receipts "ERR_FILE_NOT_FOUND") (or (stringContains? receipts "ERR_SYMBOL_NOT_FOUND") (stringContains? receipts (ao/ownedNewNote))))

; (:m :ref LEON-IDENTICAL-2 :do "node2 2026-11-03: 18 repeatFailure stops, 11 with a delimiter refusal the model resent byte-identical; on the turn before the cap the refusal text and the instruction to change the content are appended to what the model gets back")
fn refusalOf receipts: String -> String
  (let [line (optionOr (listHead (filter (fn [l] (and (failedReceipts? l) (not (stringContains? l ":echoed true")))) (stringSplit receipts "\n"))) "")
        msg (optionOr (quotedAfter line ":message") "")
        hint (optionOr (quotedAfter line ":hint") "")]
    (let [full (str msg (if (stringEmpty? hint) "" (str " ; " hint)))]
      (c/sliceOf full 0 (min 600 (stringLength full)))))

fn repeatHint receipts: String repeats: Int64 -> String
  (str "(:repeated :times " (stringFromInt64 repeats) " :refusal \"" (c/escapeAsn (refusalOf receipts)) "\" :do \"change the content, do not resend\")")

; (:m :ref LEON-RAW-PROTOCOL :do "a rejected write that only answers an :error code the model copied into its step (:echoed true) is not a new attempt, so it does not count toward the repeat cap")
fn countedFailures? receipts: String -> Bool
  (failedReceipts? (stringJoin (filter (fn [l] (not (stringContains? l ":echoed true"))) (stringSplit receipts "\n")) "\n"))

; (:m :ref LEON-RAW-PROTOCOL :do "7de069c5874e6633: gates green from turn 1 on owned files a lower rung had changed, (:step :op done) twice, no session write, so patchReady never held and the run looped to a repeatFailure; owned files differing from HEAD or from the session's start commit count as the patch")
fn ! ownedChanged! owns: (List String) rootDir: String startHead: (Option String) -> Bool
  (if (listEmpty? owns)
    false
    (or (not (listEmpty? (resultOr (go/changedOwnedFiles! owns rootDir none) (list))))
      (match startHead
        ((some h) (match (jr/git! rootDir (listAppend (list "diff" "--name-only" h "HEAD" "--") owns))
          ((ok o) (and (= o.exitCode 0) (not (stringEmpty? (stringTrim o.stdout)))))
          ((err _) false)))
        ((none) false))))

; (:m :ref PER-TURN-GATE :do "a turn whose ops all only read, or only write and edit without persisting a change (an edit whose :old is not in the file), changes nothing the gates see, so it reuses the last verdict instead of rerunning the task gates (a suite gate cost minutes per read turn; one calibration run repeated a failing edit 24 times and gated each); a turn that wrote, any other op, an unnamed form or (:done) still runs them")
fn readOnlyOps -> (List String)
  (list "read" "query" "q" "check" "outline" "tree" "diff" "tools" "help" "gitDiff" "gitLog" "gitShow" "gitStatus" "note" "observe" "search" "research" "crawl" "intent" "intel")

; (:m :ref LEON-READSTREAK-PIN :do "the forced edit-or-escalate rung: repeats of the same read or query since the last write that reach 4 after the reread ask was ignored refuse further reads and queries for the rest of the run (LEON-EFF-1: 74 readStreak events a day, the top one re-issued a single query 9x)")
fn rereadCapTurns -> Int64
  4

fn unchangedTurn? names: (List String) wrote: Bool -> Bool
  (and (not wrote) (and (not (listEmpty? names)) (listAll? (fn [n] (listContains? (listAppend (readOnlyOps) (list "write" "edit" "replaceDef")) n)) names)))

; (:m :ref GATE-DIGEST-REUSE :do "a worktree digest equal to the last gated digest reuses that verdict even when the turn has non-read op names")
fn reuseGateDigest? previous: (Option String) current: String -> Bool
  (match previous
    ((some digest) (= digest current))
    ((none) false))

fn ! worktreeDigest! owns: (List String) root: String -> String
  (rl/ownedDigest! owns root)

fn lastGateResultFor cmd: String prior: (List g/GateResult) -> (Option g/GateResult)
  (listHead (filter (fn [gate] (= (g/gateCmd gate) cmd)) (listReverse prior)))

fn reusedGateResults commands: (List String) prior: (List g/GateResult) -> (List g/GateResult)
  (listReverse (fold (fn [acc cmd]
    (match (lastGateResultFor cmd prior)
      ((some gate) (cons gate acc))
      ((none) acc))) (list) commands))

fn liveOpName op: (List (Pair String c/KvVal)) -> String
  (match (c/dictGet op "op")
    ((some value) (match value ((c/kvStr name) name) (_ "")))
    ((none) ""))

fn liveOpText op: (List (Pair String c/KvVal)) key: String -> String
  (match (c/dictGet op key)
    ((some value) (match value ((c/kvStr text) text) ((c/kvInt digits) digits)))
    ((none) ""))

; (:m :ref LOOP-BASELINE-STORED-GATE :do "turnPath over 52 journals, 278 turns: 34 turns asked for the gate before any change; a step that only asks for a declared gate is (:step :op gate) without :revert, or a run whose command is a declared gate (exec runs that as the gate too)")
fn gateAskOp? op: (List (Pair String c/KvVal)) gates: (List String) -> Bool
  (let [name (liveOpName op)
        cmd (stringTrim (let [argv (liveOpText op "argv")] (if (stringEmpty? argv) (liveOpText op "cmd") argv)))]
    (or (and (= name "gate") (stringEmpty? (liveOpText op "revert")))
      (and (= name "run") (listAny? (fn [gate] (= (stringTrim gate) cmd)) gates))))

; (:m :ref LOOP-BASELINE-STORED-GATE :do "a turn that asks for a gate and can change nothing the gate sees: every step is a gate request or read-only")
fn gateAskTurn? ops: (List (List (Pair String c/KvVal))) gates: (List String) -> Bool
  (and (listAny? (fn [op] (gateAskOp? op gates)) ops)
    (listAll? (fn [op] (or (gateAskOp? op gates) (listContains? (readOnlyOps) (liveOpName op)))) ops))

; (:m :ref LOOP-BASELINE-STORED-GATE :do "the stored verdicts a turn may answer from: taken on this owned-tree digest and carrying a verdict (a timeout is none)")
fn memoValid memo: (List ls/GateMemo) digest: String -> (List ls/GateMemo)
  (if (stringEmpty? digest) (list)
    (filter (fn [entry] (and (= entry.digest digest) (not (g/gateTimeout entry.result)))) memo))

fn memoFor cmd: String memo: (List ls/GateMemo) -> (Option ls/GateMemo)
  (listHead (filter (fn [entry] (= (g/gateCmd entry.result) cmd)) memo))

; (:m :ref LOOP-BASELINE-STORED-GATE :do "the stored results for these gates in order, only when every one of them is stored")
fn memoResults cmds: (List String) memo: (List ls/GateMemo) -> (Option (List g/GateResult))
  (if (or (listEmpty? cmds) (not (listAll? (fn [cmd] (some? (memoFor cmd memo))) cmds)))
    none
    (some (listFlatMap (fn [cmd] (match (memoFor cmd memo) ((some entry) (list entry.result)) ((none) (list)))) cmds)))

fn memoSince cmds: (List String) memo: (List ls/GateMemo) -> Int64
  (fold (fn [acc cmd] (match (memoFor cmd memo) ((some entry) (max acc entry.turn)) ((none) acc))) 0 cmds)

fn memoRec entry: ls/GateMemo -> (List (Pair String ex/Val))
  (list (pair "cmd" (ex/vStr (g/gateCmd entry.result))) (pair "exit" (ex/vInt (g/gateExit entry.result)))
    (pair "stdout" (ex/vStr (g/gateStdout entry.result))) (pair "stderr" (ex/vStr (g/gateStderr entry.result)))
    (pair "since" (ex/vInt entry.turn)))

fn gateWhyWords -> (List String)
  (list "ERR_" "FAIL" "fail" "Error" "error" "assert" "panic" "not found" "No such")

; (:m :ref LOOP-BASELINE-STORED-GATE :do "the first line of a red gate's output that names a cause, else its first non-blank line, at most 200 bytes")
fn gateWhy result: g/GateResult -> String
  (let [lines (filter (fn [line] (not (stringEmpty? line))) (map stringTrim (stringSplit (str (g/gateStdout result) "\n" (g/gateStderr result)) "\n")))
        named (filter (fn [line] (listAny? (fn [word] (stringContains? line word)) (gateWhyWords))) lines)
        line (optionOr (listHead named) (optionOr (listHead lines) ""))]
    (if (> (stringLength line) 200) (ts/stringClipUtf8 line 200) line))

; (:m :ref LOOP-BASELINE-STORED-GATE :do "what the pass before the first turn found, one form in the first turn's own text: per declared gate green, red with exit and first cause line, or lost, with the executed assertions when the output states them; a fact only, empty when no baseline ran")
fn baselineForm gates: (List String) memo: (List ls/GateMemo) -> String
  (let [before (filter (fn [entry] (= entry.turn 0)) memo)
        row (fn [k]
              (let [cmd (optionOr (listGet gates k) "")
                    head (str "(:n " (stringFromInt64 (+ k 1)) " :cmd \"" (c/escapeAsn cmd) "\"")]
                (match (memoFor cmd before)
                  ((none) "")
                  ((some entry)
                    (let [result entry.result
                          asserts (match (cb/executedAsserts (g/gateStdout result)) ((some count) (str " :asserts " (stringFromInt64 count))) ((none) ""))]
                      (cond
                        ((g/gateTimeout result) (str head " :state lost)"))
                        ((= (g/gateExit result) 0) (str head " :state green" asserts ")"))
                        (else (str head " :state red :exit " (stringFromInt64 (g/gateExit result)) asserts " :why \"" (c/escapeAsn (gateWhy result)) "\")"))))))))
        rows (filter (fn [text] (not (stringEmpty? text))) (map row (range 0 (listLength gates))))]
    (if (listEmpty? rows) "" (str "(:gatesBefore :turn 1 " (c/joinSep rows " ") ")")))

fn liveOpPath op: (List (Pair String c/KvVal)) -> String
  (match (c/dictGet op "file")
    ((some value) (match value ((c/kvStr path) path) (_ "")))
    ((none) (match (c/dictGet op "path") ((some value) (match value ((c/kvStr path) path) (_ ""))) ((none) ""))))

fn liveKvStr kv: (List (Pair String c/KvVal)) key: String -> String
  (match (c/dictGet kv key)
    ((some value) (match value ((c/kvStr s) s) (_ "")))
    ((none) ""))

fn liveTxnSubName kv: (List (Pair String c/KvVal)) -> String
  (if (= (liveKvStr kv "_head") "step") (liveKvStr kv "op") (liveKvStr kv "_head"))

; (:m :ref LEON-TXN-SNAPSHOT :do "a txn op's inner write and edit targets must be snapshotted before the txn is sent, so liveExecOps! collects them from the op's form string, reading op from step subs and head from write or edit subs exactly as txn.asl mapSub does")
fn liveTxnTargets op: (List (Pair String c/KvVal)) -> (List String)
  (let [form (liveKvStr op "form")]
    (filter (fn [p] (not (stringEmpty? p)))
      (map (fn [sub]
        (let [kv (c/parseKv sub)
              name (liveTxnSubName kv)]
          (if (or (= name "write") (= name "edit")) (liveKvStr kv "file") "")))
        (tx/txnSubs form))))

fn liveConfirmReceipt out: ex/ExecOut -> (Option j/Json)
  (let [rec out.rec]
    (match (ex/recGet rec "needsConfirm")
      ((some value) (match value ((ex/vBool requested) (if requested (some (ls/execRecJson rec)) none)) (_ none)))
      ((none) none)))

fn liveConfirmStr row: j/Json key: String fallback: String -> String
  (match (j/jsonGet row key) ((some v) (match v ((j/jstr s) s) (_ fallback))) ((none) fallback))

fn liveConfirmItems value: (Option j/Json) -> (List NeedsConfirm)
  (match value
    ((some raw) (match raw
      ((j/jarr items) (map (fn [item] (NeedsConfirm :op (liveConfirmStr item "op" "unknown") :error (liveConfirmStr item "error" ""))) items))
      (_ (list))))
    ((none) (list)))

fn ! liveAdvisor provider: pv/Provider sys: String msg: String -> (Result (Option String) String)
  (match (pv/advise! provider sys msg)
    ((none) (err "provider has no advisor channel"))
    ((some turn)
      (match turn.reply
        ((err e) (err (pv/errorMessage e)))
        ((ok reply) (ok reply)))))

; (:m :ref SERVED-ALIAS :do "node2 2026-11-02: 2589 of about 2817 write rows journalled :model unknown or empty; the gateway names the alias that answered in the served fields of its reply, so the journal's served row and the receipt carry it beside the upstream model")
fn servedAlias meta: pv/TurnMeta -> (Option String)
  (match meta.served
    ((some fields) (optionMap pairSecond (listHead (filter (fn [p] (and (= (pairFirst p) "alias") (not (stringEmpty? (pairSecond p))))) fields))))
    ((none) none))

fn servedLine turn: Int64 meta: pv/TurnMeta -> (Option String)
  (let [model (servedModel meta)
        alias (servedAlias meta)]
    (if (and (none? model) (none? alias))
      none
      (some (str "(:served :turn " (stringFromInt64 turn)
        (match model ((some m) (str " :model \"" (c/escapeAsn m) "\"")) ((none) ""))
        (match alias ((some a) (str " :alias \"" (c/escapeAsn a) "\"")) ((none) ""))
        ")\n"))))

fn quotedAfter line: String key: String -> (Option String)
  (match (stringIndexOf line (str key " \""))
    ((none) none)
    ((some at)
      (let [rest (c/sliceOf line (+ at (+ (stringLength key) 2)) (stringLength line))]
        (match (stringIndexOf rest "\"") ((some e) (some (c/asnUnescape (c/sliceOf rest 0 e)))) ((none) none)))))

; (:m :ref SERVED-ALIAS :do "the alias and model of the last served row of a journal text, each none when no row names it")
fn servedIn text: String -> (Pair (Option String) (Option String))
  (fold (fn [acc line]
          (if (stringStartsWith? line "(:served :turn ")
            (pair (match (quotedAfter line ":alias") ((some a) (some a)) ((none) (pairFirst acc)))
                  (match (quotedAfter line ":model") ((some m) (some m)) ((none) (pairSecond acc))))
            acc))
    (pair none none) (stringLines text))

; (:m :ref LEON-RECEIPT-READS :do "where in the file a read step looked: #symbol, else :start-end (or :from-to) as the step gave it, else empty; rides on the op journal row as :at so a receipt can name what a read loop kept reading")
fn readAtOf op: (List (Pair String c/KvVal)) -> String
  (let [txt (fn [k] (match (c/dictGet op k) ((some v) (match v ((c/kvStr t) t) ((c/kvInt t) t))) ((none) "")))
        sym (txt "symbol")
        a (if (stringEmpty? (txt "start")) (txt "from") (txt "start"))
        b (if (stringEmpty? (txt "end")) (txt "to") (txt "end"))]
    (cond
      ((not (stringEmpty? sym)) (str "#" sym))
      ((or (not (stringEmpty? a)) (not (stringEmpty? b))) (str ":" a "-" b))
      (else "")))

fn opRowAt turn: Int64 name: String file: String at: String status: String error: String -> String
  (let [row (opRowText turn name file status error)]
    (if (stringEmpty? at) row (stringReplace row " :status " (str " :at \"" (c/escapeAsn at) "\" :status "))))

fn intAfter line: String key: String -> Int64
  (match (stringIndexOf line (str key " "))
    ((some at) (let [rest (c/sliceOf line (+ at (+ (stringLength key) 1)) (stringLength line))]
                 (optionOr (stringToInt64 (c/sliceOf rest 0 (optionOr (stringIndexOf rest " ") (stringLength rest)))) 0)))
    ((none) 0))

; (:m :ref LEON-RECEIPT-READS :do "receipt size: at most readsTop places, each tallied by its whole name and shown in at most readsKeyChars, so :reads stays under about 4 KB however long the loop ran")
fn readsTop -> Int64
  20

fn readsKeyChars -> Int64
  120

fn readKeyOf line: String -> String
  (let [file (optionOr (quotedAfter line ":file") "")
        key (if (stringEmpty? file) (optionOr (quotedAfter line ":name") "") (str file (optionOr (quotedAfter line ":at") "")))]
    key)

fn shownKey key: String -> String
  (if (> (stringLength key) (readsKeyChars)) (c/sliceOf key 0 (readsKeyChars)) key)

fn tallyRead acc: (List (Pair String (Pair Int64 Int64))) key: String turn: Int64 -> (List (Pair String (Pair Int64 Int64)))
  (if (listAny? (fn [e] (= (pairFirst e) key)) acc)
    (map (fn [e] (if (= (pairFirst e) key) (pair key (pair (+ (pairFirst (pairSecond e)) 1) (max turn (pairSecond (pairSecond e))))) e)) acc)
    (listAppend acc (list (pair key (pair 1 turn)))))

; (:m :ref LEON-RECEIPT-READS :do "node2: blocked runs left ~/.asl/run/agentLoop empty and the receipt named no read, so a readStreak stop could not be told apart from a useful survey; from the journal's op rows of read-only ops (readOnlyOps less note): :n reads, :distinct places, and the top readsTop by count then latest turn, each (:at path#symbol|path:range|op :count C :last T); empty when the run read nothing")
fn readsIn text: String -> String
  (let [rows (filter (fn [l] (and (stringStartsWith? l "(:op :turn ")
                                  (let [n (optionOr (quotedAfter l ":name") "")] (and (!= n "note") (listContains? (readOnlyOps) n)))))
                     (stringSplit text "\n"))
        tally (fold (fn [acc l] (tallyRead acc (readKeyOf l) (intAfter l ":turn"))) (list) rows)
        ranked (listSortBy (fn [e] (- 0 (+ (* (pairFirst (pairSecond e)) 1000000) (pairSecond (pairSecond e))))) tally)
        top (listTake ranked (readsTop))]
    (if (listEmpty? rows) ""
      (str " :reads (:n " (stringFromInt64 (listLength rows)) " :distinct " (stringFromInt64 (listLength tally)) " :top ("
           (stringJoin (map (fn [e] (str "(:at \"" (c/escapeAsn (shownKey (pairFirst e))) "\" :count " (stringFromInt64 (pairFirst (pairSecond e)))
                                         " :last " (stringFromInt64 (pairSecond (pairSecond e))) ")")) top) " ")
           "))")))

; (:m :ref LEON-RECEIPT-READS :do "the streak length of the run's last readStreak stop, from its journal signal row (:reason \"K turns ...\"), 0 when the run did not stop on one")
fn streakIn text: String -> Int64
  (match (listLast (filter (fn [l] (stringContains? l ":signal :readStreak")) (stringSplit text "\n")))
    ((some l) (optionOr (stringToInt64 (let [r (optionOr (quotedAfter l ":reason") "")] (c/sliceOf r 0 (optionOr (stringIndexOf r " ") (stringLength r))))) 0))
    ((none) 0))

fn ! liveReads! rootDir: String journal: (Option String) -> (Pair String Int64)
  (match journal
    ((some p) (match (fileReadString (pyJoin rootDir p)) ((ok text) (pair (readsIn text) (streakIn text))) ((err _) (pair "" 0))))
    ((none) (pair "" 0)))

fn ! liveServed! rootDir: String journal: (Option String) -> (Pair (Option String) (Option String))
  (match journal
    ((some p) (match (fileReadString (pyJoin rootDir p)) ((ok text) (servedIn text)) ((err _) (pair none none))))
    ((none) (pair none none)))

fn servedModel meta: pv/TurnMeta -> (Option String)
  (match meta.served
    ((some fields) (optionMap pairSecond (listHead (filter (fn [p] (= (pairFirst p) "model")) fields))))
    ((none) none))

fn servedField meta: pv/TurnMeta key: String -> (Option String)
  (match meta.served
    ((some fields) (optionMap pairSecond (listHead (filter (fn [p] (= (pairFirst p) key)) fields))))
    ((none) none))

; (:m :ref LEON-CTX-ALIAS :do "a served turn resizes to the gateway row of the alias that answered before its upstream model name: the alias row carries the budget, the HF model name usually names no row, and 2026-12-02 node2 saw 292 of 495 sessions pinned at 8000 because the served model name was read first")
fn servedContextTokensIn meta: pv/TurnMeta gatewayText: String split: Bool -> (Option Int64)
  (match meta.served
    ((some _)
      (match (servedField meta "contextTokens")
        ((some raw) (match (stringToInt64 raw) ((some n) (if (> n 0) (some n) none)) ((none) none)))
        ((none)
          (let [name (match (servedAlias meta)
                       ((some a) (if (stringEmpty? (ctx/aliasRowText gatewayText a)) (servedModel meta) (some a)))
                       ((none) (servedModel meta)))]
            (match name
              ((some n) (some (ctx/contextTokensForIn (some n) (j/jnull) split gatewayText)))
              ((none) none))))))
    ((none) none))

fn servedContextTokens meta: pv/TurnMeta backend: String -> (Option Int64)
  (servedContextTokensIn meta
    (resultOr (fileReadString (ctx/gatewayConfigPathFrom (envGet "ASL_GATEWAY_CONFIG") (envGet "HOME"))) "")
    (listContains? (supportedBackends) backend))

; (:m :ref LEON-CAPS :do "the grader call is its own gateway request for the configured intent and profile; its served model is journaled as (:graderServed ...) so the spec check can compare it with the writer's")
fn writerModelFromJournal path: String -> String
  (let [text (resultOr (fileReadString path) "")]
    (fold (fn [acc line]
            (if (stringStartsWith? line "(:served ")
              (match (stringIndexOf line ":model \"")
                ((none) acc)
                ((some k)
                  (let [rest (optionOr (stringSlice line (+ k 8) (stringLength line)) "")]
                    (match (stringIndexOf rest "\"")
                      ((some e) (optionOr (stringSlice rest 0 e) acc))
                      ((none) acc)))))
              acc))
          "" (stringSplit text "\n")))

fn ! liveGrader provider: pv/Provider intent: String profile: String path: String sys: String msg: String -> (Result (Option String) String)
  (let [writer (writerModelFromJournal path)
        turn (pv/grade! (pv/withExclude provider writer) intent profile sys msg)
        _ (match (servedModel turn.meta)
            ((some model) (ok? (fileAppend path (str "(:graderServed :model \"" (c/escapeAsn model) "\")\n"))))
            ((none) true))]
    (match turn.reply
      ((err e) (err (pv/errorMessage e)))
      ((ok reply) (ok reply))))

fn ! liveReviewer provider: pv/Provider sys: String msg: String -> (Result (Option String) String)
  (let [turn (pv/review! provider sys msg)]
    (match turn.reply
      ((err e) (err (pv/errorMessage e)))
        ((ok reply) (ok reply))))

fn liveReviewerAvailable? provider: pv/Provider -> Bool
  (match provider
    ((pv/vendorProvider _) true)
    ((pv/scriptFixtureProvider _ fixture _) (some? fixture.reviewer))
    (_ false))

fn liveHookOk? result: (Result (Option String) String) -> Bool
  (match result ((err _) false) ((ok _) true))

fn liveReviewAccepts? result: (Result (Option String) String) -> Bool
  (match result
    ((err _) false)
    ((ok reply)
      (match reply
        ((none) false)
        ((some text)
          (match (ctx/parseSpecVerdict (some text))
            ((some verdict) (pairFirst verdict))
            ((none) false))))))

fn ! appendLiveHook! path: String turn: Int64 name: String result: (Result (Option String) String) -> Bool
  (match result
    ((err e) (ok? (fileAppend path (str "(:liveHook :turn " (stringFromInt64 turn) " :name \"" name
      "\" :error \"" (c/escapeAsn e) "\")\n"))))
    ((ok text)
      (match text
        ((some value) (ok? (fileAppend path (str "(:liveHook :turn " (stringFromInt64 turn) " :name \"" name
          "\" :text \"" (c/escapeAsn value) "\")\n"))))
        ((none) (ok? (fileAppend path (str "(:liveHook :turn " (stringFromInt64 turn) " :name \"" name "\" :text \"\")\n")))))))

fn ! liveHooks! provider: pv/Provider -> (Pair (fn [String String] -> (Result (Option String) String)) (fn [String String] -> (Result (Option String) String)))
  (pair (fn [sys msg] (liveAdvisor provider sys msg))
        (fn [sys msg] (liveReviewer provider sys msg)))

fn liveOwnsItems items: (List j/Json) -> (List OwnsRejection)
  (map (fn [item]
    (OwnsRejection :turn (optionOr (intValue (optionOr (j/jsonGet item "turn") (j/jint 0))) 0)
      :op (liveConfirmStr item "op" "unknown") :file (liveConfirmStr item "file" ""))) items)

fn liveUsage value: (Option j/Json) -> (Option Usage)
  (match value
    ((some raw)
      (some (Usage
        :input (optionOr (intValue (optionOr (j/jsonGet raw "inputTokens") (j/jint 0))) 0)
        :cached (optionOr (intValue (optionOr (j/jsonGet raw "cachedTokens") (j/jint 0))) 0)
        :output (optionOr (intValue (optionOr (j/jsonGet raw "outputTokens") (j/jint 0))) 0))))
    ((none) none))

fn providerUsageInt fields: (List (Pair String j/Json)) key: String -> Int64
  (match (listHead (filter (fn [p] (= (pairFirst p) key)) fields))
    ((some p) (optionOr (intValue (pairSecond p)) 0))
    ((none) 0))

fn providerUsageLine meta: pv/TurnMeta -> (Option String)
  (match meta.usage
    ((some fields) (some (str "(:liveUsage :input " (stringFromInt64 (providerUsageInt fields "inputTokens"))
      " :cached " (stringFromInt64 (providerUsageInt fields "cachedTokens"))
      " :cacheWrite " (stringFromInt64 (providerUsageInt fields "cacheWriteTokens"))
      " :output " (stringFromInt64 (providerUsageInt fields "outputTokens")) ")")))
    ((none) none))

fn liveUsageInt line: String key: String -> Int64
  (match (listHead (filter (fn [field] (= (pairFirst field) key)) (c/parseKv line)))
    ((some field) (match (pairSecond field)
      ((c/kvInt digits) (optionOr (stringToInt64 digits) 0))
      ((c/kvStr _) 0)))
    ((none) 0))

fn ! liveJournalUsage! rootDir: String journal: (Option String) -> (Option Usage)
  (match journal
    ((some journalPath)
      (let [path (pyJoin rootDir journalPath)]
      (match (fileReadString path)
        ((err _) none)
        ((ok text)
          (let [lines (filter (fn [line] (stringStartsWith? line "(:liveUsage ")) (stringSplit text "\n"))]
            (match (listLast lines)
              ((some line)
                (some (Usage
                  :input (liveUsageInt line "input")
                  :cached (liveUsageInt line "cached")
                  :output (liveUsageInt line "output"))))
              ((none) none)))))))
    ((none) none))

fn livePlan value: (Option j/Json) -> (Option pl/PlanSummary)
  (match value
    ((some raw)
      (some (pl/summaryOf
        (optionOr (intValue (optionOr (j/jsonGet raw "steps") (j/jint 0))) 0)
        (optionOr (intValue (optionOr (j/jsonGet raw "done") (j/jint 0))) 0)
        (optionOr (intValue (optionOr (j/jsonGet raw "dropped") (j/jint 0))) 0)
        (optionOr (intValue (optionOr (j/jsonGet raw "revisions") (j/jint 0))) 0))))
    ((none) none))

fn livePlanJson forms: (List String) -> (Option j/Json)
  (match (listHead (filter (fn [form] (stringStartsWith? (stringTrim form) "(:plan")) forms))
    ((some form)
      (let [summary (pl/planSummary (pl/parsePlanState form))]
        (some (j/jobj (list
          (pair "steps" (j/jint (pl/summarySteps summary)))
          (pair "done" (j/jint (pl/summaryDone summary)))
          (pair "dropped" (j/jint (pl/summaryDropped summary)))
          (pair "revisions" (j/jint (pl/summaryRevisions summary))))))))
    ((none) none))

fn ! appendRetryLines! path: String turn: Int64 retries: Int64 -> Bool
  (if (<= retries 0)
    true
    (do
      (fileAppend path (str "(:retry :turn " (stringFromInt64 turn) " :attempt " (stringFromInt64 retries) ")\n"))
      (appendRetryLines! path turn (- retries 1))))

; (:m :ref LEON-WALLBUDGET-ORPHAN :do "seconds left of the run's :wallBudget; a model call and a gate never get longer than that, so the run ends near its budget even inside a slow call")
fn wallLeft wallBudget: (Option Int64) elapsed: Float64 -> (Option Int64)
  (match wallBudget
    ((some w) (if (> w 0) (some (max 1 (- w (optionOr (float64ToInt64 elapsed) 0)))) none))
    ((none) none))

; (:m :ref WALL-GRACEFUL :do "documented defaults of the two wall settings in .asl.config.asn :agentLoop: :wallReserveSec is held back from :wallBudget for the finish (hand-back, grader, commit) and the dispatch kill margin, :wallGateMinSec is the least wall a gate run may start with; a run that cannot start its gate ends with :stop wallBudget instead of being killed")
fn defaultWallReserveSec -> Int64
  120

fn defaultWallGateMinSec -> Int64
  60

fn wallSetting cfgText: String key: String fallback: Int64 -> Int64
  (match (ac/agentLoopValue cfgText key)
    ((some v) (optionOr (ac/positiveInt v) fallback))
    ((none) fallback))

fn reservedWall wallBudget: (Option Int64) reserve: Int64 -> (Option Int64)
  (match wallBudget
    ((some w) (if (> w 0) (some (max 1 (- w reserve))) wallBudget))
    ((none) none))

fn wallTooShort? left: (Option Int64) need: Int64 -> Bool
  (match left ((some l) (< l need)) ((none) false))

fn wallCapped base: Int64 left: (Option Int64) -> Int64
  (match left ((some l) (max 1 (min base l))) ((none) base))

fn wallCappedProvider p: pv/Provider left: (Option Int64) -> pv/Provider
  (match left ((some l) (pv/capTimeouts p l)) ((none) p))

; (:m :ref LEON-FINISH-HANG :do "the finish's grader call gets the run's whole wall left less graderGraceSec for the hand-back, commit and receipt, so a slow grader ends on its own timeout inside the outer bound instead of on the provider's run timeout")
fn graderGraceSec -> Int64
  15

fn graderWall wallBudget: (Option Int64) elapsed: Float64 -> (Option Int64)
  (match (wallLeft wallBudget elapsed) ((some l) (some (max 1 (- l (graderGraceSec))))) ((none) none))

; (:m :ref LEONATTR :do "the provider a live turn calls: wall-capped, and carrying the prefill only when the attractor set one, so an off turn sends the request as before")
; (:m :ref NATIVE-TOOLS-DEFAULT :do "the tool schemas a session offers on its main turns: one per local op shape for ops, none for off or false, and the single step(form) tool otherwise, so absent means step (PROTO-STUDY: 24/27 sessions green across 9 aliases, beam 0/9 -> 7/9, no loss on any alias that worked); a route that rejects tools is marked :nativeTools false in its gateway row, never here; advisor and grader calls never carry them")
fn sessionTools v: String -> (List j/Json)
  (cond
    ((= v "ops") (nt/toolSpecs (map pairSecond (filter (fn [p] (not (listContains? (list "diff" "flush" "discard") (pairFirst p)))) (ex/opShapes)))))
    ((or (= v "off") (= v "false")) (list))
    (else (list (nt/stepToolSpec))))

; (:m :ref L0-PREFIX :do "the :prefix value is a comma list: section ids or groups the system prompt drops, and focus, which ends each turn with the goal, gate and next op form; empty is the full prompt and no tail")
fn prefixTokens -> (List String)
  (list "rules" "protocol" "orient" "authority" "evidence" "reply" "scope" "abstain" "breaker" "task" "work" "memory" "language" "git"
        "attractors" "clientRules" "glossary" "ops" "opsLean" "needsConfirm" "batch" "pool" "aslCard" "focus")

fn prefixList v: String -> (List String)
  (filter (fn [t] (not (stringEmpty? t))) (map stringTrim (stringSplit v ",")))

fn validPrefix? v: String -> Bool
  (listEmpty? (filter (fn [t] (not (listContains? (prefixTokens) t))) (prefixList v)))

fn prefixDrop v: String -> (List String)
  (filter (fn [t] (not (= t "focus"))) (prefixList v))

fn focusTail v: String task: String gates: (List String) wroteSinceGate: Bool -> String
  (if (not (listContains? (prefixList v) "focus")) ""
    (str "\n\n(:focus :goal \"" (c/escapeAsn (if (> (stringLength task) 400) (ts/stringClipUtf8 task 400) task))
      "\" :gate \"" (c/escapeAsn (optionOr (listHead gates) "")) "\" :next "
      (if wroteSinceGate "(:step :op \"gate\")" "(:step :op \"read\"|\"edit\"|\"write\" ...)") ")"))

fn attractorProvider p: pv/Provider prefill: String left: (Option Int64) -> pv/Provider
  (if (stringEmpty? prefill) (wallCappedProvider p left) (pv/withPrefill (wallCappedProvider p left) prefill))

fn ! liveProviderRetry! provider: pv/Provider call: (fn [pv/Provider Int64] -> pv/Turn) wallBudget: (Option Int64) sleep: (fn [Int64] -> Bool) now: (fn [] -> Float64) -> (Pair pv/Turn Int64)
  (rt/retryTurn! provider call 3 (list 1 2 4) wallBudget sleep now)

; (:m :ref WRITE-STAGE-YIELD :do "every pause of the live turn's provider retry and all-down wait first appends (:providerWait :turn N :sec S) to the run journal, so a conductor stall probe sees a writer waiting on its provider instead of a silent hang (node2 2026-11-16: 36 stalls after 00:45 ended 1205-1407 s after the last journal row, with allDownWaitSec 1200)")
fn ! providerWaitSleep! path: String turn: Int64 sleep: (fn [Int64] -> Bool) -> (fn [Int64] -> Bool)
  (fn [secs] (do (fileAppend path (str "(:providerWait :turn " (stringFromInt64 turn) " :sec " (stringFromInt64 secs) ")\n")) (sleep secs)))

; (:m :ref LEON-TURN-ALLDOWN-WAIT :do "the live turn's retry: the quick retries, then waits on an all-down gateway inside the run root's allDownWaitSec and allDownPauseSec, so the same session resumes instead of the unit ending with :stop provider; the same retry also waits out a regenerating Synthetic balance inside :creditWaitSec (default 10800), so a writer that hits the weekly credit floor keeps its wall instead of ending with :stop provider")
fn ! liveProviderWait! provider: pv/Provider call: (fn [pv/Provider Int64] -> pv/Turn) wallBudget: (Option Int64) sleep: (fn [Int64] -> Bool) now: (fn [] -> Float64) rootDir: String -> (Pair pv/Turn Int64)
  (rt/retryTurnCredit! provider call 3 (list 1 2 4) wallBudget sleep now (ctx/allDownWaitSecFor! rootDir) (ctx/allDownPauseSecFor! rootDir) (ctx/creditWaitSecFor! rootDir))

fn liveWriteStatus out: ex/ExecOut -> Bool
  (match (ex/recGet out.rec "status")
    ((some value) (match value ((ex/vStr status) (= status "ok")) (_ false)))
    ((none) false))

fn liveUnwritten written: jr/Written target: String -> jr/Written
  (jr/Written :root written.root
    :files (match written.files
      ((some files) (some (filter (fn [entry] (!= (pairFirst entry) target)) files)))
      ((none) none))
    :startHead written.startHead)

fn liveOwnsRejected? out: ex/ExecOut -> Bool
  (match (ex/recGet out.rec "error")
    ((some value) (match value ((ex/vStr code) (= code "ERR_OWNS")) (_ false)))
    ((none) false))

fn ! liveOwnsField! rootDir: String journal: (Option String) -> String
  (match journal
    ((some journalPath)
      (let [path (pyJoin rootDir journalPath)]
      (match (fileReadString path)
        ((err _) "")
        ((ok text)
          (let [rows (filter (fn [line] (stringStartsWith? line "(:liveOwnsRejected ")) (stringSplit text "\n"))
                forms (map (fn [line]
                  (let [start (optionOr (stringIndexOf line "(:turn") 0)]
                    (c/sliceOf line start (- (stringLength line) 1)))) rows)]
            (if (listEmpty? forms) "" (str " :ownsRejected (" (stringJoin forms " ") ")")))))))
    ((none) ""))

; (:m :ref LEON-REMOTE-TOOLS :do "a task-level :remote UNIT sets :remote on every remote-capable step that names none, so the whole run edits and tests in that VPS worktree")
fn withRemote op: (List (Pair String c/KvVal)) unit: String -> (List (Pair String c/KvVal))
  (if (or (stringEmpty? unit) (listAny? (fn [p] (= (pairFirst p) "remote")) op)) op (listAppend op (list (pair "remote" (c/kvStr unit)))))

; (:m :ref LEON-PATH-RESOLVE :do "node2 2026-11-02: the top repeatFailure ops were tree, write and read on module-name paths (asl-gates/metaAudit.asl) repeated until the stop; a step path that does not exist runs on the one workspace path it names (pathResolve), owns and the write snapshot see that path, and the receipt carries :resolvedFrom with the path as sent")
fn resolvedOut out: ex/ExecOut from: (Option String) -> ex/ExecOut
  (match from
    ((some f) (ex/ExecOut :rec (ex/recSet out.rec "resolvedFrom" (ex/vStr f)) :procs out.procs))
    ((none) out))

; (:m :ref LEONFIX-04 :do "a reply run of edits of one module reaches one batch unit through replyUnits!, so a run of edits that persists counts as one edit write and leaves writesPersisted true")
; (:m :ref LEON-READSTREAK-PIN :do "past the repeat cap a read or query op is refused without running, naming the cap and the way out, so a model that ignores the reread ask cannot burn reads to the streak stop")
fn ! liveExecOps! ops: (List (List (Pair String c/KvVal))) ra: RunArgs rootDir: String repoRoot: String sid: String journal: String env: ex/ExecEnv run: rl/LoopRun -> (Pair rl/LoopRun (Pair String Bool))
  (if (listEmpty? ops)
    (pair run (pair "" false))
    ; (:m :ref LEON-OP-HINTS :do "the op is canonicalised (synonym op name, key aliases) before it is classified: opName, target, mutating, owned and the snapshot all read the canonical form, so a write through savefile or :filename is snapshotted and restored like a canonical write")
    (let [first0 (ex/aliasedOp (c/firstOf ops) env)
          resolvedOp (pres/resolveOp! first0 (liveOpName first0) rootDir)
          op (pairFirst resolvedOp)
          opName (liveOpName op)
          target (liveOpPath op)
          mutating (listContains? (list "write" "edit" "replaceDef" "delete") opName)
          ; (:m :ref LEON-WRITE-NOT-COUNTED-20261018 :do "a session with no :owns writes anywhere inside :root, but this 'owned' flag used to feed ra.owns raw into checkOwns: checkOwns on an empty list is false by definition, never true, so a real, accepted, on-disk write with no :owns declared never counted as owned, writesPersisted stayed false forever, and the run escalated nothing written by turn 20 even though the write succeeded and read back correctly. c/effectiveOwns (LEON-OWNS-ONE-RULE-20261018) is the single normalization exec.asl's writeCheck now shares, so the two owns checks can no longer drift out of sync")
          ; (:m :ref LEONDELETE :do "a delete whose path a later write in the same reply targets is superseded and not run: the write overwrites the file anyway, and a refused write (ERR_USE_RAW, ERR_OWNS) after an executed delete left the pre-existing owned file deleted")
          superseded (and (= opName "delete") (and (not (stringEmpty? target))
                       (listAny? (fn [o] (and (= (liveOpName o) "write") (= (liveOpPath o) target))) (c/restOf ops))))
          owned (and mutating (and (not superseded) (and (not (stringEmpty? target)) (c/checkOwns target (c/effectiveOwns ra.owns) rootDir))))
          ; (:m :ref LEON-TXN-SNAPSHOT :do "liveExecOps! snapshotted only a top-level write, edit or delete target; a txn op was never snapshotted, so execTxn!'s snapAll found each inner target missing from writtenPaths and rejected every txn with ERR_SNAPSHOT unless the file had been written earlier in the run. Snapshot every owned write and edit target inside the txn form before the txn is sent")
          txnTargets (if (= opName "txn")
            (filter (fn [p] (c/checkOwns p (c/effectiveOwns ra.owns) rootDir)) (liveTxnTargets op))
            (list))
          before (if (= opName "txn")
            (fold (fn [acc path] (match acc ((err e) (err e)) ((ok w) (jr/snapshotBeforeWrite w path)))) (ok run.written) txnTargets)
            (if owned (jr/snapshotBeforeWrite run.written target) (ok run.written)))
          runOp (fn [form root] (let [r (ao/runAsl repoRoot form root ra.timeout none "subprocess")]
                                  (tx/aslRun (ao/runExit r) (ao/runStdout r) (ao/runStderr r))))
          ; (:m :ref LEON-POOL-ASK-OP :do "(:ask) and (:answer) are pool ops: poolOps runs them and exec never sees them")
          pooled (po/poolOp? op)
          rereadCapped (and env.rereadCap (listContains? (listAppend (list "read") (ctx/queryOps)) opName))
          out (if superseded
            (ex/ExecOut :rec (list (pair "id" (ex/vStr sid)) (pair "op" (ex/vStr "delete")) (pair "status" (ex/vStr "ok")) (pair "file" (ex/vStr target))
                (pair "message" (ex/vStr "not deleted: a later write in this reply replaces the file"))) :procs run.procs)
            (if rereadCapped
              (ex/ExecOut :rec (list (pair "id" (ex/vStr sid)) (pair "op" (ex/vStr opName)) (pair "status" (ex/vStr "rejected"))
                (pair "error" (ex/vStr "ERR_REREAD_CAP"))
                (pair "message" (ex/vStr (str "not run: " (stringFromInt64 (rereadCapTurns)) " repeated reads or queries since the last write; the context above already holds what this returns")))
                (pair "hint" (ex/vStr "edit one of the owned files with (:edit), or stop with (:escalate) naming what is missing; do not read again"))) :procs run.procs)
              (if pooled (ex/ExecOut :rec (list) :procs run.procs) (match before
            ((err e) (ex/ExecOut :rec (list (pair "id" (ex/vStr sid)) (pair "op" (ex/vStr opName))
                (pair "status" (ex/vStr "rejected")) (pair "error" (ex/vStr "ERR_JOURNAL"))
                (pair "message" (ex/vStr e))) :procs run.procs))
            ((ok written)
              (ex/execOp! (withRemote op ra.remote) (ex/withCreated env (rl/createdPaths run.written)) run.procs (fn [] (resultOr (newSessionId) sid))
                (fn [path] (listContains? (rl/writtenPaths written) path))
                (fn [path patch mode] (listContains? (rl/writtenPaths written) path)) runOp))))))
          out (resolvedOut out (pairSecond resolvedOp))
          receipt (if pooled (po/poolOpReceipt! ra.pool op) (ex/formatOpReceipt out.rec env.readCap))
          _opRow (liveOpRow! journal run.state.turn opName target (readAtOf op) out (or pooled (liveTerminalOp? op)))
          _ownsLogged (if (liveOwnsRejected? out)
            (ok? (fileAppend journal (str "(:liveOwnsRejected (:turn " (stringFromInt64 run.state.turn)
              " :op \"" (c/escapeAsn opName) "\" :file \"" (c/escapeAsn target) "\" :error ERR_OWNS))\n")))
            true)
          wrote (and owned (and (listContains? (list "write" "edit" "replaceDef") opName) (liveWriteStatus out)))
          snapWritten (match before
            ((err _) run.written)
            ((ok written)
              (if (and (and owned (listContains? (list "write" "edit" "replaceDef") opName))
                       (and (not (liveWriteStatus out))
                            (not (listContains? (rl/writtenPaths run.written) target))))
                (liveUnwritten written target)
                written)))
          snapRun (rl/withWritten run snapWritten)
          nextRun (rl/withProcs snapRun out.procs)
          rejection (if (liveOwnsRejected? out)
            (some (j/jobj (list (pair "turn" (j/jint run.state.turn))
              (pair "op" (j/jstr opName)) (pair "file" (j/jstr target)))))
            none)
          nextRunRejected (match rejection
            ((some item) (let [state nextRun.state
              updated (rl/withOwnsRejections state (listAppend state.ownsRejections (list item)))]
              (rl/withState nextRun updated)))
            ((none) nextRun))
          nextRunConfirm (match (liveConfirmReceipt out)
            ((some confirm) (rl/withState nextRunRejected
              (rl/withFindings nextRunRejected.state nextRunRejected.state.findingsList
                (listAppend nextRunRejected.state.needsConfirmList (list confirm)))))
            ((none) nextRunRejected))
          nextRunReceipts (if (listEmpty? out.rec) nextRunConfirm
            (rl/withState nextRunConfirm (rl/withReceipt nextRunConfirm.state (ex/vRecs (list out.rec)))))
          rest (liveExecOps! (c/restOf ops) ra rootDir repoRoot sid journal env nextRunReceipts)]
      (pair (pairFirst rest)
        (pair (str receipt (if (stringEmpty? (pairFirst (pairSecond rest))) "" (str "\n" (pairFirst (pairSecond rest)))))
              (or wrote (pairSecond (pairSecond rest)))))))

fn liveGateStr row: (List (Pair String go/RVal)) key: String fallback: String -> String
  (match (listHead (filter (fn [p] (= (pairFirst p) key)) row))
    ((some p) (match (pairSecond p) ((go/rStr v) v) (_ fallback)))
    ((none) fallback))

fn liveGateInt row: (List (Pair String go/RVal)) key: String fallback: Int64 -> Int64
  (match (listHead (filter (fn [p] (= (pairFirst p) key)) row))
    ((some p) (match (pairSecond p) ((go/rInt v) v) (_ fallback)))
    ((none) fallback))

fn liveGateBool row: (List (Pair String go/RVal)) key: String -> Bool
  (match (listHead (filter (fn [p] (= (pairFirst p) key)) row))
    ((some p) (match (pairSecond p) ((go/rBool v) v) (_ false)))
    ((none) false))

fn liveGateResult row: (List (Pair String go/RVal)) -> g/GateResult
  (g/makeGateResult (liveGateStr row "cmd" "") (liveGateInt row "exit" 1)
    (liveGateStr row "stdout" "") (liveGateStr row "stderr" "") (liveGateBool row "timeout") (liveGateInt row "seconds" 0))

fn liveLastGateMap gates: (List g/GateResult) old: (Map String j/Json) -> (Map String j/Json)
  (fold (fn [acc gate] (mapSet acc (g/gateCmd gate) (ls/gateJson gate))) old gates)

fn ! runLiveGates! gates: (List String) rootDir: String timeout: Int64 parent: (Option Int64) parallelism: Int64 -> (List g/GateResult)
  (map liveGateResult (go/runGatesPar! (map (fn [p] (pair (stringFromInt64 (+ (pairFirst p) 1)) (pairSecond p))) (enumerate gates)) rootDir timeout none parent parallelism))

; (:m :ref LEON-ORPHAN-PARENT :do "the calling CLI passes its pid as :parentPid; once that process is gone nobody reads this run, so Leon ends at the next turn boundary, and a gate it waits on is killed with its group")
fn ! parentGone? parent: (Option Int64) -> Bool
  (match parent
    ((some pid) (and (> pid 0) (not (resultOr (procAlive? pid) true))))
    ((none) false))

; (:m :ref LEON-CONTEXT-RESEND-20261017 :do "a deterministic gate-verdict summary for the turn's receipt line; feeds the aged-out-turn summary in ctx/renderTranscriptBounded instead of that turn's raw model text")
fn liveGateSummary gates: (List g/GateResult) -> String
  (if (listEmpty? gates)
    ""
    (let [total (listLength gates)
          green (listLength (filter (fn [gt] (= (g/gateExit gt) 0)) gates))]
      (if (= green total)
        (str (stringFromInt64 green) "/" (stringFromInt64 total) " green")
        (str (stringFromInt64 green) "/" (stringFromInt64 total) " green, red: "
          (c/joinSep (map g/gateCmd (filter (fn [gt] (!= (g/gateExit gt) 0)) gates)) "; ")))))

; (:m :ref PERF-VACUOUS-GATES-AT-DONE :do "grade low: the declared whole-tree gates a turn that ran gates left out, named so the model knows they run only on (:done)")
fn deferredGates declared: (List String) ran: (List g/GateResult) -> (List String)
  (if (listEmpty? ran)
    (list)
    (filter (fn [cmd] (and (g/gateWholeTree? cmd) (not (listAny? (fn [r] (= (g/gateCmd r) cmd)) ran)))) declared))

fn deferredNote deferred: (List String) -> String
  (if (listEmpty? deferred) "" (str "; deferred to (:done): " (c/joinSep deferred "; ")))

fn liveDoneOps? ops: (List (List (Pair String c/KvVal))) -> Bool
  (listAny? (fn [op] (or (= (liveOpName op) "done") (match (c/dictGet op "type") ((some v) (match v ((c/kvStr t) (= t "done")) (_ false))) ((none) false)))) ops)

; (:m :ref LEON-YIELD-F3 :do "node2 2026-11-04: 17 runs stopped as readStreak after the model itself sent (:escalate ...), because the escalate op ended nothing; a model escalation is its own stop, signal modelEscalated, carrying the model's reason, seen and tried")
fn liveEscalateOp? op: (List (Pair String c/KvVal)) -> Bool
  (or (= (liveOpName op) "escalate") (match (c/dictGet op "type") ((some v) (match v ((c/kvStr t) (= t "escalate")) (_ false))) ((none) false)))

fn kvTextOf kv: (List (Pair String c/KvVal)) key: String -> String
  (match (c/dictGet kv key) ((some v) (match v ((c/kvStr t) t) ((c/kvInt t) t))) ((none) ""))

fn modelEscalationKv op: (List (Pair String c/KvVal)) -> (List (Pair String c/KvVal))
  (match (c/dictGet op "form") ((some v) (match v ((c/kvStr f) (c/parseKv f)) ((c/kvInt _) op))) ((none) op))

fn modelEscalationReason ops: (List (List (Pair String c/KvVal))) -> (Option String)
  (match (listHead (filter liveEscalateOp? ops))
    ((some op) (some (kvTextOf (modelEscalationKv op) "reason")))
    ((none) none))

fn modelEscalationReceipt ops: (List (List (Pair String c/KvVal))) -> (Option String)
  (match (listHead (filter liveEscalateOp? ops))
    ((some op)
      (let [kv (modelEscalationKv op)]
        (some (str "(:escalate :reason \"" (c/escapeAsn (kvTextOf kv "reason")) "\" :seen \"" (c/escapeAsn (kvTextOf kv "seen")) "\" :tried \"" (c/escapeAsn (kvTextOf kv "tried")) "\")"))))
    ((none) none))

; (:m :ref LEON-ESCALATE-UNREAD :do "GWADMIT escalated at turn 7 naming owned files it had never read with 380k budget left; the owned files (paths with an extension, no glob) whose name the escalate form mentions and that no step of the run named yet; the loop answers the first such escalation with a read hint instead of stopping")
fn lastSegment path: String -> String
  (optionOr (listLast (stringSplit path "/")) path)

fn escalateUnread owns: (List String) text: String touched: (List String) -> (List String)
  (filter (fn [o]
            (let [name (lastSegment o)]
              (and (not (stringContains? o "*"))
                (and (stringContains? name ".")
                  (and (stringContains? text name)
                    (not (listAny? (fn [f] (or (= f o) (or (stringEndsWith? f (str "/" o)) (stringEndsWith? o (str "/" f))))) touched)))))))
    owns)

fn escalateRefusal unread: (List String) -> String
  (str "(:escalateRefused :unread (" (stringJoin (map (fn [o] (str "\"" (c/escapeAsn o) "\"")) unread) " ")
       ") :do \"the escalation names owned files this run has not read; read them with (:read :file F :symbol S) or (:outline :file F), then edit, or escalate again if still blocked\")")

; (:m :ref LEON-YIELD-F4 :do "node2 2026-11-04: one turn sent 724 reads of one file over 16 turns; a read-only step identical to an earlier one in the same reply ignoring its :id (parse already drops byte-identical steps and counts them in facts.repeated), with no write, edit, run or other mutating step between them, runs once, and the reply says how many were dropped")
; (:m :ref LEON-YIELD-LOWS-F4 :do "opKey joined key=value rows with a newline, so a value holding newline and another key=value collided with a step that really had that key; every key and value now carries its byte length in front, so no value can imitate a boundary")
fn opKeyPart text: String -> String
  (str (stringFromInt64 (stringLength text)) ":" text)

fn opKey op: (List (Pair String c/KvVal)) -> String
  (stringJoin (map (fn [p] (str (opKeyPart (pairFirst p)) (opKeyPart (match (pairSecond p) ((c/kvStr t) t) ((c/kvInt t) t)))))
    (filter (fn [p] (not (listContains? (list "form" "id") (pairFirst p)))) op)) "")

fn dedupeReadOps ops: (List (List (Pair String c/KvVal))) seen: (List String) kept: (List (List (Pair String c/KvVal))) dropped: Int64 -> (Pair (List (List (Pair String c/KvVal))) Int64)
  (if (listEmpty? ops)
    (pair kept dropped)
    (let [op (c/firstOf ops)
          rest (c/restOf ops)
          key (opKey op)]
      (cond
        ((not (listContains? (readOnlyOps) (liveOpName op))) (dedupeReadOps rest (list) (listAppend kept (list op)) dropped))
        ((listContains? seen key) (dedupeReadOps rest seen kept (+ dropped 1)))
        (else (dedupeReadOps rest (listAppend seen (list key)) (listAppend kept (list op)) dropped)))))

fn duplicateOpsNote dropped: Int64 -> String
  (if (> dropped 0)
    (str "(:duplicateOps :dropped " (stringFromInt64 dropped) " :do \"identical read steps in one reply run once; send each step once\")")
    "")

; (:m :ref READSTREAK-WRITE-ATTEMPT :do "readStreak, the count the live nudge shows, grows only on turns that read or ran: a turn that attempted a write, edit, delete or txn and persisted nothing, a parse defect and a malformed reply hold it; the stops keep their own caps (stalledTurnCap cause refusedWrites, malformedStreak, readStreakEscalate)")
; (:m :ref LEON-YIELD-F2 :do "node2 2026-11-04: in 123 of 217 readStreak stops the model was writing and every write was refused, yet only a persisted write reset the streak; a turn that attempted a write or edit and persisted nothing counts like a not-found read, extending the streak at most notFoundStreakCap turns in a row; repeatFailure still guards identical refused content")
fn writeAttempt? ops: (List (List (Pair String c/KvVal))) -> Bool
  (listAny? (fn [o] (listContains? (list "write" "edit" "replaceDef" "txn" "delete") (liveOpName o))) ops)

; (:m :ref TRIAL-LEON-OPROWS :do "one (:op :turn N :name OP :file F :status ok|err [:error CODE]) journal row per applied step, so a trial can read each op's outcome without parsing the next turn's history; only the op name, the path and the status/error code of the receipt, never a value of the environment or a file body; pool ops carry no receipt here and write no row")
fn recText out: ex/ExecOut key: String -> String
  (match (ex/recGet out.rec key) ((some v) (match v ((ex/vStr t) t) (_ "")) ) ((none) ""))

fn opRowText turn: Int64 name: String file: String status: String error: String -> String
  (str "(:op :turn " (stringFromInt64 turn) " :name \"" (c/escapeAsn name) "\" :file \"" (c/escapeAsn file) "\" :status " (if (= status "ok") "ok" "err")
    (if (and (!= status "ok") (not (stringEmpty? error))) (str " :error " error) (if (!= status "ok") (str " :error " (if (stringEmpty? status) "UNKNOWN" status)) "")) ")")

fn liveTerminalOp? op: (List (Pair String c/KvVal)) -> Bool
  (match (c/dictGet op "type") ((some v) (match v ((c/kvStr t) (listContains? (list "done" "escalate") t)) (_ false))) ((none) false))

; (:m :ref LEON-OPROWS-M2 :do "audit: a step whose :op is missing or not a string got a receipt and no row; every step but done, escalate and pool ops now gets one, an unnamed one as :name \"?\" with status err and the receipt's error code (ERR_NO_OP when the receipt has none)")
fn ! liveOpRow! journal: String turn: Int64 name: String file: String at: String out: ex/ExecOut skip: Bool -> Bool
  (if skip true
    (let [unnamed (stringEmpty? name)
          error (recText out "error")]
      (ok? (fileAppend journal (str (opRowAt turn (if unnamed "?" name) file at (if unnamed "rejected" (recText out "status"))
        (if (and unnamed (stringEmpty? error)) "ERR_NO_OP" error)) "\n")))))

fn historyText entry: j/Json key: String -> String
  (match (j/jsonGet entry key) ((some v) (pv/pyStr v)) ((none) ""))

fn entryOps entry: j/Json -> (List String)
  (filter (fn [n] (not (stringEmpty? n))) (stringSplit (historyText entry "ops") " "))

; (:m :ref LEON-WRITE-REJECT-LOOP :do "a turn counts toward the read-only cap only when it persisted nothing and every step only read; GWIMPL's five refused writes each added to the count and the cap stopped it with 0 lines landed")
fn readOnlyEntry? entry: j/Json -> Bool
  (let [names (entryOps entry)]
    (and (not (listEmpty? names))
      (and (!= (historyText entry "wrote") "1")
        (listAll? (fn [n] (listContains? (readOnlyOps) n)) names))))

; (:m :ref LEON-WRITE-REJECT-LOOP :do "a turn that attempted a write, edit, delete or txn and persisted nothing, beside only reads: it neither counts toward nor resets the read-only cap, so reads around refused writes still reach the cap while a run of refused writes is bounded by stalledTurnCap (OPROWS-M4 kept)")
fn refusedWriteEntry? entry: j/Json -> Bool
  (let [names (entryOps entry)]
    (and (!= (historyText entry "wrote") "1")
      (and (listAny? (fn [n] (listContains? (list "write" "edit" "replaceDef" "delete" "txn") n)) names)
        (listAll? (fn [n] (or (listContains? (readOnlyOps) n) (listContains? (list "write" "edit" "replaceDef" "delete" "txn") n))) names))))

; (:m :ref LEONFIX-READSTREAK :do "a turn whose every step was a read the session's kept turns already show (history ops reread); grade H1/M3: it saves the tokens of the content but not a turn, so it counts toward the read-only cap like any read-only turn and toward the readStreak, which only an accepted write resets")
fn rereadEntry? entry: j/Json -> Bool
  (let [names (entryOps entry)]
    (and (not (listEmpty? names))
      (and (!= (historyText entry "wrote") "1") (listAll? (fn [n] (= n "reread")) names))))

; (:m :ref LEONFIX-READSTREAK :do "repeated read receipts since the last turn that wrote, newest turn first")
fn rereadSeen entries: (List j/Json) -> Int64
  (cond
    ((listEmpty? entries) 0)
    ((= (historyText (c/firstOf entries) "wrote") "1") 0)
    (else (+ (ctx/rereadCount (historyText (c/firstOf entries) "got")) (rereadSeen (c/restOf entries)))))

; (:m :ref LEON-GREEN-NO-DONE :do "2 of 5 runs on 2026-11-14 ended escalated (wallBudget, readStreak) with the diff complete inside :owns and every gate green: with :commit true only (:done) ended a run and the model kept reading. A gate run that ends all green closes such a run when the session wrote inside :owns, the turn refused no step, and a declared gate was red before: on the base when the baseline pass ran (it did not list the gate green), else in an earlier gate run of the session (a failed run, not a timeout). A gate green before any edit never closes a run this way; grade M1: a gate the baseline saw green passes on revert, so a session red alone never closes a run whose baseline ran")
fn sessionRedGate? gates: (List String) results: (List g/GateResult) -> Bool
  (listAny? (fn [r] (and (!= (g/gateExit r) 0) (and (not (g/gateTimeout r)) (listContains? gates (g/gateCmd r))))) results)

; (:m :ref LEON-GREEN-NO-DONE :do "the baseline pass ran for this run: not a resumed run, and :agentLoop :baseline is not false")
fn baselineRan? resumed: Bool cfgText: String -> Bool
  (and (not resumed) (!= (optionOr (ac/agentLoopValue cfgText ":baseline") "true") "false"))

; (:m :ref LDR-BASELINE-RAN :do "the baseline pass produced a verdict for every declared gate: the journal's (:baseline :green (..) :red (..)) row names each gate and no gate sits in its :lost list; a pass that never wrote the row, wrote it partial or lost a gate to a timeout leaves baselineGreen empty for infrastructure reasons, which redBefore? must not read as red")
fn baselineVerdicts? journal: String gates: (List String) -> Bool
  (let [row (optionOr (listHead (filter (fn [l] (stringStartsWith? l "(:baseline :green (")) (stringSplit journal "\n"))) "")
        cut (optionOr (stringIndexOf row " :lost (") (stringLength row))
        seen (c/sliceOf row 0 cut)
        lost (c/sliceOf row cut (stringLength row))]
    (and (not (stringEmpty? row))
      (listAll? (fn [g] (let [q (str "\"" (c/escapeAsn g) "\"")] (and (stringContains? seen q) (not (stringContains? lost q))))) gates)))

fn baselineRanWith? resumed: Bool cfgText: String journal: String gates: (List String) -> Bool
  (and (baselineRan? resumed cfgText) (baselineVerdicts? journal gates))

; (:m :ref LDR-HELD-BOUND :do "greenDoneHeld rows already in the run journal: the rounds a held green close has spent against :gateVacuousRounds")
fn heldRounds journal: String -> Int64
  (listLength (filter (fn [l] (stringContains? l " :signal :greenDoneHeld ")) (stringSplit journal "\n")))

fn redBefore? gates: (List String) baselineRan: Bool baselineGreen: (List String) results: (List g/GateResult) -> Bool
  (if baselineRan
    (listAny? (fn [cmd] (not (listContains? baselineGreen cmd))) gates)
    (sessionRedGate? gates results))

fn commitQuoted parts: (List String) acc: (List String) -> String
  (match (listHead parts)
    ((none) (stringJoin (listReverse acc) "\""))
    ((some part)
      (if (stringEndsWith? part "\\")
        (commitQuoted (c/restOf parts) (cons part acc))
        (stringJoin (listReverse (cons part acc)) "\""))))

; (:m :ref LEON-GREEN-NO-DONE :do "the commit line the task itself quotes after :commit, when it is a valid (:c ...) line")
fn taskCommitLine task: String -> (Option String)
  (match (stringIndexOf task ":commit \"(:c ")
    ((none) none)
    ((some k)
      (let [line (ctx/asnUnescape (commitQuoted (stringSplit (c/sliceOf task (+ k 9) (stringLength task)) "\"") (list)))]
        (if (none? (rp/commitMessageError line)) (some line) none))))

fn commitWord text: String cap: Int64 -> String
  (let [flat (fold (fn [acc ch] (stringReplace acc ch " ")) text (list "\"" "\\" "\n" "\r" "\t" "(" ")"))
        clean (stringTrim flat)]
    (if (> (stringLength clean) cap) (stringTrim (c/sliceOf clean 0 cap)) clean))

; (:m :ref LEON-GREEN-NO-DONE :do "the commit line of a run the harness closed on green gates: the task's own line, else one built from the task head, the gates and the session id")
fn greenCommitLine task: String gates: (List String) session: String -> String
  (match (taskCommitLine task)
    ((some line) line)
    ((none) (str "(:c :a leon :do \"" (commitWord task 72) "\" :g \"" (commitWord (c/joinSep gates "; ") 160) "\" :ev (\"" (commitWord session 40) "\"))")))

fn readOnlyCount entries: (List j/Json) -> Int64
  (cond
    ((listEmpty? entries) 0)
    ((readOnlyEntry? (c/firstOf entries)) (+ 1 (readOnlyCount (c/restOf entries))))
    ((refusedWriteEntry? (c/firstOf entries)) (readOnlyCount (c/restOf entries)))
    ((rereadEntry? (c/firstOf entries)) (+ 1 (readOnlyCount (c/restOf entries))))
    (else 0))

fn readOnlyTail history: (List j/Json) -> Int64
  (readOnlyCount (listReverse history))

fn nextReadStreakOf wrote: Bool stalledTurn: Bool stalledStreak: Int64 readStreak: Int64 notFoundAt: Int64 -> Int64
  (cond (wrote 0) ((and stalledTurn (> stalledStreak notFoundAt)) readStreak) (else (+ readStreak 1)))

fn liveIntentDeliver ops: (List (List (Pair String c/KvVal))) current: (Option String) -> (Option String)
  (if (listEmpty? ops)
    current
    (let [op (c/firstOf ops)
          next (if (= (liveOpName op) "intent")
            (let [rec (ex/intentReceipt op "intent")
                  okStatus (match (ex/recGet rec "status") ((some v) (match v ((ex/vStr s) (= s "ok")) (_ false))) ((none) false))]
              (if okStatus
                (match (ex/recGet rec "deliver") ((some v) (match v ((ex/vStr d) (some d)) (_ current))) ((none) current))
                current))
            current)]
      (liveIntentDeliver (c/restOf ops) next)))

fn liveCommitMessage ops: (List (List (Pair String c/KvVal))) -> (Option String)
  (if (listEmpty? ops)
    none
    (let [op (c/firstOf ops)
          done (match (c/dictGet op "type") ((some v) (match v ((c/kvStr t) (= t "done")) (_ false))) ((none) false))]
      (if done
        (let [form (match (c/dictGet op "form") ((some v) (match v ((c/kvStr text) text) (_ ""))) ((none) ""))
              fields (c/parseKv form)]
          (match (c/dictGet fields "commit") ((some v) (match v ((c/kvStr message) (some message)) (_ none))) ((none) none)))
        (liveCommitMessage (c/restOf ops)))))

; (:m :ref PERF-VACUOUS-GATES-AT-DONE :do "every declared gate command has a result among this turn's gates")
fn gatesCovered? declared: (List String) results: (List g/GateResult) -> Bool
  (and (not (listEmpty? results)) (listAll? (fn [cmd] (listAny? (fn [r] (= (g/gateCmd r) cmd)) results)) declared))

fn liveGateResultsGreen? gates: (List g/GateResult) -> Bool
  (cond
    ((listEmpty? gates) true)
    ((= (g/gateExit (c/firstOf gates)) 0) (liveGateResultsGreen? (c/restOf gates)))
    (else false))

; (:m :ref LEON-ORPHAN-RESIDUE :do "a model call blocks this thread, so while it runs a forked sidecar polls the parent pid; once the parent is gone it logs parentGone, kills every descendant of this run (the vendor CLI or curl, which ends the call), and after a short grace kills the run itself, so a dead parent ends a call within a bound instead of at the next turn boundary")
fn ! parentIsGone? pid: Int64 -> Bool
  (and (> pid 0) (not (resultOr (procAlive? pid) true)))

fn ! killBelow! leon: Int64 keep: Int64 -> Int64
  (fold (fn [(n Int64) (p Int64)] -> Int64 (if (= p keep) n (match (procKill p "SIGKILL") ((ok _) (+ n 1)) ((err _) n))))
        0 (fr/descendantsOf (fr/psSnapshot) leon))

fn ! watchParent! pid: Int64 leon: Int64 path: String turn: Int64 -> Int64
  (cond
    ((not (resultOr (procAlive? leon) false)) 0)
    ((not (parentIsGone? pid)) (do (sleepMs 250) (watchParent! pid leon path turn)))
    (else
      (let [_ (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :parentGone :reason \"parent pid " (stringFromInt64 pid) " is gone during the model call\")\n"))
            _ (killBelow! leon (procSelf))
            _ (sleepMs 2000)]
        (if (resultOr (procAlive? leon) false) (do (procKill leon "SIGKILL") 0) 0))))

fn ! parentWatch! parent: (Option Int64) path: String turn: Int64 spanS: Int64 -> (Option fr/Forked)
  (match parent
    ((some pid)
      (if (> pid 0)
        (let [leon (procSelf)]
          (match (fr/forkLimited! "/dev/null" (fr/limits spanS 8) (fn [] -> Int64 (watchParent! pid leon path turn)))
            ((ok f) (some f))
            ((err _) none)))
        none))
    ((none) none))

fn ! parentUnwatch! watcher: (Option fr/Forked) -> Bool
  (match watcher
    ((some f) (do (fr/forkKill! f "done") true))
    ((none) true))

; (:m :ref CODE-WIRE-20261028 :do "a code-intent run whose gateway config declares a :codeRoute id code drives the gateway codeRoute step machine for its model call: the writer alias is asked with the turn's prompt, Leon's own task gates judge the answer, the raw gate output is fed back, then one escalation; no declared route, or an intent other than code, keeps the plain provider call")
(schema RouteSetup
  (:f row gc/CodeRoute)
  (:f penv pv/ProviderEnv))

fn ! codeRouteSetup! intent: (Option String) cfgText: String repoRoot: String penv: pv/ProviderEnv -> (Option RouteSetup)
  (if (!= (optionOr intent "") "code")
    none
    (let [path (optionOr (ac/agentLoopValue cfgText ":gatewayConfig") penv.gatewayConfig)]
      (match (fileReadString path)
        ((err _) none)
        ((ok text)
          (match (gc/gatewayCodeRoute! text "code" (str repoRoot "/asl/grammar/calibration.asn"))
            ((ok row) (some (RouteSetup :row row :penv penv)))
            ((err _) none))))))

fn routeStatus message: String -> Int64
  (match (stringIndexOf message "HTTP error ")
    ((none) 500)
    ((some at) (optionOr (stringToInt64 (c/sliceOf message (+ at 11) (min (stringLength message) (+ at 14)))) 500)))

fn routeReplyOf reply: (Result (Option String) pv/ProviderError) -> cr/RouteReply
  (match reply
    ((ok o) (match o ((some t) (cr/RouteReply :status 200 :text t)) ((none) (cr/RouteReply :status 204 :text ""))))
    ((err e) (cr/RouteReply :status (routeStatus (pv/errorMessage e)) :text (pv/errorMessage e))))

; (:m :ref SPEND-PACE-SYN-FLOOR :do "a route call retries its transient provider errors with the same quick backoff and the same credit wait as a live turn, and journals every sleep as (:providerWait ...) so a conductor stall probe reads a writer waiting on the provider rather than a hang")
fn ! routeCall! ra: RunArgs rs: RouteSetup rootDir: String path: String turn: Int64 left: (Option Int64) sid: String prov: pv/Provider alias: String prompt: String timeoutSec: Float64 system: String env: ls/LoopEnv -> pv/Turn
  (if (or (stringStartsWith? ra.backend "script/") (stringStartsWith? ra.backend "replay/"))
    (pv/nextTurn! prov system prompt)
    (match (pv/makeProvider! ra.backend "auto" rootDir alias (if (> timeoutSec 0.0) (optionOr (float64ToInt64 timeoutSec) ra.timeout) ra.timeout) sid ra.queueTimeout ra.timeoutSet rs.penv "code")
      ((err e) (pv/Turn :provider prov :reply (err e) :meta (pv/emptyMeta)))
      ((ok p)
        (let [call (fn [pp _] (pv/nextTurn! pp system prompt))
              sleepJ (fn [secs] (do (fileAppend path (str "(:providerWait :turn " (stringFromInt64 turn) " :sec " (stringFromInt64 secs) ")\n")) (env.sleep secs)))
              res (rt/retryTurnCredit! p call 3 (list 1 2 4) left sleepJ env.now (ctx/allDownWaitSecFor! rootDir) (ctx/allDownPauseSecFor! rootDir) (ctx/creditWaitSecFor! rootDir))
              t (pairFirst res)]
          (pv/Turn :provider prov :reply t.reply :meta t.meta)))))

; (:m :ref CODE-WIRE-20261028 :do "usage of the route's calls is summed per key so the turn books the whole route, not the last call")
fn routeUsageAdd acc: (List (Pair String j/Json)) meta: pv/TurnMeta -> (List (Pair String j/Json))
  (match meta.usage
    ((none) acc)
    ((some fields)
      (map (fn [key] (pair key (j/jint (+ (providerUsageInt acc key) (providerUsageInt fields key)))))
           (list "inputTokens" "cachedTokens" "outputTokens"))))

fn ! driveRoute! step: cr/RouteStep prov: pv/Provider usage: (List (Pair String j/Json)) ra: RunArgs rs: RouteSetup rootDir: String path: String turn: Int64 left: (Option Int64) sid: String system: String gate: (fn [String] -> cr/GateVerdict) env: ls/LoopEnv fuel: Int64 -> (Pair cr/RouteResult (Pair pv/Provider (List (Pair String j/Json))))
  (if (<= fuel 0)
    (pair (cr/RouteResult :passed false :stage "none" :text "" :error "route out of fuel" :calls 0 :trail (list)) (pair prov usage))
    (match step
      ((cr/routeDone r) (pair r (pair prov usage)))
      ((cr/routeAsk alias prompt t k)
        (let [turnRes (routeCall! ra rs rootDir path turn left sid prov alias prompt t system env)]
          (driveRoute! (k (routeReplyOf turnRes.reply)) turnRes.provider (routeUsageAdd usage turnRes.meta) ra rs rootDir path turn left sid system gate env (- fuel 1))))
      ((cr/routeGate text k) (driveRoute! (k (gate text)) prov usage ra rs rootDir path turn left sid system gate env (- fuel 1)))))

; (:m :ref CODE-WIRE-20261028 :do "the gate judges an answer in a scratch copy of the run root: its ops and the task gates run there and the copy is removed, so the real tree is written once, by the turn that replays the final answer; the error is the failing gates' own cmd, exit, stdout and stderr verbatim")
fn ! routeVerdict! text: String ra: RunArgs rootDir: String repoRoot: String path: String mkEnv: (fn [String] -> ex/ExecEnv) run: rl/LoopRun left: (Option Int64) -> cr/GateVerdict
  (let [clean (tr/turnReply text (some ra.gates))
        ops clean.facts.ops
        defect (or (listEmpty? ops) (or (listEmpty? clean.facts.forms) (stringEmpty? (stringTrim clean.text))))]
    (if defect
      (cr/GateVerdict :passed false :error "the reply contained no actionable operations")
      (let [scratch (str (optionOr (envGet "TMPDIR") "/tmp") "/leonRoute_" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs)))
            copied (go/scratchTree! rootDir scratch)]
        (match copied
          ((err e) (cr/GateVerdict :passed false :error (str "route scratch copy failed: " e)))
          ((ok kind)
            (let [ran (liveExecOps! ops ra scratch repoRoot run.session (str scratch "/.routeJournal") (mkEnv scratch) run)
                  gates (runLiveGates! ra.gates scratch (wallCapped ra.gateTimeout left) ra.parentPid ra.gateParallelism)
                  red (filter (fn [gt] (!= (g/gateExit gt) 0)) gates)
                  removed (go/scratchDrop! rootDir scratch kind)]
              (cr/GateVerdict :passed (listEmpty? red)
                :error (c/joinSep (map (fn [gt] (str (g/gateCmd gt) " exit " (stringFromInt64 (g/gateExit gt)) "\n" (g/gateStdout gt) (g/gateStderr gt))) red) "\n"))))))))

fn ! routedCall! ra: RunArgs rs: RouteSetup rootDir: String path: String turn: Int64 left: (Option Int64) sid: String system: String user: String prov: pv/Provider gate: (fn [String] -> cr/GateVerdict) env: ls/LoopEnv -> (Pair pv/Turn Int64)
  (let [driven (driveRoute! (cr/codeRouteStart rs.row user) prov (list) ra rs rootDir path turn left sid system gate env 64)
        r (pairFirst driven)
        p (pairFirst (pairSecond driven))
        usage (pairSecond (pairSecond driven))
        meta (pv/TurnMeta :timing none :usage (if (listEmpty? usage) none (some usage)) :served none :finish none :truncated false)
        _ (fileAppend path (str "(:codeRoute :turn " (stringFromInt64 turn) " :passed " (if r.passed "true" "false") " :stage \"" r.stage "\" :calls " (stringFromInt64 r.calls) " :trail (" (c/joinSep (map (fn [t] (str "\"" (c/escapeAsn t) "\"")) r.trail) " ") "))\n"))]
    (pair
      (if (and (not r.passed) (stringEmpty? r.text))
        (pv/Turn :provider p :reply (err (pv/providerError "ERR_VENDOR" r.error)) :meta meta)
        (pv/Turn :provider p :reply (ok (some r.text)) :meta meta))
      (max 0 (- r.calls 1))))

; (:m :ref SE3-POOL-DRIVER :do "the orphan stop of one turn, apart from liveBody! so a pool driver stops its sessions the same way: journal the signal, escalate with reason parentGone")
fn ! liveGone! ra: RunArgs path: String wrapped: rl/ProviderRun -> (Pair rl/ProviderRun ls/Step)
    (let [state wrapped.run.state
          pid (stringFromInt64 (optionOr ra.parentPid 0))
          _ (fileAppend path (str "(:turn " (stringFromInt64 state.turn) " :signal :parentGone :reason \"parent pid " pid " is gone\")\n"))
          next (rl/withHeadState state state.turn state.readStreak state.writesPersisted state.deliver
                 state.allGateResults state.lastGates "escalated" (some "parentGone")
                 (some (str "(:escalate :reason \"parent pid " pid " is gone after " (stringFromInt64 state.turn) " turns\")")) state.runStarted)]
      (pair (rl/ProviderRun :run (rl/withState wrapped.run next) :provider wrapped.provider :history wrapped.history) (stop)))

fn ! liveBody! ra: RunArgs repoRoot: String rootDir: String path: String system: String env: ls/LoopEnv
    providerCall: (fn [pv/Provider String String] -> pv/Turn) wrapped: rl/ProviderRun -> (Pair rl/ProviderRun ls/Step)
  (if (parentGone? ra.parentPid)
    (liveGone! ra path wrapped)
    (liveTurn! ra repoRoot rootDir path system env providerCall wrapped))

; (:m :ref LEON-ECHO-GUARD :do "every user turn ends with one imperative line naming the next required form, so a weak model that continues the prompt text has an instruction to follow")
fn nextFormLine persisted: Bool wroteSinceGate: Bool redGate: Bool -> String
  (cond
    ((and persisted wroteSinceGate)
      "\n\nReply with ASN forms only; the next form is a (:step :op \"gate\") or the (:done).")
    ((and persisted redGate)
      "\n\nReply with ASN forms only; the last gate was red and nothing was written since -- write or edit an owned file before running the gate again.")
    (persisted
      "\n\nReply with ASN forms only; the next form is a (:step :op ...) or the (:done).")
    (else
      "\n\nReply with ASN forms only; the next form is a (:step :op ...)."))

; (:m :ref SE2-LIVETURN-SPLIT :do "what the first half of a turn hands the second: the system and user text and prefill the model call needs, the sent text the history records, the attractor card names the journal logs and whether the advisor hook was acceptable; liveTurn! composes liveAsk!, the blocking call and liveApply! so its behaviour is unchanged, and a pool runs the call between the two")
(schema LiveAsk
  (:f sysA String)
  (:f stable String)
  (:f user String)
  (:f prefill String)
  (:f turnOwnSent String)
  (:f cardNames (List String))
  (:f advisorOk Bool))

; (:m :ref LEONFIX-09 :do "the stable part of the user turn is the task once and the rendered transcript, both append-only across turns, so a provider cache reads the prefix it wrote on the turn before; everything that varies with the turn is the tail, sent after the transcript")
fn stableUser task: String transcript: String -> String
  (str "Task: " task (if (stringEmpty? transcript) "" (str "\n\n" transcript)))

fn liveTranscript history: (List j/Json) windowTokens: Int64 keepTurns: Int64 toolCap: Int64 maxOlder: Int64 -> String
  (let [epochBody (ctx/renderTranscriptKept (pairSecond (dd/freshEpoch history)) keepTurns toolCap maxOlder
                    (ctx/contextKeptCapBytes windowTokens keepTurns toolCap) (ctx/contextWindowLatestCapBytes windowTokens))
        witnessText (dd/freshTranscript history)]
    (if (stringEmpty? witnessText) epochBody (if (stringEmpty? epochBody) witnessText (str witnessText "\n" epochBody))))

fn tokenEstimate text: String -> Int64
  (/ (+ (stringLength text) 3) 4)

fn sharedPrefix a: String b: String lo: Int64 hi: Int64 -> Int64
  (if (>= lo hi) lo
    (let [mid (/ (+ lo hi 1) 2)]
      (if (stringStartsWith? b (optionOr (stringSlice a 0 mid) ""))
        (sharedPrefix a b mid hi)
        (sharedPrefix a b lo (- mid 1)))))

fn sharedPrefixOf a: String b: String -> Int64
  (sharedPrefix a b 0 (min (stringLength a) (stringLength b)))

fn joinParts parts: (List String) -> String
  (c/joinSep (filter (fn [p] (not (stringEmpty? p))) (map stringTrim parts)) "\n\n")

; (:m :ref CACHE-TELEMETRY-ANTHROPIC :do "the turn's input, cached and written tokens and the read share; a write far above the read, or a read share under one half after turn 2, means the provider stopped reading the prefix it wrote and is a (:cacheBreak), with the first byte this turn's stable prefix no longer shares with the previous turn's")
fn cacheTurnRow turn: Int64 inTok: Int64 cachedTok: Int64 writeTok: Int64 -> String
  (let [share (if (<= inTok 0) 0.0 (/ (int64ToFloat64 cachedTok) (int64ToFloat64 inTok)))]
    (str "(:turn " (stringFromInt64 turn) " :cache :in " (stringFromInt64 inTok) " :cached " (stringFromInt64 cachedTok)
         " :cacheWrite " (stringFromInt64 writeTok) " :share " (ctx/floatRepr (ctx/pyRound share 3)) ")\n"))

fn cacheBreak? turn: Int64 inTok: Int64 cachedTok: Int64 writeTok: Int64 -> Bool
  (and (> turn 2) (and (> inTok 0) (or (< (* cachedTok 2) inTok) (> writeTok cachedTok))))

; (:m :ref LEONFIX-09 :do "the stable prefix the turn before this one sent: the task once and the transcript rendered from the history without this turn's newest entry, exactly the bytes liveAsk! built then")
fn prevStable task: String history: (List j/Json) windowTokens: Int64 keepTurns: Int64 toolCap: Int64 maxOlder: Int64 -> String
  (let [n (listLength history)
        before (if (<= n 0) (list) (optionOr (listSlice history 0 (- n 1)) (list)))]
    (stableUser task (liveTranscript before windowTokens keepTurns toolCap maxOlder)))

fn cacheBreakRow turn: Int64 inTok: Int64 cachedTok: Int64 writeTok: Int64 stable: String prev: String -> String
  (let [share (if (<= inTok 0) 0.0 (/ (int64ToFloat64 cachedTok) (int64ToFloat64 inTok)))
        diff (sharedPrefixOf stable prev)
        end (min (stringLength prev) (+ diff 40))
        atText (optionOr (stringSlice prev diff end) "")]
    (str "(:cacheBreak :turn " (stringFromInt64 turn) " :share " (ctx/floatRepr (ctx/pyRound share 3)) " :cached " (stringFromInt64 cachedTok)
         " :cacheWrite " (stringFromInt64 writeTok) " :firstDiff " (stringFromInt64 diff)
         " :prefixBytes " (stringFromInt64 (stringLength stable)) " :at \"" (c/escapeAsn atText) "\")\n"))

; (:m :ref LEON-INTEL-ATTR-ON :do "the attractor lane: an explicit :attractor wins; with none, a run whose taskKind is implement (the write lane) opens on the ASN contract, while scout, review and auto keep every byte as before and off stays off")
fn effectiveAttractor ra: RunArgs -> String
  (if (stringEmpty? ra.attractor)
    (if (= (optionOr (modeOf ra.modeHint) "") "implement") "asn" "")
    ra.attractor)

; (:m :ref LEON-INTEL-ATTR-ON :do "the journal's :attractors names: an on lane always names asn, then its tail cards, so a treated turn reads (asn ...) and an off turn stays ()")
fn attractorTurnNames att: String cards: (List (Pair String String)) -> (List String)
  (if (at/attractorOn? att)
    (listAppend (list "asn") (map pairFirst cards))
    (map pairFirst cards))

; (:m :ref LEON-INTEL-CARD-BUDGET :do "a refusal the compact row cannot repair: a parse defect on the prior reply, or a balance or parse error in the last receipts; the full card rides that one turn's tail")
fn syntaxRepair? lastGot: String lastDefect: Bool -> Bool
  (or lastDefect (or (stringContains? lastGot "ERR_UNBALANCED") (or (stringContains? lastGot "ERR_UNPARSEABLE") (stringContains? lastGot "ERR_PARSE"))))

; (:m :ref LEON-INTEL-CARD-BUDGET :do "the full aslCard for the turn after a syntax refusal, only when the run owns .asl code; empty in every other turn, so the 4715-byte card never sits in the cached prefix")
fn ! repairCardTail! repoRoot: String lastGot: String lastDefect: Bool owns: (List String) -> String
  (if (and (syntaxRepair? lastGot lastDefect) (listAny? (fn [o] (stringEndsWith? o ".asl")) owns))
    (match (gr/aslCard! repoRoot) ((ok cardText) cardText) ((err _) ""))
    "")

; (:m :ref LEON-INTEL-KNOW-OP :do "the cards are chosen once, on turn 1, and only after the cached prefix: they ride the turn tail like every other turn-varying row, and their ids and bytes are journalled once; AGENT-REDS: the :sent row also journals the whole tail the model was sent as :tail (expects hint and closing line included); the history entry keeps only turnOwnSent, so later prompts are unchanged")
fn ! liveAsk! ra: RunArgs repoRoot: String rootDir: String path: String system: String env: ls/LoopEnv wrapped: rl/ProviderRun -> LiveAsk
  (let [run wrapped.run
        state run.state
        turn state.turn
        keepTurns (ctx/contextKeepTurnsFor! rootDir)
        toolCap (ctx/contextToolCapBytesFor! rootDir)
        windowTokens (optionOr state.contextTokens 24000)
        ; (:m :ref LEON-CONTEXT-DEDUPE :do "after a repeat witness the prompt holds the brief, the witness and only the turns since it; the older turns stay in the history for the counters but never reach the model again")
        transcript (liveTranscript wrapped.history windowTokens keepTurns toolCap (ctx/contextMaxOlderLinesFor! rootDir))
        stable (stableUser ra.task transcript)
        advisorInvoked (= (optionOr ra.intent "") "reinforce")
        advisorResult (if advisorInvoked
          (env.advise (ctx/advisorSystem) (str "Task: " ra.task "\n\n" transcript))
          (ok none))
        advisorLogged (if advisorInvoked (appendLiveHook! path turn "advisor" advisorResult) true)
        advisorText (match advisorResult ((ok value) (optionOr value "")) ((err _) ""))
        turnsSoFar (max 0 (- turn 1))
        writeNudge (if (and (= (optionOr state.deliver "") "patch")
                        (and (not state.writesPersisted) (>= turnsSoFar (ctx/noWriteNudgeTurns))))
          (str (stringFromInt64 turnsSoFar) " turns and nothing written; the run stops at turn "
            (stringFromInt64 (ctx/noWriteTurns)) " without a write. Write now to "
            (c/joinSep ra.owns ", ") " -- stop re-reading and make the edit.")
          "")
        prefetchBlock (rl/firstTurnPrefetch state)
        ; (:m :ref LEONFIX-09 :do "the baseline verdicts ride the first turn's own text, and the prefetch block too: both live in the tail after the transcript, never between the task and the transcript, so turn 2 to turn 6 share a byte-identical prefix")
        gatesBefore (if (= state.turn (+ state.startTurn 1)) (baselineForm ra.gates state.gateMemo) "")
        prefetched (str prefetchBlock (if (or (stringEmpty? prefetchBlock) (stringEmpty? gatesBefore)) "" "\n\n") gatesBefore)
        shapes (map pairSecond (ex/opShapes))
        att (effectiveAttractor ra)
        firstTurn (= state.turn (+ state.startTurn 1))
        packs (if firstTurn (kw/packsFor! repoRoot ra.task ra.owns) (kw/Packs :text "" :ids (list) :bytes 0 :dropped (list)))
        got (gr/lastGot wrapped.history)
        sysA (at/attractorSystem att shapes system)
        ; (:m :ref ABSORB-AGENT-K1-K2-K4 :do "no (:step prefill when the turn offers the step tool, unless the prior reply had no step, which is how a route whose gateway row strips tools (:nativeTools false) shows up, so the model is never left without both tool and prefill; the model took the open (:step for the tool and wrote its parameters as markup after it (node2 2026-11-17, synDs41Flash: (:step<arg_key>form</arg_key><arg_value>(:step ...)</arg_value>), about 490 turns a day); the prefill stays for a session with nativeTools off")
        prefill (if (or (listEmpty? (sessionTools ra.nativeTools)) run.lastDefect) (at/attractorPrefill att) "")
        cards (at/attractorCards att got run.lastDefect state.writesPersisted turnsSoFar)
        cardsTail (at/attractorTail cards)
        expects (gr/rejectHints got (ex/opShapes))
        defectLine (if run.lastDefect "The prior reply contained no actionable operations; retry with a valid operation or terminal form." "")
        tailText (joinParts (list prefetched cardsTail (kw/packsTail packs) (repairCardTail! repoRoot got run.lastDefect ra.owns) expects
                              (if (stringEmpty? advisorText) "" (str "Advisor: " advisorText))
                              defectLine writeNudge
                              (focusTail ra.prefix ra.task ra.gates state.wroteSinceGate)
                              (nextFormLine state.writesPersisted state.wroteSinceGate (rl/redGateOf env.gates state.lastGates))))
        user (str stable (if (stringEmpty? tailText) "" (str "\n\n" tailText)))
        turnOwnSent (joinParts (list prefetched
                                (if (stringEmpty? advisorText) "" (str "Advisor: " advisorText))
                                defectLine writeNudge))
        inputTokens (tokenEstimate (str sysA "\n" user))
        _ (fileAppend path (str "(:turn " (stringFromInt64 turn) " :sent \"" (c/escapeAsn stable) "\" :prefixTokens " (stringFromInt64 (tokenEstimate stable))
            " :prefixBytes " (stringFromInt64 (stringLength stable)) " :inputTokens " (stringFromInt64 inputTokens)
            (if (stringEmpty? tailText) "" (str " :tail \"" (c/escapeAsn tailText) "\"")) ")\n"
            (if firstTurn (kw/packsRow packs) "")))]
    (LiveAsk :sysA sysA :stable stable :user user :prefill prefill :turnOwnSent turnOwnSent :cardNames (attractorTurnNames att cards) :advisorOk (liveHookOk? advisorResult)))

; (:m :ref LEONSPEED-TURNTIME :do "milliseconds between two monotonicNs readings, never negative")
fn nsToMs ns: Int64 -> Int64
  (max 0 (/ ns 1000000))

fn ! liveTurn! ra: RunArgs repoRoot: String rootDir: String path: String system: String env: ls/LoopEnv
    providerCall: (fn [pv/Provider String String] -> pv/Turn) wrapped: rl/ProviderRun -> (Pair rl/ProviderRun ls/Step)
  (let [turnStartNs (monotonicNs)
        ask (liveAsk! ra repoRoot rootDir path system env wrapped)
        run wrapped.run
        state run.state
        turn state.turn
        sysA ask.sysA
        user ask.user
        prefill ask.prefill
        watcher (parentWatch! ra.parentPid path turn (min 86400 (+ (+ ra.timeout ra.queueTimeout) 300)))
        routeEnvFor (fn [root] (ex/withNet (ex/makeExecEnv root repoRoot (optionOr (modeOf ra.modeHint) "auto") ra.owns state.writesPersisted ra.base
          ra.gates (resultOr (tx/loadEffects! repoRoot) (list)) "" (list) (ctx/readPayloadChars (optionOr state.contextTokens 24000))
          ra.timeout none run.session none) ra.net))
        routeLeft (wallLeft env.wallBudget (- (env.now) state.runStarted))
        modelStartNs (monotonicNs)
        retried (match ra.route
          ((some rs) (routedCall! ra rs rootDir path turn routeLeft run.session sysA user wrapped.provider
            (fn [text] (routeVerdict! text ra rootDir repoRoot path routeEnvFor run routeLeft)) env))
          ((none) (liveProviderWait! wrapped.provider
          (fn [p attempt] (providerCall (pv/withStable (attractorProvider p prefill (wallLeft env.wallBudget (- (env.now) state.runStarted))) ask.stable) sysA user))
          (match env.wallBudget
            ((some w) (some (max 0 (- w (optionOr (float64ToInt64 (- (env.now) state.runStarted)) 0)))))
            ((none) none))
          (providerWaitSleep! path turn env.sleep) env.now rootDir)))
        modelEndNs (monotonicNs)
        _unwatched (parentUnwatch! watcher)
        _retryLogged (appendRetryLines! path turn (pairSecond retried))]
    (liveApply! ra repoRoot rootDir path env wrapped ask (pairFirst retried) (pairSecond retried) turnStartNs (nsToMs (- modelEndNs modelStartNs)) false))

; (:m :ref LEONFIX-04 :do "replyUnits! groups a run of edits of one module after the gate stop drops gate steps and before execution, so the run is one check unit whatever order the reply wrote it in")
; (:m :ref LEON-READSTREAK-PIN :do "the repeats since the last write before this turn: at the cap the turn's reads and queries are refused (the forced edit-or-escalate turn), the ask already having fired at 2")
; (:m :ref LEON-READSTREAK-PIN :do "a tool op answered ERR_NATIVE_STALE fails the run at once with the named error: no check or test can run until the native build is rebuilt, so burning reads to the streak stop helps no one (NOARROW-RETURN-CHECK: 58 reads, every bin/asl stale)")
fn ! liveApply! ra: RunArgs repoRoot: String rootDir: String path: String env: ls/LoopEnv wrapped: rl/ProviderRun ask: LiveAsk response: pv/Turn retries: Int64 turnStartNs: Int64 modelMs: Int64 poolRow: Bool -> (Pair rl/ProviderRun ls/Step)
  (let [run wrapped.run
        state run.state
        turn state.turn
        prefill ask.prefill
        turnOwnSent ask.turnOwnSent
        shapes (map pairSecond (ex/opShapes))
        _usageLogged (match (providerUsageLine response.meta)
          ((some form) (ok? (fileAppend path (str form "\n")))) ((none) true))
        _servedLogged (match (servedLine turn response.meta)
          ((some line) (ok? (fileAppend path line)))
          ((none) true))]
    (match response.reply
      ((err e)
        (do
          (fileAppend path (str "(:turn " (stringFromInt64 turn) " :error :" (pv/errorCode e) " :message \"" (c/escapeAsn (pv/errorMessage e)) "\")\n"))
          (fileAppend path (str "(:err :turn " (stringFromInt64 turn) " :class :" (rt/errorClass (pv/errorCode e) (pv/errorMessage e))
            " :code :" (pv/errorCode e) " :retries " (stringFromInt64 retries) " :message \"" (c/escapeAsn (pv/errorMessage e)) "\")\n"))
          (if (rt/creditRegen? (pv/errorMessage e))
            (ok? (fileAppend path "(:creditWait :reason \"synthetic balance regenerates ~2%/200min\")\n"))
            true)
          (let [nextState (rl/withHeadState state turn state.readStreak state.writesPersisted none
                    state.allGateResults state.lastGates "failed" (some "provider") none state.runStarted)
                nextRun (rl/withState run nextState)]
            (pair (rl/ProviderRun :run nextRun :provider response.provider :history wrapped.history) (stop)))))
      ((ok replyOpt)
        (match replyOpt
          ((none)
            (do
              (fileAppend path (str "(:turn " (stringFromInt64 turn) " :error :ERR_NO_REPLY)\n"))
              (let [nextState (rl/withHeadState state turn state.readStreak state.writesPersisted none
                        state.allGateResults state.lastGates "failed" (some "noReply") none state.runStarted)
                    nextRun (rl/withState run nextState)]
                (pair (rl/ProviderRun :run nextRun :provider response.provider :history wrapped.history) (stop)))))
          ((some replyRaw)
            (let [reply (at/continueReply prefill replyRaw)
                  clean (tr/turnReply reply (some ra.gates))
                  normalized clean.text
                  facts clean.facts
                  opsDeduped (dedupeReadOps facts.ops (list) (list) 0)
                  ; (:m :ref ABSORB-AGENT-K1-K2-K4 :do "a reply with no step that is the bare text of the one owned .asl file runs as its write (tr/moduleWrite)")
                  moduleOps (if (listEmpty? facts.ops) (match (tr/moduleWrite reply ra.owns) ((some op) (list op)) ((none) (list))) (list))
                  operations (if (listEmpty? moduleOps) (pairFirst opsDeduped) moduleOps)
                  droppedOps (pairSecond opsDeduped)
                  findingForms facts.dataFindings
                  priorFindings (map ctx/pyStr state.findingsList)
                  mergedFindingForms (fold (fn [acc form] (pairFirst (cl/mergeFindings form acc))) priorFindings findingForms)
                  servedCtx (if state.explicitContext state.contextTokens
                    (match (servedContextTokens response.meta ra.backend) ((some t) (some t)) ((none) state.contextTokens)))
                  effects (resultOr (tx/loadEffects! repoRoot) (list))
                  ; (:m :ref LOOP-BASELINE-STORED-GATE :do "the first turn of a run, when it only asks for gates on the owned tree the baseline ran on, gets the baseline verdicts back: the gate step answers :same true :since 0 and the turn's own gate pass takes the same results, so no gate process starts; the turn counts toward every stop exactly as a gate turn that ran did. Grade D1: only that turn, because a gate may depend on state outside :owns (a package, a fixture) that the digest does not see, and a verdict seconds old is the measured loss (gateFirst); every later gate step starts the process")
                  gateAsk (and (= turn (+ state.startTurn 1)) (and (not (listEmpty? state.gateMemo)) (gateAskTurn? operations ra.gates)))
                  memoLive (if gateAsk (memoValid state.gateMemo (worktreeDigest! ra.owns rootDir)) (list))
                  rereadSeenBefore (rereadSeen (listReverse wrapped.history))
                  rereadCapDue (>= rereadSeenBefore (rereadCapTurns))
                  execEnv (ex/withRereadCap (ex/withGateSame (ex/withNet (ex/makeExecEnv rootDir repoRoot (optionOr (modeOf ra.modeHint) "auto") ra.owns state.writesPersisted ra.base
                    ra.gates effects "" (list) (ctx/readPayloadChars (optionOr servedCtx 24000))
                    ra.timeout none run.session none) ra.net) (map memoRec memoLive)) rereadCapDue)
                  parseDefect (and (listEmpty? moduleOps) (or (listEmpty? operations)
                    (or (listEmpty? facts.forms) (stringEmpty? (stringTrim normalized)))))
                  unnamedNow (unnamedOnly? operations)
                  malformedNow (or unnamedNow (and parseDefect (and (listEmpty? facts.forms) (brokenWrapper? replyRaw))))
                  _shapeRow (match (shapeRow turn clean.shapeRepaired clean.shapeLeft) ((some row) (ok? (fileAppend path row))) ((none) true))
                  _rawRow (match (rawReplyRow turn replyRaw (or unnamedNow (not (and (listEmpty? clean.shapeRepaired) (listEmpty? clean.shapeLeft))))) ((some row) (ok? (fileAppend path row))) ((none) true))
                  malformedStreak (if malformedNow (+ 1 (malformedStreakOf state)) 0)
                  malformedStop (and malformedNow (>= malformedStreak 2))
                  gateMin (wallSetting (ac/configText! rootDir) ":wallGateMinSec" (defaultWallGateMinSec))
                  gateOpStop (and (not (listEmpty? ra.gates))
                    (and (listAny? (fn [o] (= (liveOpName o) "gate")) operations)
                      (wallTooShort? (wallLeft env.wallBudget (- (env.now) state.runStarted)) gateMin)))
                  execOps (tx/replyUnits! rootDir (if gateOpStop (filter (fn [o] (!= (liveOpName o) "gate")) operations) operations))
                  toolStartNs (monotonicNs)
                  execResult (if parseDefect (pair run (pair "" false))
                    (liveExecOps! execOps ra rootDir repoRoot run.session path execEnv run))
                  toolEndNs (monotonicNs)
                  executedRaw (pairFirst execResult)
                  executed0 (match (if ra.plan (livePlanJson facts.forms) none)
                    ((some planState) (rl/withState executedRaw (rl/withPlan executedRaw.state planState)))
                    ((none) executedRaw))
                  turnUsageIn (match response.meta.usage ((some fields) (providerUsageInt fields "inputTokens")) ((none) 0))
                  turnUsageCached (match response.meta.usage ((some fields) (providerUsageInt fields "cachedTokens")) ((none) 0))
                  turnUsageOut (match response.meta.usage ((some fields) (providerUsageInt fields "outputTokens")) ((none) 0))
                  turnUsageWrite (match response.meta.usage ((some fields) (providerUsageInt fields "cacheWriteTokens")) ((none) 0))
                  executedUsage (rl/withState executed0 (rl/withUsageTotals executed0.state
                    (rl/usageTotalsPlus executed0.state.usageTotals turnUsageIn turnUsageCached turnUsageOut)))
                  executed (rl/withState executedUsage (rl/withBatching executedUsage.state
                    (rl/batchingPlus executedUsage.state.batching (listLength operations))))
                  opReceipts (pairFirst (pairSecond execResult))
                  wrote (pairSecond (pairSecond execResult))
                  ; (:m :ref LEON-POOL-ASK-OP :do "between turns the asks other pool tasks sent this one reach the model as a (:poolAsks ...) observation")
                  poolAsks (po/servePending! ra.pool)
                  repeatKey (stringTrim normalized)
                  repeats (if (and (not parseDefect) (and (not wrote) (countedFailures? opReceipts)))
                    (+ 1 (optionOr (mapGet state.failureCounts repeatKey) 0)) 0)
                  historyKeep (ctx/contextKeepTurnsFor! rootDir)
                  historyToolCap (ctx/contextToolCapBytesFor! rootDir)
                  historyTokens (optionOr servedCtx 24000)
                  ; (:m :ref LEONFIX-READSTREAK :do "the kept turns as the next prompt will render them, so a notice never points at a turn the coming compaction drops")
                  keptNow (if (or (stringContains? opReceipts " :op \"read\" :status :ok") (ctx/queryReceiptsIn? opReceipts))
                    (ctx/keptBefore (ctx/freezeTranscriptHistory (listAppend (pairSecond (dd/freshEpoch wrapped.history)) (list (j/jobj (list (pair "turn" (j/jint turn)) (pair "got" (j/jstr ""))))))
                      historyKeep historyToolCap (ctx/contextKeptCapBytes historyTokens historyKeep historyToolCap) (ctx/contextWindowLatestCapBytes historyTokens)))
                    (list))
                  reread (ctx/rereadMarked opReceipts keptNow)
                  rereadN (pairSecond reread)
                  rereadOnly (and (> rereadN 0) (and (not wrote) (and (= rereadN (listLength operations)) (listAll? (fn [o] (= (liveOpName o) "read")) operations))))
                  rereadSeenN (if (> rereadN 0) (+ rereadN (rereadSeen (listReverse wrapped.history))) 0)
                  _rereadRow (if (> rereadN 0) (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :reread :n " (stringFromInt64 rereadN) " :seen " (stringFromInt64 rereadSeenN) ")\n"))) true)
                  _rereadCapRow (if (stringContains? opReceipts "ERR_REREAD_CAP") (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :rereadCap :seen " (stringFromInt64 rereadSeenBefore) ")\n"))) true)
                  got (str normalized (if (stringEmpty? opReceipts) "" (str "\n" (pairFirst reread))) (if (ctx/rereadAskDue rereadSeenN rereadN) (str "\n" (ctx/rereadAsk rereadSeenN ra.owns)) "") (if (> (+ droppedOps facts.repeated) 0) (str "\n" (duplicateOpsNote (+ droppedOps facts.repeated))) "") (if (stringEmpty? poolAsks) "" (str "\n" poolAsks)) (if (and malformedNow (not malformedStop)) (str "\n" (if unnamedNow (unnamedHint) (malformedHint))) "") (if (= repeats (- (repeatFailureCap) 1)) (str "\n" (repeatHint opReceipts repeats)) ""))
                  gateLeft (wallLeft env.wallBudget (- (env.now) state.runStarted))
                  wantGates (not (or parseDefect (unchangedTurn? (map liveOpName operations) wrote)))
                  wallStop (or gateOpStop (and wantGates (and (not (listEmpty? ra.gates)) (wallTooShort? gateLeft gateMin))))
                  digestPath (str path ".gateDigest")
                  digestNow (if (and wantGates (not wallStop)) (worktreeDigest! ra.owns rootDir) "")
                  digestPrev (match (fileReadString digestPath) ((ok d) (some (stringTrim d))) ((err _) none))
                  reuseGates (and (not (stringEmpty? digestNow)) (and (not (listEmpty? state.allGateResults)) (reuseGateDigest? digestPrev digestNow)))
                  doneTurn (or (listContains? (map liveOpName operations) "done") (liveDoneOps? operations))
                  redGates (filter (fn [cmd] (not (listContains? state.baselineGreen cmd))) ra.gates)
                  ; (:m :ref PERF-VACUOUS-GATES-AT-DONE :do "whole-tree gates (noSelfHost, build.sh) run only on the done turn, also in the follow-up of skipped gates; a turn is gate-green only when every declared gate has a result this turn, so a green subset never ends the run before the deferred gates ran")
                  turnGates0 (g/gatesForTurn (if (or doneTurn (listEmpty? redGates)) ra.gates redGates) doneTurn)
                  turnGates (if (and (not doneTurn) (listAll? g/gateWholeTree? turnGates0)) (g/gatesForTurn ra.gates false) turnGates0)
                  reused (if reuseGates (reusedGateResults ra.gates state.allGateResults) (list))
                  reuseAll (and reuseGates (= (listLength reused) (listLength ra.gates)))
                  _reuseNote (if reuseAll (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :gateReuse :digest \"" digestNow "\" :gates " (stringFromInt64 (listLength reused)) ")\n"))) true)
                  sameGates (if (and wantGates (and (not wallStop) (not reuseAll))) (memoResults turnGates memoLive) none)
                  _sameNote (if (some? sameGates) (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :gateSame :since " (stringFromInt64 (memoSince turnGates memoLive)) " :gates " (stringFromInt64 (listLength turnGates)) ")\n"))) true)
                  gateStartNs (monotonicNs)
                  newGates (cond
                             ((or (not wantGates) wallStop) (list))
                             (reuseAll reused)
                             (else (let [firstRun (match sameGates
                                                    ((some stored) stored)
                                                    ((none) (runLiveGates! turnGates rootDir (wallCapped ra.gateTimeout gateLeft) ra.parentPid ra.gateParallelism)))
                                         skipped (filter (fn [cmd] (and (not (listContains? turnGates cmd)) (or doneTurn (not (g/gateWholeTree? cmd))))) ra.gates)
                                         redPassed (listAll? (fn [r] (= (g/gateExit r) 0)) firstRun)]
                                     (if (and redPassed (not (listEmpty? skipped)))
                                       (listAppend firstRun (match (memoResults skipped memoLive)
                                                              ((some stored) stored)
                                                              ((none) (runLiveGates! skipped rootDir (wallCapped ra.gateTimeout (wallLeft env.wallBudget (- (env.now) state.runStarted))) ra.parentPid ra.gateParallelism))))
                                       firstRun))))
                  gateEndNs (monotonicNs)
                  _digestSaved (if (and (not (stringEmpty? digestNow)) (not (listEmpty? newGates))) (ok? (fileWrite digestPath digestNow)) true)
                  allGates (listAppend state.allGateResults newGates)
                  lastGates (liveLastGateMap newGates state.lastGates)
                  turnOpNames (c/joinSep (map (fn [o] (if rereadOnly "reread" (liveOpName o))) operations) " ")
                  turnOpFiles (c/joinSep (filter (fn [p] (not (stringEmpty? p))) (map liveOpPath operations)) " ")
                  deferredNow (deferredGates ra.gates newGates)
                  _deferredRow (if (listEmpty? deferredNow) true
                                 (ok? (fileAppend path (str "(:gatesDeferred :turn " (stringFromInt64 turn) " :gates (" (c/joinSep (map (fn [d] (str "\"" (c/escapeAsn d) "\"")) deferredNow) " ") "))\n"))))
                  turnGateSummary (str (liveGateSummary newGates) (deferredNote deferredNow))
                  _ (fold (fn [acc gate] (and acc (ok? (fileAppend path (str "(:gate :cmd \"" (c/escapeAsn (g/gateCmd gate)) "\" :exit "
                       (stringFromInt64 (g/gateExit gate)) (if (g/gateTimeout gate) " :timeout true" "") ")\n"))))) true newGates)
                  ; (:m :ref LEONSPEED-TURNTIME :do "one (:turnTime ...) row per turn: modelMs the provider call with its retries, gateMs the gate batch, toolMs the executed ops, totalMs from the turn start to this row; monotonic clock")
                  _ (fileAppend path (str "(:turnTime :turn " (stringFromInt64 turn) " :modelMs " (stringFromInt64 modelMs) (if poolRow " :pool true" "") " :gateMs " (stringFromInt64 (nsToMs (- gateEndNs gateStartNs)))
                       " :toolMs " (stringFromInt64 (nsToMs (- toolEndNs toolStartNs))) " :totalMs " (stringFromInt64 (nsToMs (- (monotonicNs) turnStartNs))) ")\n"))
                  _ (fileAppend path (str "(:turn " (stringFromInt64 turn) " :reply \"" (c/escapeAsn normalized) "\")\n"))
                  _ (fileAppend path (cacheTurnRow turn turnUsageIn turnUsageCached turnUsageWrite))
                  _ (if (cacheBreak? turn turnUsageIn turnUsageCached turnUsageWrite)
                      (ok? (fileAppend path (cacheBreakRow turn turnUsageIn turnUsageCached turnUsageWrite ask.stable
                        (prevStable ra.task wrapped.history historyTokens historyKeep historyToolCap (ctx/contextMaxOlderLinesFor! rootDir)))))
                      true)
                  _ (let [(edits (jr/editReceiptsOf opReceipts))] (if (stringEmpty? edits) true (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :observation \"" (c/escapeAsn edits) "\")\n")))))
                  _ (if parseDefect (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :parse-defect true)\n"))) true)
                  _ (fileAppend path (str "(:turn " (stringFromInt64 turn) " :proseChars " (stringFromInt64 (at/proseChars reply)) ")\n"))
                  _ (if (at/attractorOn? (effectiveAttractor ra))
                      (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :prefixHash \"" (at/prefixHash (effectiveAttractor ra) shapes) "\" :attractors (" (c/joinSep ask.cardNames " ") "))\n")))
                      true)
                  _ (if (> (c/echoCount normalized) 0) (ok? (fileAppend path (str (c/malformedLine turn (c/echoCount normalized)) "\n"))) true)
                  done (liveDoneOps? operations)
                  findingsDelivery (and (not (listEmpty? findingForms))
                    (listContains? (list "scout" "review") (optionOr (modeOf ra.modeHint) "")))
                  intentDeliver (liveIntentDeliver operations none)
                  deliver (cond
                    (findingsDelivery (some "findings"))
                    ((some? intentDeliver) intentDeliver)
                    ((and done (= (optionOr (modeOf ra.modeHint) "") "implement")) (some "patch"))
                    (else state.deliver))
                  writesPersisted (or state.writesPersisted wrote)
                  gatesGreen (and (liveGateResultsGreen? newGates)
                    (or (listEmpty? ra.gates) (gatesCovered? ra.gates newGates)))
                  ownedDone (if (and gatesGreen (and (not writesPersisted) (not (listEmpty? ra.gates))))
                    (ownedChanged! ra.owns rootDir run.written.startHead) false)
                  patchReady (if (listEmpty? ra.gates)
                    (or (!= (optionOr deliver "") "patch") writesPersisted)
                    (or writesPersisted ownedDone))
                  gatesTerminal (and (not (listEmpty? ra.gates)) (not state.commitRequested))
                  ; (:m :ref LEON-GREEN-NO-DONE :do "grade M1/L5: a green close ends exactly as a model (:done) on the same tree: the gate integrity check runs for the candidate first and a check that fails leaves the run going (a greenDoneHeld row), never failed; a turn that sends (:escalate) is the model's own stop")
                  greenCandidate (and state.commitRequested (and (not done) (and (none? (modelEscalationReceipt operations)) (and gatesGreen (and (not (listEmpty? ra.gates)) (and writesPersisted
                    (and (not (failedReceipts? opReceipts))
                      (and (listAny? (fn [p] (c/checkOwns p (c/effectiveOwns ra.owns) rootDir)) (listAppend executed.state.writtenFiles (rl/writtenPaths executed.written)))
                        (redBefore? ra.gates (baselineRanWith? (some? env.resume) (ac/configText! rootDir) (resultOr (fileReadString path) "") ra.gates) state.baselineGreen state.allGateResults)))))))))
                  terminalModel (or findingsDelivery (and gatesGreen (and (or done gatesTerminal) patchReady)))
                  heldBefore (if (or greenCandidate terminalModel) (heldRounds (resultOr (fileReadString path) "")) 0)
                  heldCap (gi/gateVacuousRounds (ac/configText! rootDir))
                  heldOpen (and greenCandidate (< heldBefore heldCap))
                  integrityCheck (if (and (or terminalModel heldOpen) (not (listEmpty? ra.gates)))
                    (gi/gateIntegrityWithinFor! ra.gates ra.owns rootDir newGates (wallCapped ra.gateTimeout (wallLeft env.wallBudget (- (env.now) state.runStarted))) none (rl/writtenPaths executed.written) ra.parentPid ra.base (wallLeft env.wallBudget (- (env.now) state.runStarted)) ra.unitTask)
                    (pair true "not required"))
                  greenClose (and heldOpen (and patchReady (pairFirst integrityCheck)))
                  ; (:m :ref LEON-WRITE-FAIL-TOP :do "WRITER-GATE-VACUOUS for a finished turn, the main.asl hunk it left open: node2 2026-11-17 had 18 of 136 write stages fail gateIntegrity, three at turn 1 on a tree a lower rung left green; a finished turn whose revert check finds a gate green without the change, or a written fn no gate reaches (gateUnwired, the same retry as UNWIRED-AS-RETRY-ROUND), gets that form back and goes on, under the same gateVacuousRounds cap as a held green close; past the cap, or for any other integrity cause, it fails as before")
                  doneHeldForm (if (and terminalModel (and (not heldOpen) (and (not findingsDelivery) (and (not (listEmpty? ra.gates)) (not (pairFirst integrityCheck))))))
                    (gi/vacuousRetry integrityCheck heldBefore heldCap) none)
                  doneHeld (some? doneHeldForm)
                  _doneHeldRow (if doneHeld (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :greenDoneHeld :reason \"the finished turn's gates are green but the gate integrity check sends it back (a gate passes with the change reverted, or a written fn no gate reaches): " (c/escapeAsn (pairSecond integrityCheck)) "; the run goes on\")\n"))) true)
                  heldForm (if doneHeld doneHeldForm (if (and heldOpen (not greenClose)) (gi/vacuousRetry integrityCheck heldBefore heldCap) none))
                  _heldRow (if (and heldOpen (not greenClose)) (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :greenDoneHeld :reason \"every gate is green after a write inside :owns but the gate integrity check fails: " (c/escapeAsn (pairSecond integrityCheck)) "; the run goes on\")\n"))) true)
                  _greenRow (if greenClose (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :greenDone :reason \"every gate is green after a write inside :owns and a gate was red before; the run closes without (:done)\")\n"))) true)
                  terminal0 (or (and terminalModel (not doneHeld)) greenClose)
                  ; (:m :ref LEON-FINISH-GATE :do "a patch finish (done) is checked against the session's facts before it ends the run: an empty diff, no gate run after the last edit, an intent atom no hunk or gate carries, a hunk outside :owns; the blocks go back to the model as the next turn's observation, at most 2 such turns, then the finish goes on with the blocks in the turn's receipt. unwired and checkFails are not fed here, gateIntegrity owns the first and the gate command the second; the gate-before-revert run is taken as given when gates are declared, since gateIntegrity enforces it")
                  finishAttempt (and done (and (= (optionOr deliver "") "patch") (not findingsDelivery)))
                  finishRels (map (fn [p] (if (stringStartsWith? p (str rootDir "/")) (c/sliceOf p (+ (stringLength rootDir) 1) (stringLength p)) p))
                    (listAppend executed.state.writtenFiles (rl/writtenPaths executed.written)))
                  finishSince (if (not (listEmpty? newGates)) false (or state.wroteSinceGate wrote))
                  finishFacts (fg/factsOf ra.task ra.owns
                    (map (fn [p] (fg/hunkOf p (resultOr (fileReadString (str rootDir "/" p)) "") "")) finishRels)
                    (map (fn [p] (fg/logOf 1 "edit" p)) finishRels)
                    (listAppend (map (fn [g] (fg/gateRunOf (if finishSince 0 2) (g/gateCmd g) (g/gateExit g) 1 false)) allGates)
                      (map (fn [cmd] (fg/gateRunOf 0 cmd 1 1 true)) ra.gates))
                    ra.gates (list) 0 "")
                  finishRows (if finishAttempt (fg/finishBlocks finishFacts) (list))
                  finishTurns (listLength (filter (fn [e] (stringContains? (historyText e "got") "(:finishBlock ")) wrapped.history))
                  finishHeld (and (not (listEmpty? finishRows)) (< finishTurns 2))
                  finishForm (c/joinSep finishRows "\n")
                  _finishRow (if (listEmpty? finishRows) true (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :" (if finishHeld "finishBlock" "finishWithBlocks") " :n " (stringFromInt64 (listLength finishRows)) " :turns " (stringFromInt64 finishTurns) ")\n"))))
                  terminal (and (not finishHeld) terminal0)
                  historyEntry (fn [text] (j/jobj (list (pair "turn" (j/jint turn)) (pair "sent" (j/jstr turnOwnSent)) (pair "got" (j/jstr text))
                      (pair "ops" (j/jstr turnOpNames)) (pair "files" (j/jstr turnOpFiles)) (pair "gates" (j/jstr turnGateSummary)) (pair "wrote" (j/jstr (if wrote "1" "0"))))))
                  escalateForm (optionOr (modelEscalationReceipt operations) "")
                  escalateTouched (fold (fn [acc e] (listAppend acc (stringSplit (historyText e "files") " "))) (stringSplit turnOpFiles " ") wrapped.history)
                  ; (:m :ref LEON-ESCALATE-UNREAD :do "grade low: an earlier refusal is read from the journal's signal row, which compaction never drops, not from the kept history")
                  escalateRefusedBefore (and (not (stringEmpty? escalateForm)) (stringContains? (resultOr (fileReadString path) "") ":signal :escalateRefused"))
                  escalateHeld (if (or terminal (or escalateRefusedBefore (stringEmpty? escalateForm))) (list)
                                 (filter (fn [o] (ok? (fileStat (str rootDir "/" o)))) (escalateUnread ra.owns escalateForm escalateTouched)))
                  _escalateNote (if (listEmpty? escalateHeld) true
                                  (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :escalateRefused :unread " (stringFromInt64 (listLength escalateHeld)) ")\n"))))
                  gotTurn (str got (match heldForm ((some f) (str "\n" f)) ((none) "")) (if (listEmpty? escalateHeld) "" (str "\n" (escalateRefusal escalateHeld))) (if (stringEmpty? finishForm) "" (str "\n" finishForm)))
                  policy (rdp/readPolicyFor! rootDir (optionOr (modeOf ra.modeHint) "") (optionOr ra.intent ""))
                  readOnlyNow (readOnlyTail (listAppend wrapped.history (list (historyEntry gotTurn))))
                  redNow (rl/redGateOf ra.gates lastGates)
                  readNow (rdp/readCount readOnlyNow redNow (if wrote 0 (+ state.readStreak 1)))
                  readPrev (rdp/readCount (readOnlyTail wrapped.history) redNow state.readStreak)
                  ladder (if wrote "" (rdp/readAction policy readPrev readNow))
                  intendText (rdp/intendedEdit (map (fn [o] (pair (liveOpName o) (liveOpText o "text"))) operations))
                  _intendNote (if (stringEmpty? intendText) true (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :readIntent :text \"" (c/escapeAsn intendText) "\")\n"))))
                  _nudgeNote (if (or (= ladder "hint") (= ladder "plan")) (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :readNudge :rung " ladder " :readOnly " (stringFromInt64 readNow) " :cap " (stringFromInt64 policy.stopAt) ")\n"))) true)
                  ladderText (cond
                    ((= ladder "hint") (str (rdp/hintText ra.owns readNow policy) "\n" (ctx/mustEditForm (listAppend wrapped.history (list (historyEntry gotTurn))) ra.owns readNow)))
                    ((= ladder "plan") (rdp/planText readNow policy))
                    (else ""))
                  historyRaw (listAppend wrapped.history (list (historyEntry (if (stringEmpty? ladderText) gotTurn (str gotTurn "\n" ladderText)))))
                  epochRaw (dd/freshEpoch historyRaw)
                  historyFrozen (listAppend (pairFirst epochRaw) (ctx/freezeTranscriptHistory (pairSecond epochRaw) historyKeep historyToolCap
                    (ctx/contextKeptCapBytes historyTokens historyKeep historyToolCap) (ctx/contextWindowLatestCapBytes historyTokens)))
                  ; (:m :ref LEON-CONTEXT-DEDUPE :do "the third identical reply with nothing written ends the streak: the witness (tried, seen, sig) rides the turn's history entry and the next prompt is the brief plus it; a second streak after one fresh look stops the run naming what was tried instead of looping")
                  breakerEntry (historyEntry gotTurn)
                  breakerTimes (dd/sameReplyStreak (pairSecond (dd/freshEpoch wrapped.history)) breakerEntry)
                  breakerDue (and (not terminal) (and (< repeats (repeatFailureCap)) (>= breakerTimes (dd/breakerCap))))
                  breakerFire (and breakerDue (< (dd/freshLooks wrapped.history) 2))
                  breakerStop (and breakerDue (not breakerFire))
                  witnessLine (dd/witnessForm breakerEntry breakerTimes)
                  _breakerRow (if breakerDue (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :" (if breakerFire "freshLook" "repeatReply") " :sig \"" (dd/witnessSig breakerEntry) "\" :times " (stringFromInt64 breakerTimes) ")\n"))) true)
                  history (if breakerFire
                    (listAppend (optionOr (listSlice historyFrozen 0 (- (listLength historyFrozen) 1)) (list))
                      (map (fn [e] (dd/withWitness e witnessLine)) (optionOr (listSlice historyFrozen (- (listLength historyFrozen) 1) (listLength historyFrozen)) (list))))
                    historyFrozen)
                  reviewInvoked (and terminal (and (= (optionOr (modeOf ra.modeHint) "") "review")
                    (or (liveReviewerAvailable? wrapped.provider) (= (optionOr ra.intent "") "reinforce"))))
                  reviewResult (if reviewInvoked
                    (env.review (ctx/findingsCheckSystem)
                      (str "Task: " ra.task "\n\nLive response:\n" normalized))
                    (ok none))
                  reviewLogged (if reviewInvoked (appendLiveHook! path turn "reviewer" reviewResult) true)
                  integrity (if terminal integrityCheck (pair true "not required"))
                  _ (if (and terminal (not (listEmpty? ra.gates)))
                    (ok? (fileAppend path (str "(:gateIntegrity :ok " (if (pairFirst integrity) "true" "false")
                      " :message \"" (c/escapeAsn (pairSecond integrity)) "\")\n"))) true)
                  reviewOk (if reviewInvoked (liveReviewAccepts? reviewResult) true)
                  hooksOk (and ask.advisorOk reviewOk)
                  status (if (or (not (pairFirst integrity)) (not hooksOk))
                    "failed" (if terminal "ok" "running"))
                  wroteSinceGate (if (not (listEmpty? newGates)) false (or state.wroteSinceGate wrote))
                  notFoundTurn (and (not wrote) (or (notFoundReceipts? opReceipts) (writeAttempt? operations)))
                  notFoundStreak (if notFoundTurn (+ 1 state.notFoundStreak) 0)
                  nextReadStreak (if (and (not wrote) (or (writeAttempt? operations) (or parseDefect malformedNow))) state.readStreak (nextReadStreakOf wrote notFoundTurn notFoundStreak state.readStreak policy.notFoundAt))
                  nextStateBase (rl/withTurnContext executed.state servedCtx (ctx/readPayloadChars (optionOr servedCtx 24000)) wroteSinceGate)
                  nextState0 (rl/withHeadState nextStateBase turn nextReadStreak writesPersisted
                    deliver allGates lastGates
                    status (if greenClose (some "greenDone") none) none state.runStarted)
                  nextState1 (rl/withFindings nextState0 (map (fn [form] (j/jstr form)) mergedFindingForms)
                    executed.state.needsConfirmList)
                  unbackedNow (if terminal (cb/unbackedGateClaims reply ra.gates allGates) (list))
                  nextState (if terminal (rl/withUnbacked nextState1 (map (fn [t] (j/jstr t)) unbackedNow)) nextState1)
                  ; (:m :ref LEON-OK-UNCOMMITTED :do "run ade364bd 2026-11-15 ended ok under :commit true, :commitMissing true and two owned files modified but uncommitted: the model sent (:done) without a :commit line; a run that ends ok on green gates with persisted writes commits the harness line as a green close does")
                  autoCommit (and state.commitRequested (and (= status "ok") (and (not findingsDelivery) (and writesPersisted (and terminalModel (and (pairFirst integrity) (and (not (listEmpty? ra.gates)) gatesGreen)))))))
                  withCommit (match (liveCommitMessage operations)
                    ((some message) (rl/withCommitMessage executed (some message)))
                    ((none) (if (and (or greenClose autoCommit) (none? executed.commitMessage))
                      (rl/withCommitMessage executed (some (greenCommitLine ra.task ra.gates run.session)))
                      executed)))
                  notedRun (rl/noteParseTurn (rl/withState withCommit nextState) turn parseDefect)
                  nextRun0 (if (and terminal (not (pairFirst integrity)))
                    (rl/withState notedRun (rl/withHeadState nextState turn nextState.readStreak writesPersisted deliver allGates lastGates
                      "failed" (some "gateIntegrity") (some (pairSecond integrity)) state.runStarted))
                    notedRun)
                  counts (if (> repeats 0) (mapSet (mapEmpty) repeatKey repeats) (mapEmpty))
                  doneOnly (and done (and (not wrote) (and (not terminal) (listEmpty? (filter (fn [o] (!= (liveOpName o) "done")) operations)))))
                  doneStreak (if doneOnly (+ 1 (doneStreakOf state)) 0)
                  doneStop (and doneOnly (>= doneStreak (ctx/doneNoWriteTurnsFor! rootDir)))
                  doneReason (str "the reply was only done " (stringFromInt64 doneStreak) " turns in a row with nothing written and the run not finished" (if (listEmpty? finishRows) "" (str "; finish blocks: " (c/escapeAsn finishForm))))
                  _ (if doneStop (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :doneNoWrite :reason \"" doneReason "\")\n"))) true)
                  malformedReason (if unnamedNow
                    (str "no step of the reply named an op " (stringFromInt64 malformedStreak) " times in a row")
                    (str "the reply held no parseable step " (stringFromInt64 malformedStreak) " times in a row, only a broken tool-call wrapper"))
                  _ (if malformedStop (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :malformedReply :alias \"" (c/escapeAsn (optionOr (servedAlias response.meta) "")) "\" :reason \"" malformedReason "\")\n"))) true)
                  repeatStop (and (not terminal) (or breakerStop (>= repeats (repeatFailureCap))))
                  repeatReason (if breakerStop
                    (str "the same reply " (stringFromInt64 breakerTimes) " turns in a row with nothing written after a fresh look " (dd/witnessSig breakerEntry))
                    (str "the same reply failed and changed nothing " (stringFromInt64 repeats) " turns in a row"))
                  _ (if repeatStop (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :repeatFailure :reason \"" repeatReason "\")\n"))) true)
                  modelEscalation (modelEscalationReceipt operations)
                  modelReason (optionOr (modelEscalationReason operations) "")
                  modelStop (and (some? modelEscalation) (and (not terminal) (listEmpty? escalateHeld)))
                  _ (if modelStop (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :modelEscalated :reason \"" (c/escapeAsn modelReason) "\")\n"))) true)
                  nativeStaleStop (and (not terminal) (stringContains? (stringJoin (filter (fn [l] (not (stringContains? l ":echoed true"))) (stringSplit opReceipts "\n")) "\n") " :error :ERR_NATIVE_STALE"))
                  nativeStaleReason "the native build is stale: a tool op answered ERR_NATIVE_STALE and no check or test can run until it is rebuilt"
                  _nativeStaleRow (if nativeStaleStop (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :nativeStale :reason \"" (c/escapeAsn nativeStaleReason) "\")\n"))) true)
                  stalledStop (and (not terminal) (and notFoundTurn (>= notFoundStreak policy.refusedAt)))
                  stalledCause (if (writeAttempt? operations) "refusedWrites" "notFound")
                  stalledReason (str (stringFromInt64 notFoundStreak) " turns in a row persisted nothing (" stalledCause ")")
                  checkpoint (rdp/checkpointForm (resultOr (fileReadString path) ""))
                  _ (if stalledStop (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :readStreak :cause :" stalledCause " :reason \"" stalledReason "\")\n(:turn " (stringFromInt64 turn) " :checkpoint " checkpoint ")\n"))) true)
                  readOnlyN (readOnlyTail history)
                  readStopN (rdp/readCount readOnlyN (rl/redGateOf ra.gates lastGates) nextReadStreak)
                  readOnlyStop (and (not terminal) (and (not stalledStop) (and (not wrote) (>= readStopN policy.stopAt))))
                  readOnlyReason (if (> readStopN readOnlyN) (str (stringFromInt64 readStopN) " turns without a write while a gate is red") (str (stringFromInt64 readStopN) " turns in a row read and nothing else, no write and no gate run"))
                  _ (if readOnlyStop (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :readStreak :cause :readOnly :reason \"" readOnlyReason "\")\n(:turn " (stringFromInt64 turn) " :checkpoint " checkpoint ")\n"))) true)
                  wallHalt (and wallStop (not terminal))
                  wallReason (str (stringFromInt64 (optionOr gateLeft 0)) " s of the wall budget left, under the " (stringFromInt64 gateMin) " s a gate run needs")
                  _ (if wallHalt (ok? (fileAppend path (str "(:turn " (stringFromInt64 turn) " :signal :wallBudget :reason \"" wallReason "\")\n"))) true)
                  nextRun (cond
                    (nativeStaleStop
                      (rl/withState nextRun0 (withCounts (rl/withHeadState nextRun0.state turn nextRun0.state.readStreak writesPersisted deliver allGates lastGates
                        "failed" (some "nativeStale") (some (str "(:escalate :reason \"" nativeStaleReason "\")")) state.runStarted) counts)))
                    (modelStop
                      (rl/withState nextRun0 (withCounts (rl/withHeadState nextRun0.state turn nextRun0.state.readStreak writesPersisted deliver allGates lastGates
                        "escalated" (some "modelEscalated") modelEscalation state.runStarted) counts)))
                    (stalledStop
                      (rl/withState nextRun0 (withCounts (rl/withHeadState nextRun0.state turn nextRun0.state.readStreak writesPersisted deliver allGates lastGates
                        "escalated" (some "readStreak") (some (str "(:escalate :reason \"" stalledReason "\" :checkpoint " checkpoint ")")) state.runStarted) counts)))
                    (readOnlyStop
                      (rl/withState nextRun0 (withCounts (rl/withHeadState nextRun0.state turn nextRun0.state.readStreak writesPersisted deliver allGates lastGates
                        "escalated" (some "readStreak") (some (str "(:escalate :reason \"" readOnlyReason "\" :checkpoint " checkpoint ")")) state.runStarted) counts)))
                    (wallHalt
                      (rl/withState nextRun0 (withCounts (rl/withHeadState nextRun0.state turn nextRun0.state.readStreak writesPersisted deliver allGates lastGates
                        "escalated" (some "wallBudget") (some (str "(:escalate :reason \"" wallReason "\")")) state.runStarted) counts)))
                    (malformedStop
                      (rl/withState nextRun0 (withMalformedStreak (withCounts (rl/withHeadState nextRun0.state turn nextRun0.state.readStreak writesPersisted deliver allGates lastGates
                        "escalated" (some "malformedReply") (some (str "(:escalate :reason \"" malformedReason "\")")) state.runStarted) counts) malformedStreak)))
                    (doneStop
                      (rl/withState nextRun0 (withDoneStreak (withCounts (rl/withHeadState nextRun0.state turn nextRun0.state.readStreak writesPersisted deliver allGates lastGates
                        "escalated" (some "doneNoWrite") (some (str "(:escalate :reason \"" doneReason "\")")) state.runStarted) counts) doneStreak)))
                    (repeatStop
                      (rl/withState nextRun0 (withCounts (rl/withHeadState nextRun0.state turn nextRun0.state.readStreak writesPersisted deliver allGates lastGates
                        "escalated" (some "repeatFailure") (some (str "(:escalate :reason \"" repeatReason "\")")) state.runStarted) counts)))
                    (else (rl/withState nextRun0 (with (withMalformedStreak (withDoneStreak (withCounts nextRun0.state counts) doneStreak) malformedStreak) :notFoundStreak notFoundStreak))))]
              (pair (rl/ProviderRun :run nextRun :provider response.provider :history history)
                    (if (or terminal (or repeatStop (or wallHalt (or doneStop (or malformedStop (or modelStop (or stalledStop (or nativeStaleStop readOnlyStop)))))))) (stop) (nextTurn)))))))))

fn ! liveJournal ra: RunArgs rootDir: String -> (Result (Pair String String) String)
  (match (dirCreate (pyJoin rootDir ".asl/run/agentLoop"))
    ((err e) (err e))
    ((ok _)
      (let [chosen (match ra.resume
                     ((some st) (ok (pair st.session st.journal)))
                     ((none) (match (newSessionId) ((err e) (err e)) ((ok sid) (ok (pair sid (journalPathOf rootDir sid)))))))]
        (match chosen
          ((err e) (err e))
          ((ok sp) (match (fileAppend (pairSecond sp) "") ((err e) (err e)) ((ok _) (ok sp))))))))

fn receiptPhases result: ls/RunResult -> (List String)
  (let [findingsReceipt (if (listEmpty? result.findings)
                          none
                          (ctx/receiptPhase (j/jobj (list (pair "type" (j/jstr "findings"))))))]
    (match findingsReceipt
      ((some phase) (if (listContains? result.phases phase) result.phases (listAppend result.phases (list phase))))
      ((none) result.phases)))

fn loopResultOf ra: RunArgs rootDir: String result: ls/RunResult usage: (Option Usage) lastStep: (Option String) -> LoopResult
  (let [counts result.batching
        countAt (fn [key] (optionOr (intValue (optionOr (j/jsonGet counts key) (j/jint 0))) 0))
        batching (some (Batching :turns (countAt "turns") :ops (countAt "ops") :single (countAt "single")))]
  (LoopResult :status result.status :modeHint (modeOf ra.modeHint)
    :deliver (if (= (optionOr result.deliver "") "findings") none result.deliver)
    :phases (receiptPhases result) :session (some result.session)
    :journal result.journal :unbacked result.unbacked
    :unbackedClaims (map pv/pyStr result.unbackedClaims) :contextTokens result.contextTokens
    :turns (some result.turns) :gates (map ls/gateJson result.gates)
    :escalate (match result.escalate ((some e) (some (pv/pyStr e))) ((none) none))
    :patch result.patch :restored result.restored :written result.written
    :needsConfirm (liveConfirmItems result.needsConfirm) :ownsRejected (liveOwnsItems result.ownsRejected) :error result.error :gatePreflight (list)
    :parseDefect result.parseDefect :parseDefectTurn result.parseDefectTurn
    :findings (some (map pv/pyStr result.findings)) :queueWaitSec result.queueWaitSec
    :execSec result.execSec :usage (match (liveUsage result.usage) ((some u) (some u)) ((none) usage))
    :batching batching :plan (livePlan result.planSummary) :vacuousGates result.vacuousGates
    :specCheck result.specCheck :stop (some (stopCause result.status result.signal result.error result.vacuousGates)) :lastStep lastStep
    :servedAlias none :servedModel none))

; (:m :ref LEON-SPECCHECK-REVIEWER-DOWN :do "exit 0 for an ok run, and for a gated run that only lacks a reviewer: its status stays needsReview in the receipt")
fn liveExitCode r: LoopResult -> Int64
  (let [reviewerOnly (and (= r.status "needsReview")
                      (and (not (listEmpty? r.gates))
                        (match r.specCheck ((some v) (= v.verdict "unavailable")) ((none) false))))]
    (if (and (or (= r.status "ok") reviewerOnly) (= r.unbacked 0)) 0 1))

; (:m :ref SE3-POOL-DRIVER :do "executeLive in two halves: liveSetup! builds everything a run needs (journal, provider, system prompt, loop env) or the rejection, liveRun runs it blocking and liveResult turns a run result into the receipt; a pool driver prepares many sessions with liveSetup! and ends each with liveResult")
schema LiveSession
  (:f ra RunArgs)
  (:f repoRoot String)
  (:f rootDir String)
  (:f path String)
  (:f system String)
  (:f env ls/LoopEnv)
  (:f turnProvider pv/Provider)
  (:f providerCall (fn [pv/Provider String String] -> pv/Turn))

enum LivePrep
  (prepared LiveSession)
  (prepRejected MainResult)

; (:m :ref LEON-TOOLROOT :do "F5: tool ops ran <worktree>/bin/asl, whose suspect() refuses ERR_NATIVE_STALE once a unit edits CLI sources, so such a unit could neither check nor test; a run given :toolRoot (a built tree, the base build) takes it as its repo root, so check, test and forms run <toolRoot>/bin/asl with the worktree as cwd and target; absent or empty :toolRoot keeps the old behaviour")
fn toolRootOr ra: RunArgs repoRoot: String -> String
  (if (stringEmpty? ra.toolRoot) repoRoot ra.toolRoot)

; (:m :ref LEON-TOOLROOT :do "a :toolRoot naming a missing directory or one without an executable bin/asl file is refused ERR_TOOLROOT before any step runs, instead of every tool op failing on a path that does not exist")
fn ! toolRootUsable? ra: RunArgs -> Bool
  (or (stringEmpty? ra.toolRoot)
    (match (fileStat (str ra.toolRoot "/bin/asl"))
      ((err _) false)
      ((ok st) (and st.isFile (= (- (/ st.mode 64) (* 2 (/ st.mode 128))) 1)))))

fn ! liveSetup! ra0: RunArgs repoRoot0: String rootDir: String env: pv/ProviderEnv -> LivePrep
  (let [repoRoot (toolRootOr ra0 repoRoot0)
        ra (with ra0 :route (codeRouteSetup! ra0.intent (ac/configText! rootDir) repoRoot env))]
  (match (liveJournal ra rootDir)
    ((err e) (prepRejected (rejectWith (str ":error ERR_JOURNAL :message \"" (c/escapeAsn e) "\"") 1)))
    ((ok sp)
      ; (:m :ref LEON-ATTRIB-20261028 :do "the provider is made with the journal's session id, so the X-ASL-Session of every gateway call is the id the journal and the receipt carry and the ledger row joins the session")
      (match (pv/makeProvider! ra.backend "auto" rootDir ra.model ra.timeout (pairFirst sp) ra.queueTimeout ra.timeoutSet env (optionOr ra.intent "auto"))
        ((err e) (prepRejected (rejectWith (str ":error ERR_BACKEND :message \"" (c/escapeAsn (pv/errorMessage e)) "\"") 1)))
        ((ok provider0)
          (let [provider provider0
                turnProvider (pv/withTools provider0 (sessionTools ra.nativeTools))
                session (pairFirst sp)
                path (pairSecond sp)
                model (if (stringEmpty? ra.model) (defaultModel ra.backend) ra.model)
                tokens (ctx/contextTokensFor! (some model) (match ra.contextTokens ((some t) (j/jint t)) ((none) (j/jnull)))
                  (listContains? (supportedBackends) ra.backend))
                prompt (jr/buildSystemPromptFor repoRoot ra.task ra.owns rootDir ra.base
                         ra.gates (some tokens) ra.plan (prefixDrop ra.prefix))]
            (match prompt
              ((err e) (prepRejected (rejectWith (str ":error ERR_HARNESS :message \"" (c/escapeAsn e) "\"") 1)))
              ((ok system0)
                (let [system system0
                      _promptRow (jr/journalWrite path (jr/promptRow system0))
                      call (fn [sys user] (pv/nextTurn! turnProvider sys user))
                      providerCall (fn [p sys user] (pv/nextTurn! p sys user))
                      hooks (liveHooks! provider)
                      cfgText (ac/configText! rootDir)
                      startedAt (ao/nowMono)
                      graderIntent (optionOr (ac/agentLoopValue cfgText ":graderIntent") "grade")
                      graderProfile (optionOr (ac/agentLoopValue cfgText ":graderProfile") "")
                      specOn (!= (optionOr (ac/agentLoopValue cfgText ":specCheck") "true") "false")
                      liveEnv (ls/LoopEnv :provider call :task ra.task :modeHint (modeOf ra.modeHint)
                        :owns ra.owns :gates ra.gates :rootDir rootDir :budget ra.budget :inputTokenBudget ra.inputTokenBudget
                        :journalPath path :maxRetries 3 :sessionId (some session) :base (some ra.base)
                        :contextTokens (some tokens) :explicitContext (some? ra.contextTokens) :model (some model) :gateTimeout (some ra.gateTimeout)
                        :wallBudget (reservedWall ra.wallBudget (wallSetting cfgText ":wallReserveSec" (defaultWallReserveSec))) :resume none :intent ra.intent :plan ra.plan :specCheck specOn :commit ra.commit :inheritedBase ra.inheritedBase :toolRoot repoRoot
                        :next call :advise (pairFirst hooks) :review (pairSecond hooks)
                        :grade (fn [role sys msg] (liveGrader (wallCappedProvider provider (graderWall ra.wallBudget (- (ao/nowMono) startedAt))) graderIntent graderProfile path sys msg))
                        :newId (fn [] session) :now (fn [] (ao/nowMono))
                        :sleep (fn [seconds] (do (if (> seconds 0) (sleepMs (* seconds 1000)) ()) true)))]
                  (prepared (LiveSession :ra ra :repoRoot repoRoot :rootDir rootDir :path path :system system :env liveEnv :turnProvider turnProvider :providerCall providerCall)))))))))))

; (:m :ref SIGNAL-LEON-DONE :do "the bus row of a finished run: :unit is the run's :unit, else its session; :gates is passed/total of the final gates; :asserts sums the executed asserts their output reports")
fn busGatesText gates: (List j/Json) -> String
  (str (stringFromInt64 (listLength (filter (fn [g] (= (ctx/gateOutcome g) ":exit 0")) gates))) "/" (stringFromInt64 (listLength gates)))

fn busAsserts gates: (List j/Json) -> Int64
  (fold (fn [acc g] (+ acc (optionOr (cb/executedAsserts (match (j/jsonGet g "stdout") ((some v) (pv/pyStr v)) ((none) ""))) 0))) 0 gates)

fn ! busHead! rootDir: String -> String
  (match (go/runBounded! (list "git" "rev-parse" "HEAD") (some rootDir) (some 10) none none)
    ((ok b) (if (= (optionOr b.code 1) 0) (stringTrim b.out) ""))
    ((err _) ""))

; (:m :ref SIGNAL-LEON-DONE :do "every live run ends here, so this is the one place a terminal bus row is emitted, for a run that names its :unit (a run without one has no waiter, and test runs would fill the shared inbox); the inbox lives under :agentLoop :busHome of the run root's config, else HOME; a failed append is logged to stderr and the receipt is unchanged")
fn ! emitBus! ra: RunArgs rootDir: String receipt: LoopResult exit: Int64 -> Bool
  (if (stringEmpty? ra.unit) true (emitBusRow! ra.unit rootDir receipt exit))

fn ! emitBusRow! unit: String rootDir: String receipt: LoopResult exit: Int64 -> Bool
  (sendBusEvent! unit rootDir (bus/BusEvent :unit unit :stop (optionOr receipt.stop receipt.status) :head (busHead! rootDir) :gates (busGatesText receipt.gates)
    :exit exit :asserts (busAsserts receipt.gates) :receiptPath (match receipt.journal ((some p) (pyJoin rootDir p)) ((none) "")) :at (/ (nowNs) 1000000)))

; (:m :ref SIGNAL-LEON-DONE :do "grade low: a run with :unit rejected before its loop starts (journal, backend or prompt setup) still emits one row, stop setupRejected, so a waiter on that unit is not left to its deadline")
fn ! emitSetupBus! ra: RunArgs rootDir: String r: MainResult -> Bool
  (if (stringEmpty? ra.unit) true
    (sendBusEvent! ra.unit rootDir (bus/BusEvent :unit ra.unit :stop "setupRejected" :head (busHead! rootDir) :gates "0/0"
      :exit r.exitCode :asserts 0 :receiptPath "" :at (/ (nowNs) 1000000))))

fn ! sendBusEvent! unit: String rootDir: String ev: bus/BusEvent -> Bool
  (let [home (optionOr (ac/agentLoopValue (ac/configText! rootDir) ":busHome") (optionOr (envGet "HOME") ""))]
    (match (bus/emitTerminal! (bus/busPath home) ev)
      ((ok _) true)
      ((err e) (do (eprintln (str "(:busEmit :status :failed :unit \"" (c/escapeAsn unit) "\" :message \"" (c/escapeAsn e) "\")")) false))))

fn ! liveResult ls: LiveSession result: ls/RunResult -> MainResult
  (let [base (loopResultOf ls.ra ls.rootDir result (liveJournalUsage! ls.rootDir result.journal) (liveLastStep! ls.rootDir result.journal))
        served (liveServed! ls.rootDir result.journal)
        reads (liveReads! ls.rootDir result.journal)
        repaired (match result.journal ((some p) (repairedIn (resultOr (fileReadString (pyJoin ls.rootDir p)) ""))) ((none) ""))
        receipt (with base :servedAlias (pairFirst served) :servedModel (pairSecond served) :reads (pairFirst reads) :streak (pairSecond reads) :repaired repaired)
        exit (liveExitCode receipt)
        _bus (emitBus! ls.ra ls.rootDir receipt exit)]
    (MainResult :stdout (formatReceipt receipt) :exitCode exit))

fn ! liveRun ls: LiveSession -> MainResult
  (liveResult ls (rl/runLoopWithProviderWatched! ls.env ls.turnProvider ls.ra.parentPid
    (fn [le wrapped] (liveBody! ls.ra ls.repoRoot ls.rootDir ls.path ls.system le ls.providerCall wrapped))))

fn ! executeLive ra0: RunArgs repoRoot: String rootDir: String env: pv/ProviderEnv -> MainResult
  (match (liveSetup! ra0 repoRoot rootDir env)
    ((prepRejected r) (do (emitSetupBus! ra0 rootDir r) r))
    ((prepared ls) (liveRun ls)))

fn ! executeDryRun ra: RunArgs repoRoot: String rootDir: String env: pv/ProviderEnv -> MainResult
  (match (pv/buildDryRunPreview! ra.backend "auto" rootDir ra.model ra.timeout ra.queueTimeout env)
    ((err e) (rejectWith (str ":error ERR_BACKEND :message \"" (c/escapeAsn (pv/errorMessage e)) "\"") 1))
    ((ok info)
      (let [backend ra.backend
            model (if (stringEmpty? ra.model) (defaultModel backend) ra.model)
            tokens (ctx/contextTokensFor! (some model) (match ra.contextTokens ((some t) (j/jint t)) ((none) (j/jnull)))
                                         (listContains? (supportedBackends) backend))]
        (match (jr/buildSystemPromptFor (toolRootOr ra repoRoot) ra.task ra.owns rootDir ra.base ra.gates (some tokens) ra.plan (list))
          ((err e) (rejectWith (str ":error ERR_HARNESS :message \"" (c/escapeAsn e) "\"") 1))
          ((ok prompt)
            (let [receipt (formatDryRun info prompt ra.owns)
                  bad (go/gatePreflight! ra.gates rootDir none)]
              (if (listEmpty? bad)
                (MainResult :stdout receipt :exitCode 0)
                (MainResult :stdout (str (c/sliceOf receipt 0 (- (stringLength receipt) 1)) " :error ERR_GATE_UNPARSABLE :gatePreflight ("
                                         (go/formatGatePreflight bad) "))")
                            :exitCode 1))))))))

fn ! execute ra: RunArgs dry: Bool repoRoot: String rootDir: String -> MainResult
  (if (toolRootUsable? ra)
    (let [env (pv/providerEnv! rootDir)]
      (if dry (executeDryRun ra repoRoot rootDir env) (executeLive ra repoRoot rootDir env)))
    (rejectWith (str ":error ERR_TOOLROOT :message \"toolRoot has no executable bin/asl: " (c/escapeAsn ra.toolRoot) "\"") 1))

; (:m :ref CTX-RESUME-PIN :do "a session header's :contextTokens is the budget its turns were sized by, so it is inherited only while that run has turns and no result; a header at turn 0 (never started) or a finished one belongs to a new run, whose budget is resolved again, so a stale pin (120000) cannot outlive a deploy that raised the model budget (160000)")
fn resumeKeepsPin st: ResumeState -> Bool
  (and (> st.turn 0) (none? st.result))

fn resumed ra: RunArgs st: ResumeState -> RunArgs
  (RunArgs :unit ra.unit :unitTask ra.unitTask :toolRoot ra.toolRoot :task st.task :modeHint st.modeHint :owns st.owns :gates st.gates :backend ra.backend
           :model ra.model :timeout ra.timeout :timeoutSet ra.timeoutSet :queueTimeout ra.queueTimeout
           :budget ra.budget :inputTokenBudget ra.inputTokenBudget :gateTimeout ra.gateTimeout :gateParallelism ra.gateParallelism :wallBudget ra.wallBudget
           :intent (match ra.intent ((some i) (some i)) ((none) st.intent))
           :base st.base
           :inheritedBase ra.inheritedBase
           :remote ra.remote
           :contextTokens (match ra.contextTokens
                            ((some t) (if (= t 0) none (some t)))
                            ((none) (if (resumeKeepsPin st) st.contextTokens none)))
           :plan ra.plan :commit ra.commit :net ra.net :attractor ra.attractor :nativeTools ra.nativeTools :prefix ra.prefix :resume (some st) :pool ra.pool :parentPid ra.parentPid :route ra.route)

; (:m :ref LIVELOOP-COMMIT-RED :do "a run commits only when its form says :commit true (COMMIT-REQUEST-EXPLICIT dropped the task-prose scan and left the live path at :commit false); the flag reaches LoopEnv.commit and survives a resume")
; (:m :ref SE3-POOL-DRIVER :do "the run arguments of an invocation's parameters, as dispatch builds them, so a pool driver starts a run from the same parameters")
fn ! runArgsOf ps: (List (Pair String j/Json)) timeout: Int64 queueTimeout: Int64 plan: Bool -> RunArgs
  (RunArgs :task (textValue (paramOr ps "task" (j/jstr ""))) :modeHint (optText (paramGet ps "modeHint"))
                    :owns (listValue (paramOr ps "owns" (j/jarr (list)))) :gates (listValue (paramOr ps "gates" (j/jarr (list))))
                    :backend (textValue (paramOr ps "backend" (j/jstr "agy"))) :model (optionOr (optText (paramGet ps "model")) "")
                    :timeout timeout :timeoutSet (paramHas ps "timeout") :queueTimeout queueTimeout
                    :budget (optionOr (intValue (paramOr ps "budget" (j/jint 3000))) 3000)
                    :inputTokenBudget (optionOr (intValue (paramOr ps "inputTokenBudget" (j/jint 0))) 0)
                    :gateTimeout (optionOr (intValue (paramOr ps "gateTimeout" (j/jint (gl/gateLimitSec)))) (gl/gateLimitSec))
                    :gateParallelism (max 1 (min 16 (optionOr (intValue (paramOr ps "gateParallelism" (j/jint 3))) 3)))
                    :wallBudget (some (optionOr (intValue (paramOr ps "wallBudget" (j/jint (min 86400 (+ timeout queueTimeout)))))
                                                  (min 86400 (+ timeout queueTimeout))))
                    :intent (optText (paramGet ps "intent"))
                    :base (textValue (paramOr ps "base" (j/jstr ""))) :toolRoot (textValue (paramOr ps "toolRoot" (j/jstr ""))) :remote (textValue (paramOr ps "remote" (j/jstr ""))) :unit (textValue (paramOr ps "unit" (j/jstr ""))) :unitTask (textValue (paramOr ps "unitTask" (j/jstr ""))) :contextTokens (intValue (paramOr ps "contextTokens" (j/jnull)))
                    :plan plan :commit (match (paramOr ps "commit" (j/jbool false)) ((j/jbool b) b) (_ false)) :net (match (paramOr ps "net" (j/jbool false)) ((j/jbool b) b) (_ false)) :inheritedBase (textValue (paramOr ps "inheritedBase" (j/jstr "")))
                    :attractor (textValue (paramOr ps "attractor" (j/jstr ""))) :nativeTools (textValue (paramOr ps "nativeTools" (j/jstr ""))) :prefix (textValue (paramOr ps "prefix" (j/jstr ""))) :resume none :parentPid (intValue (paramOr ps "parentPid" (j/jnull))) :route none
                    :pool (po/poolSelf (textValue (paramOr ps "poolChan" (j/jstr ""))) (optionOr (intValue (paramOr ps "poolIdx" (j/jint -1))) -1)))

fn ! dispatch ps: (List (Pair String j/Json)) repoRoot: String rootDir: String timeout: Int64 queueTimeout: Int64 plan: Bool -> MainResult
  (let [resumeV (paramOr ps "resume" (j/jnull))
        ra (runArgsOf ps timeout queueTimeout plan)
        dry (match (paramOr ps "dryRun" (j/jbool false)) ((j/jbool b) b) (_ false))]
    (cond
      ((and (truthy resumeV) (not (paramHas ps "answer"))) (resumeReport (textValue resumeV) rootDir))
      ((truthy resumeV)
        (match (journalResume (textValue resumeV) rootDir)
          ((err receipt) (MainResult :stdout receipt :exitCode 2))
          ((ok st) (execute (resumed ra st) dry repoRoot rootDir))))
      (else (execute ra dry repoRoot rootDir))))

; (:m :ref SE3F-POOL-PARITY :do "the CLI check chain returns what it decided instead of running it: valid carries the checked parameters, roots and wall, invalid carries the rejection receipt; mainWithRoots dispatches a valid one, and a pool driver starts a run from the same valid one, so both reject the same invocations with the same receipt")
schema Checked
  (:f ps (List (Pair String j/Json)))
  (:f repoRoot String)
  (:f rootDir String)
  (:f timeout Int64)
  (:f queueTimeout Int64)
  (:f plan Bool)

enum Valid
  (valid Checked)
  (invalid MainResult)

fn rejectValid fields: String exit: Int64 -> Valid
  (invalid (rejectWith fields exit))

fn unknownValid! uop: String -> Valid
  (invalid (unknownArg! uop))

fn contextValid kind: String path: String -> Valid
  (invalid (contextFileRejection kind path))

fn ! checkWall ps: (List (Pair String j/Json)) repoRoot: String rootDir: String -> Valid
  (let [given (optionOr (intValue (paramOr ps "timeout" (j/jint 600))) 600)
        queueTimeout (optionOr (intValue (paramOr ps "queueTimeout" (j/jint 1200))) 1200)
        wall (intValue (paramOr ps "wallBudget" (j/jnull)))
        timeout (match wall ((some w) (if (paramHas ps "timeout") given (max given (- w queueTimeout)))) ((none) given))
        limit (min 86400 (+ timeout queueTimeout))
        planEnv (optionOr (envGet "ASL_LEON_PLAN") "")
        planNull (match (paramGet ps "plan") ((some v) (match v ((j/jnull) true) (_ false))) ((none) false))
        plan (match (paramGet ps "plan") ((some v) (match v ((j/jbool b) b) (_ false))) ((none) (= planEnv "1")))]
    (cond
      ((or planNull (not (listContains? (list "" "0" "1") planEnv)))
        (rejectValid (str ":error ERR_INVALID_ARG :key \"" (if planNull "plan" "ASL_LEON_PLAN") "\" :value \"" (c/escapeAsn (if planNull "" planEnv)) "\""
                         " :message \"plan is true or false; ASL_LEON_PLAN is 1 or 0 and sets it when :plan is absent\"")
                    2))
      ((not (at/validAttractor? (textValue (paramOr ps "attractor" (j/jstr "")))))
        (rejectValid ":error ERR_INVALID_ARG :key \"attractor\" :message \"attractor is asn or off; absent means off\"" 2))
      ((not (nt/validTools? (textValue (paramOr ps "nativeTools" (j/jstr "")))))
        (rejectValid ":error ERR_INVALID_ARG :key \"nativeTools\" :message \"nativeTools is step, ops or off; absent means step\"" 2))
      ((not (validPrefix? (textValue (paramOr ps "prefix" (j/jstr "")))))
        (rejectValid (str ":error ERR_INVALID_ARG :key \"prefix\" :message \"prefix is a comma list of " (c/joinSep (prefixTokens) " ") "\"") 2))
      ((not (inRange (intValue (paramOr ps "wallBudget" (j/jint limit))) 1 limit))
        (rejectValid (str ":error ERR_INVALID_ARG :key \"wallBudget\" :limit " (stringFromInt64 limit)
                         " :message \"wallBudget must be an integer of seconds from 1 to timeout + queueTimeout, at most 86400 (bin/asl kills the dispatch 30 s after that); raise :timeout, or leave it out and :wallBudget sets it\"")
                    2))
      (else (valid (Checked :ps ps :repoRoot repoRoot :rootDir rootDir :timeout timeout :queueTimeout queueTimeout :plan plan)))))

fn ! checkBounds ps: (List (Pair String j/Json)) repoRoot: String rootDir: String -> Valid
  (cond
    ((and (paramHas ps "contextTokens") (not (inRange (intValue (paramOr ps "contextTokens" (j/jnull))) 4000 2000000)))
      (rejectValid ":error ERR_INVALID_ARG :key \"contextTokens\" :message \"contextTokens must be an integer from 4000 to 2000000\"" 2))
    ((not (inRange (intValue (paramOr ps "gateTimeout" (j/jint (gl/gateLimitSec)))) 1 86400))
      (rejectValid ":error ERR_INVALID_ARG :key \"gateTimeout\" :message \"gateTimeout must be an integer of seconds from 1 to 86400\"" 2))
    (else (checkWall ps repoRoot rootDir)))

fn ! checkRoot ps: (List (Pair String j/Json)) repoRoot: String rootDir: String -> Valid
  (let [rootV (paramOr ps "root" (j/jnull))]
    (if (not (truthy rootV))
      (checkBounds ps repoRoot rootDir)
      (let [raw (textValue rootV)
            target (go/pyRealpath! (pyJoin rootDir (expandUser raw)))]
        (if (isDir target)
          (checkBounds ps repoRoot target)
          (rejectValid (str ":error ERR_INVALID_ARG :key \"root\" :value \"" (c/escapeAsn raw) "\" :message \"root is not a directory: " (c/escapeAsn target) "\"") 2)))))

fn ! checkInvocation inv: Invocation repoRoot: String rootDir: String -> Valid
  (let [ps inv.params]
    (cond
      ((some? inv.syntaxError) (rejectValid (str ":error ERR_SYNTAX :message \"" (c/escapeAsn (optionOr inv.syntaxError "")) "\"") 2))
      ((paramHas ps "role") (rejectValid ":error ERR_ROLE_DEPRECATED :message \"use :intent or state the task\"" 2))
      ((not (listEmpty? inv.unknownOps)) (unknownValid! (c/firstOf inv.unknownOps)))
      ((some? inv.contextFileError)
        (let [e (optionOr inv.contextFileError (pair "" ""))] (contextValid (pairFirst e) (pairSecond e))))
      ((and (not (truthy (paramOr ps "task" (j/jstr "")))) (not (truthy (paramOr ps "resume" (j/jnull)))))
        (rejectValid ":error ERR_MISSING_ARG :message \"missing :task\"" 2))
      (else (checkRoot ps repoRoot rootDir))))

fn ! mainWithRoots argv: (List String) repoRoot: String rootDir: String -> MainResult
  (if (listEmpty? argv)
    (rejectWith ":error ERR_MISSING_ARG :message \"no form provided\"" 2)
    (match (checkInvocation (parseInvocation (c/firstOf argv) rootDir) repoRoot rootDir)
      ((invalid r) r)
      ((valid c) (dispatch c.ps c.repoRoot c.rootDir c.timeout c.queueTimeout c.plan))))

fn ! mainCli argv: (List String) -> Int64
  (let [repoRoot (resultOr (realPath ".") ".")
        rootDir (match (envGet "ASL_ROOT_DIR") ((some r) (if (stringEmpty? r) repoRoot r)) ((none) repoRoot))
        res (mainWithRoots argv repoRoot rootDir)]
    (do
      (println res.stdout)
      res.exitCode))

fn ! main argv: (List String) -> Int64
  (mainCli argv)
