(module asl-know/know
  :x [generatedIndex? genReceipt genLineOf genLine! dropStaleIndexes! rendered! cardsDir staleFiles! staleDetail! ratchetRows! ratchetDiff shrinkRatchet! writeCards! know! main]
  :i [(asl-know/render :a r) (asl-know/query :a qy)])

; (:m :tags (know) :note "asl know: gen writes asl-know/cards from source, check fails on any byte drift, q answers an intent query from the written cards")

fn cardsDir root: String -> String
  (str root "/asl/packages/asl-know/cards")

fn cardText c: r/Card -> String
  (str (stringJoin (cons c.line c.rows) "\n") "\n")

fn ! rendered! root: String -> (List (Pair String String))
  (let [(cards (r/allCards! root))]
    (listAppend (r/indexFiles (r/groupsOf! root) cards)
          (map (fn [(c r/Card)] -> (Pair String String) (pair (r/cardFile c.id) (cardText c))) cards)))

fn ! staleFiles! root: String -> (List String)
  (let [(want (rendered! root))
        (dir (cardsDir root))
        (names (resultOr (dirList dir) (list)))
        (drift (listFlatMap (fn [(p (Pair String String))] -> (List String)
                              (match (fileReadString (str dir "/" (pairFirst p)))
                                ((err _) (list (str (pairFirst p) " absent")))
                                ((ok t) (if (= t (pairSecond p)) (list) (list (str (pairFirst p) " differs"))))))
                            want))
        (extra (map (fn [(n String)] -> String (str n " unexpected"))
                    (filter (fn [(n String)] -> Bool (not (listAny? (fn [(p (Pair String String))] -> Bool (= (pairFirst p) n)) want))) names)))]
    (listAppend drift extra))

fn clip200 s: String -> String
  (if (> (stringLength s) 200) (str (optionOr (stringSlice s 0 200) s) "...") s)

fn firstRowDiff want: (List String) have: (List String) n: Int64 -> String
  (cond
    ((and (listEmpty? want) (listEmpty? have)) "rows equal, only the trailing newline differs")
    ((listEmpty? want) (str "row " (stringFromInt64 n) " unexpected: " (clip200 (optionOr (listHead have) ""))))
    ((listEmpty? have) (str "row " (stringFromInt64 n) " missing, expected: " (clip200 (optionOr (listHead want) ""))))
    ((= (optionOr (listHead want) "") (optionOr (listHead have) "")) (firstRowDiff (listDrop want 1) (listDrop have 1) (+ n 1)))
    (else (str "row " (stringFromInt64 n) " expected: " (clip200 (optionOr (listHead want) "")) " | actual: " (clip200 (optionOr (listHead have) "")))))

; (:m :do "one line per stale card file: the file, then the first differing row with expected and actual text; the regen command is appended once")
fn ! staleDetail! root: String stale: (List String) -> String
  (let [(want (rendered! root))]
    (stringJoin (map (fn [(s String)] -> String
                       (let [(name (optionOr (listHead (stringSplit s " ")) s))
                             (exp (optionMap (fn [(p (Pair String String))] -> String (pairSecond p)) (listHead (filter (fn [(p (Pair String String))] -> Bool (= (pairFirst p) name)) want))))
                             (act (resultOr (fileReadString (str (cardsDir root) "/" name)) ""))]
                         (match exp
                           ((some e) (str s " in package " (optionOr (listHead (stringSplit name ".")) name) ": " (firstRowDiff (stringLines e) (stringLines act) 1)))
                           ((none) s))))
                     (listTake stale 5))
                " ; "))

fn ! ratchetRows! root: String -> (List String)
  (filter (fn [(l String)] -> Bool (not (stringEmpty? l)))
    (map (fn [(l String)] -> String (optionOr (r/unquoteRow l) ""))
         (stringLines (resultOr (fileReadString (str root "/asl/packages/asl-know/missing.asn")) ""))))

fn ratchetDiff listed: (List String) computed: (List String) -> (Pair (List String) (List String))
  (pair (filter (fn [(m String)] -> Bool (not (listContains? listed m))) computed)
        (filter (fn [(m String)] -> Bool (not (listContains? computed m))) listed))

