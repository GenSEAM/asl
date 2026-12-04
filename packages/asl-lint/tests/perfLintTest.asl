(module asl/packages/asl-lint/tests/perfLintTest
  :x [runTests RunTests]
  :i [(asl/packages/asl-lint/src/perf :a pl)])

; (:m :ref PERF-LINT :do "each perf rule fires on its positive fixture at the right line and rule and stays silent on its negative twin; the fixtures are strings so no gate parses them as source")
fn countRule src: String rule: String -> Int64
  (listLength (filter (fn [(h pl/PerfHit)] -> Bool (= h.rule rule)) (pl/lintSource src)))

fn lineOfRule src: String rule: String -> Int64
  (match (listHead (filter (fn [(h pl/PerfHit)] -> Bool (= h.rule rule)) (pl/lintSource src)))
    ((some h) (pairFirst (pl/lineColOf src h.offset)))
    ((none) -1))

fn offsetOfRule src: String rule: String -> Int64
  (match (listHead (filter (fn [(h pl/PerfHit)] -> Bool (= h.rule rule)) (pl/lintSource src)))
    ((some h) h.offset)
    ((none) -1))

fn at src: String needle: String -> Int64
  (optionOr (stringIndexOf src needle) -2)

fn strRec -> String
  "fn joinAll xs: (List String) acc: String -> String\n  (match (listHead xs)\n    ((none) acc)\n    ((some x) (joinAll (listDrop xs 1) (str acc x))))\n"

fn strRecLet -> String
  "fn joinAll xs: (List String) acc: String -> String\n  (match (listHead xs)\n    ((none) acc)\n    ((some x) (let [(next (stringConcat acc x))] (joinAll (listDrop xs 1) next))))\n"

fn strRecLetNeg -> String
  "fn joinAll xs: (List String) acc: String -> String\n  (match (listHead xs)\n    ((none) acc)\n    ((some x) (let [(unused (str acc x)) (next (stringTrim x))] (joinAll (listDrop xs 1) next))))\n"

fn strFoldSlice -> String
  "fn applyEdits text: String edits: (List Edit) -> String\n  (fold (fn [(t String) (e Edit)] -> String (str (slice t 0 e.start) e.with (slice t e.end (stringLength t)))) text edits)\n"

fn strFoldSliceNeg -> String
  "fn applyEdits text: String edits: (List Edit) -> String\n  (fold (fn [(t String) (e Edit)] -> String (str (slice s 0 e.start) e.with (slice s e.end (stringLength s)))) text edits)\n"

fn strRecNeg -> String
  "fn walk dir: String names: (List String) -> Int64\n  (match (listHead names)\n    ((none) 0)\n    ((some n) (+ (stringLength (str dir \"/\" n)) (walk dir (listDrop names 1)))))\n"

fn strLam -> String
  "fn j xs: (List String) -> String\n  (fold (fn [(a String) (x String)] -> String (str a x)) \"\" xs)\n"

fn strMapNeg -> String
  "fn pre xs: (List String) -> (List String)\n  (map (fn [(n String)] -> String (str \"p.\" n)) xs)\n"

fn mapPairs -> String
  "fn look kvs: (List (Pair String Int64)) xs: (List String) -> (List Int64)\n  (map (fn [(x String)] -> Int64 (optionOr (mapGet (mapFromPairs kvs) x) 0)) xs)\n"

fn strLamNeg -> String
  "fn j xs: (List String) -> Int64\n  (fold (fn [(a Int64) (x String)] -> Int64 (+ a (stringLength (str \"k\" x)))) 0 xs)\n"

fn appRec -> String
  "fn collect xs: (List Int64) acc: (List Int64) -> (List Int64)\n  (match (listHead xs)\n    ((none) acc)\n    ((some x) (collect (listDrop xs 1) (listAppend acc (list x)))))\n"

fn appRecNeg -> String
  "fn collect xs: (List Int64) acc: (List Int64) -> (List Int64)\n  (match (listHead xs)\n    ((none) (listReverse acc))\n    ((some x) (collect (listDrop xs 1) (cons x acc))))\n"

fn appLam -> String
  "fn grow xs: (List Int64) -> (List Int64)\n  (fold (fn [(acc (List Int64)) (x Int64)] -> (List Int64) (listAppend acc (list x))) (list) xs)\n"

