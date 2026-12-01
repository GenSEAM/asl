(module aslAgent/grounding
  :x [cardSources cardRuleAnchors cardTypeAnchors cardSigNames cardExamples sigLine cardItems languageText! languageRules typeRules libExample aslCard! wantsAslCard mentionsAsl aslCardCompact toolCard toolCardCapped toolLookup namesAfter toolCapTokens toolErrNames toolWrongNames errorCounts rankedBuiltins tokensOf
      rejectedReceipts rejectHints lastGot hintCodes]
  :i [(aslAgent/core :a c) (asl-json/json :a j) (asl-checker/types :a ty)])

; (:m :ref LEON-ASL-GROUNDING :do "a model with no ASL priors gets the language from the workspace's own sources: rule sentences cut by anchor from the tools.asn language topic and code cut by symbol from the canonical examples, shown as the write steps Leon parses; nothing here restates the language in its own words")

; (:m :ref LEON-CARD-TUNE :do "CAL ensemble-20261028: free writers fail by using an Option as a String, so the card leads with the type sentences, the checker's own signatures of the Option- and Result-returning builtins, and one checked expression per type rule; shape rules and the record example (schema construction naming every field, with) follow")
; (:m :ref LEON-TOOL-CARD :do "the card's :sigs row carries the builtins this repo calls most (counted over asl/packages/*/src, kept only when ty/builtinSig returns some) so a model stops guessing names, and a :lookup row says ASL is not on the web: a repo name comes from (:step :op query :in code), a builtin from (:step :op help) or types.asl#builtinSig")
fn cardSources -> (List String)
  (list "asl/grammar/tools.asn" "asl/grammar/examples/record.asl" "asl/packages/asl-checker/src/types.asl#builtinSig")

fn cardTypeAnchors -> (List String)
  (list "There is no nil" "Int and Float never mix" "Conditions, and, or, not")

fn cardRuleAnchors -> (List String)
  (list "An ASL file is a module header" "A function is a bare line" "(let [(a 1)" "(with x :k v)" "A test exports runTests")

fn cardSigNames -> (List String)
  (list "optionOr" "pair" "listAppend" "pairFirst" "cons" "pairSecond" "map" "stringLength" "listHead" "stringEmpty?" "listLength" "stringFromInt64" "listEmpty?" "fold" "stringStartsWith?" "filter" "bytesGet" "stringSlice" "listTail" "listGet" "stringJoin" "stringContains?" "listReverse" "listContains?" "stringReplace" "stringTrim" "mapGet" "stringSplit" "mapSet" "mapEmpty" "stringIndexOf" "stringToBytes" "bytesLength" "some?" "stringEndsWith?" "listAny?" "stringToInt64" "mod" "fileReadString" "resultOr" "max" "mapHas?" "envGet" "bytesSet" "min" "int64ToFloat64" "listDrop" "listTake" "stringLower" "listSlice" "fdClose" "pathRemove" "ok?" "stringChars" "fileExists?" "fileWrite" "bytesAlloc" "listAll?" "monotonicNs" "mapKeys" "none?" "realPath" "println" "fileStat" "dirCreate" "listLast" "procSelf" "eprintln" "nowNs" "stringConcat" "listFlatMap" "stringLines" "charCode" "dirList" "listSort" "stringFromFloat64" "listSortBy" "float64ToInt64" "stringToFloat64" "pathRename" "bytesSha256" "mapValues" "listIndexOf" "enumerate" "fileReadBytes" "optionMap" "procWaitPid")

; (:m :ref TOOLCARD-A :do "measured 2026-11-12 over .asl/run/agentLoop and .asl/run/analysis journals (8353 files, grep of the receipts): unbound symbol println! 98, isSome 62, readFile 12, replaceAll 10; ERR_TYPE_MISMATCH at pairFirst 11, pairSecond 11, listContains? 9; ERR_ARITY with 8. Names that are the repo's own helpers are not listed. Counts are per mention in the journals, not per run")
fn toolWrongNames -> (List (Pair String String))
  (list (pair "println!" "println") (pair "isSome" "some?") (pair "readFile" "fileReadString") (pair "replaceAll" "stringReplace"))

