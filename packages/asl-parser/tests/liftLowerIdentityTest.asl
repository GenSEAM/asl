(module asl-parser/tests/liftLowerIdentityTest
  :x [runTests verifyCorpusFile!]
  :i [(ast :a a) (astConverter :a ac) (reader :a rd) (asl-syntax/tests/asl/layoutCorpusLib :a lib) (asl-syntax/tests/asl/corpusCache :a cc)])

fn hasDigit? s: String -> Bool
  (fold (fn [(acc Bool) (c String)] -> Bool (or acc (stringContains? "0123456789" c))) false (stringChars s))

fn isFloatStr? s: String -> Bool
  (and (hasDigit? s) (or (stringContains? s ".") (or (stringContains? s "e") (stringContains? s "E"))))

fn atomEquivalent? a: String b: String -> Bool
  (or (= a b)
      (and (isFloatStr? a)
           (and (isFloatStr? b)
                (and (some? (stringToFloat64 a)) (= (stringToFloat64 a) (stringToFloat64 b))))))

fn sexprEquivalent? a: rd/SExpr b: rd/SExpr -> Bool
  (match a
    ((rd/sexprAtom va)
     (match b
       ((rd/sexprAtom vb) (atomEquivalent? va vb))
       (_ false)))
    ((rd/sexprList la)
     (match b
       ((rd/sexprList lb)
        (if (!= (listLength la) (listLength lb))
          false
          (fold (fn [(acc Bool) (p (Pair rd/SExpr rd/SExpr))] -> Bool
                  (and acc (sexprEquivalent? (pairFirst p) (pairSecond p))))
                true (zip la lb))))
       (_ false)))
    ((rd/sexprVect va)
     (match b
       ((rd/sexprVect vb)
        (if (!= (listLength va) (listLength vb))
          false
          (fold (fn [(acc Bool) (p (Pair rd/SExpr rd/SExpr))] -> Bool
                  (and acc (sexprEquivalent? (pairFirst p) (pairSecond p))))
                true (zip va vb))))
       (_ false))))

; (:m :do "indentParser reads a record as the ({ k v ... }) list asl-ir/lower builds, while lower splices a record body element as flat { k v ... } source tokens that indentParser reads back as that same list; both sides compare with records spliced flat")
fn braceList? xs: (List rd/SExpr) -> Bool
  (and (>= (listLength xs) 2)
       (and (= (rd/sexprHead (optionOr (listHead xs) (rd/makeAtom ""))) "{")
            (= (rd/sexprHead (optionOr (listLast xs) (rd/makeAtom ""))) "}")))

fn flatItems items: (List rd/SExpr) -> (List rd/SExpr)
  (listFlatMap (fn [(e rd/SExpr)] -> (List rd/SExpr)
                 (match e
                   ((rd/sexprList xs) (if (braceList? xs) (flatItems xs) (list (rd/makeList (flatItems xs)))))
                   ((rd/sexprVect xs) (list (rd/makeVect (flatItems xs))))
                   ((rd/sexprAtom _) (list e))))
               items)

fn flatBraces s: rd/SExpr -> rd/SExpr
  (match s
    ((rd/sexprList xs) (rd/makeList (flatItems xs)))
    ((rd/sexprVect xs) (rd/makeVect (flatItems xs)))
    ((rd/sexprAtom _) s))

fn checkBodyForms name: String body: (List rd/SExpr) -> (Option String)
  (fold (fn [(errOpt (Option String)) (b rd/SExpr)] -> (Option String)
          (match errOpt
            ((some _) errOpt)
            ((none)
             (let [(orig b)
                   (rt (ac/lower (ac/lift b)))]
               (if (not (sexprEquivalent? (flatBraces orig) (flatBraces rt)))
                 (some (str "fn " name " diff:\n  ORIG: " (rd/renderSexpr orig) "\n  LIFT: " (rd/renderSexpr rt)))
                 (none))))))
        (none) body)

fn checkFileDefuns forms: (List a/TopForm) -> (Option String)
  (fold (fn [(errOpt (Option String)) (tf a/TopForm)] -> (Option String)
          (match errOpt
            ((some _) errOpt)
            ((none)
             (match tf
               ((a/topDefun d)
                (checkBodyForms d.name d.body))
               (_ (none))))))
        (none) forms)

fn verifySource! cache: cc/Cache path: String src: String -> Bool
  (match (a/parse src)
    ((err e)
     (do
       (assert false (str path " parse error: " e.msg))
       false))
    ((ok forms)
     (let [(diffOpt (checkFileDefuns forms))]
       (do
         (assert (none? diffOpt)
           (match diffOpt
             ((some diff) (str path " diff: " diff))
             ((none) (str path " lift/lower identity preserved"))))
         (if (none? diffOpt) (cc/storeVerdict! cache "liftLower" path src "passed") false)
         (none? diffOpt)))))

