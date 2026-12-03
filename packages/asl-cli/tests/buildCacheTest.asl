(module asl-cli/tests/buildCacheTest
  :x [runTests]
  :i [(asl/packages/asl-cli/src/system :a sys)
      (asl/packages/asl-cli/src/nativeBuild :a nb)
      (asl/packages/asl-cli/src/irSplit :a ir)
      (asl/packages/asl-cli/src/objStore :a os)
      (asl/packages/asl-cli/src/asl1Cache :a cache)
      (asl/packages/asl-cli/src/nativeCli :a nc)
      (asl-tools/fleet/run :a run)])

; (:m :ref BUILD-CACHE :do "the module object cache, end to end on a three-module program built into a temp store: a cold build compiles every part, a rebuild of the same IR compiles none, a body edit in the entry module compiles exactly its part, switching back compiles none, a body edit in an imported module whose body the importer inlines recompiles the importer too and the output follows the edit, a corrupted object is found, compiled again and not linked, objects are compiled under a tmp name and renamed into place, and the sweep removes nothing while another build holds a lease")
fn configText -> String
  "(:aslConfig :workspace \"bcfx\" :root true)\n"

fn libText factor: String -> String
  (stringJoin (list "(module bcfx/lib :x [greet twice] :i [])" ""
                    "fn greet name: String -> String" "  (str \"hello \" name)" ""
                    "fn twice n: Int64 -> Int64" (str "  (* n " factor ")") "") "\n")

fn midText -> String
  (stringJoin (list "(module bcfx/mid :x [shout] :i [(bcfx/lib :a l)])" ""
                    "fn shout name: String -> String" "  (str (l/greet name) \"! \" (stringFromInt64 (l/twice 21)))" "") "\n")

fn mainText who: String -> String
  (stringJoin (list "(module bcfx/main :x [main] :i [(bcfx/mid :a m) (bcfx/lib :a l)])" ""
                    "fn ! main args: (List String) -> (Result Int64 String)"
                    (str "  (do (println (m/shout \"world\")) (println (l/greet \"" who "\")) (ok 0))") "") "\n")

(schema Env
  (:f root String)
  (:f dir String)
  (:f store String)
  (:f asl1 String)
  (:f clang String)
  (:f lib String)
  (:f upstream String))

(schema Step
  (:f receipt (Option nb/ObjLink))
  (:f err String)
  (:f out String))

fn ! write! env: Env factor: String who: String -> Bool
  (and (ok? (fileWrite (str env.dir "/lib.asl") (libText factor)))
       (and (ok? (fileWrite (str env.dir "/mid.asl") (midText)))
            (ok? (fileWrite (str env.dir "/main.asl") (mainText who)))))

fn ! runIn argv: (List String) cwd: String -> run/Done
  (run/runOneLimited (run/job argv cwd (run/childEnv (list))) (run/limits 300 16))

fn ! buildWith! env: Env n: Int64 -> Step
  (buildIn! env n 0)

fn ! buildIn! env: Env n: Int64 buckets: Int64 -> Step
  (let [(tmp (str env.store "/tmp." (stringFromInt64 (procSelf))))
        (_ (dirCreate tmp))
        (ll (str tmp "/main.ll"))
        (exe (str env.dir "/main." (stringFromInt64 n)))
        (emitted (runIn (list env.asl1 "build" "main.asl" "-o" ll) env.dir))]
    (if (!= emitted.exit 0)
      (Step :receipt (none) :err (str "asl1 build exited " emitted.exit ": " emitted.out) :out "")
      (let [(b (nb/Build :root env.dir :cache env.store :tmp tmp :lib env.lib :base "" :clangVersion "" :owner ""
                         :deadlineNs (+ (monotonicNs) 600000000000) :maxDesc 24 :objs (nb/objDirOf env.store) :buckets buckets :upstream env.upstream :take (if (stringEmpty? env.upstream) (list) (list "obj"))))
            (linked (nb/linkCached! b env.clang (list "-O2") ll exe 4))
            (_ (pathRemove tmp))]
        (match linked
          ((err e) (Step :receipt (none) :err e :out ""))
          ((ok r) (let [(ran (runIn (list exe) env.dir))]
                    (Step :receipt (some r) :err (if (= ran.exit 0) "" (str "the binary exited " ran.exit)) :out ran.out)))))))

fn compiledOf s: Step -> (List String)
  (match s.receipt ((some r) r.compiled) ((none) (list "<no receipt>")))

fn corruptOf s: Step -> (List String)
  (match s.receipt ((some r) r.corrupt) ((none) (list "<no receipt>")))

