(module aslGateway/upstream
  :x [UpstreamSettings
      UpstreamEndpoint
      TokenBucket
      BucketStep
      bucketAcquired
      bucketRefused
      bucketWait
      BucketRegistry
      RoleTokenPolicy
      UpstreamRequest
      UpstreamResponse
      UpstreamFailure
      toolAbsent
      transportFailure
      httpFailure
      protocolFailure
      joinAll
      replaceAll
      byteChar
      utf8Decode
      slice
      asciiChar
      utf8Next
      codepoints
      inRanges?
      isPySpace?
      pyDigitValue
      unicodeDigitRanges
      unicodeSpaceRanges
      pyStrip
      pyLower
      pyFloat
      objGet
      objSet
      typeName
      envMapFromList
      envGetOr
      upstreamSettings
      upstreamSettingsFrom
      defaultBases
      UpstreamProvider
      upstreamProviders
      upstreamFallback
      upstreamProviderNamed
      upstreamProviderEndpoint
      getUpstreamForModel
      getUpstreamForModelIn
      upstreamTimeoutSec
      upstreamTimeoutSecIn
      upstreamFirstByteSec
      upstreamFirstByteSecIn
      makeTokenBucket
      takeToken
      tokenBucketBegin
      tokenBucketFinish
      tokenBucketAcquire!
      emptyBucketRegistry
      bucketKey
      geminiBucket
      bucketRegistryPut
      bucketRegistrySize
      geminiAcquire!
      minTokenFloor
      replyCeiling
      roleTokenPolicyTable
      emptyContentRetries
      aslMinimalHarness
      roleTokenPolicy
      emptyContentAction
      isEmptyContent?
      looksProviderWideQuota?
      looksTransientText?
      retryableHttpStatus?
      balanceRegenError?
      balanceRegenDelayMs
      dailyCapKind
      dailyCapParkSec
      parseCurlExitCode
      retryableTransportCode?
      retryableRaised?
      retryDelayMs
      isReasoningModel?
      prepareRequestPayload
      applyHarnessPolicy
      headerGet
      headerPut
      harnessMode
      upstreamRequest
      anthropicApiVersion
      anthropicUpstreamRequest
      withSessionHeader
      childEnv
      curlArgv
      curlConfig
      curlConfigFollowing
      curlConfigLine
      parseCurlOutput
      httpErrorText
      UpstreamCall
      firstByteDeadlineText
      firstByteDeadlineAt
      firstByteExpired?
      firstByteWaitMs
      upstreamCallWithFirstByte
      upstreamCallFirstByteWaitMs
      upstreamCallFirstByteExpired?
      CallDeadlines
      noCallDeadlines
      idleDeadlineText
      reasoningRunawayText
      upstreamCallOutBytes
      upstreamCallReasonCheckDue?
      upstreamCallAfterLook
      stallDeadlineText
      stallDeadlinePrefix
      idleExpired?
      idleWaitMs
      upstreamCallWithDeadlines
      upstreamCallProgress
      upstreamCallIdleExpired?
      upstreamCallDeadlineWaitMs
      upstreamCallStart!
      upstreamCallStartFollowing!
      upstreamCallWatch
      upstreamCallOpen?
      upstreamCallPump!
      upstreamCallFinish!
      upstreamCallAbort!
      PipeState
      pumpReady!
      pumpReadyFds!
      firstByteCapSec
      upstreamCallLoop!
      callUpstream!
      wallSeconds!
      ceilMs]
  :i [(asl-json/json :a j) (localTime :a lt)])

(schema UpstreamSettings
  (:f geminiUrl String)
  (:f geminiKey String)
  (:f groqUrl String)
  (:f ollamaUrl String)
  (:f groqKey String)
  (:f url String)
  (:f key String)
  (:f ollamaTimeoutSec Float64))

(schema UpstreamEndpoint
  (:f provider String)
  (:f url String)
  (:f key String)
  (:f sessionHeader String))

(schema UpstreamProvider
  (:f id String)
  (:f prefixes (List String))
  (:f names (List String))
  (:f url (fn [UpstreamSettings (Map String String)] -> String))
  (:f key (fn [UpstreamSettings (Map String String)] -> String))
  (:f timeoutSec (fn [UpstreamSettings] -> Float64))
  (:f firstByteSec (fn [UpstreamSettings] -> Float64)))

(schema TokenBucket
  (:f rate Float64)
  (:f capacity Float64)
  (:f tokens Float64)
  (:f lastUpdate Float64))

(enum BucketStep
  (:c bucketAcquired [])
  (:c bucketRefused [])
  (:c bucketWait [(seconds Float64)]))

(schema BucketRegistry
  (:f buckets (List (Pair String TokenBucket))))

(schema RoleTokenPolicy
  (:f mode String)
  (:f floorIfReasoning Int64)
  (:f hardCap Int64))

(schema UpstreamRequest
  (:f url String)
  (:f fragment String)
  (:f method String)
  (:f headers (List (Pair String String)))
  (:f data String))

(schema UpstreamResponse
  (:f status Int64)
  (:f reason String)
  (:f body String)
  (:f headers (List (Pair String String))))

(enum UpstreamFailure
  (:c toolAbsent [(tool String) (detail String)])
  (:c transportFailure [(exitCode Int64) (stderr String)])
  (:c httpFailure [(status Int64) (reason String) (body String) (headers (List (Pair String String)))])
  (:c protocolFailure [(detail String)]))

(schema PipeState
  (:f pending String)
  (:f inOpen Bool)
  (:f outOpen Bool)
  (:f errOpen Bool)
  (:f out (List String))
  (:f errText (List String)))

(schema UpstreamCall
  (:f process SpawnedProc)
  (:f pipe PipeState)
  (:f firstByteMs Int64)
  ; (:m :ref TLE-2-PROVIDER-WAIT :do "idleMs is the longest gap allowed between stdout bytes once the first arrived, 0 for none; lastByteMs is when stdout last gave bytes")
  (:f idleMs Int64 :default 0)
  (:f lastByteMs Int64 :default 0)
  ; (:m :ref GW-EMPTY-FAST :do "stdout bytes after which the reactor asks once whether the stream is still all reasoning; 0 once asked or when unset")
  (:f reasonCapChars Int64 :default 0)
  ; (:m :ref REASONING-CUT-SILENT :do "stdout bytes before which the reactor does not look again after a look that found reasoning still under its bound; 0 before the first look")
  (:f reasonNextBytes Int64 :default 0))

; (:m :ref TLE-2-PROVIDER-WAIT :do "the two silence limits of one provider call in seconds, 0.0 meaning none: no byte at all since the start, and no further byte after the last one")
(schema CallDeadlines
  (:f firstByteSec Float64)
  (:f idleSec Float64)
  (:f reasoningCapChars Int64 :default 0))

fn pairUp xs: (List String) acc: (List String) -> (List String)
  (match (listHead xs)
    ((none) (listReverse acc))
    ((some a)
     (let [(rest (optionOr (listTail xs) (list)))]
       (match (listHead rest)
         ((none) (listReverse (cons a acc)))
         ((some b) (pairUp (optionOr (listTail rest) (list)) (cons (stringConcat a b) acc)))))))

fn joinAll xs: (List String) -> String
  (if (<= (listLength xs) 1)
    (optionOr (listHead xs) "")
    (joinAll (pairUp xs (list))))

fn printableAscii -> String
  " !\"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~"

fn asciiChar b: Int64 -> String
  (optionOr (stringSlice (printableAscii) (- b 32) (- b 31)) "")

fn slice s: String a: Int64 b: Int64 -> String
  (optionOr (stringSlice s a b) "")

fn cont? bs: Bytes i: Int64 n: Int64 lo: Int64 hi: Int64 -> Bool
  (and (< i n) (and (>= (bytesGet bs i) lo) (<= (bytesGet bs i) hi)))

fn cp2 b0: Int64 b1: Int64 -> Int64
  (+ (* (- b0 192) 64) (- b1 128))

fn cp3 b0: Int64 b1: Int64 b2: Int64 -> Int64
  (+ (* (- b0 224) 4096) (+ (* (- b1 128) 64) (- b2 128)))

fn cp4 b0: Int64 b1: Int64 b2: Int64 b3: Int64 -> Int64
  (+ (* (- b0 240) 262144) (+ (* (- b1 128) 4096) (+ (* (- b2 128) 64) (- b3 128))))

fn utf8Tail3 bs: Bytes i: Int64 n: Int64 lo: Int64 hi: Int64 -> (Pair Int64 Int64)
  (cond
    ((not (cont? bs (+ i 1) n lo hi)) (pair -1 1))
    ((not (cont? bs (+ i 2) n 128 191)) (pair -1 2))
    (else (pair (cp3 (bytesGet bs i) (bytesGet bs (+ i 1)) (bytesGet bs (+ i 2))) 3)))

fn utf8Tail4 bs: Bytes i: Int64 n: Int64 lo: Int64 hi: Int64 -> (Pair Int64 Int64)
  (cond
    ((not (cont? bs (+ i 1) n lo hi)) (pair -1 1))
    ((not (cont? bs (+ i 2) n 128 191)) (pair -1 2))
    ((not (cont? bs (+ i 3) n 128 191)) (pair -1 3))
    (else (pair (cp4 (bytesGet bs i) (bytesGet bs (+ i 1)) (bytesGet bs (+ i 2)) (bytesGet bs (+ i 3))) 4)))

fn utf8Next bs: Bytes i: Int64 n: Int64 -> (Pair Int64 Int64)
  (let [(b0 (bytesGet bs i))]
    (cond
      ((< b0 128) (pair b0 1))
      ((and (>= b0 194) (<= b0 223))
       (if (cont? bs (+ i 1) n 128 191) (pair (cp2 b0 (bytesGet bs (+ i 1))) 2) (pair -1 1)))
      ((= b0 224) (utf8Tail3 bs i n 160 191))
      ((= b0 237) (utf8Tail3 bs i n 128 159))
      ((and (>= b0 225) (<= b0 239)) (utf8Tail3 bs i n 128 191))
      ((= b0 240) (utf8Tail4 bs i n 144 191))
      ((and (>= b0 241) (<= b0 243)) (utf8Tail4 bs i n 128 191))
      ((= b0 244) (utf8Tail4 bs i n 128 143))
      (else (pair -1 1))))

fn byteTable -> String
  "\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f !\"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~\x7f\x80\x81\x82\x83\x84\x85\x86\x87\x88\x89\x8a\x8b\x8c\x8d\x8e\x8f\x90\x91\x92\x93\x94\x95\x96\x97\x98\x99\x9a\x9b\x9c\x9d\x9e\x9f\xa0\xa1\xa2\xa3\xa4\xa5\xa6\xa7\xa8\xa9\xaa\xab\xac\xad\xae\xaf\xb0\xb1\xb2\xb3\xb4\xb5\xb6\xb7\xb8\xb9\xba\xbb\xbc\xbd\xbe\xbf\xc0\xc1\xc2\xc3\xc4\xc5\xc6\xc7\xc8\xc9\xca\xcb\xcc\xcd\xce\xcf\xd0\xd1\xd2\xd3\xd4\xd5\xd6\xd7\xd8\xd9\xda\xdb\xdc\xdd\xde\xdf\xe0\xe1\xe2\xe3\xe4\xe5\xe6\xe7\xe8\xe9\xea\xeb\xec\xed\xee\xef\xf0\xf1\xf2\xf3\xf4\xf5\xf6\xf7\xf8\xf9\xfa\xfb\xfc\xfd\xfe\xff"

