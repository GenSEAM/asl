(module asl/packages/asl-lint/tests/perfPageTest
  :x [runTests RunTests]
  :i [(asl/packages/asl-lint/src/perfMain :a pm)])

; (:m :ref PERF-LINT :do "paging of asl lint --perf over 55 synthetic rows (3 pages of 20): pages are disjoint and ordered by severity, --rule and --min-severity and --path filters are exact, footer counts equal the rows, and a saved run reads back to the same pages")

fn ruleAt i: Int64 -> String
  (let [(k (mod i 3))] (if (= k 0) "strAccInLoop" (if (= k 1) "stringSplitInLoop" "repeatedFileRead")))

fn sevAt i: Int64 -> String
  (let [(k (mod i 3))] (if (= k 0) "quadratic" (if (= k 1) "linearWaste" "minor")))

fn rowAt i: Int64 -> String
  (str "(:perfLint :rule " (ruleAt i) " :at \"asl/packages/p" (stringFromInt64 (mod i 4)) "/x.asl:" (stringFromInt64 i) ":1\" :fn \"f" (stringFromInt64 (mod i 5)) "\" :why \"w\" :fix \"x\" :sev " (sevAt i) ")")

fn rowsOf -> (List String)
  (map rowAt (range 0 55))

fn opts top: Int64 page: Int64 rule: String path: String minSev: Int64 -> pm/Opts
  (pm/Opts :kind "perf" :group "site" :hotFile "" :hot (list) :top top :page page :rule rule :pathPart path :minSev minSev :out "" :from "" :tests false :strict false :paths (list))

fn footerOf lines: (List String) -> String
  (optionOr (listLast lines) "")

fn bodyOf lines: (List String) -> (List String)
  (listTake lines (- (listLength lines) 1))

fn sevNum row: String -> Int64
  (let [(r (pm/ruleOfRow row))] (if (= r "strAccInLoop") 3 (if (= r "stringSplitInLoop") 2 1)))

fn nonIncreasing? xs: (List Int64) -> Bool
  (match (listHead xs)
    ((none) true)
    ((some a) (match (listGet xs 1)
                ((none) true)
                ((some b) (and (>= a b) (nonIncreasing? (listDrop xs 1)))))))

fn ! testPages -> Bool
  (let [(sorted (pm/sortRows (rowsOf)))
        (p1 (pm/render sorted (opts 20 1 "" "" 0) "F"))
        (p2 (pm/render sorted (opts 20 2 "" "" 0) "F"))
        (p3 (pm/render sorted (opts 20 3 "" "" 0) "F"))
        (p9 (pm/render sorted (opts 20 9 "" "" 0) "F"))
        (all (listAppend (bodyOf p1) (listAppend (bodyOf p2) (bodyOf p3))))]
    (do (assert (= (listLength sorted) 55) "sorting keeps every row")
        (assert (= (listLength (bodyOf p1)) 20) "page 1 holds 20 rows")
        (assert (= (listLength (bodyOf p3)) 15) "page 3 holds the last 15")
        (assert (= all sorted) "pages 1 to 3 are disjoint and cover the sorted run in order")
        (assert (nonIncreasing? (map sevNum sorted)) "severity never rises down the run")
        (assert (= (sevNum (optionOr (listHead sorted) "")) 3) "the run opens with the quadratic rows")
        (assert (stringStartsWith? (footerOf p1) "(:perfLint :shown 20 :total 55 :page 1 :pages 3 :hidden 0 :byRule ((strAccInLoop 19) (listAppendInLoop 0)") "footer of page 1 counts shown, total, pages and rules")
        (assert (stringContains? (footerOf p1) ":next \"asl lint --perf --from F --page 2 --group site\"") "page 1 names page 2")
        (assert (stringContains? (footerOf p2) "--page 3") "page 2 names page 3")
        (assert (not (stringContains? (footerOf p3) ":next")) "the last page has no next")
        (assert (stringStartsWith? (footerOf p9) "(:perfLint :shown 0 :total 55 :page 9 :pages 3") "a page past the end shows nothing")
        true))