fn toolErrNames -> (List String)
  (list "println" "some?" "fileReadString" "stringReplace" "pairFirst" "pairSecond" "listContains?")

fn toolCapTokens -> Int64
  2000

fn tokensOf s: String -> Int64
  (/ (+ (stringLength s) 2) 3)

fn nameChar? s: String -> Bool
  (and (not (stringEmpty? s)) (stringContains? "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_?!>-" s))

fn nameEnd s: String n: Int64 i: Int64 -> Int64
  (if (and (< i n) (nameChar? (at s i))) (nameEnd s n (+ i 1)) i)

fn namesAfter text: String marker: String -> (List String)
  (filter (fn [x] (not (stringEmpty? x)))
    (map (fn [piece] (cut piece 0 (nameEnd piece (stringLength piece) 0)))
         (listDrop (stringSplit text marker) 1)))

fn padCount n: Int64 -> String
  (let [t (stringFromInt64 (- 999999999 n))]
    (str (stringJoin (listRepeat "0" (- 9 (stringLength t))) "") t))

fn listRepeat x: String n: Int64 -> (List String)
  (if (<= n 0) (list) (cons x (listRepeat x (- n 1))))

; (:m :ref TOOLCARD-A :do "name counts over journal text: unbound symbol X, ERR_ARITY X takes, argument to X; sorted by count descending then name, so equal counts order the same on every build")
fn errorCounts text: String -> (List (Pair String Int64))
  (let [names (listAppend (namesAfter text "unbound symbol: ") (listAppend (namesAfter text "ERR_ARITY ") (namesAfter text "argument to ")))
        counts (fold (fn [m n] (mapSet m n (+ 1 (optionOr (mapGet m n) 0)))) (mapEmpty) names)
        rows (map (fn [n] (pair n (optionOr (mapGet counts n) 0))) (mapKeys counts))]
    (listSortBy (fn [r] (str (padCount (pairSecond r)) (pairFirst r))) rows))

fn rankedBuiltins counts: (List (Pair String Int64)) -> (List String)
  (filter (fn [n] (not (stringEmpty? (sigLine n)))) (map pairFirst counts))

fn uniqueNames xs: (List String) -> (List String)
  (fold (fn [acc x] (if (listContains? acc x) acc (listAppend acc (list x)))) (list) xs)

fn fillSigs names: (List String) used: Int64 budget: Int64 -> (List String)
  (match (listHead names)
    ((none) (list))
    ((some n)
      (let [line (sigLine n)
            cost (+ (stringLength (c/escapeAsn line)) 3)]
        (cond
          ((stringEmpty? line) (fillSigs (listDrop names 1) used budget))
          ((> (+ used cost) budget) (list))
          (else (cons line (fillSigs (listDrop names 1) (+ used cost) budget)))))))

fn toolLookup -> String
  "ASL is not on the web, never web-search a repo name or a builtin. A name in this repo -> (:step :op query :query name :in code), definitions and calls; one function -> (:step :op read :file f :symbol name); a file's shape -> (:step :op outline :file f); a builtin signature -> its line in :sigs, else (:step :op help :name builtinName); (:step :op help :name opName) describes an op; search and research are web only"

; (:m :ref TOOLCARD-A :do "the tool card is :wrong (names models invent, measured) then :sigs (error-ranked builtins first, then the repo-frequency list, filled in order until the byte budget of toolCapTokens*4 is spent, never reordered or skipped) then :lookup; the cap counts bytes/4, an upper bound of tokens for ASCII")
fn toolCard ranked: (List String) -> String
  (toolCardCapped ranked (toolCapTokens))