fn byteChar b: Int64 -> String
  (optionOr (stringSlice (byteTable) b (+ b 1)) "")

fn decodeLoop s: String bs: Bytes n: Int64 i: Int64 start: Int64 bad: String acc: (List String) -> String
  (if (>= i n)
    (joinAll (listReverse (cons (slice s start n) acc)))
    (let [(d (utf8Next bs i n))
          (k (pairSecond d))]
      (if (< (pairFirst d) 0)
        (decodeLoop s bs n (+ i k) (+ i k) bad (cons bad (cons (slice s start i) acc)))
        (decodeLoop s bs n (+ i k) start bad acc))))

fn utf8Decode s: String bad: String -> String
  (let [(bs (stringToBytes s))]
    (decodeLoop s bs (bytesLength bs) 0 0 bad (list)))

fn codepointsLoop bs: Bytes i: Int64 n: Int64 acc: (List Int64) -> (List Int64)
  (if (>= i n)
    (listReverse acc)
    (let [(d (utf8Next bs i n))]
      (codepointsLoop bs (+ i (pairSecond d)) n (cons (pairFirst d) acc))))

fn codepoints s: String -> (List Int64)
  (let [(bs (stringToBytes s))]
    (codepointsLoop bs 0 (bytesLength bs) (list)))

fn inRangesLoop cp: Int64 rs: (List Int64) -> Bool
  (match (listHead rs)
    ((none) false)
    ((some lo)
     (let [(rest (optionOr (listTail rs) (list)))
           (hi (optionOr (listHead rest) -1))]
       (cond
         ((< cp lo) false)
         ((<= cp hi) true)
         (else (inRangesLoop cp (optionOr (listTail rest) (list))))))))

fn inRanges? cp: Int64 rs: (List Int64) -> Bool
  (inRangesLoop cp rs)

fn unicodeSpaceRanges -> (List Int64)
  (list 9 13 28 32 133 133 160 160 5760 5760 8192 8202 8232 8233 8239 8239 8287 8287 12288 12288)

fn unicodeDigitRanges -> (List Int64)
  (list 1632 1641 1776 1785 1984 1993 2406 2415 2534 2543 2662 2671 2790 2799 2918 2927 3046 3055 3174 3183
        3302 3311 3430 3439 3558 3567 3664 3673 3792 3801 3872 3881 4160 4169 4240 4249 6112 6121 6160 6169
        6470 6479 6608 6617 6784 6793 6800 6809 6992 7001 7088 7097 7232 7241 7248 7257 42528 42537 43216 43225
        43264 43273 43472 43481 43504 43513 43600 43609 44016 44025 65296 65305 66720 66729 68912 68921 69734 69743 69872 69881
        69942 69951 70096 70105 70384 70393 70736 70745 70864 70873 71248 71257 71360 71369 71472 71481 71904 71913 72016 72025
        72784 72793 73040 73049 73120 73129 73552 73561 92768 92777 92864 92873 93008 93017 120782 120831 123200 123209 123632 123641
        124144 124153 125264 125273 130032 130041)

fn isPySpace? cp: Int64 -> Bool
  (inRanges? cp (unicodeSpaceRanges))

fn digitBlockLoop cp: Int64 rs: (List Int64) -> Int64
  (match (listHead rs)
    ((none) -1)
    ((some lo)
     (let [(rest (optionOr (listTail rs) (list)))
           (hi (optionOr (listHead rest) -1))]
       (cond
         ((< cp lo) -1)
         ((<= cp hi) (mod (- cp lo) 10))
         (else (digitBlockLoop cp (optionOr (listTail rest) (list))))))))

fn pyDigitValue cp: Int64 -> Int64
  (if (and (>= cp 48) (<= cp 57)) (- cp 48) (digitBlockLoop cp (unicodeDigitRanges)))

fn stripStart bs: Bytes i: Int64 n: Int64 -> Int64
  (if (>= i n)
    n
    (let [(d (utf8Next bs i n))]
      (if (isPySpace? (pairFirst d)) (stripStart bs (+ i (pairSecond d)) n) i)))

fn charStart bs: Bytes j: Int64 lo: Int64 -> Int64
  (if (and (> j lo) (and (>= (bytesGet bs j) 128) (< (bytesGet bs j) 192))) (charStart bs (- j 1) lo) j)

fn stripEnd bs: Bytes j: Int64 lo: Int64 n: Int64 -> Int64
  (if (<= j lo)
    lo
    (let [(k (charStart bs (- j 1) lo))
          (d (utf8Next bs k n))]
      (if (and (= (+ k (pairSecond d)) j) (isPySpace? (pairFirst d))) (stripEnd bs k lo n) j)))

fn pyStrip s: String -> String
  (let [(bs (stringToBytes s))
        (n (bytesLength bs))
        (a (stripStart bs 0 n))
        (b (stripEnd bs n a n))]
    (slice s a b))

fn upperChars -> (List String)
  (stringChars "ABCDEFGHIJKLMNOPQRSTUVWXYZ\u{c0}\u{c1}\u{c2}\u{c3}\u{c4}\u{c5}\u{c6}\u{c7}\u{c8}\u{c9}\u{ca}\u{cb}\u{cc}\u{cd}\u{ce}\u{cf}\u{d0}\u{d1}\u{d2}\u{d3}\u{d4}\u{d5}\u{d6}\u{d8}\u{d9}\u{da}\u{db}\u{dc}\u{dd}\u{de}\u{130}\u{212a}")

fn lowerChars -> (List String)
  (list "a" "b" "c" "d" "e" "f" "g" "h" "i" "j" "k" "l" "m" "n" "o" "p" "q" "r" "s" "t" "u" "v" "w" "x" "y" "z"
        "\u{e0}" "\u{e1}" "\u{e2}" "\u{e3}" "\u{e4}" "\u{e5}" "\u{e6}" "\u{e7}" "\u{e8}" "\u{e9}" "\u{ea}" "\u{eb}" "\u{ec}" "\u{ed}"
        "\u{ee}" "\u{ef}" "\u{f0}" "\u{f1}" "\u{f2}" "\u{f3}" "\u{f4}" "\u{f5}" "\u{f6}" "\u{f8}" "\u{f9}" "\u{fa}" "\u{fb}" "\u{fc}"
        "\u{fd}" "\u{fe}" "i\u{307}" "k")

fn pyLower s: String -> String
  (let [(ups (upperChars))
        (lows (lowerChars))]
    (joinAll (map (fn [(c String)] -> String
                    (match (listIndexOf ups c)
                      ((some i) (optionOr (listGet lows i) c))
                      ((none) c)))
                  (stringChars s))))

fn envMapFromList rows: (List String) -> (Map String String)
  (fold (fn [(m (Map String String)) (row String)] -> (Map String String)
          (match (stringIndexOf row "=")
            ((some i) (mapSet m (slice row 0 i) (slice row (+ i 1) (stringLength row))))
            ((none) m)))
        (mapEmpty) rows)

fn envGetOr env: (Map String String) k: String fallback: String -> String
  (optionOr (mapGet env k) fallback)

fn envTruthy? env: (Map String String) k: String -> Bool
  (not (stringEmpty? (envGetOr env k "")))

fn rstripSlash s: String -> String
  (if (stringEndsWith? s "/") (rstripSlash (slice s 0 (- (stringLength s) 1))) s)

fn removeSuffix s: String suffix: String -> String
  (if (stringEndsWith? s suffix) (slice s 0 (- (stringLength s) (stringLength suffix))) s)

fn replaceAllLoop s: String old: String new: String i: Int64 start: Int64 acc: (List String) -> String
  (let [(n (stringLength s))
        (k (stringLength old))]
    (cond
      ((> (+ i k) n) (joinAll (listReverse (cons (slice s start n) acc))))
      ((= (slice s i (+ i k)) old) (replaceAllLoop s old new (+ i k) (+ i k) (cons new (cons (slice s start i) acc))))
      (else (replaceAllLoop s old new (+ i 1) start acc))))

fn replaceAll s: String old: String new: String -> String
  (replaceAllLoop s old new 0 0 (list))

fn floatCharsLoop cps: (List Int64) acc: (List String) -> (Result (List String) String)
  (match (listHead cps)
    ((none) (ok (listReverse acc)))
    ((some cp)
     (let [(rest (optionOr (listTail cps) (list)))
           (dv (pyDigitValue cp))]
       (cond
         ((isPySpace? cp) (floatCharsLoop rest (cons " " acc)))
         ((>= dv 0) (floatCharsLoop rest (cons (asciiChar (+ 48 dv)) acc)))
         ((and (>= cp 32) (< cp 127)) (floatCharsLoop rest (cons (asciiChar cp) acc)))
         (else (err "non-ASCII character"))))))

fn digitChar? c: String -> Bool
  (and (= (stringLength c) 1) (stringContains? "0123456789" c))

fn underscoresLoop cs: (List String) prev: String acc: (List String) -> (Result (List String) String)
  (match (listHead cs)
    ((none) (ok (listReverse acc)))
    ((some c)
     (let [(rest (optionOr (listTail cs) (list)))]
       (if (= c "_")
         (if (and (digitChar? prev) (digitChar? (optionOr (listHead rest) "")))
           (underscoresLoop rest c acc)
           (err "misplaced underscore"))
         (underscoresLoop rest c (cons c acc))))))

fn digitsEnd s: String i: Int64 -> Int64
  (if (and (< i (stringLength s)) (digitChar? (slice s i (+ i 1)))) (digitsEnd s (+ i 1)) i)

fn signEnd s: String i: Int64 -> Int64
  (if (and (< i (stringLength s)) (or (= (slice s i (+ i 1)) "+") (= (slice s i (+ i 1)) "-"))) (+ i 1) i)

fn decimalLiteral? s: String -> Bool
  (let [(n (stringLength s))
        (a (signEnd s 0))
        (b (digitsEnd s a))
        (hasDot (and (< b n) (= (slice s b (+ b 1)) ".")))
        (c (if hasDot (digitsEnd s (+ b 1)) b))
        (mantissa (or (> b a) (> c (+ b 1))))
        (hasExp (and (< c n) (or (= (slice s c (+ c 1)) "e") (= (slice s c (+ c 1)) "E"))))
        (f (if hasExp (signEnd s (+ c 1)) c))
        (g (if hasExp (digitsEnd s f) c))]
    (and mantissa (and (or (not hasExp) (> g f)) (= g n))))

fn specialLiteral? s: String -> Bool
  (let [(body (stringLower (slice s (signEnd s 0) (stringLength s))))]
    (or (= body "inf") (or (= body "infinity") (= body "nan"))))

fn pyFloat text: String -> (Result Float64 String)
  (let [(fail (str "ValueError: could not convert string to float: " text))]
    (match (floatCharsLoop (codepoints text) (list))
      ((err _) (err fail))
      ((ok cs)
       (match (underscoresLoop cs "" (list))
         ((err _) (err fail))
         ((ok kept)
          (let [(s (stringTrim (joinAll kept)))]
            (if (or (decimalLiteral? s) (specialLiteral? s))
              (match (stringToFloat64 s)
                ((some f) (ok f))
                ((none) (err fail)))
              (err fail))))))))