fn getRec -> String
  "fn sumAt xs: (List Int64) i: Int64 -> Int64\n  (if (>= i (listLength xs)) 0 (+ (optionOr (listGet xs i) 0) (sumAt xs (+ i 1))))\n"

fn getRecNeg -> String
  "fn sumList xs: (List Int64) -> Int64\n  (match (listHead xs)\n    ((none) 0)\n    ((some x) (+ x (sumList (listDrop xs 1)))))\n\nfn first xs: (List Int64) -> Int64\n  (optionOr (listGet xs 0) 0)\n"

fn getLam -> String
  "fn pick xs: (List Int64) -> (List Int64)\n  (map (fn [(i Int64)] -> Int64 (optionOr (listGet xs i) 0)) (range 0 5))\n"

fn readTwice -> String
  "fn twice -> Int64\n  (let [(a (fileReadString \"x.txt\")) (b (fileReadString \"x.txt\"))] 1)\n"

fn readOnce -> String
  "fn once -> Int64\n  (let [(a (fileReadString \"x.txt\")) (b (fileReadString \"y.txt\"))] 1)\n"

fn mapLam -> String
  "fn look kvs: (List (Pair String Int64)) xs: (List String) -> (List Int64)\n  (map (fn [(x String)] -> Int64 (optionOr (mapGet (mapFromList kvs) x) 0)) xs)\n"

fn mapOnce -> String
  "fn once kvs: (List (Pair String Int64)) -> (Map String Int64)\n  (mapFromList kvs)\n"

fn splitLam -> String
  "fn count text: String xs: (List Int64) -> Int64\n  (fold (fn [(a Int64) (x Int64)] -> Int64 (+ a (listLength (stringSplit text \"\\n\")))) 0 xs)\n"

fn splitLamNeg -> String
  "fn count xs: (List String) -> Int64\n  (fold (fn [(a Int64) (x String)] -> Int64 (+ a (listLength (stringSplit x \",\")))) 0 xs)\n"

fn ! testStr -> Bool
  (do (assert (= (countRule (strRec) "strAccInLoop") 1) "strAccInLoop fires on a str accumulator passed to the self call")
      (assert (= (lineOfRule (strRec) "strAccInLoop") 4) "strAccInLoop reports line 4 of the fixture")
      (assert (= (offsetOfRule (strRec) "strAccInLoop") (at (strRec) "(str acc x)")) "strAccInLoop points at the str call")
      (assert (= (countRule (strRecLet) "strAccInLoop") 1) "strAccInLoop follows a let-bound accumulator into the self call")
      (assert (= (countRule (strRecLetNeg) "strAccInLoop") 0) "strAccInLoop is silent when the let-bound result never reaches the self call")
      (assert (= (countRule (strRecNeg) "strAccInLoop") 0) "strAccInLoop is silent when the str result never reaches the self call")
      (assert (= (countRule (strLam) "strAccInLoop") 1) "strAccInLoop fires on a fold lambda that str-concatenates its accumulator")
      (assert (= (countRule (strMapNeg) "strAccInLoop") 0) "strAccInLoop ignores the element parameter of a map lambda")
      (assert (= (countRule (strLamNeg) "strAccInLoop") 0) "strAccInLoop is silent when the lambda never reads its accumulator in str")
      (assert (= (countRule (strFoldSlice) "strAccInLoop") 1) "strAccInLoop fires on a fold lambda that rebuilds the accumulator through slices")
      (assert (= (countRule (strFoldSliceNeg) "strAccInLoop") 0) "strAccInLoop is silent when the slices read a different variable")
      true)

fn ! testAppend -> Bool
  (do (assert (= (countRule (appRec) "listAppendInLoop") 1) "listAppendInLoop fires on listAppend of the accumulator in recursion")
      (assert (= (lineOfRule (appRec) "listAppendInLoop") 4) "listAppendInLoop reports line 4")
      (assert (= (countRule (appRecNeg) "listAppendInLoop") 0) "listAppendInLoop is silent for cons plus one reverse")
      (assert (= (countRule (appLam) "listAppendInLoop") 1) "listAppendInLoop fires on a fold lambda growing its accumulator with listAppend")
      true)

