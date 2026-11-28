(module asl/packages/asl-lint/tests/loudLintTest
  :x [runTests RunTests]
  :i [(asl/packages/asl-lint/src/loud :a ld)
      (asl/packages/asl-lint/src/perf :a pl)
      (asl/packages/asl-lint/src/perfMain :a pm)])

; (:m :ref LINT-LOUD :do "each loud rule hits its positive fixture at the right line and stays silent on its negatives; a marker comment suppresses; the loud rows page through the shared listing with their own severity names")

fn count src: String rule: String -> Int64
  (listLength (filter (fn [(h pl/PerfHit)] -> Bool (= h.rule rule)) (ld/lintLoud src)))

fn lineOf src: String rule: String -> Int64
  (match (listHead (filter (fn [(h pl/PerfHit)] -> Bool (= h.rule rule)) (ld/lintLoud src)))
    ((some h) (pairFirst (pl/lineColOf src h.offset)))
    ((none) -1))

fn errPos -> String
  "fn load p: String -> String\n  (match (fileReadString p)\n    ((ok t) t)\n    ((err _) \"\"))\n"

fn errPosDir -> String
  "fn names d: String -> (List String)\n  (match (dirList d)\n    ((ok xs) xs)\n    ((err _) (list)))\n"

fn errPrints -> String
  "fn load p: String -> String\n  (match (fileReadString p)\n    ((ok t) t)\n    ((err e) (do (eprintln e) \"\")))\n"

fn errPropagates -> String
  "fn load p: String -> (Result String String)\n  (match (fileReadString p)\n    ((ok t) (ok t))\n    ((err e) (err e)))\n"

fn errUsesBound -> String
  "fn load p: String -> String\n  (match (fileReadString p)\n    ((ok t) t)\n    ((err e) (str \"failed: \" e)))\n"

fn errNotIo -> String
  "fn num s: String -> Int64\n  (match (stringToInt64 s)\n    ((some n) n)\n    ((none) 0))\n"

fn defPos -> String
  "fn load p: String -> String\n  (resultOr (fileReadString p) \"\")\n"

fn defNeg -> String
  "fn first xs: (List Int64) -> Int64\n  (optionOr (listHead xs) 0)\n"

fn fbPos -> String
  "fn mode dir: String -> (Result String String)\n  (match (rcModeIn! dir \"notrace\")\n    ((ok m) (ok m))\n    ((err _) (ok \"0\")))\n"

fn fbNeg -> String
  "fn mode dir: String -> (Result String String)\n  (match (rcModeIn! dir \"notrace\")\n    ((ok m) (ok m))\n    ((err e) (do (eprintln e) (ok \"0\"))))\n"

fn fbNegLookup -> String
  "fn pick m: String -> String\n  (match (modEnum m \"e\")\n    ((some x) x)\n    ((none) \"\"))\n"

fn fbNegAbsent -> String
  "fn row d: String -> String\n  (match (configured! d \":x\")\n    ((some w) (some w))\n    ((none) \"d\"))\n"

fn errPassesAbsence -> String
  "fn first p: String -> (Option String)\n  (match (parseField p \"x\")\n    ((some t) (some t))\n    ((none) none))\n"

fn valuePos -> String
  "fn cap d: String -> Int64\n  (match (configured! d \":cap\")\n    ((some w) (optionOr (capValue w) 5))\n    ((none) 5))\n"

fn cacheNegWrite -> String
  "fn cacheSave! path: String text: String -> Bool\n  (ok? (fileWrite path text))\n"

fn cacheNegHint -> String
  "fn cacheHints name: String -> String\n  (str name \"x\")\n"

fn cacheNegPred -> String
  "fn cacheHit? name: String -> Bool\n  (= name \"a\")\n"

fn cacheNegOpaque -> String
  "fn memoGet! dir: String key: String -> (Option String)\n  (mapGet (memoMap dir) key)\n"

fn cachePos -> String
  "fn cachedParse path: String -> Int64\n  (optionOr (mapGet (cacheMap) path) 0)\n"

fn cacheHashed -> String
  "fn cachedParse path: String -> Int64\n  (let [(h (sha256 path))] (optionOr (mapGet (cacheMap) h) 0))\n"