fn objectsOf s: Step -> (List String)
  (match s.receipt ((some r) r.objects) ((none) (list)))

fn partsOf s: Step -> Int64
  (listLength (objectsOf s))

fn want factor: String who: String -> String
  (str "hello world! " (if (= factor "2") "42" "63") "\nhello " who "\n")

fn ! testCycle env: Env -> Bool
  (let [(_ (write! env "2" "x"))
        (cold (buildWith! env 1))
        (again (buildWith! env 2))
        (_ (write! env "2" "y"))
        (edited (buildWith! env 3))
        (_ (write! env "2" "x"))
        (back (buildWith! env 4))
        (_ (write! env "3" "x"))
        (inlined (buildWith! env 5))
        (_ (write! env "2" "x"))
        (restored (buildWith! env 6))
        (victim (optionOr (listGet (objectsOf restored) 3) ""))
        (size (match (fileStat victim) ((ok st) st.size) ((err _) 0)))
        (_ (fileWrite victim (stringRepeat "x" size)))
        (healed (buildWith! env 7))]
    (do (assert (= cold.err "") (str "the cold build links and runs: " cold.err))
        (assert (= cold.out (want "2" "x")) (str "the cold binary prints the program output: " cold.out))
        (assert (= (partsOf cold) 6) (str "the program splits into @globals, lib, mid, main, @entry and rt: " (stringFromInt64 (partsOf cold))))
        (assert (= (listLength (compiledOf cold)) 6) (str "a cold store compiles every part: " (stringJoin (compiledOf cold) " ")))
        (assert (listEmpty? (compiledOf again)) (str "the same IR again compiles no part: " (stringJoin (compiledOf again) " ")))
        (assert (= again.out cold.out) "the warm binary prints the same output")
        (assert (= (compiledOf edited) (list "bcfx$2Fmain")) (str "a body edit in the entry module compiles exactly its part: " (stringJoin (compiledOf edited) " ")))
        (assert (= edited.out (want "2" "y")) (str "the edited binary prints the edit: " edited.out))
        (assert (listEmpty? (compiledOf back)) (str "switching back to the first version compiles no part: " (stringJoin (compiledOf back) " ")))
        (assert (= back.out (want "2" "x")) (str "the switched-back binary prints the first output: " back.out))
        (assert (listContains? (compiledOf inlined) "bcfx$2Flib") (str "an edit of lib compiles lib: " (stringJoin (compiledOf inlined) " ")))
        (assert (listContains? (compiledOf inlined) "bcfx$2Fmid") (str "mid inlines lib's twice, so its part is compiled again: " (stringJoin (compiledOf inlined) " ")))
        (assert (not (listContains? (compiledOf inlined) "@globals")) (str "the globals part does not change with a body edit: " (stringJoin (compiledOf inlined) " ")))
        (assert (= inlined.out (want "3" "x")) (str "the importer follows the edited body it inlines: " inlined.out))
        (assert (listEmpty? (compiledOf restored)) (str "the first version is still warm: " (stringJoin (compiledOf restored) " ")))
        (assert (> size 0) (str "the main object exists to corrupt: " victim))
        (assert (= (corruptOf healed) (list "bcfx$2Fmain")) (str "the corrupted object is detected: " (stringJoin (corruptOf healed) " ")))
        (assert (= (compiledOf healed) (list "bcfx$2Fmain")) (str "the corrupted object is compiled again: " (stringJoin (compiledOf healed) " ")))
        (assert (= healed.out (want "2" "x")) (str "the binary over the rebuilt object runs correctly: " healed.out healed.err))
        true))

; (:m :ref CLI-PARTS-STABLE :do "in a store of its own, a cold link at 16 buckets (the CLI default is 128, nb/defaultBuckets) compiles one object per module part in fewer clang runs than parts; a body edit in main compiles main's part alone in one run; the same IR linked at 4 and at 0 buckets compiles nothing, since the bucket count only batches misses, and every binary follows its source")
fn runsOf s: Step -> Int64
  (match s.receipt ((some r) r.runs) ((none) -1))