; (:m :do "the one table of built-in base URLs, keyed by provider id; a gateway config provider row's :base overrides its row here, and the env URL vars are only the fallback below both")
fn defaultBases -> (Map String String)
  (mapFromPairs
    (list (pair "gemini" "https://generativelanguage.googleapis.com/v1beta/openai")
          (pair "openrouter" "https://openrouter.ai/api/v1")
          (pair "groq" "https://api.groq.com/openai/v1")
          (pair "ollama" "https://ollama.com")))

fn defaultBase id: String -> String
  (optionOr (mapGet (defaultBases) id) "")

fn baseOr bases: (Map String String) id: String fallback: String -> String
  (optionOr (mapGet bases id) fallback)

fn upstreamSettings env: (Map String String) -> (Result UpstreamSettings String)
  (upstreamSettingsFrom env (mapEmpty))

fn upstreamSettingsFrom env: (Map String String) bases: (Map String String) -> (Result UpstreamSettings String)
  (let [(openrouter (envTruthy? env "OPENROUTER_API_KEY"))
        (baseUrl (if openrouter
                   (baseOr bases "openrouter" (envGetOr env "OPENROUTER_BASE_URL" (defaultBase "openrouter")))
                   (baseOr bases "openrouter" (envGetOr env "OPENAI_BASE_URL" (envGetOr env "LLM_GATEWAY_BASE_URL" (defaultBase "openrouter"))))))
        (key (if openrouter
               (envGetOr env "OPENROUTER_API_KEY" "")
               (envGetOr env "OPENAI_API_KEY" (envGetOr env "LLM_GATEWAY_API_KEY" ""))))]
    (match (pyFloat (envGetOr env "OLLAMA_TIMEOUT_SEC" "300"))
      ((err e) (err e))
      ((ok timeout)
       (ok (UpstreamSettings
             :geminiUrl (baseOr bases "gemini" (defaultBase "gemini"))
             :geminiKey (envGetOr env "GEMINI_API_KEY" "")
             :groqUrl (rstripSlash (baseOr bases "groq" (envGetOr env "GROQ_BASE_URL" (defaultBase "groq"))))
             :ollamaUrl (str (removeSuffix (rstripSlash (baseOr bases "ollama" (envGetOr env "OLLAMA_BASE_URL" (defaultBase "ollama")))) "/v1") "/v1")
             :groqKey (envGetOr env "GROQ_API_KEY" "")
             :url (rstripSlash (replaceAll baseUrl "/v1/v1" "/v1"))
             :key key
             :ollamaTimeoutSec timeout)))))

fn oneOf? s: String xs: (List String) -> Bool
  (listContains? xs s)

fn defaultTimeoutSec st: UpstreamSettings -> Float64
  45.0

; (:m :do "0.0 is the same unconfigured sentinel firstByteCapSec reads everywhere: none of these built-in rows name a :firstByteSec of their own, so every one of them takes firstByteCapSec's 60s floor default")
fn unconfiguredFirstByteSec st: UpstreamSettings -> Float64
  0.0

fn cliProviderRow id: String url: String prefixes: (List String) names: (List String) -> UpstreamProvider
  (UpstreamProvider :id id :prefixes prefixes :names names
    :url (fn [(st UpstreamSettings) (env (Map String String))] -> String url)
    :key (fn [(st UpstreamSettings) (env (Map String String))] -> String "")
    :timeoutSec defaultTimeoutSec
    :firstByteSec unconfiguredFirstByteSec)

fn upstreamProviders -> (List UpstreamProvider)
  (list
    (cliProviderRow "agy-cli" "cli://agy" (list "agy/")
      (list "agy" "antigravity" "agy-opus" "agy-sonnet" "claude-opus-4-6-thinking" "claude-sonnet-4-6" "sonnet" "opus" "claude-sonnet" "claude-opus"))
    (cliProviderRow "codex-cli" "cli://codex" (list "codex/") (list "codex" "luna" "gpt-5.6-luna" "gpt-luna" "astra" "gpt-6-astra"))
    (cliProviderRow "claude-cli" "cli://claude" (list "claude/") (list "claude"))
    (UpstreamProvider :id "gemini" :prefixes (list "gemini-") :names (list)
      :url (fn [(st UpstreamSettings) (env (Map String String))] -> String st.geminiUrl)
      :key (fn [(st UpstreamSettings) (env (Map String String))] -> String (envGetOr env "GEMINI_API_KEY" st.geminiKey))
      :timeoutSec defaultTimeoutSec
      :firstByteSec unconfiguredFirstByteSec)
    (UpstreamProvider :id "ollama" :prefixes (list "ollama/") :names (list)
      :url (fn [(st UpstreamSettings) (env (Map String String))] -> String st.ollamaUrl)
      :key (fn [(st UpstreamSettings) (env (Map String String))] -> String (envGetOr env "OLLAMA_API_KEY" ""))
      :timeoutSec (fn [(st UpstreamSettings)] -> Float64 st.ollamaTimeoutSec)
      :firstByteSec unconfiguredFirstByteSec)
    (UpstreamProvider :id "groq" :prefixes (list "groq/" "qwen/") :names (list "groq" "qwen" "groq-qwen" "qwen-groq")
      :url (fn [(st UpstreamSettings) (env (Map String String))] -> String (envGetOr env "GROQ_BASE_URL" st.groqUrl))
      :key (fn [(st UpstreamSettings) (env (Map String String))] -> String (envGetOr env "GROQ_API_KEY" st.groqKey))
      :timeoutSec defaultTimeoutSec
      :firstByteSec unconfiguredFirstByteSec))

fn upstreamFallback -> UpstreamProvider
  (UpstreamProvider :id "openrouter" :prefixes (list) :names (list)
    :url (fn [(st UpstreamSettings) (env (Map String String))] -> String st.url)
    :key (fn [(st UpstreamSettings) (env (Map String String))] -> String st.key)
    :timeoutSec defaultTimeoutSec
    :firstByteSec unconfiguredFirstByteSec)

fn providerClaims? row: UpstreamProvider m: String -> Bool
  (or (listAny? (fn [(prefix String)] -> Bool (stringStartsWith? m prefix)) row.prefixes)
      (oneOf? m row.names))

fn firstProvider pred: (fn [UpstreamProvider] -> Bool) providers: (List UpstreamProvider) -> (Option UpstreamProvider)
  (if (listEmpty? providers) none
    (if (pred (preludeHead providers)) (some (preludeHead providers)) (firstProvider pred (preludeTail providers))))

fn upstreamProviderNamed providers: (List UpstreamProvider) id: String -> (Option UpstreamProvider)
  (firstProvider (fn [(row UpstreamProvider)] -> Bool (= row.id id)) providers)

fn upstreamProviderEndpoint row: UpstreamProvider st: UpstreamSettings env: (Map String String) -> UpstreamEndpoint
  (UpstreamEndpoint :provider row.id :url (row.url st env) :key (row.key st env) :sessionHeader "")

fn getUpstreamForModelIn providers: (List UpstreamProvider) fallback: UpstreamProvider st: UpstreamSettings env: (Map String String) model: (Option String) -> UpstreamEndpoint
  (let [(row (match model
               ((none) fallback)
               ((some m) (optionOr (firstProvider (fn [(r UpstreamProvider)] -> Bool (providerClaims? r m)) providers) fallback))))]
    (upstreamProviderEndpoint row st env))

fn getUpstreamForModel st: UpstreamSettings env: (Map String String) model: (Option String) -> UpstreamEndpoint
  (getUpstreamForModelIn (upstreamProviders) (upstreamFallback) st env model)

fn upstreamTimeoutSecIn providers: (List UpstreamProvider) st: UpstreamSettings provider: String -> Float64
  (match (upstreamProviderNamed providers provider)
    ((some row) (row.timeoutSec st))
    ((none) 45.0))

; (:m :do "0.0 (same as an unnamed provider) means nothing configured a :firstByteSec for this provider; firstByteCapSec reads that as its own 60s floor default, never a second hardcoded literal here")
fn upstreamFirstByteSecIn providers: (List UpstreamProvider) st: UpstreamSettings provider: String -> Float64
  (match (upstreamProviderNamed providers provider)
    ((some row) (row.firstByteSec st))
    ((none) 0.0))

fn upstreamFirstByteSec st: UpstreamSettings provider: String -> Float64
  (upstreamFirstByteSecIn (upstreamProviders) st provider)

fn upstreamTimeoutSec st: UpstreamSettings provider: String -> Float64
  (upstreamTimeoutSecIn (upstreamProviders) st provider)

fn pyMin a: Float64 b: Float64 -> Float64
  (if (< b a) b a)

fn makeTokenBucket rate: Float64 capacity: Float64 now: Float64 -> TokenBucket
  (TokenBucket :rate rate :capacity capacity :tokens capacity :lastUpdate now)

fn refill b: TokenBucket now: Float64 -> TokenBucket
  (let [(elapsed (- now b.lastUpdate))]
    (with b :tokens (pyMin b.capacity (+ b.tokens (* elapsed b.rate))) :lastUpdate now))

fn takeToken b: TokenBucket -> TokenBucket
  (with b :tokens (- b.tokens 1.0))

fn tokenBucketBegin b: TokenBucket timeout: Float64 now: Float64 -> (Pair TokenBucket (Result BucketStep String))
  (let [(r (refill b now))]
    (cond
      ((>= r.tokens 1.0) (pair (takeToken r) (ok (bucketAcquired))))
      ((= r.rate 0.0) (pair r (err "ZeroDivisionError: float division by zero")))
      (else
       (let [(wait (/ (- 1.0 r.tokens) r.rate))]
         (cond
           ((> wait timeout) (pair r (ok (bucketRefused))))
           ((< wait 0.0) (pair r (err "ValueError: sleep length must be non-negative")))
           (else (pair r (ok (bucketWait wait)))))))))

fn tokenBucketFinish b: TokenBucket now: Float64 -> (Pair TokenBucket Bool)
  (let [(r (refill b now))]
    (if (>= r.tokens 1.0) (pair (takeToken r) true) (pair r false)))

fn ! wallSeconds! -> Float64
  (/ (int64ToFloat64 (nowNs)) 1000000000.0)

fn ceilMs secs: Float64 -> Int64
  (let [(ms (optionOr (float64ToInt64 (* secs 1000.0)) 0))]
    (if (< (int64ToFloat64 ms) (* secs 1000.0)) (+ ms 1) ms))

fn ! tokenBucketAcquire! b: TokenBucket timeout: Float64 -> (Pair TokenBucket (Result Bool String))
  (let [(step (tokenBucketBegin b timeout (wallSeconds!)))
        (b1 (pairFirst step))]
    (match (pairSecond step)
      ((err e) (pair b1 (err e)))
      ((ok s)
       (match s
         ((bucketAcquired) (pair b1 (ok true)))
         ((bucketRefused) (pair b1 (ok false)))
         ((bucketWait secs)
          (let [(slept (sleepMs (ceilMs secs)))
                (done (tokenBucketFinish b1 (wallSeconds!)))]
            (pair (pairFirst done) (ok (pairSecond done)))))))))