fn toolCardCapped ranked: (List String) capTokens: Int64 -> String
  (let [wrong (stringJoin (map (fn [p] (str "\"" (c/escapeAsn (pairFirst p)) " -> " (c/escapeAsn (pairSecond p)) "\"")) (toolWrongNames)) " ")
        head (str " :wrong (" wrong ")\n :sigs (")
        tail (str ")\n :lookup \"" (c/escapeAsn (toolLookup)) "\"\n")
        budget (- (* capTokens 3) (+ (stringLength head) (stringLength tail)))
        sigs (fillSigs (uniqueNames (listAppend ranked (cardSigNames))) 0 budget)]
    (str head (quotedList sigs) tail))

fn cardExamples -> (List (Pair String String))
  (list (pair "(match (listGet xs 0) ((some v) v) ((none) 0))" "Int64")
        (pair "(match r ((ok v) (ok (+ v 1))) ((err e) (err e)))" "(Result Int64 String)")
        (pair "(optionOr (listGet xs 0) \"\")" "String")
        (pair "(+ n (optionOr (listGet ns 0) 0))" "Int64")
        (pair "(fold (fn [acc x] (+ acc x)) 0 ns)" "Int64"))

fn sigLine name: String -> String
  (match (ty/builtinSig name)
    ((some s) (str name " " (if (listEmpty? (pairFirst s)) "()" (stringJoin (pairFirst s) " ")) " -> " (pairSecond (pairSecond s))))
    ((none) ""))


fn at s: String i: Int64 -> String
  (optionOr (stringSlice s i (+ i 1)) "")

fn from s: String i: Int64 -> String
  (optionOr (stringSlice s i (stringLength s)) "")

fn cut s: String a: Int64 b: Int64 -> String
  (optionOr (stringSlice s a b) "")

fn quoteEnd s: String n: Int64 i: Int64 -> Int64
  (cond
    ((>= i n) n)
    ((= (at s i) "\\") (quoteEnd s n (+ i 2)))
    ((= (at s i) "\"") i)
    (else (quoteEnd s n (+ i 1))))

fn ! languageText! repoRoot: String -> (Result String String)
  (match (fileReadString (str repoRoot "/" (optionOr (listHead (cardSources)) "")))
    ((err e) (err e))
    ((ok text)
      (let [marker ":name :language :text \""]
        (match (stringIndexOf text marker)
          ((none) (err "tools.asn has no :language topic text"))
          ((some p)
            (let [a (+ p (stringLength marker))]
              (ok (c/asnUnescape (cut text a (quoteEnd text (stringLength text) a))))))))))

fn sentenceOpener? s: String -> Bool
  (and (not (stringEmpty? s)) (stringContains? "ABCDEFGHIJKLMNOPQRSTUVWXYZ(" s))

fn sentenceEnd s: String n: Int64 i: Int64 -> Int64
  (cond
    ((>= i n) n)
    ((and (or (= (at s i) ".") (= (at s i) ";"))
          (or (>= (+ i 1) n) (and (= (at s (+ i 1)) " ") (sentenceOpener? (at s (+ i 2))))))
      (+ i 1))
    (else (sentenceEnd s n (+ i 1))))

fn ruleAt text: String anchor: String -> (Option String)
  (match (stringIndexOf text anchor)
    ((none) none)
    ((some p) (some (cut text p (sentenceEnd text (stringLength text) p)))))

fn rulesFor text: String anchors: (List String) -> (List String)
  (filter (fn [r] (not (stringEmpty? r))) (map (fn [a] (optionOr (ruleAt text a) "")) anchors))

fn languageRules text: String -> (List String)
  (rulesFor text (cardRuleAnchors))

fn typeRules text: String -> (List String)
  (rulesFor text (cardTypeAnchors))

fn moduleName text: String -> String
  (let [first (optionOr (listHead (stringLines text)) "")
        rest (from first (stringLength "(module "))]
    (optionOr (listHead (stringSplit rest " ")) rest))