fn ! testFilters -> Bool
  (let [(sorted (pm/sortRows (rowsOf)))
        (byRule (pm/render sorted (opts 100 1 "stringSplitInLoop" "" 0) "F"))
        (bySev (pm/render sorted (opts 100 1 "" "" 2) "F"))
        (byPath (pm/render sorted (opts 100 1 "" "p1/" 0) "F"))
        (both (pm/render sorted (opts 100 1 "strAccInLoop" "p2/" 3) "F"))
        (paged (pm/render sorted (opts 5 1 "" "" 2) "F"))]
    (do (assert (= (listLength (bodyOf byRule)) 18) "--rule keeps exactly that rule")
        (assert (stringContains? (footerOf byRule) ":hidden 37") "--rule reports the rows it hides")
        (assert (= (listLength (filter (fn [(r String)] -> Bool (!= (pm/ruleOfRow r) "stringSplitInLoop")) (bodyOf byRule))) 0) "no other rule leaks through --rule")
        (assert (= (listLength (bodyOf bySev)) 37) "--min-severity 2 drops the minor rows")
        (assert (stringContains? (footerOf bySev) ":hidden 18") "--min-severity reports 18 hidden")
        (assert (= (listLength (bodyOf byPath)) 14) "--path keeps the rows under p1")
        (assert (= (listLength (bodyOf both)) (listLength (filter (fn [(i Int64)] -> Bool (and (= (mod i 3) 0) (= (mod i 4) 2))) (range 0 55)))) "filters combine")
        (assert (stringContains? (footerOf paged) ":total 37 :page 1 :pages 8") "paging counts the filtered rows")
        (assert (stringContains? (footerOf paged) "--page 2 --min-severity linearWaste --group site --top 5") "next keeps the filters and the page size")
        true))

fn ! testSaved -> Bool
  (let [(sorted (pm/sortRows (rowsOf)))
        (file (str (optionOr (envGet "TMPDIR") "/tmp") "/perfPageTest." (procSelf) "." (monotonicNs) ".asn"))
        (wrote (pm/writeRows! file sorted))
        (back (resultOr (pm/readRows! file) (list)))]
    (do (assert (ok? wrote) "the run is saved")
        (assert (= back sorted) "a saved run reads back unchanged")
        (assert (= (pm/render back (opts 20 2 "" "" 0) file) (pm/render sorted (opts 20 2 "" "" 0) file)) "a page of the saved run equals the page of the live run")
        (assert (ok? (pathRemove file)) "scratch removed")
        true))

fn mk rule: String line: Int64 fnName: String -> String
  (str "(:perfLint :rule " rule " :at \"a.asl:" (stringFromInt64 line) ":1\" :fn \"" fnName "\" :why \"w\" :fix \"x\" :sev x)")

fn ! testOrder -> Bool
  (let [(rows (list (mk "repeatedFileRead" 1 "m") (mk "strAccInLoop" 2 "b") (mk "stringSplitInLoop" 3 "s") (mk "strAccInLoop" 4 "c") (mk "listAppendInLoop" 5 "c") (mk "strAccInLoop" 6 "b2")))
        (got (map (fn [(r String)] -> String (stringFromInt64 (optionOr (stringToInt64 (optionOr (listHead (stringSplit (optionOr (listGet (stringSplit r "a.asl:") 1) "") ":")) "")) 0))) (pm/sortRows rows)))]
    (do (assert (= got (list "4" "5" "2" "6" "3" "1")) (str "quadratic first, the fn with two hits before single ones, source order on ties, then linearWaste, then minor: " got))
        true))