fn ! testBuckets env: Env -> Bool
  (let [(own (with env :store (str env.store "/buckets")))
        (_ (dirCreate own.store))
        (_ (write! own "2" "x"))
        (cold (buildIn! own 11 16))
        (_ (write! own "2" "z"))
        (edited (buildIn! own 12 16))
        (_ (write! own "2" "x"))
        (back (buildIn! own 13 16))
        (fewer (buildIn! own 14 4))
        (_ (write! own "2" "z"))
        (none0 (buildIn! own 15 0))]
    (do (println (str "(:bucketsCycle :coldCompiled " (stringFromInt64 (listLength (compiledOf cold))) " :coldRuns " (stringFromInt64 (runsOf cold)) " :editCompiled " (stringFromInt64 (listLength (compiledOf edited)))
                      " :at4Compiled " (stringFromInt64 (listLength (compiledOf fewer))) " :at0Compiled " (stringFromInt64 (listLength (compiledOf none0))) ")"))
        (assert (= cold.out (want "2" "x")) (str "the bucketed cold binary prints the program output: " cold.out cold.err))
        (assert (= (listSort (compiledOf cold)) (listSort (list "@entry" "@globals" "bcfx$2Flib" "bcfx$2Fmain" "bcfx$2Fmid" "rt"))) (str "a cold link compiles one object per module part, not per bucket: " (stringJoin (compiledOf cold) " ")))
        (assert (= (runsOf cold) (listLength (nb/batchNames (compiledOf cold) 16))) (str "the cold misses run in their bucket batches: " (stringFromInt64 (runsOf cold))))
        (assert (= (compiledOf edited) (list "bcfx$2Fmain")) (str "a body edit in main compiles main's part alone: " (stringJoin (compiledOf edited) " ")))
        (assert (= (runsOf edited) 1) (str "in one clang run: " (stringFromInt64 (runsOf edited))))
        (assert (= edited.out (want "2" "z")) (str "the bucketed binary follows the edit: " edited.out))
        (assert (listEmpty? (compiledOf back)) (str "switching back compiles no part: " (stringJoin (compiledOf back) " ")))
        (assert (listEmpty? (compiledOf fewer)) (str "the same IR at 4 buckets reuses every object: " (stringJoin (compiledOf fewer) " ")))
        (assert (= (runsOf fewer) 0) (str "and runs no clang -c: " (stringFromInt64 (runsOf fewer))))
        (assert (= fewer.out (want "2" "x")) (str "the binary linked at 4 buckets prints the program output: " fewer.out fewer.err))
        (assert (listEmpty? (compiledOf none0)) (str "the edited IR at 0 buckets reuses the edit's objects: " (stringJoin (compiledOf none0) " ")))
        (assert (= none0.out (want "2" "z")) (str "the binary linked at 0 buckets follows the edit: " none0.out none0.err))
        (assert (listEmpty? (filter (fn [(n String)] -> Bool (stringStartsWith? n "batch")) (resultOr (dirList (nb/objDirOf own.store)) (list "batch?")))) "no batch directory is left in the store")
        true))

fn ! fieldOf out: String key: String -> Int64
  (optionOr (stringToInt64 (optionOr (listHead (stringSplit (optionOr (listGet (stringSplit (stringReplace out ")" " ") (str ":" key " ")) 1) "") " ")) "")) -1)

fn ! raceExe! env: Env -> (Result String String)
  (let [(tmp (str env.store "/race.tmp." (stringFromInt64 (procSelf))))
        (_ (dirCreate tmp))
        (ll (str tmp "/race.ll"))
        (exe (str env.store "/objStoreRace"))
        (emitted (runIn (list env.asl1 "build" "asl/packages/asl-cli/tests/fixtures/objStoreRace.asl" "-o" ll) env.root))]
    (if (!= emitted.exit 0)
      (err (str "asl1 build of the race fixture exited " emitted.exit ": " emitted.out))
      (let [(b (nb/Build :root env.root :cache env.store :tmp tmp :lib env.lib :base "" :clangVersion "" :owner ""
                         :deadlineNs (+ (monotonicNs) 600000000000) :maxDesc 24 :objs (str env.store "/raceObjs") :buckets 0))
            (linked (nb/linkCached! b env.clang (list "-O2") ll exe 4))
            (_ (pathRemove tmp))]
        (match linked ((err e) (err e)) ((ok _) (ok exe))))))