; (:m :ref KNOW-TIER-LOWS2 :do "a file is this generator's own when it opens with the L0g group head that indexFiles writes; a hand-made index-*.asn lacks it and is never deleted (check still reports it as unexpected)")
fn ! generatedIndex? path: String -> Bool
  (match (fileReadString path)
    ((err _) false)
    ((ok text) (stringStartsWith? text (r/groupMarker))))

; (:m :ref KNOW-TIER-LOWS :ref KNOW-TIER-LOWS2 :do "gen removes an index-GROUP.asn whose group is gone: an index-*.asn in the cards dir that is not among the rendered files and carries the generator's head is deleted, so a dropped group leaves no stale file for check to report; one without the head is a foreign file and stays")
fn ! dropStaleIndexes! dir: String files: (List (Pair String String)) -> (Result Int64 String)
  (let [(stale (filter (fn [(n String)] -> Bool (and (stringStartsWith? n "index-") (and (stringEndsWith? n ".asn") (and (not (listAny? (fn [(p (Pair String String))] -> Bool (= (pairFirst p) n)) files)) (generatedIndex? (str dir "/" n))))))
                       (resultOr (dirList dir) (list))))
        (failed (filter (fn [(n String)] -> Bool (err? (pathRemove (str dir "/" n)))) stale))]
    (if (listEmpty? failed) (ok (listLength files)) (err (str "cannot remove " (optionOr (listHead failed) "")))))

; (:m :ref KNOW-TIER-LOWS3 :do "the gen receipt text, pure: the file count, then :orphans (GROUP/MEMBER of groups.asn members naming no card) and :other (cards that fell to index-other) only when non-empty")
fn genReceipt n: Int64 orphans: (List String) other: (List String) -> String
  (str "(:know :gen :files " n
       (if (listEmpty? orphans) "" (str " :orphans (" (stringJoin (map r/q orphans) " ") ")"))
       (if (listEmpty? other) "" (str " :other (" (stringJoin (map r/q other) " ") ")"))
       ")")

; (:m :ref KNOW-TIER-LOWS3 :do "the receipt for given groups and cards, so a test drives the orphan and other wiring with synthetic rows")
fn genLineOf n: Int64 groups: (List r/Group) cards: (List r/Card) -> String
  (genReceipt n (r/orphanMembers groups cards) (r/otherMembers groups cards))

fn ! genLine! root: String n: Int64 -> String
  (genLineOf n (r/groupsOf! root) (r/allCards! root))

fn ! writeCards! root: String -> (Result Int64 String)
  (let [(files (rendered! root)) (dir (cardsDir root))]
    (match (dirCreate dir)
      ((err e) (err e))
      ((ok _)
        (let [(bad (filter (fn [(p (Pair String String))] -> Bool (err? (fileWrite (str dir "/" (pairFirst p)) (pairSecond p)))) files))]
          (if (listEmpty? bad) (dropStaleIndexes! dir files) (err (str "cannot write " (pairFirst (optionOr (listHead bad) (pair "" ""))))))))))

; (:m :ref COND-AUDIT-FIX :do "missing.asn is a head line and one quoted row per line; the head carries no row count, which nobody read and which made every two branches that shrank the list conflict on line 1")
fn ratchetText rows: (List String) -> String
  (str "(:knowMissing :rule \"an exported symbol without a declaration (nodecl) or a builtin without its prelude doc (nodoc); doc.asn rows are never owed (rule docs); knowCardsTest fails when a row is added or a listed row is fixed, so this list only shrinks\")\n"
       (stringJoin (map r/q rows) "\n") "\n")

fn ! writeRatchet! root: String -> (Result Int64 String)
  (let [(rows (r/missingOf (r/allCards! root)))]
    (match (fileWrite (str root "/asl/packages/asl-know/missing.asn") (ratchetText rows))
      ((err e) (err e))
      ((ok _) (ok (listLength rows)))))

; (:m :ref COND-AUDIT-FIX :do "gen --shrink, the train's derived step: the listed rows the merged source no longer computes are dropped and nothing is ever added, so two merged branches that each fixed a row, or a branch whose generator never ran, leave a list knowCardsTest accepts while a new undocumented export still fails there; no file or nothing to drop writes nothing")
fn ! shrinkRatchet! root: String -> (Result Int64 String)
  (let [(listed (ratchetRows! root))
        (computed (fold (fn [(m (Map String Bool)) (x String)] -> (Map String Bool) (mapSet m x true)) (mapEmpty) (r/missingOf (r/allCards! root))))
        (kept (filter (fn [(x String)] -> Bool (mapHas? computed x)) listed))]
    (if (and (listEmpty? (mapKeys computed)) (not (listEmpty? listed)))
      (err "refusing to shrink: the cards compute no missing rows while missing.asn lists rows; the packages likely failed to scan")
      (if (= (listLength kept) (listLength listed)) (ok 0)
        (match (fileWrite (str root "/asl/packages/asl-know/missing.asn") (ratchetText kept))
          ((err e) (err e))
          ((ok _) (ok (- (listLength listed) (listLength kept))))))))

