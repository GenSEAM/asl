(module asl-forms/memFind :x [findOp! rowDocs rankDocs stem FDoc FHit dupOpen! dupWarn dupRefusal dupHits doFull DupHit] :i [(asl-forms/kernel :a k) (asl-forms/vfs :a v) (aslMem/simhash :a sh)])

(schema FDoc (:f id String) (:f file String) (:f line Int64) (:f text String))

(schema FHit (:f doc FDoc) (:f score Float64))

(schema Cnt (:f doc FDoc) (:f counts (Map String Int64)) (:f len Int64))

fn q s: String -> String
  (str "\"" (k/escapeAsnVal s) "\"")

fn sliceOr s: String a: Int64 b: Int64 -> String
  (optionOr (stringSlice s a b) "")

fn tail1 xs: (List String) -> (List String)
  (optionOr (listTail xs) (list))

fn stripSuffix t: String suf: String -> String
  (if (and (stringEndsWith? t suf) (> (stringLength t) (+ (stringLength suf) 2)))
    (sliceOr t 0 (- (stringLength t) (stringLength suf)))
    t)

fn stem t: String -> String
  (let [(a (cond ((stringEndsWith? t "ing") (stripSuffix t "ing")) ((stringEndsWith? t "ed") (stripSuffix t "ed")) ((stringEndsWith? t "es") (stripSuffix t "es")) ((stringEndsWith? t "s") (stripSuffix t "s")) (else t)))]
    (if (and (stringEndsWith? a "e") (> (stringLength a) 3)) (sliceOr a 0 (- (stringLength a) 1)) a))

fn terms text: String -> (List String)
  (map stem (sh/tokenizeWords text))

fn isIdChar b: Int64 -> Bool
  (and (> b 32) (and (!= b 41) (and (!= b 34) (!= b 40))))

fn atomAt s: String i: Int64 -> String
  (let [(bs (stringToBytes s)) (n (bytesLength bs))]
    (sliceOr s i (atomEnd bs n i)))

fn atomEnd bs: Bytes n: Int64 i: Int64 -> Int64
  (if (and (< i n) (isIdChar (bytesGet bs i))) (atomEnd bs n (+ i 1)) i)

fn idOfRow text: String -> String
  (match (stringIndexOf text " :id ")
    ((some i) (let [(j (+ i 5)) (bs (stringToBytes text))] (sliceOr text j (atomEnd bs (bytesLength bs) j))))
    ((none)
      (let [(parts (stringSplit text " ")) (second (optionOr (listHead (tail1 parts)) ""))]
        (if (and (stringStartsWith? text "(:") (and (not (stringEmpty? second)) (not (stringStartsWith? second ":"))))
          (stringTrim (stringReplace second ")" ""))
          ""))))

fn rowDo text: String -> String
  (match (stringIndexOf text " :do \"")
    ((some i) (sliceOr text (+ i 6) (min (stringLength text) (+ i 6 110))))
    ((none) (sliceOr text 0 (min (stringLength text) 110))))

fn flushSeg file: String start: Int64 buf: (List String) acc: (List FDoc) -> (List FDoc)
  (if (listEmpty? buf) acc
    (let [(text (stringJoin (listReverse buf) " ")) (id (idOfRow text))]
      (if (stringEmpty? id) acc (cons (FDoc :id id :file file :line start :text text) acc))))

fn segLoop file: String lines: (List String) n: Int64 start: Int64 buf: (List String) acc: (List FDoc) -> (List FDoc)
  (match (listHead lines)
    ((none) (listReverse (flushSeg file start buf acc)))
    ((some l)
      (let [(rest (tail1 lines))]
        (if (stringStartsWith? l "(:")
          (segLoop file rest (+ n 1) n (list l) (flushSeg file start buf acc))
          (segLoop file rest (+ n 1) start (if (listEmpty? buf) buf (cons l buf)) acc)))))

fn rowDocs file: String text: String -> (List FDoc)
  (let [(docs (segLoop file (stringLines text) 1 1 (list) (list)))]
    (if (and (listEmpty? docs) (not (stringEmpty? (stringTrim text))))
      (list (FDoc :id (baseName file) :file file :line 1 :text text))
      docs))