; (:m :ref BUILD-CACHE :do "two writer processes and one observer on one temp store, started through fleet/run with a 180 s bound: the writers run the part protocol of linkCached! over 600 shared keys in opposite orders, the observer polls every key; no object is ever seen without its meta row, no writer finds an entry corrupt or loses a hit, and every key ends verified")
fn ! testRace env: Env -> Bool
  (let [(race (str env.store "/race"))
        (objs (str race "/obj"))
        (made (and (ok? (dirCreate objs)) true))
        (exe (raceExe! env))
        (rounds 4)
        (n 150)
        (argsOf (fn [(mode String) (last String)] -> (List String) (list (resultOr exe "") mode race (stringFromInt64 rounds) (stringFromInt64 n) last)))
        (jobs (map (fn [(a (List String))] -> run/Job (run/job a race (run/childEnv (list)))) (list (argsOf "observer" "2") (argsOf "writer" "0") (argsOf "writer" "1"))))
        (done (if (and made (ok? exe)) (run/runPoolLimited jobs 3 (run/limits 180 8)) (list)))
        (outs (map (fn [(d run/Done)] -> String d.out) (listSortBy (fn [(d run/Done)] -> Int64 d.idx) done)))
        (obs (optionOr (listGet outs 0) ""))
        (w0 (optionOr (listGet outs 1) ""))
        (w1 (optionOr (listGet outs 2) ""))
        (keys (listFlatMap (fn [(r Int64)] -> (List String) (map (fn [(i Int64)] -> String (str "k" (stringFromInt64 r) "x" (stringFromInt64 i))) (range 0 n))) (range 0 rounds)))
        (unverified (filter (fn [(k String)] -> Bool (not (os/objVerified! objs k))) keys))
        (left (filter (fn [(f String)] -> Bool (stringContains? f ".tmp.")) (resultOr (dirList objs) (list))))]
    (do (assert (ok? exe) (str "the race fixture builds: " (match exe ((err e) e) ((ok p) p))))
        (assert (= (listLength done) 3) (str "all three processes ran: " (stringFromInt64 (listLength done))))
        (assert (listAll? (fn [(d run/Done)] -> Bool (= d.exit 0)) done) (str "every process exits 0: " (stringJoin outs " | ")))
        (assert (> (fieldOf obs "checks") 0) (str "the observer checked keys while the writers ran: " obs))
        (assert (= (fieldOf obs "violations") 0) (str "no object is ever visible without its meta row: " obs))
        (assert (> (+ (fieldOf w0 "installed") (fieldOf w1 "installed")) 0) (str "the writers installed objects: " w0 " " w1))
        (assert (and (= (fieldOf w0 "corrupt") 0) (= (fieldOf w1 "corrupt") 0)) (str "no writer finds another's entry corrupt: " w0 " " w1))
        (assert (and (= (fieldOf w0 "lost") 0) (= (fieldOf w1 "lost") 0)) (str "no hit disappears before it is linked: " w0 " " w1))
        (assert (and (= (fieldOf w0 "failed") 0) (= (fieldOf w1 "failed") 0)) (str "every install succeeds: " w0 " " w1))
        (assert (listEmpty? unverified) (str "every key ends verified: " (stringFromInt64 (listLength unverified)) " not"))
        (assert (listEmpty? left) (str "no tmp file is left in the race store: " (stringJoin left " ")))
        true))

; (:m :ref BUILD-CACHE :do "a relative :native :objStore row is taken against the directory of the config that holds it, from any directory below it; an absolute row stays as written")
fn ! testStoreFor env: Env -> Bool
  (let [(top (str env.store "/cfg"))
        (deep (str top "/a/b"))
        (_ (dirCreate deep))
        (_ (fileWrite (str top "/.asl.config.asn") "(:aslConfig :workspace \"cfg\" :root true :native (:objStore \"objs\"))\n"))
        (rel (nb/objStoreFor! deep))
        (_ (fileWrite (str top "/.asl.config.asn") "(:aslConfig :workspace \"cfg\" :root true :native (:objStore \"/var/tmp/objs\"))\n"))
        (abs (nb/objStoreFor! deep))]
    (do (assert (= rel (str top "/objs")) (str "a relative store resolves against its config's directory: " rel))
        (assert (= abs "/var/tmp/objs") (str "an absolute store stays as written: " abs))
        true))

fn ! testAtomic env: Env -> Bool
  (let [(objs (nb/objDirOf env.store))
        (argv (nb/objCompileArgv "clang" (list "-O2") "p.ll" (os/objTmpPath objs "k" 42)))
        (left (filter (fn [(n String)] -> Bool (stringContains? n ".tmp.")) (resultOr (dirList objs) (list))))]
    (do (assert (= (listLast argv) (some (os/objTmpPath objs "k" 42))) "clang writes the object to its tmp name")
        (assert (!= (os/objTmpPath objs "k" 42) (os/objPath objs "k")) "the tmp name is not the final name")
        (assert (stringContains? (os/objTmpPath objs "k" 42) ".tmp.42") "the tmp name carries the writer pid")
        (assert (listEmpty? left) (str "no tmp object is left in the store after the builds: " (stringJoin left " ")))
        true))

