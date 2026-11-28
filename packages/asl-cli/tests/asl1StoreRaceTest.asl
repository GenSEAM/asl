(module asl-cli/tests/asl1StoreRaceTest
  :x [runTests main]
  :i [(asl/packages/asl-cli/src/asl1Cache :a cache)
      (asl/packages/asl-cli/src/system :a sys)
      (asl/packages/asl-cli/src/nativeBuild :a nb)
      (asl-tools/fleet/run :a run)])

; (:m :ref ASL1-STORE-RACE :do "four cold builders and one scanner on one private asl1 store, started through fleet/run with a 240 s bound: the builders share the pinned seed and bootstrap distinct keys through fake stages that sleep and a fake clang that fails with no input files when an IR input is missing; every builder must install, the store must hold no unpublished temp, and the scanner, which treats sha256 as the commit marker of an entry, must never see a marked entry that lacks its binary, key or deps")

fn ! tempRoot -> String
  (str "/tmp/asl1StoreRaceTest_" (stringFromInt64 (monotonicNs)))

fn ! executable! path: String text: String -> Bool
  (and (ok? (fileWrite path text)) (ok? (fileChmod path 493)))

fn stageScript label: String -> String
  (str "#!/bin/sh\n"
       "printf '" label "\\n' >> \"$ASL1_STAGE_LOG\"\n"
       "out=''; prev=''; for a in \"$@\"; do if [ \"$prev\" = -o ]; then out=\"$a\"; fi; prev=\"$a\"; done\n"
       "case \"$out\" in *seed.boot*) mkdir -p \"$ASL1_BARRIER\"; : > \"$ASL1_BARRIER/c.$$\"; n=0; while [ \"$(ls \"$ASL1_BARRIER\" | grep -c '^c\\.')\" -lt 4 ] && [ \"$n\" -lt 300 ]; do sleep 0.1; n=$((n+1)); done;; esac\n"
       "printf 'llvm %s\\n' \"$$\" > \"$out\"\n"
       "exit 0\n")

fn strictClang -> String
  (str "#!/bin/sh\n"
       "if [ \"$1\" = --version ]; then echo fixture-clang; exit 0; fi\n"
       "out=''\nprev=''\nir=''\n"
       "for a in \"$@\"; do\n"
       "  if [ \"$prev\" = -o ]; then out=\"$a\"; fi\n"
       "  if [ \"$prev\" = ir ]; then ir=\"$a\"; fi\n"
       "  prev=\"$a\"\n"
       "done\n"
       "lead=0\n"
       "case \"$ir\" in *seed.boot*) if mkdir \"$ASL1_BARRIER/lead\" 2>/dev/null; then lead=1; else n=0; while [ ! -f \"$ASL1_BARRIER/leaderDone\" ] && [ \"$n\" -lt 300 ]; do sleep 0.1; n=$((n+1)); done; sleep 1; fi;; esac\n"
       "if [ -n \"$ir\" ] && [ ! -f \"$ir\" ]; then echo 'clang: error: no input files'; exit 1; fi\n"
       "cp \"$ASL1_NATIVE_SCRIPT\" \"$out\"\nchmod +x \"$out\"\n"
       "if [ \"$lead\" = 1 ]; then : > \"$ASL1_BARRIER/leaderDone\"; fi\nexit 0\n")

fn ! pinned! path: String text: String -> Bool
  (and (executable! path text)
       (match (fileReadBytes path) ((err _) false) ((ok b) (ok? (fileWrite (str path ".sha256") (str (bytesSha256 b) "\n"))))))

; (:m :ref GCR-SEED-NT :do "every native stage links the notrace runtime, which a fake stage cannot emit, and there is no tracing stage to fall back to; the store gets a placeholder libaslrt-notrace.a under the variant key of each fake compiler (seed and native), so the race exercises the stage store, not the runtime build")
fn ! prebuiltNotrace! root: String store: String compiler: String -> Bool
  (let [(rt (str store "/rt"))]
    (match (nb/variantKey! (nb/Build :root root :cache rt :tmp rt :lib "" :base "" :clangVersion "fixture-clang" :owner "" :deadlineNs 0 :maxDesc 1) (str root "/asl/packages") compiler "notrace")
      ((err _) false)
      ((ok key) (let [(dir (str rt "/rt-notrace-" key))]
                  (and (ok? (dirCreate rt)) (and (ok? (dirCreate dir)) (ok? (fileWrite (str dir "/libaslrt-notrace.a") "!<arch>\n"))))))))

