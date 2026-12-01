(module asl/bench/startupCost
  :x [InstrRow instrNames shOut instrOf medianInstr numAfter lockInstr lockBandPct overBand violations measureInstrRows measureLiveRows renderInstrRow instrMain isDarwin? PhaseRow BenchReport phaseNames evalPhases suitePhases measureMs medianMs shMs repeatMs capture runBench fixtureRows hasPhase? hasTotal? renderRow renderTotal renderReport main]
  :i [])

(schema PhaseRow (:f path Str) (:f name Str) (:f ms I64))

(schema BenchReport (:f rows (List PhaseRow)) (:f totals (List PhaseRow)) (:f load Str) (:f hostSha Str) (:f date Str))

fn phaseNames -> (List Str)
  ["shim" "hostExec" "prelude" "checkCache" "compile" "eval" "run" "exit"]

fn evalPhases -> (List Str)
  ["shim" "hostExec" "prelude" "checkCache" "compile" "eval" "exit"]

fn suitePhases -> (List Str)
  ["shim" "hostExec" "prelude" "checkCache" "compile" "run" "exit"]

fn measureMs argv: (List Str) -> I64
  (let [(t0 (monotonicNs))]
    (match (procSpawnv argv (none) (none))
      ((err _) 0)
      ((ok sp)
        (do
          (procWaitPid sp.pid true)
          (/ (- (monotonicNs) t0) 1000000)))))

fn medianMs xs: (List I64) -> I64
  (let [(s (listSort xs)) (n (listLength s))]
    (if (= n 0)
      0
      (optionOr (listGet s (/ n 2)) 0)))

fn shMs cmd: Str -> I64
  (measureMs (list "/bin/sh" "-c" (stringConcat cmd " >/dev/null 2>&1")))

fn repeatMs n: I64 cmd: Str -> (List I64)
  (if (<= n 0)
    []
    (cons (shMs cmd) (repeatMs (- n 1) cmd)))

fn capture cmd: Str -> Str
  (let [(tmp (stringConcat "/tmp/asl-bench-" (stringConcat (stringFromInt64 (procSelf)) ".txt")))]
    (match (procSpawnv (list "/bin/sh" "-c" (stringConcat cmd (stringConcat " > " (stringConcat tmp " 2>/dev/null")))) (none) (none))
      ((err _) "")
      ((ok sp)
        (do
          (procWaitPid sp.pid true)
          (stringTrim (resultOr (fileReadString tmp) ""))))))

fn evalRows path: Str total: I64 bash0: I64 floorNoPrelude: I64 floor: I64 -> (List PhaseRow)
  (let [(shim bash0)
        (hostExec (max 0 (- floorNoPrelude bash0)))
        (prelude (max 0 (- floor floorNoPrelude)))
        (checkCache 0)
        (compile (max 0 (- total floor)))
        (evalMs 0)
        (exitMs 0)]
    (list
      (PhaseRow :path path :name "shim" :ms shim)
      (PhaseRow :path path :name "hostExec" :ms hostExec)
      (PhaseRow :path path :name "prelude" :ms prelude)
      (PhaseRow :path path :name "checkCache" :ms checkCache)
      (PhaseRow :path path :name "compile" :ms compile)
      (PhaseRow :path path :name "eval" :ms evalMs)
      (PhaseRow :path path :name "exit" :ms exitMs)))

fn suiteRows path: Str total: I64 bash0: I64 floorNoPrelude: I64 floor: I64 check: I64 -> (List PhaseRow)
  (let [(shim bash0)
        (hostExec (max 0 (- floorNoPrelude bash0)))
        (prelude (max 0 (- floor floorNoPrelude)))
        (checkCache (max 0 (- check floor)))
        (compile 0)
        (runMs (max 0 (- total check)))
        (exitMs 0)]
    (list
      (PhaseRow :path path :name "shim" :ms shim)
      (PhaseRow :path path :name "hostExec" :ms hostExec)
      (PhaseRow :path path :name "prelude" :ms prelude)
      (PhaseRow :path path :name "checkCache" :ms checkCache)
      (PhaseRow :path path :name "compile" :ms compile)
      (PhaseRow :path path :name "run" :ms runMs)
      (PhaseRow :path path :name "exit" :ms exitMs)))