fn emptyBucketRegistry -> BucketRegistry
  (BucketRegistry :buckets (list))

fn bucketKey model: String rpm: Float64 -> String
  (str model "\u{0}" (stringFromFloat64 rpm))

fn findBucket xs: (List (Pair String TokenBucket)) k: String -> (Option TokenBucket)
  (match (listHead xs)
    ((none) none)
    ((some p) (if (= (pairFirst p) k) (some (pairSecond p)) (findBucket (optionOr (listTail xs) (list)) k))))

fn geminiBucket reg: BucketRegistry model: String rpm: Float64 now: Float64 -> (Pair BucketRegistry TokenBucket)
  (let [(k (bucketKey model rpm))]
    (match (findBucket reg.buckets k)
      ((some b) (pair reg b))
      ((none)
       (let [(b (makeTokenBucket (/ rpm 60.0) 1.0 now))]
         (pair (BucketRegistry :buckets (listAppend reg.buckets (list (pair k b)))) b)))))

fn bucketRegistryPut reg: BucketRegistry model: String rpm: Float64 b: TokenBucket -> BucketRegistry
  (let [(k (bucketKey model rpm))]
    (BucketRegistry :buckets (map (fn [(p (Pair String TokenBucket))] -> (Pair String TokenBucket)
                                    (if (= (pairFirst p) k) (pair k b) p))
                                  reg.buckets)))

fn bucketRegistrySize reg: BucketRegistry -> Int64
  (listLength reg.buckets)

fn ! geminiAcquire! reg: BucketRegistry model: String rpm: Float64 timeout: Float64 -> (Pair BucketRegistry (Result Bool String))
  (let [(got (geminiBucket reg model rpm (wallSeconds!)))
        (res (tokenBucketAcquire! (pairSecond got) timeout))]
    (pair (bucketRegistryPut (pairFirst got) model rpm (pairFirst res)) (pairSecond res)))

fn minTokenFloor -> Int64
  1500

fn replyCeiling mode: String -> (Option Int64)
  (cond
    ((= mode "scout") (some 450))
    ((= mode "plan") (some 600))
    ((= mode "implement") (some 350))
    ((= mode "grade") (some 350))
    ((= mode "orchestrate") (some 350))
    (else none))

fn policyRow mode: String cap: Int64 -> RoleTokenPolicy
  (RoleTokenPolicy :mode mode :floorIfReasoning (minTokenFloor) :hardCap cap)

fn roleTokenPolicyTable -> (List (Pair String RoleTokenPolicy))
  (list (pair "coder" (policyRow "implement" 4096)) (pair "falsifier" (policyRow "implement" 4096)) (pair "planner" (policyRow "plan" 4096))
        (pair "scout" (policyRow "scout" 3072)) (pair "distillator" (policyRow "scout" 3072)) (pair "audit" (policyRow "grade" 3072))
        (pair "auditor" (policyRow "grade" 3072)) (pair "shadowcritic" (policyRow "grade" 3072)) (pair "chiefjustice" (policyRow "grade" 3072))
        (pair "consult" (policyRow "orchestrate" 3072)) (pair "consilium" (policyRow "orchestrate" 3072)))

fn emptyContentRetries -> Int64
  1

fn aslMinimalHarness -> String
  ";; === ASL PROXY HARNESS ===\n;; Substrate: 100% Pure ASL / ASN. Pure Dyck-1 Parentheses. Zero Line Numbers.\n;; Format Contract: Return responses strictly as pure ASN S-expressions without markdown fences.\n;; Ground Truth: Exit 0 requires positive executed assertions (assertCount > 0).\n;; Toolbelt: Execute commands via './bin/asl' (:query, :read, :edit, :diff, :flush, check, test)."

fn lstripColons s: String -> String
  (if (stringStartsWith? s ":") (lstripColons (slice s 1 (stringLength s))) s)

fn lookupPolicy xs: (List (Pair String RoleTokenPolicy)) k: String -> (Option RoleTokenPolicy)
  (match (listHead xs)
    ((none) none)
    ((some p) (if (= (pairFirst p) k) (some (pairSecond p)) (lookupPolicy (optionOr (listTail xs) (list)) k))))

fn roleTokenPolicy role: (Option String) -> (Option RoleTokenPolicy)
  (let [(lowered (pyLower (lstripColons (optionOr role ""))))
        (base (match (stringIndexOf lowered ":") ((some i) (slice lowered 0 i)) ((none) lowered)))]
    (lookupPolicy (roleTokenPolicyTable) base))

fn emptyContentAction cascadeLen: Int64 retriesDone: Int64 -> String
  (cond
    ((> cascadeLen 1) "cascade")
    ((< retriesDone (emptyContentRetries)) "retry")
    (else "fail"))

fn isEmptyContent? content: j/Json -> Bool
  (match content
    ((j/jnull) true)
    ((j/jstr s) (stringEmpty? (pyStrip s)))
    (_ false))

; (:m :ref GW-429-BODY-SAMPLES :do "a body that names one model's own limit (google Quota exceeded for metric, groq Rate limit reached for model, the openrouter free-model counters) is that model's 429 even when its boilerplate says billing, so it never trips the whole provider; keep in sync with breaker.asl")
fn modelScopedQuota? body: String -> Bool
  (or (stringContains? body "Quota exceeded for metric")
    (or (stringContains? body "Rate limit reached for model")
      (or (stringContains? body "free_model_daily_requests") (stringContains? body "free-models-per-day"))))

; (:m :tags (retry) :do "duplicated from breaker.breakerIsProviderWideQuota (not imported, to keep upstream.asl free of a breaker dependency); keep both in sync")
fn looksProviderWideQuota? body: String -> Bool
  (let [(t (stringUpper body))]
    (and (not (stringContains? (stringLower body) "exceeded your subscription rate limits"))
    (or (stringContains? t "INSUFFICIENT_QUOTA")
      (and (not (modelScopedQuota? body))
        (or (stringContains? t "BILLING")
          (and (stringContains? t "ACCOUNT") (stringContains? t "QUOTA")))))))

fn looksTransientText? body: String -> Bool
  (let [(t (pyLower body))]
    (or (stringContains? t "temporarily unavailable")
      (or (stringContains? t "overloaded")
        (stringContains? t "rate limit"))))

; (:m :ref GW-RETRY-CLASSES :do "a status is retried only when it is 429 (unless the body is an account-wide quota or a daily cap, which no retry can clear), 502, 503 or 504 (a gateway timeout, so the timeout class); 400 401 402 403 413 and every other status are never retried, and timeouts and transport resets are classified by retryableRaised? instead; Synthetic's weekly credit limit answers 429 with You've exceeded your subscription rate limits (captured node2 2026-11/12): credits regenerate ~2% every 202 min, so the call waits this fixed delay between probes instead of exponential jitter, and the ledger writes outcome balanceRegen; any other status or body keeps its own retry class")
fn balanceRegenError? status: Int64 body: String -> Bool
  (and (= status 429) (stringContains? (stringLower body) "exceeded your subscription rate limits"))

; (:m :ref SPEND-PACE-SYN-FLOOR :do "the fixed wait before a balanceRegen probe: one 10 min sleep inside the 900 s attempt deadline, so the call usually ends on the regenerated credits instead of failing the unit")
fn balanceRegenDelayMs -> Int64
  600000

; (:m :ref SPEND-PACE-SYN-FLOOR :do "a Synthetic weekly-credit 429 carries the word billing in its usage URL, which the generic provider-wide check reads as an account quota; balanceRegen is checked first so that body keeps retrying (the balance refills) instead of being treated as a dead account")
fn retryableHttpStatus? status: Int64 body: String -> Bool
  (cond
    ((= status 429) (or (balanceRegenError? status body) (and (not (looksProviderWideQuota? body)) (stringEmpty? (dailyCapKind status body)))))
    ((or (= status 502) (or (= status 503) (= status 504))) true)
    (else false))

fn numChar? c: String -> Bool
  (and (not (stringEmpty? c)) (stringContains? "0123456789." c))

fn safeSlice s: String a: Int64 b: Int64 -> String
  (let [(n (stringLength s))]
    (slice s (if (< a n) a n) (if (< b n) b n)))

fn numEnd s: String i: Int64 -> Int64
  (if (and (< i (stringLength s)) (numChar? (safeSlice s i (+ i 1)))) (numEnd s (+ i 1)) i)

fn firstDigitFrom s: String i: Int64 -> (Option Int64)
  (if (>= i (stringLength s)) none (if (numChar? (safeSlice s i (+ i 1))) (some i) (firstDigitFrom s (+ i 1))))

; (:m :ref GW-DAILY-PARK :do "reads a run of number-unit pairs such as 7m12.96s, 2h3m4s, 34s or 200ms starting at i, summing them in seconds; stops at the first character that is no number")
fn durationAt s: String i: Int64 acc: Float64 -> Float64
  (if (not (and (< i (stringLength s)) (numChar? (safeSlice s i (+ i 1)))))
    acc
    (let [(j (numEnd s i))
          (n (optionOr (stringToFloat64 (safeSlice s i j)) 0.0))
          (u2 (safeSlice s j (+ j 2)))
          (u1 (safeSlice s j (+ j 1)))]
      (cond
        ((= u2 "ms") (durationAt s (+ j 2) (+ acc (/ n 1000.0))))
        ((= u1 "h") (durationAt s (+ j 1) (+ acc (* n 3600.0))))
        ((= u1 "m") (durationAt s (+ j 1) (+ acc (* n 60.0))))
        ((= u1 "s") (durationAt s (+ j 1) (+ acc n)))
        (else acc))))

; (:m :ref GW-DAILY-PARK :do "the wait a body names: groq says try again in 7m12.96s, google carries retryDelay 34s; 0 when it names none")
fn bodyWaitSec body: String -> Float64
  (cond
    ((some? (stringIndexOf body "try again in ")) (durationAt body (+ (optionOr (stringIndexOf body "try again in ") 0) 13) 0.0))
    ((some? (stringIndexOf body "retryDelay")) (match (firstDigitFrom body (optionOr (stringIndexOf body "retryDelay") 0)) ((some d) (durationAt body d 0.0)) ((none) 0.0)))
    (else 0.0))

; (:m :ref GW-DAILY-PARK :do "which free-tier daily cap a 429 is, by the wording each provider uses: openrouter free_model_daily_requests, a google quotaId naming PerDay, groq tokens or requests per day; monthly for an account's monthly usage limit (ollama), which breaker.breakerScope counts on the provider pool; empty for an ordinary per-minute 429")
fn dailyCapKind status: Int64 body: String -> String
  (cond
    ((!= status 429) "")
    ((stringContains? body "monthly usage limit") "monthly")
    ((or (stringContains? body "free_model_daily_requests") (stringContains? body "free-models-per-day")) "openrouter")
    ((and (stringContains? body "PerDay") (stringContains? body "quotaId")) "gemini")
    ((and (stringContains? body "Quota exceeded for metric") (stringContains? body "per day")) "gemini")
    ((or (stringContains? body "tokens per day") (or (stringContains? body "requests per day") (stringContains? body "(TPD)"))) "groq")
    (else ""))

fn secondsToUtcHour nowSec: Float64 hour: Int64 -> Int64
  (let [(t (optionOr (float64ToInt64 nowSec) 0))
        (since (mod t 86400))
        (target (* hour 3600))]
    (if (> target since) (- target since) (- (+ target 86400) since)))