fn baseName file: String -> String
  (let [(parts (stringSplit file "/")) (last (optionOr (listHead (listReverse parts)) file))]
    (if (stringEndsWith? last ".asn") (sliceOr last 0 (- (stringLength last) 4)) last))


fn tagLine line: String n: Int64 file: String -> (Option FDoc)
  (let [(t (stringTrim line))]
    (if (not (stringStartsWith? t "; (:m :ref ")) (none)
      (let [(rest (sliceOr t 11 (stringLength t)))]
        (match (stringIndexOf rest " ")
          ((none) (none))
          ((some sp) (some (FDoc :id (sliceOr rest 0 sp) :file file :line n :text (sliceOr rest (+ sp 1) (min (stringLength rest) 700)))))))))

fn tagsOfText file: String text: String -> (List FDoc)
  (if (not (stringContains? text "(:m :ref ")) (list)
    (let [(lines (stringLines text))]
      (tagLoop file lines 1 (list))))

fn tagLoop file: String lines: (List String) n: Int64 acc: (List FDoc) -> (List FDoc)
  (match (listHead lines)
    ((none) (listReverse acc))
    ((some l) (tagLoop file (tail1 lines) (+ n 1) (match (tagLine l n file) ((some d) (cons d acc)) ((none) acc)))))

fn tagToLine d: FDoc -> String
  (str "G\t" d.id "\t" (stringFromInt64 d.line) "\t" (stringReplace d.text "\t" " "))

fn lineToTag file: String l: String -> (Option FDoc)
  (let [(p (stringSplit l "\t"))]
    (if (< (listLength p) 4) (none)
      (some (FDoc :id (optionOr (listHead (tail1 p)) "") :file file
                  :line (match (stringToInt64 (optionOr (listHead (tail1 (tail1 p))) "0")) ((some n) n) ((none) 0))
                  :text (stringJoin (tail1 (tail1 (tail1 p))) "\t")))))

fn skipDir? name: String -> Bool
  (or (stringStartsWith? name ".") (listContains? (list "out" "node_modules" "build" "dist" "worktrees") name))

fn ! walkNames! dir: String rel: String names: (List String) acc: (List String) -> (List String)
  (match (listHead names)
    ((none) acc)
    ((some name)
      (let [(full (k/joinPath dir name)) (r (if (stringEmpty? rel) name (str rel "/" name))) (rest (tail1 names))]
        (cond
          ((k/isDir! full) (if (or (skipDir? name) (v/isLink? full)) (walkNames! dir rel rest acc) (walkNames! dir rel rest (walkDir! full r acc))))
          ((stringEndsWith? name ".asl") (walkNames! dir rel rest (cons r acc)))
          (else (walkNames! dir rel rest acc))))))

fn ! walkDir! dir: String rel: String acc: (List String) -> (List String)
  (match (dirList dir) ((err _) acc) ((ok names) (walkNames! dir rel names acc)))

; (:m :do "the tag cache is per file, keyed by byte length and an fnv hash of the content, so a changed file is the only one reread and equal size and mtime cannot serve stale tags; a miss or an unwritable cache never changes the answer")
fn parseCache text: String -> (Map String (Pair String (List String)))
  (cacheLoop (stringLines text) "" "" (list) (mapEmpty))

fn cacheFlush path: String key: String ls: (List String) m: (Map String (Pair String (List String))) -> (Map String (Pair String (List String)))
  (if (stringEmpty? path) m (mapSet m path (pair key (listReverse ls))))

fn cacheLoop lines: (List String) path: String key: String ls: (List String) m: (Map String (Pair String (List String))) -> (Map String (Pair String (List String)))
  (match (listHead lines)
    ((none) (cacheFlush path key ls m))
    ((some l)
      (let [(rest (tail1 lines))]
        (cond
          ((stringStartsWith? l "C\t")
            (let [(p (stringSplit l "\t"))]
              (cacheLoop rest (optionOr (listHead (tail1 p)) "") (optionOr (listHead (tail1 (tail1 p))) "") (list) (cacheFlush path key ls m))))
          ((stringStartsWith? l "G\t") (cacheLoop rest path key (cons l ls) m))
          (else (cacheLoop rest path key ls m))))))

