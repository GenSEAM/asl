(module asl-know/pack
  :x [Pack Pred Facts Selection pAll pAny pNot pWords pPaths pPkgs pPhase pRole pClient pErr pFact tokensOf globMatch? scoreOf predOf predOfLayer packOf packsOf addPack kindRank rankPacks fillLayer]
  :i [(asl-parser/reader :a rd)])

; (:m :tags (harness) :note "knowledge pack model: pack rows, activation predicates over facts known before the first model call, deterministic rank and layer budget fill; pure, no model call, no env; schema asl/grammar/pack.schema.asn")
enum Pred
  (pAll items: (List Pred))
  (pAny items: (List Pred))
  (pNot inner: Pred)
  (pWords names: (List String))
  (pPaths names: (List String))
  (pPkgs names: (List String))
  (pPhase names: (List String))
  (pRole names: (List String))
  (pClient names: (List String))
  (pErr names: (List String))
  (pFact names: (List String))

(schema Facts (:f words (List String)) (:f paths (List String)) (:f pkgs (List String)) (:f errs (List String)) (:f flags (List String)) (:f phase String) (:f role String) (:f client String))

(schema Pack (:f id String) (:f kind String) (:f layer String) (:f tokens Int64) (:f src String) (:f on Pred) (:f body String))

(schema Selection (:f chosen (List Pack)) (:f dropped (List String)) (:f used Int64) (:f budget Int64))

fn tailOf xs: (List T) -> (List T)
  (optionOr (listTail xs) (list))

fn tokensOf s: String -> Int64
  (/ (+ (* (stringLength s) 5) 17) 18)

fn ch s: String i: Int64 -> String
  (optionOr (stringSlice s i (+ i 1)) "")

fn starTry p: String np: Int64 pn: Int64 s: String k: Int64 sn: Int64 deep: Bool -> Bool
  (cond
    ((globAt p np pn s k sn) true)
    ((>= k sn) false)
    ((and (not deep) (= (ch s k) "/")) false)
    (else (starTry p np pn s (+ k 1) sn deep)))

fn globAt p: String pi: Int64 pn: Int64 s: String si: Int64 sn: Int64 -> Bool
  (cond
    ((>= pi pn) (>= si sn))
    ((= (ch p pi) "*")
      (let [(deep (and (< (+ pi 1) pn) (= (ch p (+ pi 1)) "*")))]
        (starTry p (if deep (+ pi 2) (+ pi 1)) pn s si sn deep)))
    ((>= si sn) false)
    ((= (ch p pi) (ch s si)) (globAt p (+ pi 1) pn s (+ si 1) sn))
    (else false))

fn globMatch? g: String path: String -> Bool
  (globAt g 0 (stringLength g) path 0 (stringLength path))

fn countHave xs: (List String) have: (List String) -> Int64
  (listLength (filter (fn [(x String)] -> Bool (listContains? have x)) xs))

fn factHas f: Facts n: String -> Bool
  (or (listContains? f.flags n) (or (= f.phase n) (or (= f.role n) (= f.client n))))

fn pathHits gs: (List String) paths: (List String) -> Int64
  (listLength (filter (fn [(g String)] -> Bool (listAny? (fn [(p String)] -> Bool (globMatch? g p)) paths)) gs))

fn scoreAll ps: (List Pred) f: Facts acc: Int64 -> Int64
  (match (listHead ps)
    ((none) (if (< acc 1) 1 acc))
    ((some p)
      (let [(s (scoreOf p f))]
        (if (< s 1) 0 (scoreAll (tailOf ps) f (+ acc s))))))

fn scoreOf p: Pred f: Facts -> Int64
  (match p
    ((pAll xs) (scoreAll xs f 0))
    ((pAny xs) (listSum (map (fn [(x Pred)] -> Int64 (scoreOf x f)) xs)))
    ((pNot x) (if (< (scoreOf x f) 1) 1 0))
    ((pWords ws) (countHave ws f.words))
    ((pPaths gs) (* 10000 (pathHits gs f.paths)))
    ((pPkgs ps) (* 10000 (countHave ps f.pkgs)))
    ((pPhase xs) (if (listContains? xs f.phase) 1 0))
    ((pRole xs) (if (listContains? xs f.role) 1 0))
    ((pClient xs) (if (listContains? xs f.client) 1 0))
    ((pErr cs) (* 100 (countHave cs f.errs)))
    ((pFact ns) (if (listAll? (fn [(n String)] -> Bool (factHas f n)) ns) 1 0)))

fn atomText s: rd/SExpr -> String
  (match s ((rd/sexprAtom v) v) (_ ""))

