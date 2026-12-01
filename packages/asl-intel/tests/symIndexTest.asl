(module asl-intel/tests/symIndexTest
  :x [runTests]
  :i [(asl-intel/symIndex :a si)
      (asl-forms/search :a s)
      (asl-proc/gitFixture :a fr)])

fn ! scratch! tag: String -> String
  (str (resultOr (realPath "/tmp") "/tmp") "/aslSymIndex-" tag "-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (nowNs)))

fn row line: Int64 name: String -> si/DefRow
  (si/DefRow :line line :name name)

fn sameRows? a: (List si/DefRow) b: (List si/DefRow) -> Bool
  (and (= (listLength a) (listLength b))
       (listAll? (fn [(p (Pair si/DefRow si/DefRow))] -> Bool (let [(x (pairFirst p)) (y (pairSecond p))] (and (= x.line y.line) (= x.name y.name)))) (zip a b)))

fn testEntryText -> Bool
  (let [(rows (list (row 3 "plain") (row 9 "q\"uote\\back")))
        (text (si/entryText "k1" rows))]
    (do (assert (match (si/parseEntry "k1" text) ((some got) (sameRows? got rows)) ((none) false)) "an entry reads back the rows it was written with, escapes included")
        (assert (none? (si/parseEntry "k2" text)) "an entry written for another key never answers")
        (assert (none? (si/parseEntry "k1" (optionOr (stringSlice text 0 (- (stringLength text) 3)) ""))) "a truncated entry never answers")
        (assert (none? (si/parseEntry "k1" (str text "(:d 12 \"extra\")\n"))) "an entry with more rows than its header never answers")
        true))

fn ! testStoreLookup -> Bool
  (let [(store (scratch! "store"))
        (build (fn [(t String)] -> (List si/DefRow) (list (row 1 t))))
        (key (si/indexKey "tag" "asl" "git:abc"))
        (first (si/defsFor! store key "alpha" build))
        (second (si/defsFor! store key "beta" build))
        (_w (fileWrite (si/entryPath store key) (si/entryText "otherKey" (list (row 7 "stale")))))
        (third (si/defsFor! store key "gamma" build))
        (unpinned (si/defsFor! store "" "delta" build))
        (_r (pathRemove store))]
    (do (assert (and (not first.hit) (stringEmpty? first.writeError)) (str "a miss builds and stores: " first.writeError))
        (assert (and second.hit (sameRows? second.rows (list (row 1 "alpha")))) "the same key is served from the store, not rebuilt")
        (assert (and (not third.hit) (and third.rebuilt (sameRows? third.rows (list (row 1 "gamma"))))) "an entry naming another key is rebuilt, its rows never served")
        (assert (and (not unpinned.pinned) (sameRows? unpinned.rows (list (row 1 "delta")))) "an unpinned lookup builds and is reported unpinned")
        true))

fn fixtureA -> String
  "(module fx/a :x [route])\n\nfn route op: String -> Int64\n  (cond\n    ((= op \"zqDispatchKey\") 1)\n    (else 0))\n\n; zqDispatchKey is documented here only\nfn zqOther -> Int64\n  (route \"x\")\n"

fn fixtureB shift: Bool -> String
  (str "(module fx/b :x [zqHelper])\n" (if shift "\n; moved down\n" "") "\nfn zqHelper x: Int64 -> Int64\n  (+ x 1)\n")

fn ctxOf ws: String home: String -> s/KnowCtx
  (s/KnowCtx :ws ws :toolRoot "" :binDir "" :vfsDir "" :toolsFile "" :home home)

fn kw pairs: (List (Pair String String)) -> (Map String String)
  (fold (fn [(m (Map String String)) (p (Pair String String))] -> (Map String String) (mapSet m (pairFirst p) (pairSecond p))) (mapEmpty) pairs)

fn ! q! ws: String home: String pairs: (List (Pair String String)) -> String
  (let [(o (s/queryStep! (ctxOf ws home) 1 (kw pairs) (list)))] (stringJoin o.lines "\n"))

fn withoutIndex out: String -> String
  (match (stringIndexOf out " :index (")
    ((none) out)
    ((some i) (optionOr (stringSlice out 0 i) out)))

fn ! entryFiles! dir: String -> (List String)
  (match (dirList dir)
    ((err _) (list))
    ((ok names) (fold (fn [(acc (List String)) (n String)] -> (List String)
                        (let [(p (str dir "/" n))]
                          (if (stringEndsWith? n ".asn") (cons p acc) (listAppend acc (entryFiles! p)))))
                      (list) names)))

fn ! testQueryIndex -> Bool
  (let [(ws (scratch! "ws"))
        (home (scratch! "home"))
        (_d (dirCreate (str ws "/src")))
        (made (fr/initContained! ws))
        (_a (fileWrite (str ws "/src/a.asl") (fixtureA)))
        (_b (fileWrite (str ws "/src/b.asl") (fixtureB false)))
        (zq (list (pair "text" "zq") (pair "limit" "5")))
        (cold (q! ws home zq))
        (warm (q! ws home zq))
        (fresh (q! ws "" zq))
        (_c (fileWrite (str ws "/src/b.asl") (fixtureB true)))
        (moved (q! ws home zq))
        (entries (entryFiles! (si/defaultStore home)))
        (_t (map (fn [(p String)] -> Bool (ok? (fileWrite p (si/entryText "bogusKey" (list))))) entries))
        (tampered (q! ws home zq))
        (code (q! ws home (list (pair "text" "zqDispatchKey"))))
        (strings (q! ws home (list (pair "text" "zqDispatchKey") (pair "in" "strings"))))
        (files (q! ws home (list (pair "text" "zq") (pair "in" "all") (pair "shape" "files"))))
        (count (q! ws home (list (pair "text" "zq") (pair "in" "all") (pair "shape" "count"))))
        (badShape (q! ws home (list (pair "text" "zq") (pair "shape" "table"))))
        (_r (map (fn [(p String)] -> Bool (ok? (pathRemove p))) (list ws home)))]
    (do (assert (ok? made) "fixture repository initialised")
        (assert (stringContains? cold ":defs (\"src/a.asl:9#zqOther\" \"src/b.asl:3#zqHelper\")") (str "defs carry path:line#name: " cold))
        (assert (stringContains? cold ":index (:hits 0 :built 2)") (str "a cold query builds one entry per definition file: " cold))
        (assert (stringContains? warm ":index (:hits 2 :built 0)") (str "a warm query is answered from the index: " warm))
        (assert (= (withoutIndex warm) (withoutIndex cold)) "the index answers exactly what the build answered")
        (assert (= (withoutIndex fresh) (withoutIndex warm)) "an indexed answer equals a full walk with no store")
        (assert (stringContains? fresh ":index (:store :none)") "a query with no store says so")
        (assert (stringContains? moved ":defs (\"src/a.asl:9#zqOther\" \"src/b.asl:5#zqHelper\")") (str "an edited file is re-indexed, never answered from its old rows: " moved))
        (assert (stringContains? moved ":index (:hits 1 :built 1)") (str "editing one file rebuilds only that file: " moved))
        (assert (= (listLength entries) 3) (str "one entry per distinct content: " (stringFromInt64 (listLength entries))))
        (assert (stringContains? tampered ":defs (\"src/a.asl:9#zqOther\" \"src/b.asl:5#zqHelper\")") (str "entries that name another key are never served: " tampered))
        (assert (stringContains? tampered ":rebuilt 2") (str "the tampered entries are reported rebuilt: " tampered))
        (assert (stringContains? code ":text (:comment 1 :strings 1)") (str "code mode counts the string literal apart from the comment: " code))
        (assert (stringContains? strings ":strings ((:at \"src/a.asl:5\" :in \"src/a.asl#route\"") (str "strings mode finds the dispatch key inside its function: " strings))
        (assert (not (stringContains? strings "src/a.asl:8")) "strings mode leaves the comment out")
        (assert (stringContains? files ":shape :files :files (\"src/a.asl 3\" \"src/b.asl 2\") :total 2") (str "files shape gives one row per file with its hit count: " files))
        (assert (stringContains? count ":shape :count :total 5 :files 2 :counts (:defs 2 :code 1 :comment 1 :strings 1)") (str "count shape gives totals only: " count))
        (assert (stringContains? badShape "ERR_QUERY_FAILED") (str "an unknown shape is refused: " badShape))
        true))

fn ! runTests -> Bool
  (and (testEntryText) (and (testStoreLookup) (testQueryIndex)))
