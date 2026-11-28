(module asl-tools/fleet/tests/perfParseTest
  :x [runTests RunTests]
  :i [(asl-tools/fleet/perf :a pf)])

; (:m :ref PERF-REPORT :do "the pure parts of asl perf: the /usr/bin/time block of macOS and linux, the runtime counter line and the percent deltas parse to exact numbers; kept apart from the build-and-run gate so a mutant of them is judged in under a second")

fn macBlock -> String
  "        0.52 real         0.40 user         0.05 sys\n             9535488  maximum resident set size\n            15597679  instructions retired\n"

fn linuxBlock -> String
  "\tUser time (seconds): 0.40\n\tSystem time (seconds): 0.05\n\tMaximum resident set size (kbytes): 9312\n\tExit status: 3\n"

fn ! testParse -> Bool
  (let [(mac (pf/parseTime (macBlock)))
        (lin (pf/parseTime (linuxBlock)))
        (st (pf/parseStats "(:rcStats :fresh 10 :reused 3 :freed 8 :large 2)"))
        (none (pf/parseStats "nothing printed"))]
    (do (assert (= mac.cpuMs 450) (str "macOS user+sys is 450 ms: " mac.cpuMs))
        (assert (= mac.rssKb 9312) (str "macOS rss bytes become kB: " mac.rssKb))
        (assert (= mac.instr 15597679) "macOS instructions retired")
        (assert (= lin.cpuMs 450) (str "linux user+sys is 450 ms: " lin.cpuMs))
        (assert (= lin.rssKb 9312) "linux rss is kB as printed")
        (assert (= lin.instr -1) "linux reports no instruction count")
        (assert (= st (list 15 -1 5)) (str "allocs fresh+reused+large, live fresh+reused-freed: " st))
        (assert (= none (list -1 -1 -1)) "no counter line reports -1")
        (assert (= (pf/parseStats "(:rcStats :fresh 4)") (list 4 -1 4)) "a line with only fresh counts fresh")
        (assert (= (pf/parseStats "(:rcStats :fresh 0 :reused 0 :freed 0)") (list 0 -1 0)) "zero fresh is a report, not an absence")
        (assert (= (pf/parseStats "x :fresh 5 :reused 1 :freed 2 :large 7 :bytes 99)") (list 13 99 4)) "bytes is read when printed")
        (assert (= (pf/parseTime "  0.5 real\n").cpuMs -1) "a block without user and sys reports no cpu")
        (assert (= (pf/parseTime "x real y user z sys\n").cpuMs -1) "non-numeric seconds report no cpu")
        (assert (= (pf/parseTime "  1.0 user  2.0 sys\n").cpuMs -1) "a user word at the start of the line has no seconds before it")
        (assert (= (pf/parseTime "") (pf/Measure :cpuMs -1 :rssKb -1 :instr -1)) "an empty block reports -1 everywhere")
        (assert (= (pf/parseTime "  0.01 real  0.00 user  0.00 sys\n  0  maximum resident set size\n").rssKb 0) "a zero rss stays 0")
        true))

fn ! testCompare -> Bool
  (do (assert (= (pf/pctText 200 300) "+50.0%") "300 over 200 is +50.0%")
      (assert (= (pf/pctText 300 200) "-33.3%") "200 under 300 is -33.3%")
      (assert (= (pf/pctText 3 1) "-66.6%") "1 under 3 is -66.6%")
      (assert (= (pf/pctText 1000 1001) "+0.1%") "one in a thousand is +0.1%")
      (assert (= (pf/pctText 7 7) "+0.0%") "no change is +0.0%")
      (assert (= (pf/pctText 0 5) "n/a") "a zero base has no percent")
      (assert (= (pf/pctText -1 5) "n/a") "a missing field has no percent")
      (let [(a "(:perf :file \"x\" :wallMs 100 :cpuMs 80 :rssKb 1000 :instr -1 :allocs 10 :bytes -1 :liveAtExit 0 :exit 0)")
            (b "(:perf :file \"x\" :wallMs 150 :cpuMs 80 :rssKb 500 :instr -1 :allocs 20 :bytes -1 :liveAtExit 0 :exit 0)")
            (row (pf/compareRows a b "A" "B"))]
        (do (assert (stringContains? row ":wallMs \"+50.0%\"") (str "wall delta in the row: " row))
            (assert (stringContains? row ":rssKb \"-50.0%\"") "rss delta")
            (assert (stringContains? row ":allocs \"+100.0%\"") "allocs delta")
            (assert (stringContains? row ":instr \"n/a\"") "missing instr is n/a")
            (assert (stringContains? row ":liveAtExit \"0.0%\"") "zero over zero is 0.0%")
            true)))