fn ! metaCount objs: String -> Int64
  (listLength (filter (fn [(n String)] -> Bool (stringEndsWith? n ".meta")) (resultOr (dirList objs) (list))))

fn ! testSweep env: Env -> Bool
  (let [(objs (nb/objDirOf env.store))
        (before (metaCount objs))
        (_ (nc/leaseEntry! env.store "cli-test" (monotonicNs)))
        (held (nb/sweepObjectsAs! env.store objs 0 0 0))
        (afterHeld (metaCount objs))
        (_ (nc/dropLeases! env.store))
        (swept (nb/sweepObjectsAs! env.store objs 0 0 0))
        (afterSwept (metaCount objs))]
    (do (assert (> before 0) (str "the store holds objects to sweep: " (stringFromInt64 before)))
        (assert (= held 0) (str "with another build's lease live the sweep removes nothing: " (stringFromInt64 held)))
        (assert (= afterHeld before) "every object survives while a lease is held")
        (assert (= swept before) (str "with no build in flight a zero cap sweeps every entry: " (stringFromInt64 swept)))
        (assert (= afterSwept 0) "the store is empty after the sweep")
        true))

; (:m :ref CLI-PARTS-STABLE :do "a program of 40 modules, one body each, and main calling them all; the edit changes the body of one module")
fn modName i: Int64 -> String
  (str "app$2Fm" (stringFromInt64 i))

fn modBody i: Int64 add: Int64 -> String
  (stringJoin (list (str "define i64 @" (modName i) "$2Ef(i64 %x) {") "bb.entry:" (str "  %r = add i64 %x, " (stringFromInt64 add)) "  ret i64 %r" "}" "") "\n")

fn manyModules edited: Int64 -> String
  (str "source_filename = \"cps\"\n\n"
       (stringJoin (map (fn [(i Int64)] -> String (modBody i (if (= i edited) 1000 i))) (range 0 40)) "\n")
       "\ndefine i32 @main(i32 %argc, ptr %argv) {\nbb.entry:\n"
       (stringJoin (map (fn [(i Int64)] -> String (str "  %c" (stringFromInt64 i) " = call i64 @" (modName i) "$2Ef(i64 1)")) (range 0 40)) "\n")
       "\n  ret i32 0\n}\n")

fn keysOf r: (Result (List nb/Keyed) String) -> (List String)
  (match r ((ok ks) (map (fn [(k nb/Keyed)] -> String k.key) ks)) ((err e) (list (str "<" e ">"))))

fn shared xs: (List String) ys: (List String) -> Int64
  (listLength (filter (fn [(x String)] -> Bool (listContains? ys x)) xs))

; (:m :ref CLI-PARTS-STABLE :do "the keys the link took before, one object per bucket of n, printed beside the per-part keys for comparison")
fn bucketKeys text: String n: Int64 -> (List String)
  (match (ir/splitBuckets text (ir/inlineLimit) n) ((ok ps) (map (fn [(p ir/Named)] -> String (nb/objKey "ident" (list "-O2") p.text)) ps)) ((err e) (list)))

fn mates batches: (List (List String)) name: String -> (List String)
  (optionOr (listHead (filter (fn [(b (List String))] -> Bool (listContains? b name)) batches)) (list))