; (:m :ref NEWPKG-REGISTER :do "gen registers a package no groups.asn row lists in its nearest group before it writes the cards, so a branch that adds a package carries its group row; prints the ids it placed")
fn ! registerPackages! root: String -> (Result Int64 String)
  (let [(path (str root "/asl/packages/asl-know/groups.asn"))
        (text (resultOr (fileReadString path) ""))
        (others (r/otherMembers (r/groupsOf text) (r/allCards! root)))
        (placed (filter (fn [(o String)] -> Bool (not (stringEmpty? (r/registerGroupOf (r/groupsOf text) o)))) others))
        (next (r/registerGroupsText text others))]
    (if (or (listEmpty? placed) (= next text)) (ok 0)
      (match (fileWrite path next)
        ((err e) (err e))
        ((ok _) (do (println (str "(:know :registered (" (stringJoin (map r/q placed) " ") "))")) (ok (listLength placed)))))))

fn ! know! root: String query: String budget: Int64 -> String
  (qy/answer (qy/loadEntries! (cardsDir root)) query budget)

fn indexFileOf group: (Option String) -> String
  (match group
    ((some g) (if (or (stringContains? g "/") (stringContains? g "..")) "index.asn" (str "index-" g ".asn")))
    ((none) "index.asn"))

fn budgetArg args: (List String) -> Int64
  (match (listIndexOf args "--budget")
    ((none) 1200)
    ((some i) (optionOr (match (listGet args (+ i 1)) ((some s) (stringToInt64 s)) ((none) (none))) 1200)))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(cmd (optionOr (listGet args 0) "help"))
        (root (resultOr (realPath (optionOr (listGet args 1) ".")) "."))]
    (cond
      ((= cmd "gen")
        (match (registerPackages! root)
         ((err e) (err e))
         ((ok _) (match (writeCards! root)
          ((err e) (err e))
          ((ok n) (do (println (genLine! root n))
                      (if (not (listContains? args "--shrink")) (ok 0)
                        (match (shrinkRatchet! root) ((err e) (err e)) ((ok k) (do (println (str "(:know :shrink :dropped " k ")")) (ok 0)))))))))))
      ((= cmd "missing")
        (let [(d (ratchetDiff (ratchetRows! root) (r/missingOf (r/allCards! root))))]
          (do (println (str "(:know :missing :new " (listLength (pairFirst d)) ")"))
              (if (listEmpty? (pairFirst d)) () (println (stringJoin (pairFirst d) "\n")))
              (ok 0))))
      ((= cmd "ratchet") (match (writeRatchet! root) ((err e) (err e)) ((ok n) (do (println (str "(:know :ratchet :rows " n ")")) (ok 0)))))
      ((= cmd "check")
        (let [(stale (staleFiles! root))]
          (if (listEmpty? stale)
            (do (println "(:know :check :status ok)") (ok 0))
            (do (println (str "(:know :check :status stale :files (" (stringJoin (map r/q stale) " ") ") :detail " (r/q (staleDetail! root stale)) ")")) (ok 1)))))
      ((= cmd "q") (do (println (know! root (stringJoin (listTake (listDrop args 2) (optionOr (optionMap (fn [(i Int64)] -> Int64 (- i 2)) (listIndexOf args "--budget")) (listLength args))) " ") (budgetArg args))) (ok 0)))
      ((= cmd "index") (do (println (resultOr (fileReadString (str (cardsDir root) "/" (indexFileOf (listGet args 2)))) "(:know :error \"no such index; run gen, groups are listed in index.asn\")")) (ok 0)))
      (else (do (println "(:know :usage \"gen ROOT [--shrink] | check ROOT | missing ROOT | ratchet ROOT | index ROOT [GROUP] | q ROOT words... [--budget N]\")") (ok 2)))))