fn statKey! p: String -> String
  (match (fileReadString p) ((ok t) (str (stringFromInt64 (stringLength t)) ":" (stringFromInt64 (sh/fnv1a64 t)))) ((err _) ""))

fn ! codeTags! root: String files: (List String) old: (Map String (Pair String (List String))) outLines: (List String) tags: (List FDoc) fresh: Int64 -> (Pair (Pair (List String) (List FDoc)) Int64)
  (match (listHead files)
    ((none) (pair (pair outLines tags) fresh))
    ((some rel)
      (let [(full (k/joinPath root rel)) (key (statKey! full)) (rest (tail1 files))
            (hit (match (mapGet old rel) ((some pr) (if (= (pairFirst pr) key) (some (pairSecond pr)) (none))) ((none) (none))))]
        (match hit
          ((some ls)
            (if (listEmpty? ls)
              (codeTags! root rest old (cons (str "C\t" rel "\t" key) outLines) tags fresh)
              (codeTags! root rest old (listAppend (listReverse ls) (cons (str "C\t" rel "\t" key) outLines)) (listAppend (listReverse (filterMap (fn [(l String)] -> (Option FDoc) (lineToTag rel l)) ls)) tags) fresh)))
          ((none)
            (let [(ts (match (fileReadString full) ((ok text) (tagsOfText rel text)) ((err _) (list))))
                  (ls (map tagToLine ts))]
              (codeTags! root rest old (listAppend (listReverse ls) (cons (str "C\t" rel "\t" key) outLines)) (listAppend (listReverse ts) tags) (+ fresh 1))))))))

fn filterMap f: (Fn (String) (Option FDoc)) xs: (List String) -> (List FDoc)
  (fold (fn [(acc (List FDoc)) (x String)] -> (List FDoc) (match (f x) ((some d) (listAppend acc (list d))) ((none) acc))) (list) xs)

fn mergeTags tags: (List FDoc) -> (List FDoc)
  (let [(m (fold (fn [(acc (Map String FDoc)) (d FDoc)] -> (Map String FDoc)
              (match (mapGet acc d.id)
                ((some e) (mapSet acc d.id (FDoc :id e.id :file e.file :line e.line :text (str e.text " " d.text))))
                ((none) (mapSet acc d.id d)))) (mapEmpty) tags))]
    (map (fn [(key String)] -> FDoc (optionOr (mapGet m key) (FDoc :id key :file "" :line 0 :text ""))) (mapKeys m)))


fn ! ledgerDocs! root: String rel: String -> (List FDoc)
  (match (fileReadString (k/joinPath root rel)) ((ok text) (rowDocs rel text)) ((err _) (list)))

fn ! namesIn! root: String dir: String prefix: String -> (List String)
  (match (dirList (k/joinPath root dir))
    ((err _) (list))
    ((ok names) (map (fn [(n String)] -> String (str dir "/" n)) (filter (fn [(n String)] -> Bool (and (stringEndsWith? n ".asn") (stringStartsWith? n prefix))) names))))

fn ! areaDocs! root: String area: String -> (List FDoc)
  (cond
    ((= area "backlog") (flat (map (fn [(r String)] -> (List FDoc) (ledgerDocs! root r)) (namesIn! root ".asl/mem/work/SH" "backlog-"))))
    ((= area "decisions") (flat (map (fn [(r String)] -> (List FDoc) (ledgerDocs! root r)) (namesIn! root ".asl/mem/decisions" ""))))
    ((= area "principles") (ledgerDocs! root ".asl/mem/principles.asn"))
    ((= area "plan") (ledgerDocs! root ".asl/mem/work/SH/plan.asn"))
    (else (list)))

fn flat xs: (List (List FDoc)) -> (List FDoc)
  (fold (fn [(acc (List FDoc)) (x (List FDoc))] -> (List FDoc) (listAppend acc x)) (list) xs)