fn unquote s: String -> String
  (if (and (>= (stringLength s) 2) (and (stringStartsWith? s "\"") (stringEndsWith? s "\"")))
    (optionOr (stringSlice s 1 (- (stringLength s) 1)) "")
    s)

fn valueText s: rd/SExpr -> String
  (unquote (atomText s))

fn leafArgs xs: (List rd/SExpr) -> (Result (List String) String)
  (if (listAll? (fn [(x rd/SExpr)] -> Bool (rd/isAtom? x)) xs)
    (ok (map valueText xs))
    (err "pack: predicate arguments must be atoms"))

fn leafOf name: String xs: (List rd/SExpr) -> (Result Pred String)
  (match (leafArgs xs)
    ((err e) (err (str e " in (" name ")")))
    ((ok vs)
      (cond
        ((= name "words") (ok (pWords (map stringLower vs))))
        ((= name "paths") (ok (pPaths vs)))
        ((= name "pkgs") (ok (pPkgs vs)))
        ((= name "phase") (ok (pPhase vs)))
        ((= name "role") (ok (pRole vs)))
        ((= name "client") (ok (pClient vs)))
        ((= name "err") (ok (pErr vs)))
        ((= name "fact") (ok (pFact vs)))
        (else (err (str "pack: unknown predicate " name))))))

fn predsOf xs: (List rd/SExpr) acc: (List Pred) -> (Result (List Pred) String)
  (match (listHead xs)
    ((none) (ok (listReverse acc)))
    ((some x)
      (match (predOf x)
        ((err e) (err e))
        ((ok p) (predsOf (tailOf xs) (cons p acc))))))

fn predOf s: rd/SExpr -> (Result Pred String)
  (let [(xs (rd/sexprToList s))]
    (match (listHead xs)
      ((none) (if (= (atomText s) "always") (ok (pAll (list))) (err "pack: empty predicate")))
      ((some h)
        (let [(name (atomText h)) (args (tailOf xs))]
          (cond
            ((= name "all") (match (predsOf args (list)) ((err e) (err e)) ((ok ps) (ok (pAll ps)))))
            ((= name "any") (match (predsOf args (list)) ((err e) (err e)) ((ok ps) (ok (pAny ps)))))
            ((= name "not")
              (match (predsOf args (list))
                ((err e) (err e))
                ((ok ps) (if (= (listLength ps) 1) (ok (pNot (optionOr (listHead ps) (pAll (list))))) (err "pack: (not) takes exactly one predicate")))))
            (else (leafOf name args)))))))

fn kvGet xs: (List rd/SExpr) key: String -> (Option rd/SExpr)
  (match (listHead xs)
    ((none) (none))
    ((some x) (if (= (atomText x) key) (listHead (tailOf xs)) (kvGet (tailOf xs) key))))

fn factNames xs: (List rd/SExpr) key: String -> (List String)
  (match (kvGet xs key)
    ((some v) (map valueText (rd/sexprToList v)))
    ((none) (list)))

fn predOfLayer row: rd/SExpr -> Pred
  (let [(xs (rd/sexprToList row))
        (whens (factNames xs ":when"))
        (unlesses (factNames xs ":unless"))]
    (pAll (listAppend
            (if (listEmpty? whens) (list) (list (pFact whens)))
            (if (listEmpty? unlesses) (list) (list (pNot (pAny (map (fn [(n String)] -> Pred (pFact (list n))) unlesses))))))))

fn kindRank k: String -> Int64
  (cond
    ((= k "rule") 0)
    ((= k "practice") 1)
    ((= k "template") 2)
    ((= k "card") 3)
    ((= k "guide") 4)
    (else 9))

fn packLoop xs: (List rd/SExpr) acc: Pack -> (Result Pack String)
  (match (listHead xs)
    ((none) (ok acc))
    ((some k)
      (let [(key (atomText k)) (rest (tailOf xs))]
        (match (listHead rest)
          ((none) (err (str "pack " acc.id ": key " key " has no value")))
          ((some v)
            (let [(next (tailOf rest))]
              (cond
                ((= key ":id") (packLoop next (with acc :id (valueText v))))
                ((= key ":kind") (packLoop next (with acc :kind (valueText v))))
                ((= key ":layer") (packLoop next (with acc :layer (valueText v))))
                ((= key ":src") (packLoop next (with acc :src (valueText v))))
                ((= key ":body") (packLoop next (with acc :body (rd/renderSexpr v))))
                ((= key ":tokens")
                  (match (stringToInt64 (valueText v))
                    ((some n) (if (< n 1) (err (str "pack " acc.id ": :tokens must be at least 1")) (packLoop next (with acc :tokens n))))
                    ((none) (err (str "pack " acc.id ": :tokens is not an integer")))))
                ((= key ":on")
                  (match (predOf v)
                    ((err e) (err (str "pack " acc.id ": " e)))
                    ((ok p) (packLoop next (with acc :on p)))))
                (else (err (str "pack " acc.id ": unknown key " key))))))))))