fn mkS rule: String line: Int64 fnName: String supp: Bool -> String
  (str "(:perfLint :rule " rule " :at \"a.asl:" (stringFromInt64 line) ":1\" :fn \"" fnName "\" :why \"w\" :fix \"x\" :sev x" (if supp " :supp true" "") ")")

fn groupOpts group: String hot: (List String) -> pm/Opts
  (pm/Opts :kind "perf" :group group :hotFile "" :hot hot :top 20 :page 1 :rule "" :pathPart "" :minSev 0 :out "" :from "" :tests false :strict false :paths (list))

fn groupRowsIn -> (List String)
  (pm/sortRows (list (mkS "strAccInLoop" 1 "a" false) (mkS "stringSplitInLoop" 2 "a" false) (mkS "strAccInLoop" 3 "a" false)
                     (mkS "listGetInLoop" 4 "b" false) (mkS "strAccInLoop" 5 "c" true) (mkS "listAppendInLoop" 6 "c" true)
                     (mkS "repeatedFileRead" 7 "d" false)))

fn ! testGroup -> Bool
  (let [(byFn (pm/render (groupRowsIn) (groupOpts "fn" (list)) "F"))
        (bySite (pm/render (groupRowsIn) (groupOpts "site" (list)) "F"))]
    (do (assert (= (listLength byFn) 4) "three live fns plus the footer")
        (assert (stringContains? (optionOr (listGet byFn 0) "") ":fn \"a\" :at \"a.asl:1:1\" :sites 3 :rules (strAccInLoop stringSplitInLoop) :sev quadratic") (str "fn a: 3 sites, 2 rules, first site, max severity: " (optionOr (listGet byFn 0) "")))
        (assert (stringContains? (optionOr (listGet byFn 1) "") ":fn \"b\" :at \"a.asl:4:1\" :sites 1") "fn b: one site")
        (assert (stringContains? (optionOr (listGet byFn 2) "") ":fn \"d\" :at \"a.asl:7:1\" :sites 1 :rules (repeatedFileRead) :sev minor") "fn d is minor and last")
        (assert (stringContains? (footerOf byFn) ":total 3 ") "total counts fns")
        (assert (stringContains? (footerOf byFn) ":suppressed 2 :cold 0 :sites 5 :group fn") (str "suppressed fn counted, not shown: " (footerOf byFn)))
        (assert (not (stringContains? (stringJoin byFn "\n") "\"c\"")) "the suppressed fn is not listed")
        (assert (= (listLength (bodyOf bySite)) 5) "site view keeps the five live site rows")
        (assert (stringContains? (footerOf bySite) ":suppressed 2 :cold 0 :sites 5 :group site") "site view counts suppression too")
        true))

fn ! testHot -> Bool
  (let [(both (pm/render (groupRowsIn) (groupOpts "fn" (list "(:cpuSite :fn \"mod.b\" :pct 12.5)" "(:allocSite :fn \"a\" :pct 3)")) "F"))
        (onlyB (pm/render (groupRowsIn) (groupOpts "fn" (list "(:cpuSite :fn \"b\" :pct 12.5)")) "F"))]
    (do (assert (= (listLength (bodyOf both)) 2) "only fns present in the profile are listed")
        (assert (stringContains? (optionOr (listGet both 0) "") ":fn \"b\"") "the hotter fn ranks first (12.5 x 3 over 3 x 3)")
        (assert (stringContains? (optionOr (listGet both 0) "") ":hot 1250 :sev") "the row carries its share in hundredths")
        (assert (stringContains? (footerOf both) ":cold 1 ") "fns absent from the profile are counted cold")
        (assert (= (listLength (bodyOf onlyB)) 1) "one hot fn, two cold")
        (assert (stringContains? (footerOf onlyB) ":cold 2") "cold count is exact")
        (assert (stringContains? (footerOf onlyB) ":total 1 ") "total counts the listed fns")
        true))

