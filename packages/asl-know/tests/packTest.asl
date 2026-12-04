(module asl-know/packTest
  :x [runTests]
  :i [(asl-know/pack :a p) (asl-parser/reader :a rd)])

fn tailOf xs: (List T) -> (List T)
  (optionOr (listTail xs) (list))

fn fx -> String
  (stringJoin (list
    "(:pack :id t/a :kind rule :layer L1 :tokens 10 :src fxa :on (words alpha) :body (ra))"
    "(:pack :id t/b :kind practice :layer L1 :tokens 10 :src fxb :on (all (words alpha) (words beta)) :body (rb))"
    "(:pack :id t/c :kind card :layer L1 :tokens 10 :src fxc :on (pkgs asl-know) :body (rc))"
    "(:pack :id t/d :kind template :layer L1 :tokens 10 :src fxd :on (any (words alpha) (words beta)) :body (rd))"
    "(:pack :id t/e :kind guide :layer L1 :tokens 10 :src fxe :on (paths asl/packages/asl-know/**) :body (re))"
    "(:pack :id t/f :kind practice :layer L1 :tokens 10 :src fxf :on (not (words alpha)) :body (rf))"
    "(:pack :id t/g :kind card :layer L2 :tokens 5 :src fxg :on (err ERR_USE_RAW) :body (rg))"
    "(:pack :id t/h :kind card :layer L1 :src fxh :body (x y z))") " ")

fn facts w: (List String) pa: (List String) pk: (List String) fl: (List String) ph: String -> p/Facts
  (p/Facts :words w :paths pa :pkgs pk :errs (list) :flags fl :phase ph :role "" :client "")

fn packsFx -> (List p/Pack)
  (match (p/packsOf (fx)) ((ok ps) ps) ((err _) (list)))

fn ids ps: (List p/Pack) -> (List String)
  (map (fn [(x p/Pack)] -> String x.id) ps)

fn idsOf s: p/Selection -> (List String)
  (ids s.chosen)

fn sc text: String f: p/Facts -> Int64
  (match (p/predOf (rd/parseSexpr text)) ((ok x) (p/scoreOf x f)) ((err _) -1))

fn errOf r: (Result (List p/Pack) String) -> String
  (match r ((err e) e) ((ok _) ""))

fn rowErr row: String -> (List String)
  (let [(e (errOf (p/packsOf row)))] (if (stringEmpty? e) (list) (list e)))

fn layersIn s: rd/SExpr -> (List rd/SExpr)
  (let [(xs (rd/sexprToList s))
        (below (listFlatMap layersIn xs))]
    (if (= (headAtom xs) ":layer") (cons s below) below))

fn headAtom xs: (List rd/SExpr) -> String
  (match (listHead xs) ((some (rd/sexprAtom v)) v) (_ ""))

fn namesAfter xs: (List rd/SExpr) key: String -> (List String)
  (match (listHead xs)
    ((none) (list))
    ((some x)
      (if (= (headAtom (list x)) key)
        (match (listHead (tailOf xs)) ((some v) (map (fn [(a rd/SExpr)] -> String (headAtom (list a))) (rd/sexprToList v))) ((none) (list)))
        (namesAfter (tailOf xs) key))))

fn oracle row: rd/SExpr fs: (List String) -> Bool
  (let [(xs (rd/sexprToList row))
        (whens (namesAfter xs ":when"))
        (unlesses (namesAfter xs ":unless"))]
    (and (listAll? (fn [(w String)] -> Bool (listContains? fs w)) whens)
         (not (listAny? (fn [(u String)] -> Bool (listContains? fs u)) unlesses))))

fn factSets -> (List (List String))
  (list (list) (list "shell") (list "chat") (list "shell" "asl" "git") (list "shell" "asl" "git" "implement" "aslProject" "tools")
        (list "agy" "subagent" "once") (list "agy" "subagent") (list "chat" "once") (list "tools" "asex") (list "codex" "shell")
        (list "session" "foreign" "distill") (list "git" "chat") (list "implement" "tools" "asex"))

fn mismatches rows: (List rd/SExpr) -> (List String)
  (listFlatMap (fn [(row rd/SExpr)] -> (List String)
                 (listFlatMap (fn [(fs (List String))] -> (List String)
                                (let [(got (> (p/scoreOf (p/predOfLayer row) (facts (list) (list) (list) fs "")) 0))]
                                  (if (= got (oracle row fs)) (list) (list (str (stringJoin fs ",") " " (headAtom (tailOf (rd/sexprToList row))))))))
                              (factSets)))
               rows)

