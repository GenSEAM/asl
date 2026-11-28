(module asl-target-llvm/tests/cpuProfileTest
  :x [runTests]
  :i [(asl-ir/link :a lk)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/cpuProfile :a cp)
      (asl-target-llvm/cpuProfileView :a cpv)
      (asl-target-llvm/tests/rcTest :a rc)])

fn fixture -> String
  "asl/packages/asl-target-llvm/tests/fixtures/cpuProfile/hotCold.asl"

; (:m :ref PROF-SAMPLE :do "hot runs 70 chunks of n LCG steps and cold 30, both recursive so neither is inlined, so about 70% of the samples land in hot and 30% in cold, each with its callers down to the runtime thread start")
fn workload -> String
  "2500000"

fn ! emitIn mode: String -> (Result String String)
  (match (lk/linkEntry! (fixture))
    ((err ds) (err (rc/diagText ds)))
    ((ok m)
      (match (llvm/emitLlvmProgramNativeWith! m (str m.name ".main") mode)
        ((err ds) (err (rc/diagText ds)))
        ((ok code) (ok code)))))

fn clangCmd -> String
  (let [(c (optionOr (envGet "CLANG") ""))] (if (stringEmpty? c) "clang" c))

fn ! root -> String
  (resultOr (realPath ".") ".")

fn countOf text: String part: String -> Int64
  (- (listLength (stringSplit text part)) 1)

fn field row: String key: String -> String
  (let [(tokens (filter (fn [(t String)] -> Bool (not (stringEmpty? t))) (stringSplit row " ")))]
    (match (listIndexOf tokens key)
      ((some i) (stringReplace (stringReplace (optionOr (listGet tokens (+ i 1)) "") ")" "") "\"" ""))
      ((none) "")))

fn intField row: String key: String -> Int64
  (optionOr (stringToInt64 (field row key)) -1)

fn rowsOf stderr: String head: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringStartsWith? l head)) (stringSplit stderr "\n"))

fn rowFor rows: (List String) suffix: String -> String
  (optionOr (listHead (filter (fn [(r String)] -> Bool (stringEndsWith? (field r ":fn") suffix)) rows)) "")

fn pct part: Int64 whole: Int64 -> Int64
  (if (<= whole 0) -1 (/ (* part 100) whole))

fn foldedCount l: String -> Int64
  (optionOr (stringToInt64 (optionOr (listLast (stringSplit l " ")) "")) 0)

fn defineOf code: String suffix: String -> String
  (optionOr (listHead (filter (fn [(l String)] -> Bool (and (stringStartsWith? l "define ") (stringContains? l (str suffix "(")))) (stringSplit code "\n"))) "")

