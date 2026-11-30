(module asl-intel/tests/outlineRangesTest
  :x [runTests]
  :i [(asl-intel :a intel)
      (asl-intel/host :a h)])

fn fixtureText -> String
  (str "(module fx/rng :x [pub runTests])\n"
       "\n"
       "(schema Pt (:f x Int64) (:f y Int64))\n"
       "\n"
       "fn pub kw: (Map String String) args: (List String) -> Int64\n"
       "  (+ 1\n"
       "     2)\n"
       "\n"
       "fn ! eff! a: Int64 -> Int64\n"
       "  (rejectLike (str \"a\"\n"
       "    \"b\"))\n"
       "\n"
       "fn !glued x: Int64 -> Int64\n"
       "  0\n")

fn ! scratchDir! tag: String -> String
  (str (resultOr (realPath "/tmp") "/tmp") "/aslOutlineRanges-" tag "." (stringFromInt64 (procSelf)))

fn ! fixtureCtx dir: String -> h/Ctx
  (h/Ctx :home dir :cwd dir :aslRoot "" :env (none))

fn ! outlineOf! dir: String rel: String sig: Bool -> String
  (let [(o (intel/runIntel! (fixtureCtx dir) (if sig (list "outline" rel "--sig") (list "outline" rel))))]
    (str o.out o.err))

fn ! testFixtureRows -> Bool
  (let [(dir (scratchDir! "rows"))
        (src (str dir "/asl/packages/fx/src"))
        (_m (dirCreate src))
        (_w (fileWrite (str src "/rng.asl") (fixtureText)))
        (plain (outlineOf! dir "asl/packages/fx/src/rng.asl" false))
        (sig (outlineOf! dir "asl/packages/fx/src/rng.asl" true))
        (_r (pathRemove dir))]
    (do (assert (stringContains? plain ":items [\"Pt 3-3 schema\" \"pub 5-7 fn :x\" \"eff! 9-11 fn\" \"!glued 13-14 fn\"]") (str "compact rows carry name, line range, kind and export: " plain))
        (assert (stringContains? sig "(:item :name \"pub\" :kind \"fn\" :start 5 :end 7 :exported true :signature \"kw: (Map String String) args: (List String) -> Int64\")") (str "nested types stay whole: " sig))
        (assert (stringContains? sig "(:item :name \"eff!\" :kind \"fn\" :start 9 :end 11 :exported false :signature \"a: Int64 -> Int64\")") (str "body text never spills into a signature: " sig))
        (assert (stringContains? sig "(:item :name \"!glued\" :kind \"fn\" :start 13 :end 14 :exported false :signature \"x: Int64 -> Int64\")") (str "glued bang kept: " sig))
        (assert (stringContains? sig ":unbalancedSignatures 0") (str "fixture has no unbalanced signature: " sig))
        true))

fn itemsOf out: String -> (List String)
  (match (stringIndexOf out ":items [\"")
    ((none) (list))
    ((some i) (let [(rest (optionOr (stringSlice out (+ i 9) (stringLength out)) ""))
                    (e (optionOr (stringIndexOf rest "\"]") 0))]
                (stringSplit (optionOr (stringSlice rest 0 e) "") "\" \""))))

fn rowOk? lines: (List String) row: String -> Bool
  (let [(parts (stringSplit row " "))
        (name (optionOr (listHead parts) ""))
        (range (stringSplit (optionOr (listGet parts 1) "") "-"))
        (a (optionOr (stringToInt64 (optionOr (listHead range) "")) 0))
        (b (optionOr (stringToInt64 (optionOr (listGet range 1) "")) 0))]
    (and (>= a 1) (and (<= a b) (and (<= b (listLength lines)) (stringContains? (optionOr (listGet lines (- a 1)) "") name)))))

fn headLine? l: String -> Bool
  (or (stringStartsWith? l "fn ") (or (stringStartsWith? l "(schema ") (or (stringStartsWith? l "(enum ") (or (stringStartsWith? l "(macro ") (or (stringStartsWith? l "(const ") (stringStartsWith? l "(type "))))))