fn ! fileKeys! root: String files: (List String) acc: (List String) -> (List String)
  (match (listHead files)
    ((none) (listReverse acc))
    ((some rel) (fileKeys! root (tail1 files) (cons (str rel ":" (statKey! (k/joinPath root rel))) acc))))

fn mergedLine d: FDoc -> String
  (str "M\t" d.id "\t" d.file "\t" (stringFromInt64 d.line) "\t" (stringReplace d.text "\t" " "))

fn mergedDoc l: String -> (Option FDoc)
  (let [(p (stringSplit l "\t"))]
    (if (or (< (listLength p) 5) (not (stringStartsWith? l "M\t"))) (none)
      (some (FDoc :id (optionOr (listHead (tail1 p)) "") :file (optionOr (listHead (tail1 (tail1 p))) "")
                  :line (match (stringToInt64 (optionOr (listHead (tail1 (tail1 (tail1 p)))) "0")) ((some n) n) ((none) 0))
                  :text (stringJoin (tail1 (tail1 (tail1 (tail1 p)))) "\t")))))

fn ! tagDocs! root: String -> (Pair (List FDoc) Int64)
  (let [(cachePath (k/joinPath root ".asl/cache/memFindTags.txt")) (mergedPath (k/joinPath root ".asl/cache/memFindMerged.txt"))
        (files (listSort (flat2 (map (fn [(d String)] -> (List String) (walkDir! (k/joinPath root d) d (list))) (list "asl" "tools")))))
        (sig (stringFromInt64 (sh/fnv1a64 (stringJoin (fileKeys! root files (list)) "\n"))))
        (head (str "S\t" sig))
        (mergedText (match (fileReadString mergedPath) ((ok t) t) ((err _) "")))
        (mlines (stringLines mergedText))]
    (if (and (not (listEmpty? mlines)) (= (optionOr (listHead mlines) "") head))
      (pair (filterMap mergedDoc (tail1 mlines)) 0)
      (let [(old (match (fileReadString cachePath) ((ok t) (parseCache t)) ((err _) (mapEmpty))))
            (r (codeTags! root files old (list) (list) 0))
            (outLines (listReverse (pairFirst (pairFirst r))))
            (docs (mergeTags (listReverse (pairSecond (pairFirst r)))))
            (w1 (match (dirCreate (k/joinPath root ".asl/cache")) ((err _) false) ((ok _) (ok? (fileWrite cachePath (stringJoin outLines "\n"))))))
            (w2 (and w1 (ok? (fileWrite mergedPath (stringJoin (cons head (map mergedLine docs)) "\n")))))]
        (pair docs (if w2 0 -1)))))

fn flat2 xs: (List (List String)) -> (List String)
  (fold (fn [(acc (List String)) (x (List String))] -> (List String) (listAppend acc x)) (list) xs)


fn countLoop toks: (List String) qset: (Map String Bool) m: (Map String Int64) -> (Map String Int64)
  (match (listHead toks)
    ((none) m)
    ((some t) (countLoop (tail1 toks) qset (if (mapHas? qset t) (mapSet m t (+ 1 (match (mapGet m t) ((some c) c) ((none) 0)))) m))))

fn mentions? low: String qterms: (List String) -> Bool
  (listAny? (fn [(t String)] -> Bool (stringContains? low t)) qterms)

fn countDocs docs: (List FDoc) qset: (Map String Bool) qterms: (List String) acc: (List Cnt) -> (List Cnt)
  (match (listHead docs)
    ((none) acc)
    ((some d)
      (let [(rest (optionOr (listTail docs) (list)))]
        (if (not (mentions? (stringLower (str d.id " " d.text)) qterms))
          (countDocs rest qset qterms acc)
          (let [(toks (terms (str d.id " " d.text))) (m (countLoop toks qset (mapEmpty)))]
            (countDocs rest qset qterms (if (= (mapSize m) 0) acc (cons (Cnt :doc d :counts m :len (listLength toks)) acc))))))))