fn ! workerMain! root: String -> (Result Int64 String)
  (match (envGet "ASL1_RACE_CLANG")
    ((none) (err "missing ASL1_RACE_CLANG"))
    ((some clang)
      (match (sys/context!)
        ((err e) (err e))
        ((ok original)
          (let [(ctx (sys/Context :root original.root :scriptDir original.scriptDir :argv0 original.argv0 :hostBin (optionOr (envGet "ASL1_RACE_HOST") "")))
                (lib (str original.root "/asl/packages/asl-compiler/src/asl1.asl"))
                (id (optionOr (envGet "ASL1_RACE_ID") "0"))
                (result (cache/nativeAsl1! ctx lib clang))
                (_ (fileWrite (str root "/w" id ".done") "done\n"))]
            (match result
              ((err e) (do (sys/say! (str "(:worker :id " id " :ok false :err \"" (stringReplace e "\n" " ") "\")")) (ok 0)))
              ((ok b) (do (sys/say! (str "(:worker :id " id " :ok true)")) (ok 0)))))))))

fn ! partialEntry? dir: String -> Bool
  (let [(sha (str dir "/sha256"))]
    (and (fileExists? sha)
         (not (and (fileExists? (str dir "/asl1-native")) (and (fileExists? (str dir "/key")) (fileExists? (str dir "/deps")))))))

fn ! partialSeed? dir: String -> Bool
  (let [(bin (str dir "/asl1-native"))]
    (and (fileExists? bin)
         (match (fileReadBytes bin)
           ((err _) false)
           ((ok b) (not (= (sys/stripTrailingNewlines (resultOr (fileReadString (str bin ".sha256")) "")) (bytesSha256 b)))))))

fn ! scanOnce! store: String -> (Pair Int64 Int64)
  (let [(entries (resultOr (dirList store) (list)))
        (seeds (resultOr (dirList (str store "/seed")) (list)))
        (bad (+ (listLength (filter (fn [(e String)] -> Bool (partialEntry? (str store "/" e))) entries))
                (listLength (filter (fn [(s String)] -> Bool (partialSeed? (str store "/seed/" s))) seeds))))]
    (pair (listLength entries) bad))

fn ! scanLoop! root: String store: String deadlineNs: Int64 scans: Int64 bad: Int64 -> (Pair Int64 Int64)
  (let [(finished (listAll? (fn [(i String)] -> Bool (fileExists? (str root "/w" i ".done"))) (list "0" "1" "2" "3")))]
    (if (or finished (> (monotonicNs) deadlineNs))
      (pair scans bad)
      (let [(r (scanOnce! store)) (_ (sleepMs 2))]
        (scanLoop! root store deadlineNs (+ scans 1) (+ bad (pairSecond r))))))

fn ! scanMain! root: String -> (Result Int64 String)
  (let [(r (scanLoop! root (optionOr (envGet "ASL_NATIVE_ASL1_CACHE") "") (+ (monotonicNs) 200000000000) 0 0))]
    (do (sys/say! (str "(:scan :scans " (stringFromInt64 (pairFirst r)) " :partial " (stringFromInt64 (pairSecond r)) ")")) (ok 0)))

fn ! main -> (Result Int64 String)
  (match (envGet "ASL1_RACE_ROOT")
    ((none) (err "missing ASL1_RACE_ROOT"))
    ((some root) (if (= (optionOr (envGet "ASL1_RACE_MODE") "") "scan") (scanMain! root) (workerMain! root))))

fn ! workerEnv! root: String f: String id: String -> (List String)
  (list (str "ASL1_RACE_ROOT=" root) (str "ASL1_RACE_ID=" id) (str "ASL1_RACE_HOST=" f "/host") (str "ASL1_RACE_CLANG=" f "/clang")
        (str "ASL1_FAKE_SOURCE=" f "/source" id ".asl") (str "ASL1_NATIVE_SCRIPT=" f "/native")
        (str "ASL1_STAGE_LOG=" f "/stages") (str "ASL1_BARRIER=" f "/barrier") (str "ASL_NATIVE_ASL1_CACHE=" root "/store")
        (str "ASL_NATIVE_ASL1_SEED=" f "/seed") (str "ASL_NATIVE_ASL1_SOURCE=" f "/source" id ".asl"))