; (:m :ref CLI-PARTS-STABLE :do "the parts linkCached! keys: one per module, so two IR texts that differ in one body share every key but that module's, and the bucket count, which only batches misses into clang processes, enters no key; a module's batch mates do not depend on which other modules come before it")
fn ! testStableParts -> Bool
  (let [(base (nb/cacheParts "ident" (list "-O2") (manyModules -1) (ir/inlineLimit)))
        (edit (nb/cacheParts "ident" (list "-O2") (manyModules 7) (ir/inlineLimit)))
        (names (match base ((ok ks) (map (fn [(k nb/Keyed)] -> String k.name) ks)) ((err _) (list))))
        (changed (match edit ((ok ks) (map (fn [(k nb/Keyed)] -> String k.name) (filter (fn [(k nb/Keyed)] -> Bool (not (listContains? (keysOf base) k.key))) ks))) ((err _) (list))))
        (at16 (nb/batchNames names 16))
        (at128 (nb/batchNames names 128))
        (later (nb/batchNames (cons "app$2Fzz" names) 16))
        (moved (filter (fn [(n String)] -> Bool (!= (mates at16 n) (filter (fn [(m String)] -> Bool (!= m "app$2Fzz")) (mates later n)))) names))]
    (do (println (str "(:bucketKeys :at16 " (stringFromInt64 (listLength (bucketKeys (manyModules -1) 16))) " :sharedAt128 " (stringFromInt64 (shared (bucketKeys (manyModules -1) 128) (bucketKeys (manyModules -1) 16))) " :sharedAfterEditAt16 " (stringFromInt64 (shared (bucketKeys (manyModules 7) 16) (bucketKeys (manyModules -1) 16))) ")"))
        (println (str "(:stableParts :parts " (stringFromInt64 (listLength names)) " :sharedAfterEdit " (stringFromInt64 (shared (keysOf edit) (keysOf base))) " :changed (" (stringJoin changed " ") ") :runsAt16 " (stringFromInt64 (listLength at16)) " :runsAt128 " (stringFromInt64 (listLength at128)) ")"))
        (assert (ok? base) (str "the fixture splits: " (stringJoin (keysOf base) " ")))
        (assert (= (listLength names) 42) (str "40 modules, @globals and @entry are 42 parts: " (stringFromInt64 (listLength names))))
        (assert (= (shared (keysOf edit) (keysOf base)) 41) (str "a one-body edit shares all but one part key: " (stringFromInt64 (shared (keysOf edit) (keysOf base)))))
        (assert (= changed (list (modName 7))) (str "the one changed key is the edited module's part: " (stringJoin changed " ")))
        (assert (= (listSort (listFlatMap (fn [(b (List String))] -> (List String) b) at16)) (listSort names)) "the batches at 16 compile every part once")
        (assert (= (listSort (listFlatMap (fn [(b (List String))] -> (List String) b) at128)) (listSort names)) "the batches at 128 compile every part once")
        (assert (and (<= (listLength at16) 18) (> (listLength at128) (listLength at16))) (str "the bucket count sets the clang runs of a cold link: " (stringFromInt64 (listLength at16)) " at 16, " (stringFromInt64 (listLength at128)) " at 128"))
        (assert (= (listLength (nb/batchNames names 0)) 42) "zero buckets runs one clang per part")
        (assert (listEmpty? moved) (str "a module added in front moves no other module to another batch: " (stringJoin moved " ")))
        true))

fn ! testSplitNames -> Bool
  (do (assert (= (ir/groupOf "bcfx$2Flib$2Egreet") "bcfx$2Flib") "a body's group is its module")
      (assert (= (ir/groupOf "prelude$2Efold$24cs0$24asl$2Dchecker$2Fresolve$2EcollectSummary") "asl$2Dchecker$2Fresolve") "a prelude clone goes with its caller's module")
      (assert (= (ir/groupOf "valrt.hash") "rt") "a body with no module path is in rt")
      (assert (= (ir/groupOf "main") "@entry") "the C entry is a part of its own")
      (assert (= (ir/groupOf "asl.main") "@entry") "the entry wrapper goes with the C entry")
      (assert (= (ir/bucketOf "asl$2Dintel$2Fsearch" 24) (ir/bucketOf "asl$2Dintel$2Fsearch" 24)) "a module's bucket is a function of its name")
      (assert (= (ir/bucketOf "@globals" 24) "@globals") "@globals is never bucketed")
      (assert (= (ir/bucketOf "bcfx$2Fmain" 0) "bcfx$2Fmain") "zero buckets keeps one part per module")
      (assert (= (ir/renameLocal "@str.7 = private c\"@str.9\"\n  call @f(ptr @strVal.4, ptr @str.7)\n") "@str.0 = private c\"@str.9\"\n  call @f(ptr @strVal.0, ptr @str.0)\n") "string constants and cells are renumbered by first use, quoted text untouched")
      true)

; (:m :ref LINK-TIME :do "captureless closures are hoisted into program-wide singletons; a closure added in one module must not rename the singletons other modules use, or their parts miss the store. lib and mid each return one, main calls both; one edit adds a second to lib, the next one to mid")
fn hookText name: String n: String extra: Bool -> String
  (stringJoin (list (str "(module bcfx/" name " :x [hooks one" (if extra " two" "") "] :i [])") ""
                    "fn one -> (fn [Int64] -> Int64)" (str "  (fn [(x Int64)] -> Int64 (+ x " n "))") ""
                    (if extra (str "fn two -> (fn [Int64] -> Int64)\n  (fn [(x Int64)] -> Int64 (+ x " n "0))\n") "")
                    "fn hooks -> Int64"
                    (if extra "  (let [(f (one)) (g (two))] (f (g 0)))" "  (let [(f (one))] (f 0))") "") "\n")