fn cacheNotNamed -> String
  "fn parse path: String -> Int64\n  (optionOr (mapGet (tableMap) path) 0)\n"

fn cacheNoKey -> String
  "fn cacheSize n: Int64 -> Int64\n  (+ n 1)\n"

fn casePos -> String
  "fn kind cmd: String -> Int64\n  (cond\n    ((= cmd \"a\") 1)\n    ((= cmd \"b\") 2)\n    ((= cmd \"c\") 3)\n    (else 0))\n"

fn caseFew -> String
  "fn kind cmd: String -> Int64\n  (cond\n    ((= cmd \"a\") 1)\n    ((= cmd \"b\") 2)\n    (else 0))\n"

fn caseErr -> String
  "fn kind cmd: String -> (Result Int64 String)\n  (cond\n    ((= cmd \"a\") (ok 1))\n    ((= cmd \"b\") (ok 2))\n    ((= cmd \"c\") (ok 3))\n    (else (err \"unknown\")))\n"

fn matchPos -> String
  "fn kind x: Foo -> Int64\n  (match x\n    ((a) 1)\n    ((b) 2)\n    ((c) 3)\n    (_ 0))\n"

fn matchErr -> String
  "fn kind x: Foo -> (Result Int64 String)\n  (match x\n    ((a) (ok 1))\n    ((b) (ok 2))\n    ((c) (ok 3))\n    (_ (err \"unknown\")))\n"

; (:m :ref PERF-REPORT-FIX :do "fixtures of the tightened rules that must stay hits: an error text built and discarded, a config-lookup fn whose integer parse falls back to a default, an optionOr over a config match, and a reader that answers none for an unreadable file")
fn errMentionThrown -> String
  "fn load p: String -> String\n  (match (fileReadString p)\n    ((ok t) t)\n    ((err e) (do (str e) \"\")))\n"

fn confParseDefault -> String
  "fn graceFor! d: String -> Int64\n  (match (configured! d \":g\")\n    ((some w) (match (stringToInt64 w)\n                ((some n) n)\n                ((none) 10)))\n    ((none) 10)))\n"

fn confParseNoConfig -> String
  "fn graceFor w: String -> Int64\n  (match (stringToInt64 w)\n    ((some n) n)\n    ((none) 10))\n"

fn confMatchDefault -> String
  "fn ageFor! d: String -> Int64\n  (optionOr (match (configured! d \":a\") ((some w) (ageValue w)) ((none) (none))) 60)\n"

fn readerNone -> String
  "fn hasBad! p: String -> (Option String)\n  (match (readText! p)\n    ((none) (none))\n    ((some t) (some t)))\n"

fn helperLocal -> String
  "fn emit m: String -> Bool\n  (do (eprintln m) true)\n\nfn load p: String -> String\n  (match (fileReadString p)\n    ((ok t) t)\n    ((err e) (do (emit e) \"\")))\n"

fn helperNamed -> String
  "fn load p: String -> String\n  (match (fileReadString p)\n    ((ok t) t)\n    ((err e) (do (logLine! e) \"\")))\n"

fn helperFd2 -> String
  "fn load p: String -> String\n  (match (fileReadString p)\n    ((ok t) t)\n    ((err e) (do (writeAll! 2 e) \"\")))\n"

fn helperFd1 -> String
  "fn load p: String -> String\n  (match (fileReadString p)\n    ((ok t) t)\n    ((err e) (do (writeAll! 1 e) \"\")))\n"

fn helperErrOnly -> String
  "fn wrap e: String -> (Result String String)\n  (err e)\n\nfn load p: String -> String\n  (match (fileReadString p)\n    ((ok t) t)\n    ((err e) (do (wrap e) \"\")))\n"

fn ! testHelpers -> Bool
  (do (assert (= (count (helperLocal) "silentErrArm") 0) "an arm printing through a same-file helper is not a hit")
      (assert (= (count (helperNamed) "silentErrArm") 0) "logLine! prints")
      (assert (= (count (helperFd2) "silentErrArm") 0) "writeAll! to fd 2 prints")
      (assert (= (count (helperFd1) "silentErrArm") 1) "writeAll! to fd 1 is not an error print")
      (assert (= (count (helperErrOnly) "silentErrArm") 1) "a helper that only builds an err value does not print")
      (assert (= (count (errMentionThrown) "silentErrArm") 1) "a built and discarded text is still a hit")
      true)