fn verifyCorpusFile! cache: cc/Cache path: String -> (Pair Bool Bool)
  (match (lib/knownMisparseReason path)
    ((some _) (pair true false))
    ((none)
     (match (fileReadString path)
       ((err e)
        (do
          (assert false (str path " read error: " e))
          (pair false false)))
       ((ok src)
        (match (cc/lookupVerdict! cache "liftLower" path src (list "passed"))
          ((some outcome)
           (do
             (assert (= outcome "passed") (str path " lift/lower identity preserved (cached)"))
             (pair true true)))
          ((none) (pair (verifySource! cache path src) false)))))))

fn runCorpusFilesLoop! cache: cc/Cache files: (List String) runCount: Int64 passCount: Int64 cachedCount: Int64 -> Bool
  (if (listEmpty? files)
    (do
      (print (str "run=" (stringFromInt64 runCount) " passed=" (stringFromInt64 passCount) " cached=" (stringFromInt64 cachedCount) "\n"))
      (= runCount passCount))
    (let [(f (optionOr (listHead files) ""))
          (rest (optionOr (listTail files) (list)))]
      (match (lib/knownMisparseReason f)
        ((some _)
         (runCorpusFilesLoop! cache rest runCount passCount cachedCount))
        ((none)
         (let [(verdict (verifyCorpusFile! cache f))]
           (runCorpusFilesLoop! cache rest (+ runCount 1) (if (pairFirst verdict) (+ passCount 1) passCount) (if (pairSecond verdict) (+ cachedCount 1) cachedCount)))))))

; (:m :ref FHR-LIFT-TRY :do "a hand-written pass-through match over a result (binders s and e, nested as a match scrutinee) is not the lowering's own try desugaring (binders __v and __e), so lift then lower keeps its text; the desugared spelling still lifts to try")
fn passThroughShapeOk -> Bool
  (let [(src "(module m :x [f g] :i [])

fn f r: (Result Int64 String) -> Result Int64 String
  (match (match r ((ok s) s) ((err e) (err e))) ((ok v) (ok v)) ((err e) (err e)))

fn g r: (Result Int64 String) -> Result Int64 String
  (match (f r) ((ok __v) __v) ((err __e) (err __e)))
")]
    (match (a/parse src)
      ((err e) (do (assert false (str "pass-through shapes parse: " e.msg)) false))
      ((ok forms)
       (do (assert (none? (checkFileDefuns forms)) (str "pass-through match shapes keep their text through lift and lower: " (optionOr (checkFileDefuns forms) "")))
           true))))

fn testConverterMutants -> Bool
  (let [(unknownHead (rd/makeList (list (rd/makeAtom "invalidDeclarationHead") (rd/makeAtom "x"))))
        (underFn (rd/makeList (list (rd/makeAtom "fn") (rd/makeAtom "bad"))))
        (underSchema (rd/makeList (list (rd/makeAtom "schema"))))
        (underEnum (rd/makeList (list (rd/makeAtom "enum"))))
        (emptyModule (rd/makeList (list (rd/makeAtom "module"))))
        (resUnknown (ac/sexprToTopForm unknownHead))
        (resUnderFn (ac/sexprToTopForm underFn))
        (resUnderSchema (ac/sexprToTopForm underSchema))
        (resUnderEnum (ac/sexprToTopForm underEnum))
        (resEmptyMod (ac/sexprToTopForm emptyModule))]
    (do
      (assert (err? resUnknown) "unknown declaration head must return err")
      (assert (err? resUnderFn) "under-length fn form must return err")
      (assert (err? resUnderSchema) "under-length schema form must return err")
      (assert (err? resUnderEnum) "under-length enum form must return err")
      (assert (err? resEmptyMod) "missing module path must return err")
      true))

fn envInt! key: String defaultVal: Int64 -> Int64
  (match (envGet key)
    ((some v) (optionOr (stringToInt64 v) defaultVal))
    ((none) defaultVal))

fn testTailrecTestRoundtrip! -> Bool
  (let [(path "tests/host/tailrecTest.asl")]
    (match (fileReadString path)
      ((err e) (do (assert false (str path " read error: " e)) false))
      ((ok src) (verifySource! (cc/cacheFromEnv!) path src))))

fn ! runTests -> Bool
  (let [(tailrecOk (testTailrecTestRoundtrip!))
        (mutantsOk (and (testConverterMutants) (passThroughShapeOk)))]
    (match (lib/allCorpusFiles!)
      ((err e)
       (do
         (assert false (str "git ls-files failed: " e))
         false))
      ((ok allFiles)
       (let [(numShards (envInt! "LIFT_LOWER_NUM_SHARDS" 1))
             (shardIdx (envInt! "LIFT_LOWER_SHARD" 1))
             (shard (lib/shardFiles allFiles numShards shardIdx))]
         (and tailrecOk (and mutantsOk (runCorpusFilesLoop! (cc/cacheFromEnv!) shard 0 0 0)))))))