fn ! writeHooks! dir: String libExtra: Bool midExtra: Bool -> Bool
  (and (ok? (fileWrite (str dir "/lib.asl") (hookText "lib" "1" libExtra)))
       (and (ok? (fileWrite (str dir "/mid.asl") (hookText "mid" "2" midExtra)))
            (ok? (fileWrite (str dir "/main.asl") (stringJoin (list "(module bcfx/main :x [main] :i [(bcfx/mid :a m) (bcfx/lib :a l)])" ""
                                                                     "fn ! main args: (List String) -> (Result Int64 String)"
                                                                     "  (do (println (stringFromInt64 (+ (* 10 (l/hooks)) (m/hooks)))) (ok 0))" "") "\n")))))

fn ! testSingletons env: Env -> Bool
  (let [(own (with env :dir (str env.dir "/hooks") :store (str env.store "/hooks")))
        (_ (dirCreate own.dir))
        (_ (dirCreate own.store))
        (_ (fileWrite (str own.dir "/.asl.config.asn") (configText)))
        (_ (writeHooks! own.dir false false))
        (cold (buildIn! own 21 16))
        (_ (writeHooks! own.dir true false))
        (libEdit (buildIn! own 22 16))
        (_ (writeHooks! own.dir true true))
        (midEdit (buildIn! own 23 16))]
    (do (println (str "(:singletons :lib (" (stringJoin (compiledOf libEdit) " ") ") :mid (" (stringJoin (compiledOf midEdit) " ") "))"))
        (assert (= cold.out "12\n") (str "the hooks binary calls one closure per module: " cold.out cold.err))
        (assert (= libEdit.out "112\n") (str "the binary follows the closure added to lib: " libEdit.out libEdit.err))
        (assert (= midEdit.out "132\n") (str "the binary follows the closure added to mid: " midEdit.out midEdit.err))
        (assert (listContains? (compiledOf libEdit) "bcfx$2Flib") (str "the lib edit compiles lib: " (stringJoin (compiledOf libEdit) " ")))
        (assert (not (listContains? (compiledOf libEdit) "bcfx$2Fmid")) (str "a closure added to lib leaves mid's part as it was: " (stringJoin (compiledOf libEdit) " ")))
        (assert (listContains? (compiledOf cold) "@singletons") (str "the singleton inits and getters are a part of their own, not the entry module's: " (stringJoin (compiledOf cold) " ")))
        (assert (listContains? (compiledOf libEdit) "@singletons") (str "a closure added to lib compiles the singletons part: " (stringJoin (compiledOf libEdit) " ")))
        (assert (listContains? (compiledOf midEdit) "bcfx$2Fmid") (str "the mid edit compiles mid: " (stringJoin (compiledOf midEdit) " ")))
        (assert (not (listContains? (compiledOf midEdit) "bcfx$2Flib")) (str "a closure added to mid leaves lib's part as it was: " (stringJoin (compiledOf midEdit) " ")))
        (assert (<= (listLength (compiledOf libEdit)) 5) (str "a closure added to lib compiles at most lib, main (which inlines lib), @singletons, @globals and main's init: " (stringJoin (compiledOf libEdit) " ")))
        true))

; (:m :ref JAIL-SHARES-BUILD-STORE :do "the shim wraps the real clang and appends a line to COUNT for every object compile (-c), so the number of clang spawns is measured, not inferred from a receipt")
fn ! shimFor! work: String clang: String -> String
  (let [(path (str work "/clangShim"))
        (_ (fileWrite path (str "#!/bin/sh\ncase \" $* \" in *\" -c \"*) echo x >> " work "/count;; esac\nexec " clang " \"$@\"\n")))
        (_ (runIn (list "chmod" "+x" path) work))]
    path)

fn ! countOf! work: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines (resultOr (fileReadString (str work "/count")) ""))))

fn ! resetCount! work: String -> Bool
  (ok? (fileWrite (str work "/count") ""))

fn ! firstObject! store: String -> String
  (optionOr (listHead (listSort (filter (fn [(n String)] -> Bool (stringEndsWith? n ".o")) (resultOr (dirList (nb/objDirOf store)) (list))))) "")