; (:m :ref PROF-SAMPLE :do "the attribute lands after the parameter list even when a parameter attribute or a function attribute carries its own parentheses")
fn ! unitChecks -> Bool
  (do (assert (= (cp/withFramePointer "define i64 @f(i64 %a) memory(none) {") "define i64 @f(i64 %a) \"frame-pointer\"=\"all\" memory(none) {") "the attribute follows the parameter list, before memory(none)")
      (assert (= (cp/withFramePointer "define void @g(ptr byval(%T) %p) #0 {") "define void @g(ptr byval(%T) %p) \"frame-pointer\"=\"all\" #0 {") "nested parentheses in a parameter do not end the list")
      (assert (= (cp/withFramePointer "define void @h(") "define void @h(") "a list that does not close is left as it was")
      (assert (= (viewWith (list "--profile" "cpu" "--top" "5" "--profile-out" "F")).top 5) "--profile-out F as the last pair keeps --top 5")
      (assert (= (viewWith (list "--top" "7" "--profile" "cpu")).top 7) "a trailing --profile cpu keeps --top 7")
      (assert (err? (cpv/viewOf (list "--top"))) "a view flag without a value is still an error")
      (assert (some? (cp/abiOf "arm64-apple-macosx15.0.0")) "darwin arm64 has a context layout")
      (assert (some? (cp/abiOf "x86_64-unknown-linux-gnu")) "linux x86_64 has a context layout")
      (assert (none? (cp/abiOf "wasm32-unknown-wasi")) "wasm has no signal context")
      (let [(wasm "target triple = \"wasm32-unknown-wasi\"\ndefine i64 @f() {\nentry:\n  ret i64 0\n}")
            (ctors (cp/profileText "target triple = \"arm64-apple-macosx15.0.0\"\n@llvm.global_ctors = appending global [1 x { i32, ptr, ptr }] [{ i32, ptr, ptr } { i32 65535, ptr @aslRc.ctor, ptr null }]\ndefine void @aslRc.ctor() {\nentry:\n  ret void\n}" ""))]
        (do (assert (= (cp/profileText wasm "darwin-arm64") wasm) "a triple without a context layout is returned unchanged")
            (assert (= (cp/profileText "declare i32 @puts(ptr)" "darwin-arm64") "declare i32 @puts(ptr)") "a text without functions is returned unchanged")
            (assert (stringContains? ctors "@llvm.global_ctors = appending global [2 x { i32, ptr, ptr }] [{ i32, ptr, ptr } { i32 65535, ptr @aslCpu.start, ptr null }, { i32, ptr, ptr } { i32 65535, ptr @aslRc.ctor, ptr null }]") "an existing constructor array grows by the sampler's entry")
            (assert (= (countOf ctors "@llvm.global_ctors =") 1) "the constructor array is defined once")
            true)))

fn ! textChecks -> String
  (let [(plain (emitIn "0"))
        (prof (emitIn "cpuProfile"))
        (code (resultOr prof ""))]
    (do (assert (ok? plain) (str "the tracing build emits: " (match plain ((err e) e) ((ok _) ""))))
        (assert (ok? prof) (str "the cpuProfile build emits: " (match prof ((err e) e) ((ok _) ""))))
        (assert (not (stringContains? (resultOr plain "aslCpu") "aslCpu")) "a tracing build carries no profiler code")
        (assert (not (stringContains? (resultOr plain "frame-pointer\"=\"all") "frame-pointer\"=\"all")) "a tracing build keeps its frame-pointer default")
        (assert (stringContains? code "define internal void @aslCpu.handler(i32 %sig, ptr %info, ptr %uc)") "the profile build carries the SIGPROF handler")
        (assert (stringContains? code "call i32 @setitimer(i32 2, ptr @aslCpu.timer, ptr null)") "the profile build arms ITIMER_PROF")
        (assert (stringContains? code "ptr @aslCpu.start, ptr null }") "the sampler starts from a constructor")
        (assert (stringContains? (defineOf code "hotCold$2Ehot") "\"frame-pointer\"=\"all\"") (str "every function keeps its frame pointer: " (defineOf code "hotCold$2Ehot")))
        (assert (= (countOf code "@llvm.global_ctors =") 1) "the profile build defines one constructor array")
        code))