fn idf df: Int64 n: Int64 -> Float64
  (let [(x (+ 1.0 (/ (+ (- (int64ToFloat64 n) (int64ToFloat64 df)) 0.5) (+ (int64ToFloat64 df) 0.5))))]
    (max 0.01 (fastLn x)))

fn lnReduce x: Float64 k: Float64 -> Float64
  (if (>= x 2.0) (lnReduce (/ x 2.0) (+ k 1.0)) (if (< x 1.0) (lnReduce (* x 2.0) (- k 1.0)) (+ (* k 0.6931471805599453) (lnSeries x))))

fn lnSeries m: Float64 -> Float64
  (let [(z (/ (- m 1.0) (+ m 1.0))) (z2 (* z z))]
    (* 2.0 (* z (+ 1.0 (+ (/ z2 3.0) (+ (/ (* z2 z2) 5.0) (+ (/ (* z2 (* z2 z2)) 7.0) (/ (* (* z2 z2) (* z2 z2)) 9.0))))))))

fn fastLn x: Float64 -> Float64
  (if (<= x 0.0) -10.0 (lnReduce x 0.0))

fn scoreCnt c: Cnt qterms: (List String) dfm: (Map String Int64) n: Int64 avg: Float64 -> Float64
  (fold (fn [(acc Float64) (t String)] -> Float64
          (match (mapGet c.counts t)
            ((none) acc)
            ((some tf)
              (let [(tfF (int64ToFloat64 tf)) (df (match (mapGet dfm t) ((some x) x) ((none) 1)))
                    (norm (* 1.5 (+ 0.25 (* 0.75 (/ (int64ToFloat64 c.len) avg)))))]
                (+ acc (* (idf df n) (/ (* tfF 2.5) (+ tfF norm)))))))) 0.0 qterms)

fn rankDocs docs: (List FDoc) query: String top: Int64 -> (List FHit)
  (let [(qterms (dedup (terms query))) (qset (fold (fn [(m (Map String Bool)) (t String)] -> (Map String Bool) (mapSet m t true)) (mapEmpty) qterms))
        (cnts (countDocs docs qset qterms (list)))
        (n (listLength docs))
        (dfm (fold (fn [(m (Map String Int64)) (c Cnt)] -> (Map String Int64) (fold (fn [(m2 (Map String Int64)) (t String)] -> (Map String Int64) (if (mapHas? c.counts t) (mapSet m2 t (+ 1 (match (mapGet m2 t) ((some x) x) ((none) 0)))) m2)) m qterms)) (mapEmpty) cnts))
        (total (fold (fn [(a Int64) (c Cnt)] -> Int64 (+ a c.len)) 0 cnts))
        (avg (if (= (listLength cnts) 0) 1.0 (max 1.0 (/ (int64ToFloat64 total) (int64ToFloat64 (listLength cnts))))))
        (hits (map (fn [(c Cnt)] -> FHit (FHit :doc c.doc :score (scoreCnt c qterms dfm n avg))) cnts))
        (sorted (listSortBy (fn [(h FHit)] -> Int64 (- 0 (optionOr (float64ToInt64 (* h.score 1000.0)) 0))) hits))]
    (listTake sorted (min (listLength sorted) (max 0 top))))

fn dedup xs: (List String) -> (List String)
  (mapKeys (fold (fn [(m (Map String Bool)) (t String)] -> (Map String Bool) (mapSet m t true)) (mapEmpty) xs))

fn hitRow h: FHit -> String
  (str "(:hit :id " (q h.doc.id) " :file " (q h.doc.file) " :line " (stringFromInt64 h.doc.line) " :score " (stringFromFloat64 (/ (int64ToFloat64 (optionOr (float64ToInt64 (* h.score 100.0)) 0)) 100.0)) " :title " (q (rowDo h.doc.text)) ")")

fn ! allDocs! root: String areas: (List String) -> (Pair (List FDoc) Int64)
  (let [(rows (flat (map (fn [(a String)] -> (List FDoc) (areaDocs! root a)) areas)))
        (tg (if (listContains? areas "tags") (tagDocs! root) (pair (list) 0)))]
    (pair (listAppend rows (pairFirst tg)) (pairSecond tg)))