fn ! testTightened -> Bool
  (do (assert (= (count (errMentionThrown) "silentErrArm") 1) "an error text built and thrown away is still silent")
      (assert (= (count (confParseDefault) "fallbackNoPrint") 1) "a config fn whose integer parse defaults silently is reported")
      (assert (= (count (confParseNoConfig) "fallbackNoPrint") 0) "the same parse outside a config fn is not")
      (assert (= (count (confMatchDefault) "silentDefault") 1) "optionOr over a config match is reported")
      (assert (= (count (readerNone) "silentErrArm") 1) "an unreadable file answered as none is reported")
      true)

fn ! testErrArm -> Bool
  (do (assert (= (count (errPos) "silentErrArm") 1) "silentErrArm fires on an err arm of fileReadString that returns a default")
      (assert (= (lineOf (errPos) "silentErrArm") 4) "silentErrArm points at the arm line")
      (assert (= (count (errPosDir) "silentErrArm") 1) "silentErrArm covers dirList")
      (assert (= (count (errPrints) "silentErrArm") 0) "an arm that prints is loud")
      (assert (= (count (errPropagates) "silentErrArm") 0) "an arm that returns err propagates")
      (assert (= (count (errUsesBound) "silentErrArm") 0) "an arm that uses the error text is not silent")
      (assert (= (count (errNotIo) "silentErrArm") 0) "a none arm of a plain string parse is not an IO failure")
      (assert (= (count (errPassesAbsence) "silentErrArm") 0) "a none arm returning none passes the absence on")
      (assert (= (count (errPassesAbsence) "fallbackNoPrint") 0) "and is not a config fallback")
      true)

fn ! testDefault -> Bool
  (do (assert (= (count (defPos) "silentDefault") 1) "silentDefault fires on resultOr over fileReadString")
      (assert (= (lineOf (defPos) "silentDefault") 2) "silentDefault reports line 2")
      (assert (= (count (defNeg) "silentDefault") 0) "optionOr over listHead is not an IO swallow")
      true)

fn ! testFallback -> Bool
  (do (assert (= (count (fbPos) "fallbackNoPrint") 1) "fallbackNoPrint fires on a mode lookup whose err arm picks a value silently")
      (assert (= (count (fbPos) "silentErrArm") 0) "the mode fallback is reported once, as fallbackNoPrint")
      (assert (= (count (fbNeg) "fallbackNoPrint") 0) "a fallback that prints is loud")
      (assert (= (count (fbNegLookup) "fallbackNoPrint") 0) "a pure lookup named modEnum is not a mode lookup")
      (assert (= (count (fbNegAbsent) "fallbackNoPrint") 0) "an absent config row defaulting is by design, only an err arm is a failure fallback")
      (assert (= (count (valuePos) "silentDefault") 1) "an invalid configured value turned into a default by optionOr is reported")
      true)

fn ! testCache -> Bool
  (do (assert (= (count (cachePos) "unkeyedCache") 1) "unkeyedCache fires on a path-keyed cache fn with no content stamp")
      (assert (= (lineOf (cachePos) "unkeyedCache") 1) "unkeyedCache points at the fn")
      (assert (= (count (cacheHashed) "unkeyedCache") 0) "a hash in the body keys the cache")
      (assert (= (count (cacheNotNamed) "unkeyedCache") 0) "a fn not named cache or memo is not a cache")
      (assert (= (count (cacheNegWrite) "unkeyedCache") 0) "a cache writer does not serve entries")
      (assert (= (count (cacheNegHint) "unkeyedCache") 0) "a cache hint builder is not a cache")
      (assert (= (count (cacheNegPred) "unkeyedCache") 0) "a cache predicate does not serve entries")
      (assert (= (count (cacheNegOpaque) "unkeyedCache") 0) "a key and dir param is an opaque caller key")
      (assert (= (count (cacheNoKey) "unkeyedCache") 0) "a cache fn without a path or name param is not path keyed")
      true)