; (:m :ref PROF-SAMPLE :do "the folded file proves the walk: with only the sampled pc every line would be a lone leaf, so most samples must carry the runtime thread start below hot or cold")
fn ! checkRun dir: String code: String -> Bool
  (let [(ll (str dir "/hotCold.cpuProfile.ll"))
        (exe (str dir "/hotCold.cpuProfile"))
        (out (str dir "/hotCold.asn"))]
    (match (fileWrite ll code)
      ((err e) (do (assert false (str "cannot write " ll ": " e)) false))
      ((ok _)
        (let [(linked (rc/sh (str (clangCmd) " -O2 -Wno-override-module -x ir " (rc/shellQuote ll) " -x none " (rc/shellQuote (str (root) "/asl/host/out/libaslrt.a")) " -lm -o " (rc/shellQuote exe))))
              (run (rc/sh (str "ASL_CPU_PROFILE_OUT=" (rc/shellQuote out) " " (rc/shellQuote exe) " " (workload))))
              (head (optionOr (listHead (rowsOf run.stderr "(:cpuProfile ")) ""))
              (samples (intField head ":samples"))
              (rows (rowsOf run.stderr "(:cpuSite "))
              (top (optionOr (listHead rows) ""))
              (hot (rowFor rows "hotCold.hot"))
              (cold (rowFor rows "hotCold.cold"))
              (folded (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringSplit (resultOr (fileReadString (str out ".folded")) "") "\n")))
              (foldedTotal (fold (fn [(acc Int64) (l String)] -> Int64 (+ acc (foldedCount l))) 0 folded))
              (underWork (fold (fn [(acc Int64) (l String)] -> Int64 (if (and (stringContains? l "rtAbi.mainThread;") (or (stringContains? l "hotCold.hot ") (stringContains? l "hotCold.cold "))) (+ acc (foldedCount l)) acc)) 0 folded))]
          (do (assert (= linked.exitCode 0) (str "the profile build links: " linked.stderr))
              (assert (= run.exitCode 0) (str "the profile build exits 0: " run.stderr))
              (assert (not (stringEmpty? (stringTrim run.stdout))) (str "the profile build prints what the program prints: " run.stdout))
              (assert (> samples 100) (str "more than 100 samples at 1 kHz: " head))
              (assert (= (intField head ":dropped") 0) (str "no sample is dropped: " head))
              (assert (stringEndsWith? (field top ":fn") "hotCold.hot") (str "hot ranks first by self samples: " run.stderr))
              (assert (and (>= (pct (intField hot ":self") samples) 55) (<= (pct (intField hot ":self") samples) 85)) (str "hot has 55-85% of the self samples: " hot " of " samples))
              (assert (and (>= (pct (intField cold ":self") samples) 15) (<= (pct (intField cold ":self") samples) 45)) (str "cold has 15-45% of the self samples: " cold " of " samples))
              (assert (>= (intField hot ":total") (intField hot ":self")) (str "a total counts at least the self samples: " hot))
              (assert (<= (listLength rows) 20) (str "at most 20 rows are printed: " (listLength rows)))
              (assert (= foldedTotal samples) (str "the folded counts add up to the samples: " foldedTotal " of " samples))
              (assert (>= (pct underWork samples) 80) (str "at least 80% of the samples reach the runtime thread start below hot or cold: " underWork " of " samples " in " (stringJoin (listTake folded 5) " | ")))
              true)))))

; (:m :ref PROF-SAMPLE :do "48 sites of equal weight: more than two pages, so paging, the threshold and the footer counts are checked against the saved table")
fn wideFixture -> String
  "asl/packages/asl-target-llvm/tests/fixtures/cpuProfile/wide.asl"

fn ! emitFile path: String mode: String -> (Result String String)
  (match (lk/linkEntry! path)
    ((err ds) (err (rc/diagText ds)))
    ((ok m)
      (match (llvm/emitLlvmProgramNativeWith! m (str m.name ".main") mode)
        ((err ds) (err (rc/diagText ds)))
        ((ok code) (ok code)))))

fn profileLines text: String -> (List String)
  (filter (fn [(l String)] -> Bool (or (stringStartsWith? l "(:cpuProfile ") (stringStartsWith? l "(:cpuSite "))) (stringSplit text "\n"))

fn footerOf text: String -> String
  (optionOr (listLast (rowsOf text "(:cpuProfile ")) "")

fn ranksOf text: String -> (List Int64)
  (map (fn [(r String)] -> Int64 (intField r ":rank")) (rowsOf text "(:cpuSite "))

fn selfsOf text: String -> (List Int64)
  (map (fn [(r String)] -> Int64 (intField r ":self")) (rowsOf text "(:cpuSite "))

fn nonIncreasing? xs: (List Int64) -> Bool
  (listEmpty? (filter (fn [(i Int64)] -> Bool (< (optionOr (listGet xs i) 0) (optionOr (listGet xs (+ i 1)) 0))) (range 0 (- (listLength xs) 1))))

fn envWords v: cpv/View -> String
  (stringJoin (map (fn [(e String)] -> String (rc/shellQuote e)) (cpv/viewEnv v)) " ")