fn ! testGet -> Bool
  (do (assert (= (countRule (getRec) "listGetInLoop") 2) "listGetInLoop fires on listLength and listGet of an invariant list under a changing index")
      (assert (= (lineOfRule (getRec) "listGetInLoop") 2) "listGetInLoop reports line 2")
      (assert (= (countRule (getRecNeg) "listGetInLoop") 0) "listGetInLoop is silent for a head/rest walk and for listGet outside a loop")
      (assert (= (countRule (getLam) "listGetInLoop") 1) "listGetInLoop fires on index lookups into a captured list inside a map lambda")
      true)

fn ! testRead -> Bool
  (do (assert (= (countRule (readTwice) "repeatedFileRead") 1) "repeatedFileRead fires once on the second read of one literal path")
      (assert (= (offsetOfRule (readTwice) "repeatedFileRead") (+ 3 (at (readTwice) "(b (fileReadString"))) "repeatedFileRead points at the second read")
      (assert (= (countRule (readOnce) "repeatedFileRead") 0) "repeatedFileRead is silent for two different paths")
      true)

fn ! testMap -> Bool
  (do (assert (= (countRule (mapLam) "mapRebuildInLoop") 1) "mapRebuildInLoop fires on mapFromList inside a map lambda")
      (assert (= (lineOfRule (mapLam) "mapRebuildInLoop") 2) "mapRebuildInLoop reports line 2")
      (assert (= (countRule (mapPairs) "mapRebuildInLoop") 1) "mapRebuildInLoop also covers mapFromPairs")
      (assert (= (countRule (mapOnce) "mapRebuildInLoop") 0) "mapRebuildInLoop is silent outside a loop")
      true)

fn ! testSplit -> Bool
  (do (assert (= (countRule (splitLam) "stringSplitInLoop") 1) "stringSplitInLoop fires on splitting a captured string inside a fold lambda")
      (assert (= (countRule (splitLamNeg) "stringSplitInLoop") 0) "stringSplitInLoop is silent when the lambda splits its own element")
      true)

fn ! testRow -> Bool
  (let [(rows (pl/lintSource (strRec)))
        (row (pl/hitRow "f.asl" (strRec) (optionOr (listHead rows) (pl/PerfHit :rule "" :offset 0 :fnName "" :why "" :fix ""))))]
    (do (assert (stringStartsWith? row "(:perfLint :rule strAccInLoop :at \"f.asl:4:") "the row names rule and file:line")
        (assert (and (stringContains? row ":fn \"joinAll\"") (and (stringContains? row ":why ") (stringContains? row ":fix "))) "the row carries fn, why and fix")
        (assert (= (listLength (pl/ruleNames)) 6) "six rules are declared")
        true))

fn strRecFirst -> String
  "fn joinAll acc: String xs: (List String) -> String\n  (match (listHead xs)\n    ((none) acc)\n    ((some x) (joinAll (str acc x) (listDrop xs 1))))\n"

fn getRecFirst -> String
  "fn sumAt i: Int64 xs: (List Int64) -> Int64\n  (if (>= i 3) 0 (+ (optionOr (listGet xs i) 0) (sumAt (+ i 1) xs)))\n"

fn getRecChanging -> String
  "fn sumAt xs: (List Int64) i: Int64 -> Int64\n  (if (>= i (listLength xs)) 0 (+ (optionOr (listGet xs i) 0) (sumAt (listDrop xs 1) (+ i 1))))\n"

fn getRecConst -> String
  "fn walk xs: (List Int64) n: Int64 -> Int64\n  (if (= n 0) (optionOr (listGet xs 0) 0) (walk xs (- n 1)))\n"

fn getLamOwn -> String
  "fn pick rows: (List (List Int64)) -> (List Int64)\n  (map (fn [(row (List Int64)) (i Int64)] -> Int64 (optionOr (listGet row i) 0)) rows)\n"

fn readBytesTwice -> String
  "fn twice -> Int64\n  (let [(a (fileReadBytes \"x.bin\")) (b (fileReadBytes \"x.bin\"))] 1)\n"

fn readVarTwice -> String
  "fn twice p: String -> Int64\n  (let [(a (fileReadString p)) (b (fileReadString p))] 1)\n"