fn ! testOpsRanges -> Bool
  (let [(ctx (intel/makeCtx!))
        (rel "asl/packages/asl-forms/src/ops.asl")
        (text (resultOr (fileReadString (str ctx.home "/" rel)) ""))
        (lines (stringSplit text "\n"))
        (heads (listLength (filter headLine? lines)))
        (o (intel/runIntel! ctx (list "outline" rel)))
        (s (intel/runIntel! ctx (list "outline" rel "--sig")))
        (rows (itemsOf o.out))
        (bad (filter (fn [(r String)] -> Bool (not (rowOk? lines r))) rows))]
    (do (assert (= o.code 0) (str "outline exits 0: " o.err))
        (assert (> heads 0) "ops.asl has top-level definitions")
        (assert (= (listLength rows) heads) (str "one row per top-level definition: rows " (stringFromInt64 (listLength rows)) " heads " (stringFromInt64 heads)))
        (assert (stringContains? o.out (str ":itemsCount " (stringFromInt64 heads))) "itemsCount counts every row")
        (assert (listEmpty? bad) (str "every row has a range whose first line names it: " (stringJoin bad " | ")))
        (assert (< (stringLength o.out) 2500) (str "compact outline under 2500 bytes: " (stringFromInt64 (stringLength o.out))))
        (assert (stringContains? s.out ":unbalancedSignatures 0") "no signature of ops.asl is cut or spills")
        (assert (= (listLength (stringSplit s.out "(:item :name ")) (+ heads 1)) "the signature form lists every definition too")
        true))

fn ! writeCallers! dir: String sub: String n: Int64 i: Int64 -> Bool
  (if (>= i n) true
    (let [(d (str dir "/asl/packages/" sub (stringFromInt64 i) "/src"))
          (_m (dirCreate d))
          (_w (fileWrite (str d "/user" (stringFromInt64 i) ".asl") "(module u :x [])\n\nfn f -> Int64\n  (zqSym (zqSym 1))\n\nfn g -> Int64\n  zqSymOther\n"))]
      (writeCallers! dir sub n (+ i 1))))

fn ! impactOf! dir: String -> String
  (let [(o (intel/runIntel! (fixtureCtx dir) (list "impact" "zqSym")))] (str o.out o.err))

fn ! testImpactEveryCaller -> Bool
  (let [(dir (scratchDir! "few"))
        (_a (writeCallers! dir "pkgCaller" 14 0))
        (_b (writeCallers! dir "pkgTest" 3 0))
        (out (impactOf! dir))
        (listed (filter (fn [(i Int64)] -> Bool (stringContains? out (str "/pkgCaller" (stringFromInt64 i) "/src/user" (stringFromInt64 i) ".asl 2\""))) (list 0 1 2 3 4 5 6 7 8 9 10 11 12 13)))
        (_r (pathRemove dir))]
    (do (assert (stringContains? out ":directCallersCount 14") (str "14 direct callers counted: " out))
        (assert (stringContains? out ":testCallersCount 3") "3 test callers counted")
        (assert (= (listLength listed) 14) (str "every direct caller file is listed with its hit count, listed " (stringFromInt64 (listLength listed))))
        (assert (stringContains? out ":occurrences 34") "occurrences count word hits only, not zqSymOther")
        (assert (stringContains? out ":blastRadius 146") "blastRadius is uncapped: 14*10+3*2")
        (assert (stringContains? out ":shown 17 :hidden 0)") "nothing hidden when it fits")
        true))

fn ! testImpactOverflowNamesHidden -> Bool
  (let [(dir (scratchDir! "many"))
        (_a (writeCallers! dir "packageWithAQuiteLongDirectoryNameForCallers" 60 0))
        (out (impactOf! dir))
        (table (match (stringIndexOf out ":file \".asl/run/lists/impact-")
                 ((none) "")
                 ((some i) (let [(p (optionOr (stringSlice out (+ i 7) (stringLength out)) ""))
                                 (e (optionOr (stringIndexOf p "\"") 0))]
                             (resultOr (fileReadString (str dir "/" (optionOr (stringSlice p 0 e) ""))) "")))))
        (shownRows (- (listLength (stringSplit out "/src/user")) 1))
        (_r (pathRemove dir))]
    (do (assert (stringContains? out ":directCallersCount 60") (str "60 direct callers counted: " out))
        (assert (stringContains? out (str ":shown " (stringFromInt64 shownRows) " :hidden " (stringFromInt64 (- 60 shownRows)))) (str "shown plus hidden is the total: " out))
        (assert (< shownRows 60) "an over-budget list is paged")
        (assert (< (stringLength out) 4096) (str "receipt stays under 4096 bytes: " (stringFromInt64 (stringLength out))))
        (assert (stringContains? out ":next \"(:read :file") "the hidden rest has a drill form")
        (assert (= (- (listLength (stringSplit table "(:caller :file ")) 1) 60) (str "the saved table holds every caller: " (optionOr (stringSlice table 0 200) "")))
        true))

fn ! runTests -> Bool
  (and (testFixtureRows) (and (testOpsRanges) (and (testImpactEveryCaller) (testImpactOverflowNamesHidden))))