fn indented? line: String -> Bool
  (stringStartsWith? line "  ")

fn takeWhileIndented lines: (List String) -> (List String)
  (match (listHead lines)
    ((none) (list))
    ((some l) (if (indented? l) (cons l (takeWhileIndented (listDrop lines 1))) (list))))

fn blockLines lines: (List String) head: String -> (List String)
  (match (listHead lines)
    ((none) (list))
    ((some l)
      (if (or (stringStartsWith? l (str "fn " head " ")) (stringStartsWith? l (str "fn ! " head " ")))
        (cons l (takeWhileIndented (listDrop lines 1)))
        (blockLines (listDrop lines 1) head))))

fn itemLines lines: (List String) name: String -> (List String)
  (let [decl (filter (fn [l] (stringStartsWith? l (str "(schema " name " "))) lines)]
    (if (listEmpty? decl) (blockLines lines name) decl))

fn libExample text: String names: (List String) -> String
  (str "(module " (moduleName text) "\n  :x [" (stringJoin names " ") "]\n  :i [])\n\n"
       (stringJoin (map (fn [n] (stringJoin (itemLines (stringLines text) n) "\n")) names) "\n\n"))

fn cardItems -> (List String)
  (list "Point" "origin" "moveBy")

fn rawStep path: String code: String -> String
  (str "(:step :op \"write\" :file \"" path "\" :content :raw)\n```\n" code "\n```")

fn quotedList xs: (List String) -> String
  (c/joinSep (map (fn [x] (str "\"" (c/escapeAsn x) "\"")) xs) " ")

fn ! aslCard! repoRoot: String -> (Result String String)
  (let [libPath (optionOr (listGet (cardSources) 1) "")]
    (match (languageText! repoRoot)
      ((err e) (err e))
      ((ok lang)
        (match (fileReadString (str repoRoot "/" libPath))
          ((err e) (err e))
          ((ok lib)
            (ok (str "(:aslCard :types (" (quotedList (typeRules lang)) ")\n" (toolCard (toolErrNames))
                 " :examples (" (quotedList (map pairFirst (cardExamples))) ")\n :rules (" (quotedList (languageRules lang)) ")\n"
                 " :reply \"a write step ends its line; the file follows unescaped in a ``` fence\")\n"
                 (rawStep libPath (libExample lib (cardItems))))))))))

; (:m :ref ASLCARD-TRIGGER :do "the full card is 37% of the prompt and loaded in 362 of 363 sessions because any .asl substring in the task or a gate triggered it; it now loads when the run owns an .asl file, or, with no :owns, when the task names an .asl path and an authoring verb; a gate that merely runs an .asl test no longer counts")
fn wantsAslCard task: String owns: (List String) -> Bool
  (if (listEmpty? owns)
    (and (stringContains? task ".asl") (authoringTask? task))
    (listAny? (fn [o] (stringEndsWith? o ".asl")) owns))

; (:m :ref ASLCARD-TRIGGER :do "a task that only mentions ASL (an .asl path or gate with no .asl code to write) keeps the compact card: the lookup row that says where names come from, not the language rules and the example")
fn mentionsAsl task: String gates: (List String) -> Bool
  (or (stringContains? task ".asl") (listAny? (fn [g] (stringContains? g ".asl")) gates))

fn authoringVerbs -> (List String)
  (list "create" "add" "write" "implement" "port" "fix" "edit" "change" "refactor" "rename" "replace" "extend" "update" "build" "make" "introduce" "convert" "rewrite" "delete" "remove" "move" "split" "merge")

fn authoringTask? task: String -> Bool
  (let [words (stringSplit (stringLower (fold (fn [t ch] (stringReplace t ch " ")) task (list "," ";" ":" "(" ")" "\"" "\n"))) " ")]
    (listAny? (fn [w] (listContains? (authoringVerbs) w)) words))

