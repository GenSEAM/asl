(module asl/host/tests/runtimeSeedTest :x [runTests] :i [(asl-tools/fleet/run :a run)])

fn members -> (List String)
  (list "gcAsl.o" "rtAbi.o" "rtFloor.o")

; (:m :ref GCR-SEED-NT :do "a mode-0 program that churns about 140 MB: on the traced libaslrt.a it collects (4 collections on the mac, 2026-11-27), on an untraced archive it reports :collections 0 and keeps every byte, the silent state a mode-0 suite must never link")
fn churnSource -> String
  "(module churn :x [main] :i [])\n\nfn ! spin n: Int64 acc: Int64 -> Int64\n  (if (= n 0) acc (spin (- n 1) (+ acc (stringLength (str \"churn-\" n \"-\" acc)))))\n\nfn ! main -> (Result Int64 String)\n  (do (println (str \"churn \" (spin 3000000 0))) (ok 0))\n"

fn churnScript -> String
  (str "a=$(ls \"$1\"/hosts/seed/*/asl1 | head -n 1) && test -x \"$a\" && cd \"$1/root\" && "
       "ASL_PRELUDE=\"$1/root/asl/prelude/prelude.asl\" \"$a\" build \"$1/churn.asl\" -o \"$1/churn.ll\" && "
       "clang -O1 -Wno-override-module -x ir \"$1/churn.ll\" -x none asl/host/out/libaslrt.a -lm -o \"$1/churn\" && ASL_GC_STATS=1 \"$1/churn\"")

fn freshClone -> String
  (str "export SERVED_STOP_PID=$$; "
       "sh asl/host/build.sh || exit 3; "
       "printf '#!/bin/sh\\necho host-invoked >> \\\"$ASL_HOST_WITNESS\\\"\\nexit 97\\n' > asl/host/out/asl-host; "
       "chmod +x asl/host/out/asl-host; "
       "ASL_NATIVE_CLI_WAIT=1 bin/asl test asl/packages/asl-cli/tests/fixtures/servedBy/failingProbe.asl; code=$?; test $code -eq 1")

fn ! sh! root: String argv: (List String) -> run/Done
  (run/runOneLimited (run/job argv root (run/childEnv (list))) (run/limits 120 8))

fn ! sameMember? a: String b: String name: String -> Bool
  (match (fileReadBytes (str a "/" name))
    ((err _) false)
    ((ok x) (match (fileReadBytes (str b "/" name)) ((err _) false) ((ok y) (= (bytesSha256 x) (bytesSha256 y))))))

fn inherited? row: String -> Bool
  (or (stringStartsWith? row "ASL_HOST_")
      (or (stringStartsWith? row "ASL_NATIVE_")
          (or (stringStartsWith? row "ASL_ROOT=")
              (or (stringStartsWith? row "ASL_PRELUDE=") (or (stringStartsWith? row "SNAP=") (stringStartsWith? row "SERVED_STOP_PID="))))))