; (:m :ref OLLAMA-MONTHLY-EXHAUSTED :do "seconds from nowSec to the first day of the next month at 00:00 UTC")
fn secondsToNextUtcMonth nowSec: Float64 -> Int64
  (let [(t (optionOr (float64ToInt64 nowSec) 0))
        (ymd (lt/civilFromDays (/ t 86400)))
        (y (optionOr (listGet ymd 0) 1970))
        (m (optionOr (listGet ymd 1) 1))
        (next (if (= m 12) (lt/daysFromCivil (+ y 1) 1 1) (lt/daysFromCivil y (+ m 1) 1)))]
    (- (* next 86400) t))

; (:m :ref GW-DAILY-PARK :do "seconds to park a model after a daily-cap 429: the provider's own reset (openrouter X-RateLimit-Reset as epoch seconds or milliseconds) or the wait its body names, else the next reset boundary (openrouter 00:00 UTC, google midnight Pacific taken as 08:00 UTC, a monthly limit the next month start at 00:00 UTC, groq an hour); never under 60 s; a daily cap never over a day and an hour, while a monthly park is bounded only by breaker parkMaxSec (the :parkMaxSec config row)")
fn dailyCapParkSec kind: String headers: (List (Pair String String)) body: String nowSec: Float64 -> Int64
  (let [(resetRaw (match (headerGet headers "X-RateLimit-Reset") ((some v) (optionOr (stringToFloat64 (pyStrip v)) 0.0)) ((none) 0.0)))
        (resetSec (if (> resetRaw 1000000000000.0) (/ resetRaw 1000.0) resetRaw))
        (fromHeader (if (> resetSec nowSec) (optionOr (float64ToInt64 (- resetSec nowSec)) 0) 0))
        (fromBody (optionOr (float64ToInt64 (bodyWaitSec body)) 0))
        (boundary (cond ((= kind "openrouter") (secondsToUtcHour nowSec 0)) ((= kind "gemini") (secondsToUtcHour nowSec 8)) ((= kind "monthly") (secondsToNextUtcMonth nowSec)) (else 3600)))
        (picked (cond ((> fromHeader 0) fromHeader) ((> fromBody 0) (+ fromBody 1)) (else boundary)))]
    (cond ((< picked 60) 60) ((and (> picked 90000) (not (= kind "monthly"))) 90000) (else picked)))

; (:m :tags (retry) :do "server.asl's failureReply renders a transportFailure as httpRaised false (str \"curl exit \" code \": \" stderr); this re-extracts the curl exit code from that text so chat.asl's raised can classify it without a new effect field")
fn parseCurlExitCode text: String -> (Option Int64)
  (if (not (stringStartsWith? text "curl exit "))
    none
    (let [(rest (slice text 10 (stringLength text)))
          (i (stringIndexOf rest ":"))
          (codeText (pyStrip (match i ((some k) (slice rest 0 k)) ((none) rest))))]
      (stringToInt64 codeText)))

fn retryableTransportCode? code: Int64 -> Bool
  (listContains? (list 7 52 56) code)

fn retryableRaised? timeoutFlag: Bool text: String -> Bool
  (or timeoutFlag
    (match (parseCurlExitCode text) ((some c) (retryableTransportCode? c)) ((none) false)))

fn fracPart f: Float64 -> Float64
  (- f (int64ToFloat64 (optionOr (float64ToInt64 f) 0)))

fn pow2 n: Int64 -> Int64
  (if (<= n 0) 1 (* 2 (pow2 (- n 1))))

fn expBackoffMs baseMs: Int64 capMs: Int64 attemptNum: Int64 -> Int64
  (let [(raw (* baseMs (pow2 (- attemptNum 1))))]
    (if (> raw capMs) capMs raw))

; (:m :tags (retry) :do "honours Retry-After exactly (capped); otherwise full-jitter exponential backoff, baseMs*2^(attempt-1) capped at capMs, scaled by the fractional part of jitterClock (an already-fetched wall-clock reading) so the delay is deterministic given the same clock in a test and decorrelated across concurrent callers in production")
fn retryDelayMs baseMs: Int64 capMs: Int64 attemptNum: Int64 retryAfterSec: (Option Float64) jitterClock: Float64 -> Int64
  (match retryAfterSec
    ((some s) (max 1 (let [(ms (ceilMs s))] (if (> ms capMs) capMs ms))))
    ((none)
     (let [(expMs (expBackoffMs baseMs capMs attemptNum))
           (frac (fracPart jitterClock))]
       (max 1 (optionOr (float64ToInt64 (* frac (int64ToFloat64 expMs))) 0)))))

; (:m :do "GW-UPSTREAM-TABLES, rule LEON-ROLE/gateway-config-in-home: no model-name knowledge in code at all, not even a name-pattern fallback -- the floor applies only when the caller's own request body says :reasoning or the resolved model's config row (GatewayParams.reasoning) does; absent both, there is no floor and no guess")
fn isReasoningModel? requestReasoning: (Option Bool) configReasoning: (Option Bool) -> Bool
  (or (optionOr requestReasoning false) (optionOr configReasoning false))

fn objGet kvs: (List (Pair String j/Json)) k: String -> (Option j/Json)
  (match (listHead kvs)
    ((none) none)
    ((some p) (if (= (pairFirst p) k) (some (pairSecond p)) (objGet (optionOr (listTail kvs) (list)) k))))

fn objSet kvs: (List (Pair String j/Json)) k: String v: j/Json -> (List (Pair String j/Json))
  (if (some? (objGet kvs k))
    (map (fn [(p (Pair String j/Json))] -> (Pair String j/Json) (if (= (pairFirst p) k) (pair k v) p)) kvs)
    (listAppend kvs (list (pair k v))))

fn objDel kvs: (List (Pair String j/Json)) k: String -> (List (Pair String j/Json))
  (filter (fn [(p (Pair String j/Json))] -> Bool (!= (pairFirst p) k)) kvs)

fn boolOf v: j/Json -> (Option Bool)
  (match v ((j/jbool b) (some b)) (_ none))

fn asFloat v: j/Json -> Float64
  (match v
    ((j/jint x) (int64ToFloat64 x))
    ((j/jbig t) (optionOr (stringToFloat64 t) 0.0))
    ((j/jfloat x) x)
    ((j/jnum x) x)
    (_ 0.0))

fn numberLess? a: j/Json b: j/Json -> Bool
  (match a
    ((j/jint x) (match b ((j/jint y) (< x y)) (_ (< (int64ToFloat64 x) (asFloat b)))))
    (_ (< (asFloat a) (asFloat b))))

fn numberOf v: j/Json -> (Option j/Json)
  (match v
    ((j/jint _) (some v))
    ((j/jfloat _) (some v))
    ((j/jnum _) (some v))
    (_ none))

fn typeName v: j/Json -> String
  (match v
    ((j/jnull) "NoneType")
    ((j/jbool _) "bool")
    ((j/jint _) "int")
    ((j/jbig _) "int")
    ((j/jfloat _) "float")
    ((j/jnum _) "float")
    ((j/jstr _) "str")
    ((j/jarr _) "list")
    ((j/jobj _) "dict"))

fn cappedTokens asked: (Option j/Json) pol: (Option RoleTokenPolicy) floor: Int64 -> (Option j/Json)
  (match asked
    ((none) none)
    ((some v)
     (match pol
       ((none) (some v))
       ((some p)
        (let [(cap (j/jint (max p.hardCap floor)))]
          (some (if (numberLess? cap v) cap v)))))))

; (:m :do "a client may set :reasoning on the request body itself (an ASL-Gateway extension, never forwarded upstream -- objDel strips it before dispatch either way); it is one of the two signals isReasoningModel? ORs together, the other being the caller-resolved model config answer")
fn prepareRequestPayload payload: j/Json role: (Option String) configReasoning: (Option Bool) -> (Result j/Json String)
  (match payload
    ((j/jobj kvs)
     (let [(modelVal (optionOr (objGet kvs "model") (j/jstr "")))]
       (match modelVal
         ((j/jstr raw)
          (let [(requestReasoning (match (objGet kvs "reasoning") ((none) none) ((some v) (boolOf v))))
                (kvs2 (if (some? (objGet kvs "reasoning")) (objDel kvs "reasoning") kvs))
                (pol (roleTokenPolicy role))
                (floor (if (isReasoningModel? requestReasoning configReasoning) (match pol ((some p) p.floorIfReasoning) ((none) (minTokenFloor))) 0))
                (asked (match (objGet kvs2 "max_tokens") ((some v) (numberOf v)) ((none) none)))]
            (match (cappedTokens asked pol floor)
              ((none) (ok (if (> floor 0) (j/jobj (objSet kvs2 "max_tokens" (j/jint floor))) (j/jobj kvs2))))
              ((some v) (ok (j/jobj (objSet kvs2 "max_tokens" (if (numberLess? (j/jint floor) v) v (j/jint floor)))))))))
         (_ (err (str "AttributeError: '" (typeName modelVal) "' object has no attribute 'startswith'"))))))
    (_ (ok payload)))

fn systemMessage content: String -> j/Json
  (j/jobj (list (pair "role" (j/jstr "system")) (pair "content" (j/jstr content))))

fn messageRole msg: j/Json -> (Result (Option j/Json) String)
  (match msg
    ((j/jobj kvs) (ok (objGet kvs "role")))
    (_ (err (str "AttributeError: '" (typeName msg) "' object has no attribute 'get'"))))

fn isSystemRole? role: (Option j/Json) -> Bool
  (match role
    ((some v) (= v (j/jstr "system")))
    ((none) false))

fn overrideLoop msgs: (List j/Json) harness: String found: Bool acc: (List j/Json) -> (Result (List j/Json) String)
  (match (listHead msgs)
    ((none) (ok (if found (listReverse acc) (cons (systemMessage harness) (listReverse acc)))))
    ((some m)
     (match (messageRole m)
       ((err e) (err e))
       ((ok role)
        (if (isSystemRole? role)
          (overrideLoop (optionOr (listTail msgs) (list)) harness true (cons (systemMessage harness) acc))
          (overrideLoop (optionOr (listTail msgs) (list)) harness found (cons m acc)))))))

fn minimalLoop msgs: (List j/Json) acc: (List j/Json) -> (Result (List j/Json) String)
  (match (listHead msgs)
    ((none) (ok (listReverse acc)))
    ((some m)
     (match (messageRole m)
       ((err e) (err e))
       ((ok role) (minimalLoop (optionOr (listTail msgs) (list)) (if (isSystemRole? role) acc (cons m acc)))))))

fn harnessText role: (Option String) -> String
  (match (roleTokenPolicy role)
    ((some p) (str (aslMinimalHarness) "\n;; Reply Ceiling: one ASN form, no preamble or file bodies, under "
                   (stringFromInt64 (optionOr (replyCeiling p.mode) 0)) " tok."))
    ((none) (aslMinimalHarness)))