fn aslCardCompact -> String
  (str "(:aslCard :compact true :lookup \"" (c/escapeAsn (toolLookup)) "\")")

fn hintCodes -> (List String)
  (list "ERR_RAW_MISSING" "ERR_USE_RAW" "ERR_UNKNOWN_KEY" "ERR_MISSING_ARG")

fn quotedAfter line: String key: String -> String
  (match (stringIndexOf line (str key " \""))
    ((none) "")
    ((some p)
      (let [rest (from line (+ p (stringLength key) 2))]
        (cut rest 0 (optionOr (stringIndexOf rest "\"") 0)))))

fn codeChar? s: String -> Bool
  (and (not (stringEmpty? s)) (stringContains? "ABCDEFGHIJKLMNOPQRSTUVWXYZ_" s))

fn codeEnd s: String n: Int64 i: Int64 -> Int64
  (if (and (< i n) (codeChar? (at s i))) (codeEnd s n (+ i 1)) i)

fn errorCode line: String -> String
  (match (stringIndexOf line ":error ")
    ((none) "")
    ((some p)
      (let [rest (from line p)]
        (match (stringIndexOf rest "ERR_")
          ((none) "")
          ((some q) (cut rest q (codeEnd rest (stringLength rest) q)))))))

fn acceptedKeys line: String -> String
  (match (stringIndexOf line ":accepted (")
    ((none) "")
    ((some p)
      (let [rest (from line (+ p (stringLength ":accepted (")))]
        (cut rest 0 (optionOr (stringIndexOf rest ")") 0)))))

fn rejectedReceipts got: String -> (List (List String))
  (map (fn [l] (list (quotedAfter l ":op") (errorCode l) (quotedAfter l ":file") (acceptedKeys l)))
       (filter (fn [l] (and (stringStartsWith? l "(:receipt ") (stringContains? l ":status :rejected"))) (stringLines got)))

fn hintFor r: (List String) shapes: (List (Pair String String)) -> String
  (let [op (optionOr (listGet r 0) "")
        code (optionOr (listGet r 1) "")
        file (optionOr (listGet r 2) "")
        accepted (optionOr (listGet r 3) "")
        shape (optionOr (listHead (map pairSecond (filter (fn [p] (= (pairFirst p) op)) shapes))) "")
        raw (or (= code "ERR_RAW_MISSING") (= code "ERR_USE_RAW"))]
    (str "(:expect :op \"" (c/escapeAsn op) "\" :error " code
         (if (stringEmpty? shape) "" (str " :form \"" (c/escapeAsn shape) "\""))
         (if (stringEmpty? accepted) "" (str " :accepted (" accepted ")"))
         (if raw (str " :example \"" (c/escapeAsn (rawStep (if (stringEmpty? file) "f" file) "<code>")) "\"") "")
         ")"))

fn rejectHints got: String shapes: (List (Pair String String)) -> String
  (let [hits (filter (fn [r] (listContains? (hintCodes) (optionOr (listGet r 1) ""))) (rejectedReceipts got))
        keys (fold (fn [acc r] (let [k (str (optionOr (listGet r 0) "") " " (optionOr (listGet r 1) ""))]
                                 (if (listAny? (fn [p] (= (pairFirst p) k)) acc) acc (listAppend acc (list (pair k r))))))
                   (list) hits)]
    (stringJoin (map (fn [p] (hintFor (pairSecond p) shapes)) keys) "\n"))

fn lastGot history: (List j/Json) -> String
  (match (listHead (listReverse history))
    ((none) "")
    ((some h)
      (match h
        ((j/jobj kvs)
          (match (listHead (filter (fn [p] (= (pairFirst p) "got")) kvs))
            ((some p) (match (pairSecond p) ((j/jstr s) s) (_ "")))
            ((none) "")))
        (_ ""))))