fn splitLit -> String
  "fn count xs: (List Int64) -> Int64\n  (fold (fn [(a Int64) (x Int64)] -> Int64 (+ a (listLength (stringSplit \"a b\" \" \")))) 0 xs)\n"

fn splitRec -> String
  "fn go text: String i: Int64 -> Int64\n  (if (> i 3) 0 (+ (listLength (stringSplit text \",\")) (go text (+ i 1))))\n"

fn splitRecNeg -> String
  "fn go text: String i: Int64 -> Int64\n  (if (> i 3) 0 (+ (listLength (stringSplit text \",\")) (go (stringTrim text) (+ i 1))))\n"

fn ! testMore -> Bool
  (do (assert (= (countRule (strRecFirst) "strAccInLoop") 1) "strAccInLoop finds an accumulator in param position 0")
      (assert (= (countRule (getRecFirst) "listGetInLoop") 1) "listGetInLoop finds an invariant list in position 1 under an index in position 0")
      (assert (= (countRule (getRecChanging) "listGetInLoop") 0) "listGetInLoop is silent when the list shrinks on every self call")
      (assert (= (countRule (getRecConst) "listGetInLoop") 0) "listGetInLoop is silent for a constant index")
      (assert (= (countRule (getLamOwn) "listGetInLoop") 0) "listGetInLoop is silent when the lambda indexes its own list parameter")
      (assert (= (countRule (readBytesTwice) "repeatedFileRead") 1) "repeatedFileRead covers fileReadBytes")
      (assert (= (countRule (readVarTwice) "repeatedFileRead") 0) "repeatedFileRead needs a literal path")
      (assert (= (countRule (splitLit) "stringSplitInLoop") 1) "stringSplitInLoop fires on a literal split inside a loop lambda")
      (assert (= (countRule (splitRec) "stringSplitInLoop") 1) "stringSplitInLoop fires on an invariant string in recursion")
      (assert (= (countRule (splitRecNeg) "stringSplitInLoop") 0) "stringSplitInLoop is silent when the string changes per call")
      true)

fn supBody -> String
  "fn joinAll xs: (List String) acc: String -> String\n  (match (listHead xs)\n    ((none) acc)\n    ((some x) (joinAll (listDrop xs 1) (str acc x))))\n"

fn supOf src: String -> (List Bool)
  (map (fn [(h pl/PerfHit)] -> Bool h.supp) (pl/lintSource src))

fn ! testSuppress -> Bool
  (let [(plain (supOf (supBody)))
        (marked (supOf (str "; (:m :perf bounded :do \"at most 8 items\")\n" (supBody))))
        (stacked (supOf (str "; (:m :perf bounded :do \"at most 8 items\")\n; (:m :do \"other note\")\n" (supBody))))
        (gap (supOf (str "; (:m :perf bounded :do \"at most 8 items\")\n\n" (supBody))))
        (other (supOf (str "fn pre -> Int64\n  1\n\n; (:m :perf bounded :do \"belongs to the next fn only\")\nfn mid -> Int64\n  2\n\n" (supBody))))
        (row (match (listHead (pl/lintSource (str "; (:m :perf bounded :do \"x\")\n" (supBody)))) ((some h) (pl/hitRow "f.asl" "" h)) ((none) "")))]
    (do (assert (= plain (list false)) "an unmarked fn keeps its hit listed")
        (assert (= marked (list true)) "a bounded meta comment above the fn marks its hit suppressed")
        (assert (= stacked (list true)) "other comment lines between the marker and the fn do not break it")
        (assert (= gap (list false)) "a blank line detaches the marker")
        (assert (= other (list false)) "a marker above another fn does not reach this one")
        (assert (stringContains? row " :supp true") "the saved row carries :supp true")
        true))

fn ! runTests -> Bool
  (do (assert (testSuppress) "suppression")
      (assert (testMore) "more fixtures")
      (assert (testStr) "str rule")
      (assert (testAppend) "append rule")
      (assert (testGet) "get rule")
      (assert (testRead) "read rule")
      (assert (testMap) "map rule")
      (assert (testSplit) "split rule")
      (assert (testRow) "row format")
      true)

fn ! RunTests -> Bool
  (runTests)