fn ! findOp! id: Int64 root: String kw: (Map String String) -> k/EditOutcome
  (let [(text (k/kwOr kw "text" "")) (inArg (k/kwOr kw "in" "")) (topArg (k/kwOr kw "top" "10"))
        (areas (if (stringEmpty? inArg) (list "backlog" "decisions" "principles" "tags") (filter (fn [(a String)] -> Bool (not (stringEmpty? a))) (stringSplit (stringReplace inArg "," " ") " "))))
        (top (match (stringToInt64 topArg) ((some n) n) ((none) 10)))]
    (if (stringEmpty? (stringTrim text))
      (k/EditOutcome :lines (list (str "  (:step :id " (stringFromInt64 id) " :op \"mem\" :status \"rejected\" :error-code \":ERR_MISSING_ARG\" :message \"find requires :text\")")) :errCount 1)
      (let [(ad (allDocs! root areas)) (hits (rankDocs (pairFirst ad) text top))]
        (k/EditOutcome :lines (list (str "  (:step :id " (stringFromInt64 id) " :op \"mem\" :status \"ok\" :count " (stringFromInt64 (listLength hits)) " :docs " (stringFromInt64 (listLength (pairFirst ad))) " :cache " (if (< (pairSecond ad) 0) "\"writeFailed\"" "\"ok\"") " :hits [" (stringJoin (map hitRow hits) " ") "])")) :errCount 0))))



fn strEnd bs: Bytes n: Int64 i: Int64 -> Int64
  (if (>= i n) n
    (let [(b (bytesGet bs i))]
      (cond ((= b 92) (strEnd bs n (+ i 2))) ((= b 34) i) (else (strEnd bs n (+ i 1))))))

fn doFull text: String -> String
  (match (stringIndexOf text " :do \"")
    ((some i) (let [(bs (stringToBytes text)) (st (+ i 6))] (sliceOr text st (strEnd bs (bytesLength bs) st))))
    ((none) ""))

(schema DupHit (:f id String) (:f file String) (:f line Int64) (:f sim Float64))

(schema DupDoc (:f doc FDoc) (:f terms (List String)))

fn dupDocs docs: (List FDoc) -> (List DupDoc)
  (filterDocs (map (fn [(d FDoc)] -> DupDoc (DupDoc :doc d :terms (dedup (terms (doFull d.text))))) docs))

fn filterDocs xs: (List DupDoc) -> (List DupDoc)
  (filter (fn [(x DupDoc)] -> Bool (not (listEmpty? x.terms))) xs)

fn idfW df: Int64 n: Int64 -> Float64
  (let [(x (+ 1.0 (/ (+ (- (int64ToFloat64 n) (int64ToFloat64 df)) 0.5) (+ (int64ToFloat64 df) 0.5))))] (fastLn x))

fn weight t: String dfm: (Map String Int64) aset: (Map String Bool) n: Int64 -> Float64
  (let [(df (+ (match (mapGet dfm t) ((some c) c) ((none) 0)) (if (mapHas? aset t) 1 0))) (w (idfW df (+ n 1)))] (* w w))

fn sumW ts: (List String) dfm: (Map String Int64) aset: (Map String Bool) n: Int64 -> Float64
  (fold (fn [(acc Float64) (t String)] -> Float64 (+ acc (weight t dfm aset n))) 0.0 ts)