fn packChecked p: Pack -> (Result Pack String)
  (cond
    ((not (stringContains? p.id "/")) (err (str "pack " p.id ": id must be ns/name")))
    ((not (listContains? (list "rule" "card" "practice" "template" "guide") p.kind)) (err (str "pack " p.id ": unknown kind " p.kind)))
    ((not (listContains? (list "L0" "L1" "L2" "L3") p.layer)) (err (str "pack " p.id ": unknown layer " p.layer)))
    ((stringEmpty? p.body) (err (str "pack " p.id ": missing :body")))
    (else (ok (if (< p.tokens 1) (with p :tokens (tokensOf p.body)) p))))

fn packOf row: rd/SExpr -> (Result Pack String)
  (let [(xs (rd/sexprToList row))]
    (if (= (stringReplace (atomText (optionOr (listHead xs) (rd/sexprAtom ""))) ":" "") "pack")
      (match (packLoop (tailOf xs) (Pack :id "" :kind "" :layer "" :tokens -1 :src "" :on (pAll (list)) :body ""))
        ((err e) (err e))
        ((ok p) (packChecked p)))
      (err "pack: a row must start with (:pack")))

fn addPack acc: (List Pack) p: Pack -> (Result (List Pack) String)
  (match (listHead (filter (fn [(q Pack)] -> Bool (= q.id p.id)) acc))
    ((some q) (err (str "pack: duplicate id " p.id " from " q.src " and " p.src)))
    ((none) (ok (listAppend acc (list p)))))

fn rowsLoop rows: (List rd/SExpr) acc: (List Pack) -> (Result (List Pack) String)
  (match (listHead rows)
    ((none) (ok acc))
    ((some r)
      (match (packOf r)
        ((err e) (err e))
        ((ok p)
          (match (addPack acc p)
            ((err e) (err e))
            ((ok next) (rowsLoop (tailOf rows) next)))))))

fn packsOf text: String -> (Result (List Pack) String)
  (let [(kept (filter (fn [(l String)] -> Bool (not (stringStartsWith? (stringTrim l) ";"))) (stringLines text)))]
    (rowsLoop (rd/sexprToList (rd/parseSexpr (str "(" (stringJoin kept "\n") ")"))) (list)))

fn scoredIn packs: (List Pack) f: Facts layer: String -> (List (Pair Pack Int64))
  (filter (fn [(x (Pair Pack Int64))] -> Bool (> (pairSecond x) 0))
    (map (fn [(p Pack)] -> (Pair Pack Int64) (pair p (if (= p.layer layer) (scoreOf p.on f) 0))) packs))

fn rankPacks packs: (List Pack) f: Facts layer: String -> (List Pack)
  (let [(byId (listSortBy (fn [(x (Pair Pack Int64))] -> String (idOfPair x)) (scoredIn packs f layer)))
        (byRank (listSortBy (fn [(x (Pair Pack Int64))] -> Int64 (rankKey x)) byId))]
    (map (fn [(x (Pair Pack Int64))] -> Pack (pairFirst x)) byRank))

fn idOfPair x: (Pair Pack Int64) -> String
  (let [(p (pairFirst x))] p.id)

fn rankKey x: (Pair Pack Int64) -> Int64
  (let [(p (pairFirst x))] (- (* (kindRank p.kind) 1000000000000000) (pairSecond x)))

fn idOf p: Pack -> String
  p.id

fn fillLoop ps: (List Pack) room: Int64 used: Int64 chosen: (List Pack) budget: Int64 -> Selection
  (match (listHead ps)
    ((none) (Selection :chosen (listReverse chosen) :dropped (list) :used used :budget budget))
    ((some p)
      (if (> p.tokens room)
        (Selection :chosen (listReverse chosen) :dropped (map idOf ps) :used used :budget budget)
        (fillLoop (tailOf ps) (- room p.tokens) (+ used p.tokens) (cons p chosen) budget))))

fn fillLayer packs: (List Pack) f: Facts layer: String budget: Int64 -> Selection
  (fillLoop (rankPacks packs f layer) (if (< budget 0) 0 budget) 0 (list) (if (< budget 0) 0 budget))