fn runBench -> BenchReport
  (let [(bash0 (shMs "bash -c 'exit 0'"))
        (floorNoPrelude (shMs "ASL_PRELUDE= ./bin/asl --version"))
        (floor (shMs "./bin/asl --version"))
        (evalCold (shMs "./bin/asl -e '(+ 1 2)'"))
        (evalWarm (medianMs (repeatMs 5 "./bin/asl -e '(+ 1 2)'")))
        (suitePath (optionOr (envGet "ASL_BENCH_SUITE") "asl/bench/tests/dyckTest.asl"))
        (suiteCmd (stringConcat "./bin/asl test " suitePath))
        (suiteWarm (medianMs (repeatMs 3 suiteCmd)))
        (checkMs (shMs (stringConcat "./bin/asl check " suitePath)))
        (load (capture "cut -d' ' -f1 /proc/loadavg"))
        (hostSha (capture "git rev-parse --short HEAD"))
        (date (capture "date -u +%Y-%m-%d"))]
    (BenchReport
      :rows (listAppend
              (listAppend
                (evalRows "evalCold" evalCold bash0 floorNoPrelude floor)
                (evalRows "evalWarm" evalWarm bash0 floorNoPrelude floor))
              (suiteRows "suiteWarm" suiteWarm bash0 floorNoPrelude floor checkMs))
      :totals (list
                (PhaseRow :path "evalCold" :name "total" :ms evalCold)
                (PhaseRow :path "evalWarm" :name "total" :ms evalWarm)
                (PhaseRow :path "suiteWarm" :name "total" :ms suiteWarm))
      :load load
      :hostSha hostSha
      :date date))

fn fixtureRows -> BenchReport
  (BenchReport
    :rows (listAppend
            (listAppend
              (evalRows "evalCold" 8793 40 60 120)
              (evalRows "evalWarm" 1697 40 60 120))
            (suiteRows "suiteWarm" 214 40 60 120 150))
    :totals (list
              (PhaseRow :path "evalCold" :name "total" :ms 8793)
              (PhaseRow :path "evalWarm" :name "total" :ms 1697)
              (PhaseRow :path "suiteWarm" :name "total" :ms 214))
    :load "fixture"
    :hostSha "fixture"
    :date "2026-11-30")

fn hasPhase? rows: (List PhaseRow) path: Str name: Str -> Bool
  (listAny? (fn [(r PhaseRow)] (and (= r.path path) (and (= r.name name) (>= r.ms 0)))) rows)

fn hasTotal? totals: (List PhaseRow) path: Str -> Bool
  (listAny? (fn [(r PhaseRow)] (and (= r.path path) (>= r.ms 0))) totals)

fn renderRow r: PhaseRow -> Str
  (stringConcat "(:phase :path \"" (stringConcat r.path (stringConcat "\" :name \"" (stringConcat r.name (stringConcat "\" :ms " (stringConcat (stringFromInt64 r.ms) ")"))))))

fn renderTotal r: PhaseRow -> Str
  (stringConcat "(:total :path \"" (stringConcat r.path (stringConcat "\" :ms " (stringConcat (stringFromInt64 r.ms) ")"))))

fn renderReport rep: BenchReport -> Str
  (let [(meta (stringConcat "(:meta :load \"" (stringConcat rep.load (stringConcat "\" :hostSha \"" (stringConcat rep.hostSha (stringConcat "\" :date \"" (stringConcat rep.date "\")")))))))]
    (stringJoin (listAppend (listAppend (map renderRow rep.rows) (map renderTotal rep.totals)) (list meta)) "\n"))

fn main -> Unit
  (println (renderReport (runBench)))

; (:m :do "instruction-count rows: wall time swings 5x under load, retired instructions do not")
(schema InstrRow (:f name Str) (:f instr I64))

fn instrNames -> (List Str)
  ["shimCall" "warmCheck" "coldCheck" "warmBuild" "warmTest" "coldTest"]

fn shOut cmd: Str -> Str
  (let [(p (processRun cmd))]
    (stringTrim p.stdout))

fn isDarwin? -> Bool
  (= (shOut "uname -s") "Darwin")

; (:m :do "-1 when /usr/bin/time -l prints no instructions-retired line: the caller fails on it, never reads it as zero")
fn instrOf cmd: Str -> I64
  (let [(raw (shOut (str "/usr/bin/time -l " cmd " 2>&1 >/dev/null | grep 'instructions retired' | awk '{print $1}'")))]
    (optionOr (stringToInt64 raw) -1))

fn repeatInstr n: I64 cmd: Str -> (List I64)
  (if (<= n 0)
    []
    (cons (instrOf cmd) (repeatInstr (- n 1) cmd)))

fn medianInstr n: I64 cmd: Str -> I64
  (medianMs (repeatInstr n cmd))

