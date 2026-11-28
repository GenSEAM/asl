(module asl-tools/fleet/tests/perfReportTest
  :x [runTests RunTests]
  :i [(asl-tools/fleet/perf :a pf)
      (asl-tools/fleet/run :a fr)
      (asl-ir/link :a lk)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/tests/rcTest :a rc)])

; (:m :ref PERF-REPORT :do "asl perf: the /usr/bin/time block of macOS and linux parses to exact cpu, rss and instruction counts; a stats build run through measure! reports the same allocs, bytes-free live-at-exit and exit code the runtime printed, stable across two runs; the exit code passes through; compare prints percent deltas")

fn ! testExit -> Bool
  (let [(r (pf/measure! "/bin/sh" (list "-c" "exit 3") 30))
        (ok0 (pf/measure! "/bin/sh" (list "-c" "exit 0") 30))]
    (do (assert (= r.exit 3) (str "the program's exit code passes through: " r.exit))
        (assert (= ok0.exit 0) "exit 0 passes through")
        (assert (> r.m.rssKb 0) (str "peak rss is positive: " r.m.rssKb))
        (assert (>= r.wallMs 0) "wall is measured")
        true))

fn ! buildStats! libs: rc/Libs dir: String name: String -> (Result String String)
  (match (lk/linkEntry! (str "asl/packages/asl-target-llvm/tests/fixtures/rc/" name ".asl"))
    ((err ds) (err (str name " links: " (rc/diagText ds))))
    ((ok m) (match (llvm/emitLlvmProgramNativeWith! m (str m.name ".main") "notraceStats")
              ((err ds) (err (str name " emits: " (rc/diagText ds))))
              ((ok code)
                (let [(ll (str dir "/" name ".ll")) (exe (str dir "/" name ".exe"))]
                  (match (fileWrite ll code)
                    ((err e) (err e))
                    ((ok _) (let [(linked (rc/sh (rc/linkCmd libs "notraceStats" ll exe)))]
                              (if (= linked.exitCode 0) (ok exe) (err (str "link: " linked.stderr)))))))))))

fn allocsOf text: String -> Int64
  (+ (rc/statOf text "fresh") (+ (max 0 (rc/statOf text "reused")) (max 0 (rc/statOf text "large"))))

fn ! testStats -> Bool
  (match (rc/runtimes!)
    ((err e) (do (assert false (str "runtimes: " e)) false))
    ((ok libs)
      (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/perfReportTest." (procSelf) "." (monotonicNs)))
            (made (dirCreate dir))]
        (match (buildStats! libs dir "rcAppend")
          ((err e) (do (assert false (str "stats build: " e)) false))
          ((ok exe)
            (let [(a (pf/measure! exe (list) 120))
                  (b (pf/measure! exe (list) 120))
                  (direct (rc/sh (str "ASL_RC_STATS=1 " exe)))
                  (want (allocsOf direct.stderr))
                  (live (- (+ (rc/statOf direct.stderr "fresh") (max 0 (rc/statOf direct.stderr "reused"))) (rc/statOf direct.stderr "freed")))]
              (do (assert (> want 0) (str "the fixture allocates: " direct.stderr))
                  (assert (= (optionOr (listGet a.stats 0) -2) want) (str "perf allocs equal the runtime's own count " want ": " a.stats))
                  (assert (= (optionOr (listGet a.stats 2) -2) live) (str "perf live-at-exit equals fresh+reused-freed " live ": " a.stats))
                  (assert (= a.stats b.stats) "the counters are stable across two runs")
                  (assert (= a.exit 0) "the stats build exits 0")
                  (assert (stringContains? (pf/perfRow "rcAppend" a.wallMs a.m a.stats a.exit) (str ":allocs " want " ")) "the row carries the allocs")
                  (assert (ok? (pathRemove dir)) "scratch removed")
                  true)))))))

fn ! testBuildRun -> Bool
  (let [(cli (fr/nativeCli!))
        (fixture "asl/tools/fleet/tests/fixtures/perfProgram.asl")
        (bad (fr/runOneLimited (fr/job (list cli "perf" fixture "--" "fail") "." (fr/childEnv (list))) (fr/limits 900 64)))
        (good (fr/runOneLimited (fr/job (list cli "perf" fixture) "." (fr/childEnv (list))) (fr/limits 900 64)))
        (usage (fr/runOneLimited (fr/job (list cli "perf" "--compare" "/nonexistent/a.asn" "/nonexistent/b.asn") "." (fr/childEnv (list))) (fr/limits 120 64)))]
    (do (assert (= bad.exit 3) (str "asl perf builds the program, runs it and passes its exit 3 through: " bad.exit " " bad.out))
        (assert (stringContains? bad.out ":exit 3)") (str "the row records the program exit: " bad.out))
        (assert (stringContains? bad.out "(:perf :file \"asl/tools/fleet/tests/fixtures/perfProgram.asl\" :wallMs ") "the row opens with the file and wall")
        (assert (= good.exit 0) (str "a program that succeeds exits 0: " good.out))
        (assert (stringContains? good.out ":exit 0)") "the row records exit 0")
        (assert (!= usage.exit 0) "comparing unreadable files fails")
        true))

fn ! runTests -> Bool
  (do (assert (testBuildRun) "build and run through the verb")
      (assert (testExit) "exit passthrough and rss")
      (assert (testStats) "rc stats build allocs")
      true)

fn ! RunTests -> Bool
  (runTests)