; (:m :ref NATIVE-ROOT-ANCHOR-20261019 :do "work used to sit under root + /.asl/cache/runtimeSeed, nesting the fresh clone inside this very checkout; that checkout's own .asl.config.asn copies verbatim into the clone, so any still-frozen bootstrap stage (the pinned seed asl1, not rebuildable except at seedFixpointTest/release per seed.asn's policy) that has not absorbed resolve.asl's scanUp! root-anchor fix keeps climbing past the clone's config into the enclosing checkout's, and computes asl1.asl's own dependency closure rooted there: absolute, outer-worktree paths that do not exist relative to the clone, which bin/asl's native_suspect reads as the just-finished build's sources having moved again. mktemp -d gives a work dir outside every checkout, so nothing above the clone ever has a .asl.config.asn to escape into, independent of which bootstrap stage is frozen")
fn ! runTests -> Bool
  (let [(root (resultOr (realPath ".") "."))
        (tmp (sh! root (list "/bin/sh" "-c" "mktemp -d")))
        (work (stringTrim tmp.out))
        (clone (str work "/root"))
        (made (if (and (= tmp.exit 0) (not (stringEmpty? work))) (ok work) (err (str "mktemp -d failed: " tmp.out))))
        (copied (sh! root (list "/bin/sh" "-c" "mkdir -p \"$1\" && git ls-files -co --exclude-standard -z asl bin tools .asl.config.asn pack.asn | tar --null -T - -cf - | (cd \"$1\" && tar xf -)" "copy" clone)))
        (bare (not (fileExists? (str clone "/asl/host/out/libaslrt.a"))))
        (witness (str work "/host-witness"))
        (env (listAppend (list (str "ASL_HOST_CACHE_DIR=" work "/hosts") (str "ASL_NATIVE_CLI_CACHE=" work "/cli") (str "ASL_HOST_WITNESS=" witness))
               (filter (fn [(row String)] -> Bool (not (inherited? row))) (run/childEnv (list)))))
        (built (run/runOneLimited (run/job (list "/bin/sh" "-c" (freshClone)) clone env) (run/limits 1800 64)))
        (witnessed (fileExists? witness))
        (wrapperReady (stringContains? (resultOr (fileReadString (str clone "/asl/host/out/asl-host")) "") "host-invoked"))
        (split (sh! root (list "/bin/sh" "-c" "mkdir -p \"$1/fresh\" \"$1/tree\" \"$1/freshNt\" \"$1/treeNt\" && cd \"$1/fresh\" && ar x \"$1/root/asl/host/out/libaslrt.a\" && cd \"$1/tree\" && ar x \"$2/libaslrt.a\" && cd \"$1/freshNt\" && ar x \"$1/root/asl/host/out/libaslrt-notrace.a\" && cd \"$1/treeNt\" && ar x \"$2/libaslrt-notrace.a\"" "split" work (str root "/asl/host/out"))))
        (equal (map (fn [(m String)] -> Bool (and (sameMember? (str work "/fresh") (str work "/tree") m) (sameMember? (str work "/freshNt") (str work "/treeNt") m))) (members)))
        (traced (sh! root (list "/bin/sh" "-c" "nm \"$1/fresh/gcAsl.o\"" "nm" work)))
        (untraced (sh! root (list "/bin/sh" "-c" "nm \"$1/freshNt/gcAsl.o\"" "nm" work)))
        (churnWritten (fileWrite (str work "/churn.asl") (churnSource)))
        (churn (run/runOneLimited (run/job (list "/bin/sh" "-c" (churnScript) "churn" work) root (run/childEnv (list))) (run/limits 300 8)))
        (cleaned (sh! root (list "/bin/rm" "-rf" work)))]
    (do (assert (ok? made) "the work dir was created")
        (assert (= copied.exit 0) (str "the tree was copied: " copied.out))
        (assert bare "the copy starts with no libaslrt.a")
        (assert wrapperReady (str "the clone's host fallback is replaced by the witness wrapper (build.sh got that far): " built.out))
        (refute witnessed (str "no asl-host ran in the fresh clone's native CLI test: " built.out))
        (assert (= built.exit 0) (str "build.sh and the probe finished: " built.out))
        (refute (stringContains? built.out "run on asl-host to bootstrap") "build.sh took the native emitter path")
        (assert (stringContains? built.out "two has two letters") "the probe suite ran, served by a native binary")
        (assert (= split.exit 0) (str "the fresh and tree libaslrt.a and libaslrt-notrace.a split into members: " split.out))
        (assert (listAll? (fn [(b Bool)] -> Bool b) equal) "gcAsl.o, rtAbi.o and rtFloor.o of both archives equal the tree's members byte for byte")
        (assert (and (= traced.exit 0) (stringContains? traced.out "gcMutatorRoots")) (str "GCR-SEED-NT: the default libaslrt.a keeps the traced collector, which walks gcMutatorRoots: " traced.out))
        (assert (and (= untraced.exit 0) (stringContains? untraced.out "asl_alloc")) (str "nm reads the fresh libaslrt-notrace.a gcAsl.o: " untraced.out))
        (refute (stringContains? untraced.out "gcMutatorRoots") "GCR-SEED-NT: libaslrt-notrace.a holds the untraced allocator, no collector root walk")
        (assert (and (ok? churnWritten) (and (= churn.exit 0) (stringContains? churn.out "churn 64353806\n"))) (str "a mode-0 churn program builds with the seed asl1 and runs on the fresh libaslrt.a, printing its fixed sum: " churn.out))
        (assert (stringContains? churn.out "(:gcStats :collections ") (str "ASL_GC_STATS=1 makes the churn program print its collector stats: " churn.out))
        (refute (stringContains? churn.out ":collections 0 ") (str "GCR-SEED-NT: a mode-0 program on the default libaslrt.a collects, never a silent no-op collector: " churn.out))
        (assert (= cleaned.exit 0) "the work dir was removed")
        true))