fn applyHarnessMessages kvs: (List (Pair String j/Json)) msgs: (List j/Json) mode: String role: (Option String) payload: j/Json -> (Result j/Json String)
  (cond
    ((= mode "override")
     (match (overrideLoop msgs (harnessText role) false (list))
       ((err e) (err e))
       ((ok out) (ok (j/jobj (objSet kvs "messages" (j/jarr out)))))))
    ((= mode "minimal")
     (match (minimalLoop msgs (list))
       ((err e) (err e))
       ((ok out) (ok (j/jobj (objSet kvs "messages" (j/jarr (cons (systemMessage (harnessText role)) out))))))))
    (else (ok payload)))

fn applyHarnessPolicy payload: j/Json mode: String role: (Option String) -> (Result j/Json String)
  (match payload
    ((j/jobj kvs)
     (match (objGet kvs "messages")
       ((some v)
        (match v
          ((j/jarr msgs) (applyHarnessMessages kvs msgs mode role payload))
          (_ (ok payload))))
       ((none) (ok payload))))
    (_ (ok payload)))

fn headerGet headers: (List (Pair String String)) name: String -> (Option String)
  (match (listHead headers)
    ((none) none)
    ((some p) (if (= (pyLower (pairFirst p)) (pyLower name)) (some (pairSecond p)) (headerGet (optionOr (listTail headers) (list)) name))))

fn nonEmpty v: (Option String) -> (Option String)
  (match v
    ((some s) (if (stringEmpty? s) none (some s)))
    ((none) none))

fn harnessMode headers: (List (Pair String String)) env: (Map String String) -> String
  (pyLower (match (nonEmpty (headerGet headers "X-ASL-Harness"))
             ((some s) s)
             ((none) (match (nonEmpty (headerGet headers "X-ASL-Harness-Mode"))
                       ((some s) s)
                       ((none) (envGetOr env "ASL_HARNESS_MODE" "passthrough"))))))

fn capitalize s: String -> String
  (let [(cs (stringChars s))]
    (match (listHead cs)
      ((none) "")
      ((some c) (str (stringUpper c) (pyLower (joinAll (optionOr (listTail cs) (list))))))))

fn headerPut hs: (List (Pair String String)) name: String v: String -> (List (Pair String String))
  (let [(k (capitalize name))]
    (if (listAny? (fn [(p (Pair String String))] -> Bool (= (pairFirst p) k)) hs)
      (map (fn [(p (Pair String String))] -> (Pair String String) (if (= (pairFirst p) k) (pair k v) p)) hs)
      (listAppend hs (list (pair k v)))))

fn unwrapUrl u: String -> String
  (let [(a (pyStrip u))
        (b (if (and (stringStartsWith? a "<") (stringEndsWith? a ">")) (pyStrip (slice a 1 (- (stringLength a) 1))) a))]
    (if (stringStartsWith? b "URL:") (pyStrip (slice b 4 (stringLength b))) b))

fn lastIndexOf s: String c: String i: Int64 -> Int64
  (cond
    ((< i 0) -1)
    ((= (slice s i (+ i 1)) c) i)
    (else (lastIndexOf s c (- i 1))))

fn hasScheme? u: String -> Bool
  (match (stringIndexOf u ":")
    ((some i) (and (> i 0) (not (stringContains? (slice u 0 i) "/"))))
    ((none) false))

; (:m :ref REVIEW-LANES-STALE-REST :do "the client Accept names the format it wants from the gateway, not from the provider (z.ai answers 406 to application/asn+sexpr), so it is dropped here and transportLines then empties curl's default, so a provider gets no Accept header; federation remoteRequest puts the client Accept back for a remote asl gateway")
fn forwardHeaders hs: (List (Pair String String)) client: (List (Pair String String)) -> (List (Pair String String))
  (fold (fn [(acc (List (Pair String String))) (p (Pair String String))] -> (List (Pair String String))
          (if (oneOf? (pyLower (pairFirst p)) (list "host" "content-length" "authorization" "user-agent" "accept")) acc (headerPut acc (pairFirst p) (pairSecond p))))
        hs client)

fn upstreamRequest url: String path: String key: String data: String clientHeaders: (List (Pair String String)) -> (Result UpstreamRequest String)
  (let [(full (unwrapUrl (str url path)))
        (hashAt (lastIndexOf full "#" (- (stringLength full) 1)))
        (base (if (>= hashAt 0) (slice full 0 hashAt) full))
        (fragment (if (>= hashAt 0) (slice full (+ hashAt 1) (stringLength full)) ""))
        (h1 (forwardHeaders (headerPut (list) "User-Agent" "ASL-Gateway/1.0 (Darwin; macOS)") clientHeaders))
        (h2 (if (stringEmpty? key) h1 (headerPut h1 "Authorization" (str "Bearer " key))))
        (h3 (if (stringContains? url "openrouter.ai")
              (headerPut (headerPut h2 "HTTP-Referer" "https://aslang.dev") "X-Title" "ASL Gateway (OpenRouter Free Pool)")
              h2))]
    (if (hasScheme? base)
      (ok (UpstreamRequest :url base :fragment fragment :method "POST" :headers h3 :data data))
      (err (str "ValueError: unknown url type: " full))))

fn anthropicApiVersion -> String
  "2023-06-01"

; (:m :tags (anthropic) :do "the Anthropic Messages API authenticates with x-api-key plus anthropic-version, never Authorization: Bearer; kept as a sibling of upstreamRequest instead of a branch inside it since upstreamRequest's signature and behavior are pinned by upstreamParityTest.asl/upstreamParityFixtures.asn")
fn anthropicUpstreamRequest url: String path: String key: String data: String clientHeaders: (List (Pair String String)) -> (Result UpstreamRequest String)
  (let [(full (unwrapUrl (str url path)))
        (hashAt (lastIndexOf full "#" (- (stringLength full) 1)))
        (base (if (>= hashAt 0) (slice full 0 hashAt) full))
        (fragment (if (>= hashAt 0) (slice full (+ hashAt 1) (stringLength full)) ""))
        (h1 (forwardHeaders (headerPut (list) "User-Agent" "ASL-Gateway/1.0 (Darwin; macOS)") clientHeaders))
        (h2 (headerPut h1 "Anthropic-Version" (anthropicApiVersion)))
        (h3 (if (stringEmpty? key) h2 (headerPut h2 "X-Api-Key" key)))]
    (if (hasScheme? base)
      (ok (UpstreamRequest :url base :fragment fragment :method "POST" :headers h3 :data data))
      (err (str "ValueError: unknown url type: " full))))

fn withSessionHeader clientHeaders: (List (Pair String String)) sessionHeader: String -> (List (Pair String String))
  (if (stringEmpty? sessionHeader) clientHeaders
    (match (nonEmpty (headerGet clientHeaders "X-ASL-Session"))
      ((none) clientHeaders)
      ((some sid) (headerPut clientHeaders sessionHeader sid))))

fn childEnvNames -> (List String)
  (list "PATH" "TMPDIR" "LANG" "LC_ALL" "SSL_CERT_FILE" "SSL_CERT_DIR" "CURL_CA_BUNDLE" "http_proxy" "https_proxy" "HTTP_PROXY" "HTTPS_PROXY"
        "no_proxy" "NO_PROXY" "all_proxy" "ALL_PROXY")

fn childEnv env: (Map String String) -> (List String)
  (fold (fn [(acc (List String)) (k String)] -> (List String)
          (match (mapGet env k)
            ((some v) (listAppend acc (list (str k "=" v))))
            ((none) acc)))
        (list) (childEnvNames))

fn curlArgv -> (List String)
  (list "curl" "-q" "--config" "-")

fn escapeFor b: Int64 -> String
  (cond
    ((= b 92) "\\\\")
    ((= b 34) "\\\"")
    ((= b 10) "\\n")
    ((= b 13) "\\r")
    ((= b 9) "\\t")
    ((= b 11) "\\v")
    (else ""))

fn quoteLoop s: String bs: Bytes n: Int64 i: Int64 start: Int64 acc: (List String) -> (Result String String)
  (if (>= i n)
    (ok (joinAll (listReverse (cons (slice s start n) acc))))
    (let [(b (bytesGet bs i))
          (esc (escapeFor b))]
      (cond
        ((= b 0) (err "curl config cannot carry a NUL byte"))
        ((stringEmpty? esc) (quoteLoop s bs n (+ i 1) start acc))
        (else (quoteLoop s bs n (+ i 1) (+ i 1) (cons esc (cons (slice s start i) acc)))))))

fn configLine name: String value: String -> (Result String String)
  (let [(bs (stringToBytes value))]
    (match (quoteLoop value bs (bytesLength bs) 0 0 (list))
      ((ok q) (ok (str name " = \"" q "\"\n")))
      ((err e) (err e))))

fn curlConfigLine name: String value: String -> (Result String String)
  (configLine name value)

fn collectLines xs: (List (Result String String)) acc: (List String) -> (Result String String)
  (match (listHead xs)
    ((none) (ok (joinAll (listReverse acc))))
    ((some r)
     (match r
       ((ok l) (collectLines (optionOr (listTail xs) (list)) (cons l acc)))
       ((err e) (err e)))))

fn hasHeader? hs: (List (Pair String String)) name: String -> Bool
  (listAny? (fn [(p (Pair String String))] -> Bool (= (pyLower (pairFirst p)) name)) hs)

fn ceilSeconds t: Float64 -> Int64
  (let [(i (optionOr (float64ToInt64 t) 0))
        (up (if (< (int64ToFloat64 i) t) (+ i 1) i))]
    (if (< up 1) 1 up))

fn transportLines hs: (List (Pair String String)) -> (List (Result String String))
  (list (ok (if (hasHeader? hs "accept") "" "header = \"Accept:\"\n"))
        (ok (if (hasHeader? hs "expect") "" "header = \"Expect:\"\n"))
        (ok (if (hasHeader? hs "accept-encoding") "" "header = \"Accept-Encoding: identity\"\n"))
        (ok "header = \"Connection: close\"\n"))

fn tokenByte? b: Int64 -> Bool
  (or (inRanges? b (list 48 57 65 90 97 122)) (listContains? (list 33 35 36 37 38 39 42 43 45 46 94 95 96 124 126) b))

fn bytesAll? bs: Bytes i: Int64 n: Int64 pred: (fn [Int64] -> Bool) -> Bool
  (cond
    ((>= i n) true)
    ((pred (bytesGet bs i)) (bytesAll? bs (+ i 1) n pred))
    (else false))

fn headerNameOk? name: String -> Bool
  (let [(bs (stringToBytes name))]
    (and (> (bytesLength bs) 0) (bytesAll? bs 0 (bytesLength bs) tokenByte?)))

fn noLineBreak? s: String -> Bool
  (let [(bs (stringToBytes s))]
    (bytesAll? bs 0 (bytesLength bs) (fn [(b Int64)] -> Bool (not (or (= b 10) (or (= b 13) (= b 0)))))))

fn urlOk? s: String -> Bool
  (let [(bs (stringToBytes s))]
    (bytesAll? bs 0 (bytesLength bs) (fn [(b Int64)] -> Bool (and (> b 32) (not (= b 127))))))