fn ! testHotSeverity -> Bool
  (let [(rows (pm/sortRows (list (mkS "repeatedFileRead" 1 "m" false) (mkS "stringSplitInLoop" 2 "l" false) (mkS "strAccInLoop" 3 "q" false))))
        (prof (list "(:cpuSite :fn \"m\" :pct 10)" "(:cpuSite :fn \"l\" :pct 10)" "(:cpuSite :fn \"q\" :pct 10)"))
        (got (pm/render rows (groupOpts "fn" prof) "F"))
        (flip (pm/render rows (groupOpts "fn" (list "(:cpuSite :fn \"m\" :pct 40)" "(:cpuSite :fn \"l\" :pct 10)" "(:cpuSite :fn \"q\" :pct 10)")) "F"))]
    (do (assert (= (map (fn [(r String)] -> String (optionOr (listGet (stringSplit r "\"") 1) "")) (bodyOf got)) (list "q" "l" "m")) "equal shares rank by severity: quadratic, linearWaste, minor")
        (assert (stringContains? (optionOr (listGet got 0) "") ":hot 1000 ") "ten percent is 1000 hundredths")
        (assert (= (map (fn [(r String)] -> String (optionOr (listGet (stringSplit r "\"") 1) "")) (bodyOf flip)) (list "m" "q" "l")) "a minor fn at 4x the share outranks quadratic: 40x1 over 10x3 over 10x2")
        true))

; (:m :ref PERF-REPORT-FIX :do "the front end fails loud: a missing --from, --hot or PATH, an unwritable save and every malformed flag are errors naming the input, never an empty table with exit 0")
fn errNames? r: (Result Int64 String) needle: String -> Bool
  (match r ((err e) (stringContains? e needle)) ((ok _) false))

fn ! testLoud -> Bool
  (let [(none "/nonexistent-perfPageTest/missing.asn")
        (o (opts 20 1 "" "" 0))]
    (do (assert (stringEmpty? (pm/argError (list "--loud" "--top" "5" "--group" "site" "--min-severity" "high" "--strict" "asl/packages"))) "valid flags pass")
        (assert (stringContains? (pm/argError (list "--loud" "--top" "abc")) "--top") "--top abc is named")
        (assert (stringContains? (pm/argError (list "--loud" "--top" "0")) "--top") "--top 0 is refused")
        (assert (stringContains? (pm/argError (list "--loud" "--page")) "--page") "--page without a value is named")
        (assert (stringContains? (pm/argError (list "--loud" "--bogus")) "--bogus") "an unknown flag is named")
        (assert (stringContains? (pm/argError (list "--loud" "--min-severity" "loud")) "--min-severity") "an unknown severity is named")
        (assert (stringContains? (pm/argError (list "--loud" "--from")) "--from") "--from without a value is named")
        (assert (err? (pm/readRows! none)) "a missing saved table is an error")
        (assert (err? (pm/readHot! none)) "a missing --hot file is an error")
        (assert (ok? (pm/readHot! "")) "no --hot is fine")
        (assert (err? (pm/expand! o none)) "a missing PATH is an error")
        (assert (err? (pm/writeRows! none (list "x"))) "an unwritable save is an error")
        (assert (errNames? (pm/main (list "--loud" "--from" none)) "missing.asn") "main names a missing --from")
        (assert (errNames? (pm/main (list "--loud" "--out" "x.asn" none)) "missing.asn") "main names a missing PATH")
        (assert (errNames? (pm/main (list "--loud" "--top" "abc")) "--top") "main names a bad number")
        true))

fn ! runTests -> Bool
  (do (assert (testLoud) "loud front end")
      (assert (testHotSeverity) "hot severity")
      (assert (testGroup) "group by fn")
      (assert (testHot) "hot ranking")
      (assert (testOrder) "sort order")
      (assert (testPages) "pages")
      (assert (testFilters) "filters")
      (assert (testSaved) "saved run")
      true)

fn ! RunTests -> Bool
  (runTests)