fn ! testCases -> Bool
  (do (assert (= (count (casePos) "unknownCaseValue") 1) "unknownCaseValue fires on a three-way string dispatch whose else is a literal")
      (assert (= (lineOf (casePos) "unknownCaseValue") 6) "it points at the else clause")
      (assert (= (count (caseFew) "unknownCaseValue") 0) "two cases are not a dispatch table")
      (assert (= (count (caseErr) "unknownCaseValue") 0) "an else that returns err is loud")
      (assert (= (count (matchPos) "unknownCaseValue") 1) "unknownCaseValue fires on a match with a wildcard literal")
      (assert (= (count (matchErr) "unknownCaseValue") 0) "a wildcard that returns err is loud")
      true)

fn cacheNamedInput -> String
  "fn inputCache path: String -> Int64\n  (optionOr (mapGet (cacheMap) path) 0)\n"

fn cacheNamedPath -> String
  "fn pathCache path: String -> Int64\n  (optionOr (mapGet (cacheMap) path) 0)\n"

fn cacheLocator -> String
  "fn cachePath name: String -> Int64\n  (optionOr (mapGet (cacheMap) name) 0)\n"

fn ! testSuppress -> Bool
  (let [(plain (map (fn [(h pl/PerfHit)] -> Bool h.supp) (ld/lintLoud (defPos))))
        (marked (map (fn [(h pl/PerfHit)] -> Bool h.supp) (ld/lintLoud (str "; (:m :loud ok :do \"missing file means default config\")\n" (defPos)))))
        (bare (map (fn [(h pl/PerfHit)] -> Bool h.supp) (ld/lintLoud (str "; (:m :loud ok)\n" (defPos)))))
        (row (match (listHead (ld/lintLoud (str "; (:m :loud ok :do \"x\")\n" (defPos)))) ((some h) (ld/loudRow "f.asl" "" h)) ((none) "")))]
    (do (assert (= plain (list false)) "an unmarked fn is listed")
        (assert (= bare (list false)) "a marker without a :do reason does not suppress")
        (assert (= (count (cacheNamedInput) "unkeyedCache") 1) "inputCache is a cache read, not a put")
        (assert (= (count (cacheNamedPath) "unkeyedCache") 1) "pathCache is a cache read, not a locator")
        (assert (= (count (cacheLocator) "unkeyedCache") 0) "cachePath locates a cache and serves nothing")
        (assert (= marked (list true)) "a loud ok marker above the fn suppresses its hit")
        (assert (stringContains? row " :supp true") "the row carries :supp true")
        true))

fn ! testListing -> Bool
  (let [(srcs (list (errPos) (defPos) (fbPos) (cachePos) (casePos)))
        (rows (pm/sortRows (fold (fn [(acc (List String)) (s String)] -> (List String)
                                   (listAppend acc (map (fn [(h pl/PerfHit)] -> String (ld/loudRow "f.asl" s h)) (ld/lintLoud s))))
                                 (list) srcs)))
        (o (pm/Opts :kind "loud" :group "site" :hotFile "" :hot (list) :top 2 :page 1 :rule "" :pathPart "" :minSev 0 :out "" :from "" :tests false :strict false :paths (list)))
        (page1 (pm/render rows o "F"))
        (high (pm/render rows (with (with o :top 20) :minSev 3) "F"))
        (one (pm/render rows (with (with o :top 20) :rule "unkeyedCache") "F"))
        (footer (optionOr (listLast page1) ""))]
    (do (assert (= (listLength rows) 5) "five fixtures give five rows")
        (assert (stringStartsWith? footer "(:loudLint :shown 2 :total 5 :page 1 :pages 3 :hidden 0 :byRule ((silentErrArm 1) (silentDefault 1) (fallbackNoPrint 1) (unkeyedCache 1) (unknownCaseValue 1))") (str "loud footer: " footer))
        (assert (stringContains? footer ":next \"asl lint --loud --from F --page 2 --group site --top 2\"") "next names the loud verb")
        (assert (= (listLength (filter (fn [(r String)] -> Bool (stringStartsWith? r "(:loudLint :rule ")) page1)) 2) "page rows are loud rows")
        (assert (stringContains? (optionOr (listHead page1) "") ":sev high") "high severity rows lead")
        (assert (stringContains? (optionOr (listLast high) "") ":total 2 ") "--min-severity 3 keeps the two high rules")
        (assert (stringContains? (optionOr (listLast one) "") ":total 1 ") "--rule is exact")
        (assert (stringContains? (optionOr (listHead (pm/render rows (with (with o :top 20) :group "fn") "F")) "") ":sev high") "grouped loud rows keep the loud severity names")
        true))