; (:m :ref JAIL-SHARES-BUILD-STORE :do "a populated upstream obj store and an empty private store: the build adopts every part and spawns no object compile (shim count 0, receipt compiled empty) and the binary runs; the same build with no upstream compiles every part (the control); with one upstream object damaged, only that part is compiled")
fn ! testUpstream env: Env -> Bool
  (let [(work (str env.store "/up"))
        (_ (dirCreate work))
        (_ (write! env "2" "x"))
        (shim (shimFor! work env.clang))
        (a (with (with env :store (str work "/a")) :clang shim))
        (b (with (with (with env :store (str work "/b")) :clang shim) :upstream (str work "/a")))
        (c (with (with env :store (str work "/c")) :clang shim))
        (d (with (with (with env :store (str work "/d")) :clang shim) :upstream (str work "/a")))
        (_ (dirCreate a.store))
        (_ (dirCreate b.store))
        (_ (dirCreate c.store))
        (_ (dirCreate d.store))
        (_ (resetCount! work))
        (cold (buildIn! a 31 16))
        (nCold (countOf! work))
        (_ (resetCount! work))
        (adopted (buildIn! b 32 16))
        (nAdopt (countOf! work))
        (_ (resetCount! work))
        (control (buildIn! c 33 16))
        (nControl (countOf! work))
        (victim (firstObject! a.store))
        (_ (fileAppend (str (nb/objDirOf a.store) "/" victim) "x"))
        (_ (resetCount! work))
        (damaged (buildIn! d 34 16))
        (nDamaged (countOf! work))]
    (do (println (str "(:upstreamObjs :cold " (stringFromInt64 nCold) " :adopted " (stringFromInt64 nAdopt) " :control " (stringFromInt64 nControl) " :damaged " (stringFromInt64 nDamaged) ")"))
        (assert (and (= cold.err "") (> nCold 0)) (str "the first build compiles its parts through the shim: " (stringFromInt64 nCold) " " cold.err))
        (assert (= adopted.err "") (str "the adopting build succeeds: " adopted.err))
        (assert (= nAdopt 0) (str "a populated upstream and an empty private store spawn no object compile: " (stringFromInt64 nAdopt)))
        (assert (listEmpty? (compiledOf adopted)) (str "the receipt compiles nothing: " (stringJoin (compiledOf adopted) " ")))
        (assert (= adopted.out (want "2" "x")) (str "the adopted binary runs: " adopted.out))
        (assert (> nControl 0) (str "without an upstream the same build compiles: " (stringFromInt64 nControl)))
        (assert (= nDamaged 1) (str "one damaged upstream object is compiled and the rest adopted: " (stringFromInt64 nDamaged)))
        (assert (= damaged.out (want "2" "x")) (str "the build with a damaged upstream object still runs: " damaged.out damaged.err))
        true))

fn ! runTests -> Bool
  (let [(root (resultOr (realPath ".") "."))
        (work (str root "/.asl/cache/buildCacheTest." (stringFromInt64 (procSelf))))
        (dir (str work "/fx"))
        (store (str work "/store"))
        (lib (str root "/asl/host/out/libaslrt.a"))
        (clang (resultOr (nc/clangFor! root) "clang"))
        (made (and (ok? (dirCreate dir)) (and (ok? (dirCreate store)) (ok? (fileWrite (str dir "/.asl.config.asn") (configText))))))
        (asl1 (cache/nativeAsl1! (sys/Context :root root :scriptDir "" :argv0 "" :hostBin "") lib clang))
        (env (Env :root root :dir dir :store store :asl1 (resultOr asl1 "") :clang clang :lib lib :upstream ""))
        (names (testSplitNames))
        (stable (testStableParts))
        (cycle (if (and made (ok? asl1)) (testCycle env) false))
        (buckets (if (and made (ok? asl1)) (testBuckets env) false))
        (race (if (and made (ok? asl1)) (testRace env) false))
        (singletons (if (and made (ok? asl1)) (testSingletons env) false))
        (storeFor (testStoreFor env))
        (atomic (testAtomic env))
        (sweep (testSweep env))
        (upstream (if (and made (ok? asl1)) (testUpstream env) false))
        (cleaned (pathRemove work))]
    (do (assert made (str "the work directory " work " was created"))
        (assert (ok? asl1) (str "a native asl1 is available: " (match asl1 ((err e) e) ((ok p) p))))
        (assert names "module groups and local names")
        (assert stable "part keys are per module and independent of the bucket count")
        (assert cycle "the cached build cycle")
        (assert buckets "the bucketed build cycle")
        (assert race "the multi-process store race")
        (assert singletons "a closure added in one module recompiles no other module's part")
        (assert storeFor "the configured object store path")
        (assert atomic "objects land by rename")
        (assert sweep "the sweep respects leases")
        (assert upstream "an upstream object store is adopted, read-only and verified")
        (assert (ok? cleaned) "the work directory was removed")
        true))