fn checkRequest req: UpstreamRequest -> (Result Bool String)
  (let [(badName (listAny? (fn [(p (Pair String String))] -> Bool (not (headerNameOk? (pairFirst p)))) req.headers))
        (badValue (filter (fn [(p (Pair String String))] -> Bool (not (noLineBreak? (pairSecond p)))) req.headers))]
    (cond
      ((not (urlOk? req.url)) (err "ValueError: url carries a control character or space"))
      (badName (err "ValueError: a header name is not an RFC 7230 token"))
      ((not (listEmpty? badValue)) (err (str "ValueError: header " (pairFirst (optionOr (listHead badValue) (pair "" ""))) " value carries CR, LF or NUL")))
      (else (ok true))))

fn curlConfig req: UpstreamRequest timeoutSec: Float64 caFile: (Option String) -> (Result String String)
  (curlConfigFollowing req timeoutSec caFile 0)

fn curlConfigFollowing req: UpstreamRequest timeoutSec: Float64 caFile: (Option String) maxRedirects: Int64 -> (Result String String)
  (let [(hs (filter (fn [(p (Pair String String))] -> Bool (not (= (pyLower (pairFirst p)) "connection"))) req.headers))
        (secs (stringFromInt64 (ceilSeconds timeoutSec)))
        (follow (if (> maxRedirects 0) (str "location\nmax-redirs = " (stringFromInt64 maxRedirects) "\n") ""))
        (method (if (and (> maxRedirects 0) (= req.method "POST")) (ok "") (configLine "request" req.method)))
        (fixed (list (configLine "url" req.url) (ok "proto = \"=http,https\"\n") method (ok "http1.1\n") (ok "include\n") (ok follow)
                     (ok "silent\n") (ok "no-buffer\n") (ok "show-error\n") (ok (str "connect-timeout = " secs "\n")) (ok (str "speed-time = " secs "\n"))
                     (ok "speed-limit = 1\n")))
        (headerLines (map (fn [(p (Pair String String))] -> (Result String String) (configLine "header" (str (pairFirst p) ": " (pairSecond p)))) hs))
        (tail (list (configLine "data-raw" req.data)
                    (match caFile ((some f) (configLine "cacert" f)) ((none) (ok "")))))]
    (match (checkRequest req)
      ((err e) (err e))
      ((ok _) (collectLines (listAppend fixed (listAppend headerLines (listAppend (transportLines hs) tail))) (list)))))

fn statusCode line: String -> (Option (Pair Int64 String))
  (match (stringIndexOf line " ")
    ((none) none)
    ((some i)
     (let [(rest (stringTrim (slice line i (stringLength line))))
           (sp (stringIndexOf rest " "))
           (codeText (match sp ((some k) (slice rest 0 k)) ((none) rest)))
           (reason (match sp ((some k) (stringTrim (slice rest k (stringLength rest)))) ((none) "")))]
       (match (stringToInt64 codeText)
         ((some c) (if (and (= (stringLength codeText) 3) (>= c 100)) (some (pair c reason)) none))
         ((none) none)))))

; (:m :tags (retry) :do "curl's --include prints the response headers it would otherwise discard; a line with no ':' (there should be none, but a malformed proxy is not this parser's problem to reject) is skipped rather than failing the whole response")
fn httpHeaderLinePair line: String -> (Option (Pair String String))
  (match (stringIndexOf line ":")
    ((none) none)
    ((some at) (some (pair (stringTrim (optionOr (stringSlice line 0 at) ""))
                           (stringTrim (optionOr (stringSlice line (+ at 1) (stringLength line)) ""))))))

fn httpHeaderLines block: String -> (List (Pair String String))
  (fold (fn [(acc (List (Pair String String))) (line String)] -> (List (Pair String String))
          (match (httpHeaderLinePair line) ((some p) (listAppend acc (list p))) ((none) acc)))
    (list) (stringSplit block "\r\n"))

fn afterHeaders raw: String eol: Int64 sc: (Pair Int64 String) -> (Result UpstreamResponse String)
  (let [(afterStatus (slice raw eol (stringLength raw)))]
    (match (stringIndexOf afterStatus "\r\n\r\n")
      ((none) (err "curl output header block is unterminated"))
      ((some end)
       (let [(headers (httpHeaderLines (slice afterStatus 2 end)))
             (body (slice afterStatus (+ end 4) (stringLength afterStatus)))]
         (if (or (and (>= (pairFirst sc) 100) (< (pairFirst sc) 200))
                 (and (>= (pairFirst sc) 300) (and (< (pairFirst sc) 400) (stringStartsWith? body "HTTP/"))))
           (parseCurlOutput body)
           (ok (UpstreamResponse :status (pairFirst sc) :reason (pairSecond sc) :body body :headers headers)))))))

fn parseCurlOutput raw: String -> (Result UpstreamResponse String)
  (if (not (stringStartsWith? raw "HTTP/"))
    (err "curl output has no HTTP status line")
    (match (stringIndexOf raw "\r\n")
      ((none) (err "curl output status line is unterminated"))
      ((some eol)
       (match (statusCode (slice raw 0 eol))
         ((none) (err (str "curl output status line is malformed: " (slice raw 0 eol))))
         ((some sc) (afterHeaders raw eol sc))))))

fn httpErrorText status: Int64 reason: String -> String
  (str "HTTP Error " (stringFromInt64 status) ": " reason)

fn pipeWith st: PipeState pending: String inOpen: Bool outOpen: Bool errOpen: Bool out: (List String) errText: (List String) -> PipeState
  (PipeState :pending pending :inOpen inOpen :outOpen outOpen :errOpen errOpen :out out :errText errText)

fn readyFd? ready: (List (Pair Int64 Int64)) fd: Int64 -> Bool
  (listAny? (fn [(p (Pair Int64 Int64))] -> Bool (= (pairFirst p) fd)) ready)

fn ! pumpStdin! stdinFd: Int64 st: PipeState -> (Result PipeState String)
  (if (stringEmpty? st.pending)
    (match (fdClose stdinFd)
      ((ok _) (ok (pipeWith st "" false st.outOpen st.errOpen st.out st.errText)))
      ((err e) (err (str "curl stdin close: " e))))
    (match (fdWrite stdinFd st.pending)
      ((ok k) (ok (pipeWith st (slice st.pending k (stringLength st.pending)) true st.outOpen st.errOpen st.out st.errText)))
      ((err e) (if (= e "wouldBlock") (ok st) (err (str "curl stdin write: " e))))))

fn ! pumpRead! fd: Int64 -> (Result (Option String) String)
  (match (fdRead fd 1048576)
    ((ok chunk)
     (if (stringEmpty? chunk)
       (match (fdClose fd) ((ok _) (ok none)) ((err e) (err (str "fdClose: " e))))
       (ok (some chunk))))
    ((err e) (if (= e "wouldBlock") (ok (some "")) (err e))))

fn absorbOut st: PipeState got: (Option String) -> PipeState
  (match got
    ((none) (pipeWith st st.pending st.inOpen false st.errOpen st.out st.errText))
    ((some c) (if (stringEmpty? c) st (pipeWith st st.pending st.inOpen true st.errOpen (cons c st.out) st.errText))))

fn absorbErr st: PipeState got: (Option String) -> PipeState
  (match got
    ((none) (pipeWith st st.pending st.inOpen st.outOpen false st.out st.errText))
    ((some c) (if (stringEmpty? c) st (pipeWith st st.pending st.inOpen st.outOpen true st.out (cons c st.errText)))))

fn watchSet sp: SpawnedProc st: PipeState -> (List (Pair Int64 Int64))
  (listAppend (if st.inOpen (list (pair sp.stdin 2)) (list))
              (listAppend (if st.outOpen (list (pair sp.stdout 1)) (list))
                          (if st.errOpen (list (pair sp.stderr 1)) (list))))

; (:m :ref HUB-HANG-AFTER-CUT :do "the pipe state after the pump together with the error if one stopped it: a step that fails after an earlier step closed its end still reports that end closed, and a failed close counts as closed, so the abort that follows never closes a number twice")
fn closeFailed? e: String -> Bool
  (or (stringContains? e "close:") (stringContains? e "fdClose:"))

fn ! pumpReadyFds! stdinFd: Int64 stdoutFd: Int64 stderrFd: Int64 st: PipeState ready: (List (Pair Int64 Int64)) -> (Pair PipeState (Option String))
  (match (if (and st.inOpen (readyFd? ready stdinFd)) (pumpStdin! stdinFd st) (ok st))
    ((err e) (pair (if (closeFailed? e) (pipeWith st st.pending false st.outOpen st.errOpen st.out st.errText) st) (some e)))
    ((ok s1)
     (match (if (and s1.outOpen (readyFd? ready stdoutFd)) (pumpRead! stdoutFd) (ok (some "")))
       ((err e) (pair (if (closeFailed? e) (pipeWith s1 s1.pending s1.inOpen false s1.errOpen s1.out s1.errText) s1) (some (str "curl stdout read: " e))))
       ((ok o)
        (let [(s2 (absorbOut s1 o))]
          (match (if (and s2.errOpen (readyFd? ready stderrFd)) (pumpRead! stderrFd) (ok (some "")))
            ((err e) (pair (if (closeFailed? e) (pipeWith s2 s2.pending s2.inOpen s2.outOpen false s2.out s2.errText) s2) (some (str "curl stderr read: " e))))
            ((ok r) (pair (absorbErr s2 r) none))))))))

fn ! pumpReady! sp: SpawnedProc st: PipeState ready: (List (Pair Int64 Int64)) -> (Pair PipeState (Option String))
  (pumpReadyFds! sp.stdin sp.stdout sp.stderr st ready)

; (:m :ref HUB-HANG-AFTER-CUT :do "closes only the pipe ends the call's PipeState still holds open: pumpStdin! and pumpRead! already closed the others, and closing such a number again closes whatever concurrent call was handed it meanwhile, so one cut call broke its neighbours' stdin (curl stdin write/close badFd, curl exit 2 no URL) and left the reactor unable to finish them")
fn ! closeOpen! sp: SpawnedProc st: PipeState -> Bool
  (do
    (if st.inOpen (ok? (fdClose sp.stdin)) true)
    (if st.outOpen (ok? (fdClose sp.stdout)) true)
    (if st.errOpen (ok? (fdClose sp.stderr)) true)
    true)

fn curlOutcome code: Int64 out: String errText: String -> (Result UpstreamResponse UpstreamFailure)
  (if (!= code 0)
    (err (transportFailure code errText))
    (match (parseCurlOutput out)
      ((err e) (err (protocolFailure e)))
      ((ok resp)
       (if (and (>= resp.status 200) (< resp.status 300))
         (ok resp)
         (err (httpFailure resp.status resp.reason resp.body resp.headers))))))

fn ! finishCurl! sp: SpawnedProc st: PipeState -> (Result UpstreamResponse UpstreamFailure)
  (match (procWaitPid sp.pid false)
    ((err e) (err (protocolFailure (str "curl wait: " e))))
    ((ok status)
     (match status
       ((none) (err (protocolFailure "curl wait returned no status")))
       ((some code) (curlOutcome code (joinAll (listReverse st.out)) (joinAll (listReverse st.errText)))))))

fn ! upstreamCallStart! req: UpstreamRequest env: (Map String String) timeoutSec: Float64 -> (Result UpstreamCall UpstreamFailure)
  (upstreamCallStartFollowing! req env timeoutSec 0)

