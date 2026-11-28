(module asl-target-llvm/tests/allocProfileTest
  :x [runTests]
  :i [(asl-ir/link :a lk)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/allocProfile :a ap)
      (asl-target-llvm/tests/rcTest :a rc)])

fn fixture -> String
  "asl/packages/asl-target-llvm/tests/fixtures/allocProfile/two.asl"

fn ! emitIn mode: String -> (Result String String)
  (match (lk/linkEntry! (fixture))
    ((err ds) (err (rc/diagText ds)))
    ((ok m)
      (match (llvm/emitLlvmProgramNativeWith! m (str m.name ".main") mode)
        ((err ds) (err (rc/diagText ds)))
        ((ok code) (ok code)))))

; (:m :ref ALLOC-SITE-PROFILE :do "a global string holding IR text with an allocation call (the compiler's own templates do) is data, not a site: emitAllocTest's workload failed to link when it was instrumented")
fn synthetic -> String
  (stringJoin (list "@c = private unnamed_addr constant [44 x i8] c\"  %o = call ptr @aslRc.alloc(i32 0, i64 8)\\00\""
                    "define internal void @aslRc.ctor() {" "entry:" "  ret void" "}"
                    "define ptr @f() {" "entry:" "  %o = call ptr @aslRc.alloc(i32 2, i64 24)" "  ret ptr %o" "}")
              "\n")

; (:m :ref EMIT-MEM-TOP :do "a module function (m/a.g) calls two runtime helpers: valrt.mk allocates, valrt.nop does not; only the call into the allocating one is charged, so calls that cannot allocate cost the profile build nothing")
fn charged -> String
  (stringJoin (list "define internal void @aslRc.ctor() {" "entry:" "  ret void" "}"
                    "define internal %Val @valrt.mk() {" "entry:" "  %o = call ptr @aslRc.alloc(i32 0, i64 24)" "  ret %Val zeroinitializer" "}"
                    "define internal %Val @valrt.nop() {" "entry:" "  ret %Val zeroinitializer" "}"
                    "define %Val @m$2Fa.g() {" "entry:" "  %x = call %Val @valrt.nop()" "  %y = call %Val @valrt.mk()" "  ret %Val %y" "}")
              "\n")

fn countOf text: String part: String -> Int64
  (- (listLength (stringSplit text part)) 1)

fn siteRows stderr: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:allocSite ")) (stringSplit stderr "\n"))

fn callerRows stderr: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:allocCaller ")) (stringSplit stderr "\n"))

fn field row: String key: String -> String
  (let [(tokens (filter (fn [(t String)] -> Bool (not (stringEmpty? t))) (stringSplit row " ")))]
    (match (listIndexOf tokens key)
      ((some i) (stringReplace (stringReplace (optionOr (listGet tokens (+ i 1)) "") ")" "") "\"" ""))
      ((none) "")))

; (:m :ref ALLOC-SITE-PROFILE :do "two.asl allocates 2n Small records (32 B cells) in makeSmall and n Wide records (72 B cells) in makeWide: Wide leads by bytes (72000 > 64000) though Small has more cells, so the order is by bytes and the counts are exact")
fn ! checkRun libs: rc/Libs dir: String code: String -> Bool
  (let [(ll (str dir "/two.allocProfile.ll"))
        (exe (str dir "/two.allocProfile"))]
    (match (fileWrite ll code)
      ((err e) (do (assert false (str "cannot write " ll ": " e)) false))
      ((ok _)
        (let [(linked (rc/sh (rc/linkCmd libs "notraceStats" ll exe)))
              (run (rc/sh (str (rc/shellQuote exe) " 1000")))
              (rows (siteRows run.stderr))
              (wide (optionOr (listGet rows 0) ""))
              (small (optionOr (listGet rows 1) ""))
              (label (optionOr (listHead (filter (fn [(r String)] -> Bool (stringEndsWith? (field r ":caller") "two.label")) (callerRows run.stderr))) ""))]
          (do (assert (= linked.exitCode 0) (str "the profile build links: " linked.stderr))
              (assert (= run.exitCode 0) (str "the profile build exits 0: " run.stderr))
              (assert (= (stringTrim run.stdout) "1999000 499500 2890") (str "the profile build prints what the program prints: " run.stdout))
              (assert (stringContains? run.stderr "(:allocProfile :sites ") (str "the report has its header: " run.stderr))
              (assert (stringEndsWith? (field wide ":fn") "two.makeWide") (str "the most bytes come from makeWide: " run.stderr))
              (assert (= (field wide ":kind") ":record") (str "makeWide allocates records: " wide))
              (assert (= (field wide ":cells") "1000") (str "makeWide allocates exactly n cells: " wide))
              (assert (= (field wide ":bytes") "72000") (str "makeWide allocates n 72-byte cells: " wide))
              (assert (stringEndsWith? (field small ":fn") "two.makeSmall") (str "makeSmall ranks second by bytes: " run.stderr))
              (assert (= (field small ":cells") "2000") (str "makeSmall allocates exactly 2n cells: " small))
              (assert (= (field small ":bytes") "64000") (str "makeSmall allocates 2n 32-byte cells: " small))
              (assert (<= (listLength rows) 20) (str "at most 20 sites are printed: " (listLength rows)))
              (assert (= (field label ":cells") "1000") (str "the n strings label formats are charged to label, the module caller of the runtime formatter: " run.stderr))
              (assert (= (field label ":bytes") "27890") (str "label is charged n 25-byte string heads plus 2890 digits: " label))
              (assert (<= (listLength (callerRows run.stderr)) 20) "at most 20 caller rows are printed")
              true)))))

fn ! textChecks -> String
  (let [(plain (emitIn "0"))
        (stats (emitIn "notraceStats"))
        (prof (emitIn "allocProfile"))]
    (do (assert (and (= (countOf (ap/profileText (synthetic)) "%aslProf0.cells.p = ") 1) (= (countOf (ap/profileText (synthetic)) "%aslProf1.") 0)) "only the instruction is a site, not the string constant holding the same text")
        (assert (stringContains? (ap/profileText (synthetic)) "@aslProf.cells = internal global [1 x i64]") "one site gets one counter slot")
        (assert (= (countOf (ap/profileText (charged)) "store i64 1, ptr @aslProf.edge") 1) "the call from m/a.g into the allocating helper sets its edge")
        (assert (= (countOf (ap/profileText (charged)) "ptr @aslProf.edge\n  %x = call") 0) "the call into the helper that cannot allocate is not charged")
        (assert (stringContains? (ap/profileText (charged)) "%aslProf0.e = load i64, ptr @aslProf.edge") "the site inside the helper charges the current edge")
        (assert (and (ok? plain) (not (stringContains? (resultOr plain "aslProf") "aslProf"))) "a tracing build carries no profile code")
        (assert (and (ok? stats) (not (stringContains? (resultOr stats "aslProf") "aslProf"))) "a notraceStats build carries no profile code")
        (assert (stringContains? (resultOr prof "") "call i32 @atexit(ptr @aslProf.report)") "the profile build registers its report")
        (resultOr prof "")))

fn ! runTests -> Bool
  (let [(prof (textChecks))]
    (match (rc/runtimes!)
      ((err e) (do (assert false (str "allocProfileTest runtimes: " e)) false))
      ((ok libs)
        (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/allocProfileTest." (procSelf) "." (monotonicNs)))
              (made (dirCreate dir))]
          (do (assert (ok? made) "work directory created")
              (assert (checkRun libs dir prof) "the profile ranks the two allocating functions by bytes with exact counts")
              (assert (ok? (pathRemove dir)) "work directory removed")
              true)))))