fn ! testRace -> Bool
  (let [(root (tempRoot))
        (f (str root "/fixture"))
        (store (str root "/store"))
        (made (and (ok? (dirCreate root)) (and (ok? (dirCreate f)) (ok? (dirCreate store)))))
        (_ (assert made "private race root and store are created"))
        (hostText (str "#!/bin/sh\nif [ \"$1\" = run ] && [ \"$3\" = deps ]; then printf '%s\\n' \"$ASL1_FAKE_SOURCE\"; exit 0; fi\nexit 9\n"))
        (fixtures (and (executable! (str f "/host") hostText)
                    (and (executable! (str f "/clang") (strictClang))
                      (and (executable! (str f "/native") (stageScript "native"))
                           (pinned! (str f "/seed") (stageScript "seed"))))))
        (_ (map (fn [(i String)] -> Bool (ok? (fileWrite (str f "/source" i ".asl") (str "(module fixture/source" i ")\n")))) (list "0" "1" "2" "3")))
        (_ (assert fixtures "fake host, strict clang, native stage and pinned seed are written"))]
    (match (sys/context!)
      ((err e) (do (pathRemove root) (assert false (str "context unavailable: " e))))
      ((ok ctx)
        (let [(rtReady (and (prebuiltNotrace! ctx.root store (str f "/seed")) (prebuiltNotrace! ctx.root store (str f "/native"))))
              (_ (assert rtReady "the store holds a notrace runtime keyed by each fake compiler"))
              (exe (str ctx.root "/bin/asl"))
              (testPath (str ctx.root "/asl/packages/asl-cli/tests/asl1StoreRaceTest.asl"))
              (jobFor (fn [(id String) (mode String)] -> run/Job
                        (run/job (list exe "run" testPath "main") ctx.root
                                 (run/childEnv (cons (str "ASL1_RACE_MODE=" mode) (workerEnv! root f id))))))
              (jobs (listAppend (map (fn [(id String)] -> run/Job (jobFor id "worker")) (list "0" "1" "2" "3")) (list (jobFor "scan" "scan"))))
              (done (listSortBy (fn [(d run/Done)] -> Int64 d.idx) (run/runPoolLimited jobs 5 (run/limits 240 24))))
              (outs (map (fn [(d run/Done)] -> String d.out) done))
              (workers (filter (fn [(o String)] -> Bool (stringContains? o "(:worker ")) outs))
              (okWorkers (filter (fn [(o String)] -> Bool (stringContains? o ":ok true")) workers))
              (scan (optionOr (listHead (filter (fn [(o String)] -> Bool (stringContains? o "(:scan ")) outs)) ""))
              (all (stringJoin outs "\n"))
              (leftovers (filter (fn [(p String)] -> Bool (or (stringContains? p ".boot.") (stringContains? p ".part")))
                                 (listAppend (resultOr (dirList (str f)) (list)) (listAppend (resultOr (dirList store) (list)) (resultOr (dirList (str store "/seed")) (list))))))
              (_ (assert (= (listLength done) 5) "all five children ran and were judged"))
              (_ (assert (listAll? (fn [(d run/Done)] -> Bool (= d.verdict "exit")) done) (str "no child timed out or was killed: " (stringJoin (map (fn [(d run/Done)] -> String d.verdict) done) ","))))
              (_ (assert (= (listLength workers) 4) (str "every builder reported: " all)))
              (_ (assert (= (listLength okWorkers) 4) (str "every concurrent builder installed a compiler: " all)))
              (_ (assert (not (stringContains? all "no input files")) "no builder lost an IR input to another builder"))
              (_ (assert (not (stringContains? all "stage failed")) "no builder's stage was broken by another builder"))
              (_ (assert (stringContains? scan ":partial 0") (str "the scanner never saw a marked entry without its binary, key or deps: " scan)))
              (_ (assert (listEmpty? leftovers) (str "no unpublished stage temp is left in the store or seed dir: " (stringJoin leftovers ","))))]
          (do (pathRemove root) true)))))

fn ! runTests -> Bool
  (testRace)