fn ! upstreamCallStartFollowing! req: UpstreamRequest env: (Map String String) timeoutSec: Float64 maxRedirects: Int64 -> (Result UpstreamCall UpstreamFailure)
  (match (curlConfigFollowing req timeoutSec (nonEmpty (mapGet env "SSL_CERT_FILE")) maxRedirects)
    ((err e) (err (protocolFailure e)))
    ((ok cfg)
     (match (procSpawnv (curlArgv) (none) (some (childEnv env)))
       ((err e) (err (toolAbsent "curl" (if (= e "notFound") "curl is not on PATH" e))))
       ((ok sp)
        (match (fdNonBlocking sp.stdin true)
          ((err e) (do (upstreamCallAbort! (UpstreamCall :process sp :pipe (PipeState :pending "" :inOpen true :outOpen true :errOpen true :out (list) :errText (list)) :firstByteMs 0))
                     (err (protocolFailure (str "curl stdin nonblocking: " e)))))
          ((ok _) (ok (UpstreamCall :process sp :pipe (PipeState :pending cfg :inOpen true :outOpen true :errOpen true :out (list) :errText (list)) :firstByteMs 0))))))))

; (:m :ref GW-SLOW-STREAM :do "the reactor's first-byte guard: startMs plus sec is the wall-clock ms by which curl must have written any stdout byte (headers or a stream chunk); sec 0.0 sets no deadline. The text is what chat.asl matches to note the attempt firstByteTimeout")
fn firstByteDeadlineText -> String
  "firstByteTimeout: no response bytes within the first-byte deadline"

fn noCallDeadlines -> CallDeadlines
  (CallDeadlines :firstByteSec 0.0 :idleSec 0.0)

; (:m :ref TLE-2-PROVIDER-WAIT :do "the reactor's stream stall guard: a call that gave bytes and then none for idleMs is aborted with this text, which chat.asl matches to note the attempt idleTimeout")
fn idleDeadlineText -> String
  "idleTimeout: the response stream gave no bytes within the idle deadline"

; (:m :ref STALL-FIRST-BYTE :do "the text of a non-stream call cut for sending no byte within its first-byte limit: stall: no first byte in Ns from <provider>; stallDeadlinePrefix is what chat.asl matches to note the attempt stall, a class distinct from the stream rows firstByteTimeout")
fn stallDeadlinePrefix -> String
  "stall: no first byte in "

fn stallDeadlineText provider: String sec: Int64 -> String
  (str (stallDeadlinePrefix) (stringFromInt64 sec) "s from " provider)

fn idleExpired? idleMs: Int64 lastByteMs: Int64 gotBytes: Bool nowMs: Int64 -> Bool
  (and (> idleMs 0) (and gotBytes (>= nowMs (+ lastByteMs idleMs))))

fn idleWaitMs idleMs: Int64 lastByteMs: Int64 gotBytes: Bool nowMs: Int64 -> (Option Int64)
  (if (and (> idleMs 0) gotBytes) (some (max 0 (- (+ lastByteMs idleMs) nowMs))) none)

fn firstByteDeadlineAt startMs: Int64 sec: Float64 -> Int64
  (if (> sec 0.0) (+ startMs (ceilMs sec)) 0)

fn firstByteExpired? deadlineMs: Int64 gotBytes: Bool nowMs: Int64 -> Bool
  (and (> deadlineMs 0) (and (not gotBytes) (>= nowMs deadlineMs)))

fn firstByteWaitMs deadlineMs: Int64 gotBytes: Bool nowMs: Int64 -> (Option Int64)
  (if (and (> deadlineMs 0) (not gotBytes)) (some (max 0 (- deadlineMs nowMs))) none)

fn upstreamCallWithFirstByte call: UpstreamCall startMs: Int64 sec: Float64 -> UpstreamCall
  (with call :firstByteMs (firstByteDeadlineAt startMs sec))

fn upstreamCallFirstByteExpired? call: UpstreamCall nowMs: Int64 -> Bool
  (firstByteExpired? call.firstByteMs (not (listEmpty? call.pipe.out)) nowMs)

fn upstreamCallFirstByteWaitMs call: UpstreamCall nowMs: Int64 -> (Option Int64)
  (firstByteWaitMs call.firstByteMs (not (listEmpty? call.pipe.out)) nowMs)

fn upstreamCallWithDeadlines call: UpstreamCall startMs: Int64 d: CallDeadlines -> UpstreamCall
  (with call :firstByteMs (firstByteDeadlineAt startMs d.firstByteSec) :idleMs (if (> d.idleSec 0.0) (ceilMs d.idleSec) 0) :lastByteMs startMs :reasonCapChars d.reasoningCapChars)

; (:m :ref GW-EMPTY-FAST :do "the text of a stream call the reactor cut because it spent its reasoning bound with no content; chat.asl matches it to retry the call at once without reasoning effort")
fn reasoningRunawayText -> String
  "reasoningRunaway: the stream spent its reasoning bound with no content"

fn upstreamCallOutBytes call: UpstreamCall -> Int64
  (fold (fn [(n Int64) (c String)] -> Int64 (+ n (stringLength c))) 0 call.pipe.out)

; (:m :ref REASONING-CUT-SILENT :do "when to look, not whether to cut: raw stdout bytes (status line, headers, one JSON wrapper per token) are never fewer than the reasoning chars they carry, so below the bound in bytes there is nothing to judge; the verdict compares the folded reasoning text, streamJudge")
fn upstreamCallReasonCheckDue? call: UpstreamCall -> Bool
  (and (> call.reasonCapChars 0) (>= (upstreamCallOutBytes call) (max call.reasonCapChars call.reasonNextBytes)))

; (:m :ref REASONING-CUT-SILENT :do "after a look that left the stream undecided: the next look comes when the bound could be met (every byte adds at most one reasoning char) and not before an eighth more bytes arrived, so a long undecided stream is parsed a bounded number of times instead of on every pump")
fn upstreamCallAfterLook call: UpstreamCall reasoningChars: Int64 -> UpstreamCall
  (let [(bytes (upstreamCallOutBytes call))]
    (with call :reasonNextBytes (+ bytes (max (- call.reasonCapChars reasoningChars) (/ bytes 8)))))

; (:m :ref TLE-2-PROVIDER-WAIT :do "after a pump: stdout was readable this turn, so the idle clock restarts; an end of stream closes the call and needs no clock")
fn upstreamCallProgress call: UpstreamCall ready: (List (Pair Int64 Int64)) nowMs: Int64 -> UpstreamCall
  (if (readyFd? ready call.process.stdout) (with call :lastByteMs nowMs) call)

fn upstreamCallIdleExpired? call: UpstreamCall nowMs: Int64 -> Bool
  (idleExpired? call.idleMs call.lastByteMs (not (listEmpty? call.pipe.out)) nowMs)

; (:m :ref TLE-2-PROVIDER-WAIT :do "when the reactor must look at this call again with no fd ready: the first-byte deadline before any byte, the idle deadline after")
fn upstreamCallDeadlineWaitMs call: UpstreamCall nowMs: Int64 -> (Option Int64)
  (match (upstreamCallFirstByteWaitMs call nowMs)
    ((some w) (some w))
    ((none) (idleWaitMs call.idleMs call.lastByteMs (not (listEmpty? call.pipe.out)) nowMs)))

fn upstreamCallWatch call: UpstreamCall -> (List (Pair Int64 Int64))
  (watchSet call.process call.pipe)

fn upstreamCallOpen? call: UpstreamCall -> Bool
  (let [(st call.pipe)]
    (or st.inOpen (or st.outOpen st.errOpen)))

fn ! upstreamCallAbort! call: UpstreamCall -> Bool
  (let [(sp call.process)]
    (do
      (closeOpen! sp call.pipe)
      (procKill (- 0 sp.pid) "SIGKILL")
      (procWaitPid sp.pid false)
      true))

fn ! upstreamCallPump! call: UpstreamCall ready: (List (Pair Int64 Int64)) -> (Result UpstreamCall UpstreamFailure)
  (let [(r (pumpReady! call.process call.pipe ready))]
    (match (pairSecond r)
      ((some e) (do (upstreamCallAbort! (with call :pipe (pairFirst r))) (err (protocolFailure e))))
      ((none) (ok (with call :pipe (pairFirst r))))))

fn ! upstreamCallFinish! call: UpstreamCall -> (Result UpstreamResponse UpstreamFailure)
  (finishCurl! call.process call.pipe)

; (:m :tags (retry) :do "GW-RETRY-OCGO-HANG: curl's own stall guard (curlConfigFollowing's speed-time/speed-limit) uses speed-time == the full per-attempt timeoutSec, so a provider that accepts the connection and sends zero bytes is invisible to curl until the ENTIRE timeout elapses -- e.g. 900s for a reasoning model's :timeoutSec -- well past any bench or outer caller's own deadline, and nothing is logged while fdPoll blocks (-1, no bound of its own). A separate, shorter first-byte deadline, never longer than the attempt's own timeout, fails fast on a totally silent connection and reports it as (transportFailure 28 ...), the exact shape failureReply already maps to httpRaised true (curl's own CURLE_OPERATION_TIMEDOUT exit code), so the existing :retry policy (retryableRaised? treats a timeout flag as always retryable) picks it up with no further changes. Once any byte of the response has arrived, curl's own speed-limit governs the rest -- this deadline only guards the silent-from-the-start case. configuredFirstByteSec is the caller's resolved :firstByteSec from the gateway config (model override, else provider default); 0.0 means neither set one, in which case 60s is the floor default -- never a bare literal at the call site")
fn firstByteCapSec timeoutSec: Float64 configuredFirstByteSec: Float64 -> Float64
  (let [(wanted (if (> configuredFirstByteSec 0.0) configuredFirstByteSec 60.0))]
    (pyMin timeoutSec wanted))

fn ! upstreamCallLoop! call: UpstreamCall firstByteDeadline: Float64 -> (Result UpstreamResponse UpstreamFailure)
  (if (not (upstreamCallOpen? call))
    (upstreamCallFinish! call)
    (if (not (listEmpty? call.pipe.out))
      (match (fdPoll (upstreamCallWatch call) -1)
        ((err e) (do (upstreamCallAbort! call) (err (protocolFailure (str "curl pipe poll: " e)))))
        ((ok ready)
         (match (upstreamCallPump! call ready)
           ((err e) (err e))
           ((ok next) (upstreamCallLoop! next firstByteDeadline)))))
      (let [(remainSec (- firstByteDeadline (wallSeconds!)))]
        (if (<= remainSec 0.0)
          (do (upstreamCallAbort! call) (err (transportFailure 28 (firstByteDeadlineText))))
          (match (fdPoll (upstreamCallWatch call) (ceilMs remainSec))
            ((err e) (do (upstreamCallAbort! call) (err (protocolFailure (str "curl pipe poll: " e)))))
            ((ok ready)
             (match (upstreamCallPump! call ready)
               ((err e) (err e))
               ((ok next) (upstreamCallLoop! next firstByteDeadline)))))))))

fn ! callUpstream! req: UpstreamRequest env: (Map String String) timeoutSec: Float64 configuredFirstByteSec: Float64 -> (Result UpstreamResponse UpstreamFailure)
  (match (upstreamCallStart! req env timeoutSec)
    ((err e) (err e))
    ((ok call) (upstreamCallLoop! call (+ (wallSeconds!) (firstByteCapSec timeoutSec configuredFirstByteSec)))))