fn ! runTests -> Bool
  (let [(ps (packsFx))
        (fa (facts (list "alpha") (list) (list) (list) ""))
        (fb (facts (list "alpha" "beta") (list "asl/packages/asl-know/src/pack.asl") (list "asl-know") (list) ""))
        (sel (p/fillLayer ps fb "L1" 1000))
        (tight (p/fillLayer ps fb "L1" 25))
        (h5 (resultOr (fileReadString "asl/grammar/harness5.asn") ""))
        (rows (layersIn (rd/parseSexpr (str "(" h5 ")"))))]
    (do
      (assert (= (listLength ps) 8) (str "fixture loads 8 packs, got " (listLength ps) " " (errOf (p/packsOf (fx)))))
      (assert (= (idsOf (p/fillLayer ps fa "L1" 1000)) (list "t/a" "t/d" "t/h")) "alpha only: rule, template any-of, always card; b needs both words, f is not-alpha")
      (assert (= (sc "(all (words alpha) (words beta))" fa) 0) "all fails when one child fails")
      (assert (> (sc "(any (words alpha) (words beta))" fa) 0) "any holds when one child holds")
      (assert (> (sc "(all (words alpha) (words beta))" fb) 0) "all holds when every child holds")
      (assert (= (idsOf sel) (list "t/a" "t/b" "t/d" "t/c" "t/h" "t/e")) (str "rank is kind order then score then id: " (stringJoin (idsOf sel) " ")))
      (assert (= (idsOf (p/fillLayer (listReverse ps) fb "L1" 1000)) (idsOf sel)) "input order does not change the selection")
      (assert (= (idsOf (p/fillLayer ps fb "L2" 1000)) (list)) "a pack of another layer, or an err pack without the err, is not chosen")
      (assert (= (listLength (p/fillLayer ps fb "L1" 1000).dropped) 0) "nothing dropped when every pack fits")
      (assert (and (= (idsOf tight) (list "t/a" "t/b")) (= tight.used 20) (= tight.budget 25)) "budget 25 keeps the two best 10-token packs")
      (assert (= tight.dropped (list "t/d" "t/c" "t/h" "t/e")) "overflow drops the lowest ranked packs and names them")
      (assert (<= tight.used tight.budget) "used never exceeds the budget")
      (assert (and (= (listLength (idsOf (p/fillLayer ps fb "L1" 0))) 0) (= (listLength (p/fillLayer ps fb "L1" 0).dropped) 6)) "budget 0 drops every matching pack")
      (assert (= (listLength (idsOf (p/fillLayer ps fb "L1" -5))) 0) "a negative budget behaves as 0")
      (assert (= (idsOf (p/fillLayer ps fb "L1" 30)) (list "t/a" "t/b" "t/d")) "an exact fit is kept")
      (assert (= (idsOf (p/fillLayer ps (p/Facts :words (list) :paths (list) :pkgs (list) :errs (list "ERR_USE_RAW") :flags (list) :phase "" :role "" :client "") "L2" 10)) (list "t/g")) "an err fact activates the L2 pack")
      (assert (= (listLength (filter (fn [(x p/Pack)] -> Bool (= x.id "t/h")) ps)) 1) "the default predicate is always")
      (assert (= (p/tokensOf "(x y z)") 2) "tokens estimate is bytes/3.6 rounded up")
      (assert (= (listLength (filter (fn [(x p/Pack)] -> Bool (and (= x.id "t/h") (= x.tokens 2))) ps)) 1) "an absent :tokens is estimated from the body")
      (assert (p/globMatch? "asl/**" "asl/a/b.asl") "** spans segments")
      (assert (not (p/globMatch? "asl/*" "asl/a/b")) "* stays inside a segment")
      (assert (and (p/globMatch? "*.asl" "x.asl") (not (p/globMatch? "*.asl" "x.asn"))) "suffix glob")
      (assert (and (> (sc "(phase implement)" (facts (list) (list) (list) (list) "implement")) 0) (= (sc "(phase implement)" fa) 0)) "phase predicate")
      (assert (> (sc "(fact shell asl)" (facts (list) (list) (list) (list "shell" "asl") "")) 0) "fact holds when all listed facts are set")
      (assert (= (sc "(fact shell asl)" (facts (list) (list) (list) (list "shell") "")) 0) "fact fails when one is missing")
      (assert (> (sc "(fact implement)" (facts (list) (list) (list) (list) "implement")) 0) "a fact name also matches the phase")
      (assert (> (sc "(not (words zzz))" fa) 0) "not of a miss holds")
      (assert (= (sc "(words ALPHA)" fa) 1) "word match is case-insensitive on the predicate side")
      (assert (> (sc "(pkgs asl-know)" fb) (sc "(words alpha beta)" fb)) "a package match outranks word matches")
      (assert (> (listLength (rowErr "(:pack :id t/x :kind widget :layer L1 :body (x))")) 0) "unknown kind is refused")
      (assert (> (listLength (rowErr "(:pack :id t/x :kind card :layer L9 :body (x))")) 0) "unknown layer is refused")
      (assert (> (listLength (rowErr "(:pack :id x :kind card :layer L1 :body (x))")) 0) "id without namespace is refused")
      (assert (> (listLength (rowErr "(:pack :id t/x :kind card :layer L1)")) 0) "missing body is refused")
      (assert (> (listLength (rowErr "(:pack :id t/x :kind card :layer L1 :body (x) :bogus 1)")) 0) "unknown key is refused")
      (assert (> (listLength (rowErr "(:pack :id t/x :kind card :layer L1 :on (sometimes x) :body (x))")) 0) "unknown predicate is refused")
      (assert (> (listLength (rowErr "(:pack :id t/x :kind card :layer L1 :on (not (words a) (words b)) :body (x))")) 0) "not takes one predicate")
      (assert (> (listLength (rowErr "(:pack :id t/x :kind card :layer L1 :tokens many :body (x))")) 0) "non-integer tokens refused")
      (assert (> (listLength (rowErr "(:pack :id t/x :kind card :layer L1 :tokens 0 :body (x))")) 0) "zero tokens refused")
      (assert (stringContains? (errOf (p/packsOf "(:pack :id t/x :kind card :layer L1 :src s1 :body (x)) (:pack :id t/x :kind rule :layer L0 :src s2 :body (y))")) "s1 and s2") "duplicate id names both sources")
      (assert (> (listLength rows) 30) (str "harness5 yields its layer rows, got " (listLength rows)))
      (assert (listEmpty? (mismatches rows)) (str "harness5 :when/:unless rows load unchanged as predicates: " (stringJoin (mismatches rows) "; ")))
      true))