fn viewWith flags: (List String) -> cpv/View
  (resultOr (cpv/viewOf flags) (cpv/defaultView))

; (:m :ref PROF-SAMPLE :do "the live page and asl profile show on the saved table must be the same text; pages split the passing sites without gap or overlap; the footer's hidden count and share are recomputed from the table rows")
fn ! checkPaging dir: String -> Bool
  (let [(ll (str dir "/wide.cpuProfile.ll"))
        (exe (str dir "/wide.cpuProfile"))
        (table (str dir "/wide.asn"))
        (all (viewWith (list "--min-pct" "0")))
        (code (resultOr (emitFile (wideFixture) "cpuProfile") ""))]
    (match (fileWrite ll code)
      ((err e) (do (assert false (str "cannot write " ll ": " e)) false))
      ((ok _)
        (let [(linked (rc/sh (str (clangCmd) " -O2 -Wno-override-module -x ir " (rc/shellQuote ll) " -x none " (rc/shellQuote (str (root) "/asl/host/out/libaslrt.a")) " -lm -o " (rc/shellQuote exe))))
              (run (rc/sh (str "env ASL_CPU_PROFILE_OUT=" (rc/shellQuote table) " " (envWords all) " " (rc/shellQuote exe) " 1700000")))
              (saved (resultOr (fileReadString table) ""))
              (head (optionOr (listHead (rowsOf saved "(:cpuProfile ")) ""))
              (samples (intField head ":samples"))
              (sites (rowsOf saved "(:cpuSite "))
              (live (stringJoin (profileLines run.stderr) "\n"))
              (shown (stringJoin (profileLines (cpv/showText saved table all)) "\n"))
              (page1 (cpv/showText saved table all))
              (page2 (cpv/showText saved table (viewWith (list "--min-pct" "0" "--page" "2"))))
              (cut (viewWith (list "--min-pct" "2.0")))
              (cutPage (cpv/showText saved table cut))
              (hiddenRows (filter (fn [(r String)] -> Bool (< (* (intField r ":self") 1000) (* 20 samples))) sites))
              (hiddenSelf (fold (fn [(acc Int64) (r String)] -> Int64 (+ acc (intField r ":self"))) 0 hiddenRows))
              (byTotal (cpv/showText saved table (viewWith (list "--min-pct" "0" "--sort" "total"))))
              (totals (map (fn [(r String)] -> Int64 (intField r ":total")) (rowsOf byTotal "(:cpuSite ")))
              (narrow (viewWith (list "--top" "100" "--min-pct" "0" "--min-samples" "3" "--fn" "wide.site1")))
              (table2 (str dir "/wideNarrow.asn"))
              (run2 (rc/sh (str "env ASL_CPU_PROFILE_OUT=" (rc/shellQuote table2) " " (envWords narrow) " " (rc/shellQuote exe) " 1700000")))
              (saved2 (resultOr (fileReadString table2) ""))
              (sites2 (rowsOf saved2 "(:cpuSite "))
              (live2 (stringJoin (profileLines run2.stderr) "\n"))
              (shown2 (stringJoin (profileLines (cpv/showText saved2 table2 narrow)) "\n"))
              (want2 (filter (fn [(r String)] -> Bool (and (>= (intField r ":self") 3) (stringContains? (field r ":fn") "wide.site1"))) sites2))
              (zeroSelf (filter (fn [(r String)] -> Bool (= (intField r ":self") 0)) sites))
              (allPage (cpv/showText saved table (viewWith (list "--top" "100" "--min-pct" "0"))))
              (folded (resultOr (fileReadString (str table ".folded")) ""))]
          (do (assert (= linked.exitCode 0) (str "the wide profile build links: " linked.stderr))
              (assert (= run.exitCode 0) (str "the wide profile build exits 0: " run.stderr))
              (assert (> (listLength sites) 40) (str "the saved table holds more than 40 sites: " (listLength sites)))
              (assert (= (intField head ":sites") (listLength sites)) (str "the header counts every saved row: " head))
              (assert (> (intField head ":hz") 0) (str "the measured rate is reported: " head))
              (assert (= (intField head ":hzRequested") 1000) (str "the asked rate is reported beside it: " head))
              (assert (nonIncreasing? (selfsOf saved)) "the saved table is sorted by self")
              (assert (= live shown) (str "asl profile show on the saved table prints the live page: " live " vs " shown))
              (assert (= run2.exitCode 0) (str "the narrowed profile build exits 0: " run2.stderr))
              (assert (not (listEmpty? want2)) (str "some wide.site1x site has at least 3 self samples: " (listLength sites2)))
              (assert (= live2 shown2) (str "--min-samples and --fn pick the same page live and from the table: " live2 " vs " shown2))
              (assert (= (listLength (rowsOf shown2 "(:cpuSite ")) (listLength want2)) (str "the page holds exactly the sites with self >= 3 whose name holds wide.site1: " shown2))
              (assert (not (listEmpty? zeroSelf)) "the table also lists callers with no self samples")
              (assert (= (intField (footerOf allPage) ":hidden") 0) (str "--min-pct 0 hides no site, not even one with zero self samples: " (footerOf allPage)))
              (assert (= (listLength (rowsOf allPage "(:cpuSite ")) (listLength sites)) "a page as large as the table shows every site")
              (assert (= (ranksOf page1) (range 1 21)) (str "page 1 holds ranks 1-20: " (ranksOf page1)))
              (assert (= (ranksOf page2) (range 21 41)) (str "page 2 holds ranks 21-40, contiguous with page 1: " (ranksOf page2)))
              (assert (>= (optionOr (listLast (selfsOf page1)) 0) (optionOr (listHead (selfsOf page2)) 0)) "page 2 continues page 1 in sort order")
              (assert (stringContains? (footerOf page1) (str ":next \"asl profile show " table " --page 2 --min-pct 0.0\"")) (str "the footer names the next page: " (footerOf page1)))
              (assert (= (intField (footerOf cutPage) ":hidden") (listLength hiddenRows)) (str "the footer counts the sites below --min-pct exactly: " (footerOf cutPage) " vs " (listLength hiddenRows)))
              (assert (= (field (footerOf cutPage) ":hiddenPct") (cpv/pctText hiddenSelf samples)) (str "the footer's hidden share is their self share: " (footerOf cutPage)))
              (assert (= (intField (footerOf cutPage) ":total") (listLength sites)) "the footer total counts every site")
              (assert (listEmpty? (filter (fn [(s Int64)] -> Bool (< (* s 1000) (* 20 samples))) (selfsOf cutPage))) "no shown site is below --min-pct")
              (assert (nonIncreasing? totals) "--sort total orders by total")
              (assert (stringContains? folded "rtAbi.mainThread;") "folded stacks go to OUT.folded")
              (assert (= (cpv/permilleOf "0.5") (some 5)) "0.5 percent is 5 permille")
              (assert (= (cpv/permilleOf "12.25") (some 122)) "a percent keeps one decimal")
              (assert (none? (cpv/permilleOf "x")) "a malformed percent is refused")
              (assert (none? (cpv/permilleOf "-1")) "a negative percent is refused")
              (assert (none? (cpv/permilleOf "1.2.3")) "a percent with two dots is refused")
              (assert (= (cpv/permilleOf "3") (some 30)) "a whole percent has no tenth")
              (assert (= (cpv/nextSuffix (cpv/defaultView)) "") "the default view adds no flags to the next command")
              true)))))

fn ! runTests -> Bool
  (let [(code (textChecks))
        (dir (str (optionOr (envGet "TMPDIR") "/tmp") "/cpuProfileTest." (procSelf) "." (monotonicNs)))
        (made (dirCreate dir))]
    (do (assert (unitChecks) "the text pass handles attributes, constructors and unknown triples")
        (assert (ok? made) "work directory created")
        (assert (checkRun dir code) "the profile ranks hot above cold and its stacks carry their caller")
        (assert (checkPaging dir) "pages of the saved table are disjoint, contiguous and equal to the live page")
        (assert (ok? (pathRemove dir)) "work directory removed")
        true))