fn dupHits docs: (List FDoc) newDo: String selfId: String thr: Float64 -> (List DupHit)
  (let [(a (dedup (terms newDo))) (aset (fold (fn [(m (Map String Bool)) (t String)] -> (Map String Bool) (mapSet m t true)) (mapEmpty) a))
        (ds (dupDocs docs)) (n (listLength ds))
        (dfm (fold (fn [(m (Map String Int64)) (x DupDoc)] -> (Map String Int64) (fold (fn [(m2 (Map String Int64)) (t String)] -> (Map String Int64) (mapSet m2 t (+ 1 (match (mapGet m2 t) ((some c) c) ((none) 0))))) m x.terms)) (mapEmpty) ds))
        (na (sumW a dfm aset n))
        (hits (filterMap2 (fn [(x DupDoc)] -> (Option DupHit)
                (if (= x.doc.id selfId) (none)
                  (let [(common (filter (fn [(t String)] -> Bool (mapHas? aset t)) x.terms))
                        (num (sumW common dfm aset n)) (nb (sumW x.terms dfm aset n))
                        (sim (if (or (<= na 0.0) (<= nb 0.0)) 0.0 (/ num (sqrt (* na nb)))))]
                    (if (>= sim thr) (some (DupHit :id x.doc.id :file x.doc.file :line x.doc.line :sim sim)) (none))))) ds))]
    (if (< (listLength a) 4) (list) (listSortBy (fn [(h DupHit)] -> Int64 (- 0 (optionOr (float64ToInt64 (* h.sim 1000.0)) 0))) hits)))

fn filterMap2 f: (Fn (DupDoc) (Option DupHit)) xs: (List DupDoc) -> (List DupHit)
  (fold (fn [(acc (List DupHit)) (x DupDoc)] -> (List DupHit) (match (f x) ((some h) (cons h acc)) ((none) acc))) (list) xs)

fn ! dupCandidates! root: String rel: String -> (List FDoc)
  (let [(back (areaDocs! root "backlog")) (own (if (stringContains? rel "backlog-") (list) (ledgerDocs! root (str ".asl/mem/" rel))))]
    (listAppend back own))

fn idsIn s: String -> (List String)
  (filter (fn [(t String)] -> Bool (not (stringEmpty? t))) (stringSplit (stringReplace (stringReplace (stringReplace s "(" " ") ")" " ") "," " ") " "))

fn dupRefusal id: Int64 hits: (List DupHit) -> k/EditOutcome
  (k/EditOutcome :lines (list (str "  (:step :id " (stringFromInt64 id) " :op \"mem\" :status \"rejected\" :error-code \":ERR_LIKELY_DUP\" :message "
      (q (str "the row's :do reads like " (stringJoin (map (fn [(h DupHit)] -> String h.id) hits) ", ") "; add :overrides with those ids to add it anyway"))
      " :matches [" (stringJoin (map (fn [(h DupHit)] -> String (str "(:match :id " (q h.id) " :file " (q h.file) " :line " (stringFromInt64 h.line) " :sim " (stringFromFloat64 (/ (int64ToFloat64 (optionOr (float64ToInt64 (* h.sim 100.0)) 0)) 100.0)) ")")) hits) " ") "])")) :errCount 1)

; (:m :do "add refuses a new row whose :do text has idf-weighted cosine over stemmed terms of 0.5 or more with an existing backlog row of another id (calibrated on the 1439 :do rows of the backlog of 2026-12-04: nearest other-id neighbour p99 0.46, the three true duplicates found by hand at 0.59-0.61, related follow-ups at 0.54); :overrides lists the ids it is declared distinct from")
fn ! dupOpen! root: String rel: String staged: String row: String key: String overrides: String -> (List DupHit)
  (let [(nd (doFull row)) (own (str ".asl/mem/" rel))
        (docs (listAppend (filter (fn [(d FDoc)] -> Bool (!= d.file own)) (areaDocs! root "backlog")) (rowDocs own staged)))]
    (if (stringEmpty? nd) (list)
      (filter (fn [(h DupHit)] -> Bool (not (listContains? (idsIn overrides) h.id))) (dupHits docs nd key 0.5))))

fn dupWarn hits: (List DupHit) -> String
  (str "(:likelyDup :matches [" (stringJoin (map (fn [(h DupHit)] -> String (str "(:match :id " (q h.id) " :file " (q h.file) " :line " (stringFromInt64 h.line) " :sim " (stringFromFloat64 (/ (int64ToFloat64 (optionOr (float64ToInt64 (* h.sim 100.0)) 0)) 100.0)) ")")) hits) " ") "])")