; (:m :do "digits right after marker in text, -1 when the marker is absent or no digits follow")
fn numAfter text: Str marker: Str -> I64
  (match (stringIndexOf text marker)
    ((none) -1)
    ((some i)
      (let [(from (+ i (stringLength marker)))
            (rest (optionOr (stringSliceUtf8 text from (stringLength text)) ""))
            (end (optionOr (stringIndexOf rest " ") (stringLength rest)))
            (end2 (optionOr (stringIndexOf rest ")") end))]
        (optionOr (stringToInt64 (stringTrim (optionOr (stringSliceUtf8 rest 0 (min end end2)) ""))) -1))))

fn lockInstr lockText: Str name: Str -> I64
  (numAfter lockText (str "(:instrRow :name \"" name "\" :instr "))

fn lockBandPct lockText: Str -> I64
  (numAfter lockText ":bandPct ")

; (:m :do "measured exceeds lock by more than pct percent; a negative measured (counter unavailable) always violates")
fn overBand measured: I64 lock: I64 pct: I64 -> Bool
  (or (< measured 0) (> (* measured 100) (* lock (+ 100 pct))))

fn violations rows: (List InstrRow) lockText: Str -> (List Str)
  (let [(pct (lockBandPct lockText))]
    (map (fn [(r InstrRow)] r.name)
      (filter (fn [(r InstrRow)] (or (< pct 0) (overBand r.instr (lockInstr lockText r.name) pct))) rows)))

fn rowCmd name: Str scratch: Str -> Str
  (match name
    ("shimCall" "./bin/asl version")
    ("warmCheck" "./bin/asl check asl/packages/asl-parser/tests/readerTest.asl")
    ("warmBuild" (str "./bin/asl build " scratch "/probe.asl -o " scratch "/probe.out"))
    ("warmTest" "./bin/asl test asl/packages/asl-parser/tests/readerTest.asl")
    (_ ""))

fn prepScratch scratch: Str -> Unit
  (do
    (shOut (str "mkdir -p " scratch " && printf 'module perfaProbe\\n  :x [main]\\n  :i []\\n\\nfn main -> Unit\\n  (println \"hi\")\\n' > " scratch "/probe.asl && env -u ASL_ROOT -u ASL_PRELUDE ./bin/asl build " scratch "/probe.asl -o " scratch "/probe.out"))
    ())

fn envCmd cmd: Str -> Str
  (str "env -u ASL_ROOT -u ASL_PRELUDE " cmd)

; (:m :do "the three rows cheap enough for a gate: shim, warm check, warm no-op build")
fn measureLiveRows -> (List InstrRow)
  (let [(scratch (str "/tmp/asl-bench-" (stringFromInt64 (procSelf))))]
    (do
      (prepScratch scratch)
      (let [(rows (list
                    (InstrRow :name "shimCall" :instr (medianInstr 3 (envCmd (rowCmd "shimCall" scratch))))
                    (InstrRow :name "warmCheck" :instr (medianInstr 3 (envCmd (rowCmd "warmCheck" scratch))))
                    (InstrRow :name "warmBuild" :instr (medianInstr 3 (envCmd (rowCmd "warmBuild" scratch))))))]
        (do (shOut (str "rm -rf " scratch)) rows))))

fn coldCheckInstr nonce: Str -> I64
  (let [(src "asl/packages/asl-parser/tests/readerTest.asl")
        (cp (str "asl/packages/asl-parser/tests/readerTestBenchCold" nonce ".asl"))]
    (do
      (shOut (str "cp " src " " cp " && printf '; (:m :do \"bench cold %s\")\\n' " nonce " >> " cp))
      (let [(n (medianInstr 1 (envCmd (str "./bin/asl check " cp))))]
        (do (shOut (str "rm -f " cp)) n))))

fn coldTestInstr nonce: Str -> I64
  (let [(dir (str "/tmp/asl-bench-tc-" nonce))
        (n (medianInstr 1 (envCmd (str "ASL_NATIVE_TEST_CACHE=" dir " ./bin/asl test asl/packages/asl-parser/tests/readerTest.asl"))))]
    (do (shOut (str "rm -rf " dir)) n))

fn measureInstrRows -> (List InstrRow)
  (let [(live (measureLiveRows))
        (nonce (stringFromInt64 (monotonicNs)))
        (warmTest (medianInstr 3 (envCmd (rowCmd "warmTest" ""))))]
    (listAppend live
      (list
        (InstrRow :name "coldCheck" :instr (coldCheckInstr nonce))
        (InstrRow :name "warmTest" :instr warmTest)
        (InstrRow :name "coldTest" :instr (coldTestInstr nonce)))))

fn renderInstrRow r: InstrRow -> Str
  (str "(:instrRow :name \"" r.name "\" :instr " (stringFromInt64 r.instr) ")")

fn instrMain -> Unit
  (println (stringJoin (map renderInstrRow (measureInstrRows)) "\n"))