fn ! testAttach -> Bool
  (let [(rows (map (fn [(i Int64)] -> String (str "(:profile :site \"s" (stringFromInt64 i) "\" :pct " (stringFromInt64 i) ")")) (range 1 8)))
        (p1 (pf/pageAttach rows 3 1 0 "T.asn"))
        (p3 (pf/pageAttach rows 3 3 0 "T.asn"))
        (cut (pf/pageAttach rows 10 1 5 "T.asn"))
        (bare (pf/pageAttach (list "(:profile :site \"x\")") 5 1 50 "T.asn"))]
    (do (assert (= (listLength p1) 4) "a page holds top rows plus the footer")
        (assert (stringContains? (optionOr (listHead p1) "") ":pct 7") "the biggest pct comes first")
        (assert (stringStartsWith? (optionOr (listLast p1) "") "(:perfAttach :shown 3 :total 7 :page 1 :pages 3 :hidden 0 :hiddenPct 0 :next \"asl perf --from T.asn --page 2 --top 3 --min-pct 0\")") "footer of page 1 names the saved table")
        (assert (stringStartsWith? (optionOr (listLast p3) "") "(:perfAttach :shown 1 :total 7 :page 3 :pages 3 :hidden 0 :hiddenPct 0)") "last page has no next")
        (assert (stringStartsWith? (optionOr (listLast cut) "") "(:perfAttach :shown 3 :total 3 :page 1 :pages 1 :hidden 4 :hiddenPct 57)") "min-pct 5 hides the 4 rows below it")
        (assert (stringContains? (optionOr (listLast bare) "") ":total 1") "a row without pct is kept")
        (assert (listEmpty? (pf/pageAttach (list) 5 1 0 "T.asn")) "no attached rows prints nothing")
        true))

; (:m :ref PERF-REPORT-FIX :do "page 2 comes from the saved table through --from without a rerun, a missing or empty table is an error, and a non-numeric flag value is a usage error naming the flag")
fn ! testView -> Bool
  (let [(path ".asl/cache/perfParseTestView.asn")
        (_ (dirCreate ".asl/cache"))
        (_ (fileWrite path "(:profile :site \"a\" :pct 9)\n(:profile :site \"b\" :pct 8)\n(:profile :site \"c\" :pct 7)\n"))
        (o (pf/parseOpts (list "--from" path "--top" "2" "--page" "2") (pf/Opts :top 20 :page 1 :minPct 0 :from "" :file "" :exe "" :timeoutS 600 :show false :forward (list) :progArgs (list) :compare (list) :error "")))
        (page2 (pf/viewFrom! o))
        (missing (pf/viewFrom! (with o :from ".asl/cache/perfParseTestNone.asn")))
        (_ (fileWrite path "nothing here\n"))
        (empty (pf/viewFrom! o))
        (_ (pathRemove path))
        (bad (pf/parseOpts (list "--top" "abc") (with o :error "")))
        (noval (pf/parseOpts (list "--page") (with o :error "")))]
    (do (assert (= o.from path) "--from is parsed")
        (assert (= page2 (ok 2)) "page 2 of the saved table prints without a rerun")
        (assert (err? missing) "a missing saved table is an error")
        (assert (err? empty) "a saved table with no profile row is an error")
        (assert (stringContains? bad.error "--top") "a non-number --top is named")
        (assert (stringContains? noval.error "--page") "a missing --page value is named")
        true))

; (:m :ref PERF-REPORT-FIX :do "attachPage! on a fixture saves the table the footer :next names: that file exists, holds every row, and --from pages it to page 2")
fn ! testAttachSaved -> Bool
  (let [(text (stringJoin (map (fn [(i Int64)] -> String (str "(:profile :site \"s\" :pct " (stringFromInt64 i) ")")) (range 1 8)) "\n"))
        (o (pf/parseOpts (list "--top" "3") (pf/Opts :top 20 :page 1 :minPct 0 :from "" :file "perfAttachFx" :exe "" :timeoutS 600 :show false :forward (list) :progArgs (list) :compare (list) :error "")))
        (page (resultOr (pf/attachPage! text o) (list)))
        (footer (optionOr (listLast page) ""))
        (named (optionOr (listHead (stringSplit (optionOr (listGet (stringSplit footer "--from ") 1) "") " ")) ""))
        (saved (resultOr (fileReadString named) ""))
        (via (pf/viewFrom! (with (with o :from named) :page 2)))
        (_ (pathRemove named))]
    (do (assert (= (listLength page) 4) "page 1 holds 3 rows and the footer")
        (assert (not (stringEmpty? named)) "the footer :next names a table")
        (assert (= (listLength (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:profile")) (stringLines saved))) 7) "the named file holds all 7 rows")
        (assert (= via (ok 4)) "--from pages the saved table to page 2 without a rerun")
        true))

fn ! runTests -> Bool
  (do (assert (testAttachSaved) "attach saves the table its footer names")
      (assert (testView) "view from saved table and strict numbers")
      (assert (testAttach) "attach paging")
      (assert (testParse) "time and stats parsing")
      (assert (testCompare) "compare deltas")
      true)

fn ! RunTests -> Bool
  (runTests)