fn condWith dflt: String -> String
  (str "fn kind cmd: String -> Int64\n  (cond\n    ((= cmd \"a\") 1)\n    ((= cmd \"b\") 2)\n    ((= cmd \"c\") 3)\n    (else " dflt "))\n")

fn errWith body: String -> String
  (str "fn load p: String -> Int64\n  (match (fileReadString p)\n    ((ok t) 1)\n    ((err _) " body "))\n")

fn ! testLiterals -> Bool
  (let [(lit (fn [(d String)] -> Int64 (count (condWith d) "unknownCaseValue")))]
    (do (assert (= (lit "0") 1) "an int default is a literal")
        (assert (= (lit "\"none\"") 1) "a string default is a literal")
        (assert (= (lit "1.5") 1) "a float default is a literal")
        (assert (= (lit "true") 1) "true is a literal")
        (assert (= (lit "false") 1) "false is a literal")
        (assert (= (lit "(list)") 1) "an empty list is a literal")
        (assert (= (lit "(none)") 1) "none is a literal")
        (assert (= (lit "(ok 1)") 1) "ok of a literal is a literal")
        (assert (= (lit "()") 1) "unit is a literal")
        (assert (= (lit "(foo 1)") 0) "a call is not a literal")
        (assert (= (lit "cmd") 0) "a symbol is not a literal")
        (assert (= (lit "(ok cmd)") 0) "ok of a symbol is not a literal")
        (assert (= (lit "(list 1)") 0) "a non-empty list is not a literal")
        true))

fn ! testOutputHeads -> Bool
  (let [(silent (fn [(b String)] -> Int64 (count (errWith b) "silentErrArm")))]
    (do (assert (= (silent "(do (fooBar \"x\") 0)") 1) "control: an unrelated call leaves the arm silent")
        (assert (= (silent "(do (println \"x\") 0)") 0) "println is output")
        (assert (= (silent "(do (eprintln \"x\") 0)") 0) "eprintln is output")
        (assert (= (silent "(do (print \"x\") 0)") 0) "print is output")
        (assert (= (silent "(do (assert false \"x\") 0)") 0) "assert is output")
        (assert (= (silent "(do (sys/say! \"x\") 0)") 0) "say! is output")
        (assert (= (silent "(do (sys/sayErr! \"x\") 0)") 0) "sayErr! is output")
        (assert (= (silent "(do (warnUser \"x\") 0)") 0) "warn calls are output")
        (assert (= (silent "(do (reportFail \"x\") 0)") 0) "report calls are output")
        (assert (= (silent "(do (noteIt \"x\") 0)") 0) "note calls are output")
        (assert (= (silent "(err \"x\")") 0) "err propagates")
        (assert (= (silent "(trap \"x\")") 0) "trap is output")
        (assert (= (silent "(do (str \"x\") 0)") 1) "a built and discarded string is not output")
        true))

fn ! runTests -> Bool
  (do (assert (testHelpers) "helper printing arms")
      (assert (testTightened) "tightened rules")
      (assert (testLiterals) "literal bodies")
      (assert (testOutputHeads) "output heads")
      (assert (testErrArm) "silentErrArm")
      (assert (testDefault) "silentDefault")
      (assert (testFallback) "fallbackNoPrint")
      (assert (testCache) "unkeyedCache")
      (assert (testCases) "unknownCaseValue")
      (assert (testSuppress) "suppression")
      (assert (testListing) "listing")
      true)

fn ! RunTests -> Bool
  (runTests)
