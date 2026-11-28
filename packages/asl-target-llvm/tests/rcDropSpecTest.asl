(module asl-target-llvm/tests/rcDropSpecTest
  :x [runTests]
  :i [(asl-ir/link :a lk)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/costLens :a lens)
      (asl-target-llvm/rcDropSpec :a dsp)
      (asl-target-llvm/tests/rcTest :a rc)])

fn fixture -> String
  "asl/packages/asl-target-llvm/tests/fixtures/rcDropSpec/flat.asl"

fn arenaFixture -> String
  "asl/packages/asl-target-llvm/tests/fixtures/rc/rcArena.asl"

; (:m :ref PERCEUS-DROPSPEC :do "oracle from the tracing build, which frees nothing early")
fn want -> String
  "248487\n22\n"

; (:m :ref PERCEUS-DROPSPEC :do "cells the fixture holds at exit under notraceStats (fresh + reused - freed): globals and interned strings, measured with the pass off and on")
fn heldAtExit -> Int64
  2

fn rowOf rows: (List lens/CostRow) name: String -> (Option lens/CostRow)
  (listHead (filter (fn [(c lens/CostRow)] -> Bool (= c.name name)) rows))

fn ! rows! -> (List lens/CostRow)
  (match (lk/linkEntry! (fixture))
    ((err ds) (do (assert false (str "flat links: " (listLength ds) " diagnostics")) (list)))
    ((ok m) (match (lens/lensModule m)
              ((err ds) (do (assert false (str "flat routes: " (listLength ds) " diagnostics")) (list)))
              ((ok after) (lens/costRowsOf after)))))

fn ! expectDrops rows: (List lens/CostRow) name: String drops: Int64 flat: Int64 -> Bool
  (match (rowOf rows name)
    ((none) (do (assert false (str name " has a cost row")) false))
    ((some c) (do (assert (= c.drops drops) (str name " :drops " c.drops ", want " drops))
                  (assert (= c.flatDrops flat) (str name " :flatDrops " c.flatDrops ", want " flat))
                  true)))

; (:m :ref PERCEUS-DROPSPEC :do "exact drop counts after rcModule and the pass: mix drops its record, shape and closure through the flat helpers (the pair cons holds a cell, so it keeps the generic drop), single drops its one cons flat, kept drops the shared record through the flat helper once")
fn ! testCost -> Bool
  (let [(rows (rows!))]
    (do (assert (expectDrops rows "flat.mix" 5 3) "mix: 5 drops, 3 flat (record, shape, closure)")
        (assert (expectDrops rows "flat.single" 1 0) "single: its cons is consumed by sizeOf's fold, no local drop is flat")
        (assert (expectDrops rows "flat.kept" 3 1) "kept: 3 drops, 1 flat (the record, still shared with the list when dropped)")
        (assert (expectDrops rows "flat.shapeValue" 1 0) "shapeValue drops a parameter, which is never flat")
        true))

fn ! build! libs: rc/Libs dir: String path: String mode: String patch: (fn [String] -> String) label: String -> (Result (Pair String rc/Captured) String)
  (match (lk/linkEntry! path)
    ((err ds) (err (str path " links: " (rc/diagText ds))))
    ((ok m) (match (llvm/emitLlvmProgramNativeWith! m (str m.name ".main") mode)
              ((err ds) (err (str path " emits in mode " mode ": " (rc/diagText ds))))
              ((ok code0)
                (let [(code (patch code0)) (ll (str dir "/flat." label ".ll")) (exe (str dir "/flat." label))]
                  (match (fileWrite ll code)
                    ((err e) (err (str "cannot write " ll ": " e)))
                    ((ok _) (let [(linked (rc/sh (rc/linkCmd libs mode ll exe)))]
                              (if (!= linked.exitCode 0)
                                (err (str path " " mode " links: " linked.stderr))
                                (ok (pair code (rc/sh (str "ASL_RC_STATS=1 " (rc/shellQuote exe))))))))))))))

fn same code: String -> String
  code

; (:m :ref PERCEUS-DROPSPEC :do "the pass-off build: every flat call goes back to the generic drop, the helper definitions stay unused")
fn off code: String -> String
  (fold (fn [(t String) (k String)] -> String (stringReplace t (str "call tailcc i64 @" (dsp/flatName k) "(") (str "call tailcc i64 @aslRcDrop(")))
        code (dsp/flatKinds))

; (:m :ref PERCEUS-DROPSPEC :do "audit mutant: the helpers free at any count, so a cell that other owners still hold is recycled under them")
fn mutant code: String -> String
  (fold (fn [(t String) (k String)] -> String
          (match (stringIndexOf t (str "define internal tailcc i64 @" (dsp/flatName k) "("))
            ((none) t)
            ((some at) (let [(head (optionOr (stringSlice t 0 at) ""))
                             (tail (optionOr (stringSlice t at (stringLength t)) ""))]
                         (str head (stringReplace tail "  br i1 %last, label %free, label %dec" "  br label %free"))))))
        code (dsp/flatKinds))

fn held s: String -> Int64
  (- (+ (rc/statOf s "fresh") (rc/statOf s "reused")) (rc/statOf s "freed"))

fn ! testStats libs: rc/Libs dir: String -> Bool
  (match (build! libs dir (fixture) "notraceStats" same "on")
    ((err e) (do (assert false e) false))
    ((ok on) (match (build! libs dir (fixture) "notraceStats" off "off")
      ((err e) (do (assert false e) false))
      ((ok base) (let [(son (pairSecond on).stderr) (sbase (pairSecond base).stderr)]
        (do (assert (= (pairSecond on).stdout (want)) (str "the pass-on build prints the oracle: " (pairSecond on).stdout))
            (assert (= (pairSecond base).stdout (want)) (str "the pass-off build prints the oracle: " (pairSecond base).stdout))
            (assert (stringContains? (pairFirst on) "call tailcc i64 @aslRcDropFlat_rec(") "the pass-on build calls the flat record drop")
            (assert (stringContains? (pairFirst on) "define internal tailcc i64 @aslRcDropFlat_ctor(") "the helper for the shape variant is defined in the module")
            (assert (stringContains? (pairFirst on) "define internal tailcc i64 @aslRcDropFlat_clo(") "the helper for the closure is defined in the module")
            (assert (stringContains? (pairFirst on) "define internal tailcc i64 @aslRcDropFlat_rec(") "the helper for the record is defined in the module")
            (refute (stringContains? (pairFirst on) "@aslRcDropFlat_cons") "no flat cons is dropped in the fixture, so no cons helper is emitted")
            (refute (stringContains? (pairFirst on) "declare tailcc i64 @aslRcDropFlat_") "no helper is left only declared")
            (assert (= (rc/statOf son "freed") (rc/statOf sbase "freed")) (str "freed equal: " son " vs " sbase))
            (assert (= (rc/statOf son "fresh") (rc/statOf sbase "fresh")) (str "fresh equal: " son " vs " sbase))
            (assert (= (rc/statOf son "reused") (rc/statOf sbase "reused")) (str "reused equal: " son " vs " sbase))
            (assert (= (rc/statOf son "stuck") 0) (str "stuck 0: " son))
            (assert (> (rc/statOf son "freed") 3000) (str "the loop frees its cells: " son))
            (assert (= (held son) (held sbase)) (str "held at exit equals the pass-off build's: " (held son) " vs " (held sbase)))
            (assert (= (held son) (heldAtExit)) (str "held at exit pinned at 2 (4 before print/println/eprintln released their rendered text, LOOP-RSS-GROWTH f9833f098 and RC-FORMAT-LEAK 7533432be): " (held son) " in " son))
            true))))))

fn ! testAsan libs: rc/Libs dir: String -> Bool
  (match (build! libs dir (fixture) "asanNotrace" same "asan")
    ((err e) (do (assert false e) false))
    ((ok a) (let [(run (pairSecond a))]
              (do (assert (= run.exitCode 0) (str "the pass-on build under ASan exits 0: " run.stderr))
                  (assert (= run.stdout (want)) (str "the pass-on build under ASan prints the oracle: " run.stdout))
                  (refute (stringContains? run.stderr "Sanitizer") (str "no flat drop frees a cell that is still held: " run.stderr))
                  true))))

fn ! testMutant libs: rc/Libs dir: String -> Bool
  (match (build! libs dir (fixture) "asanNotrace" mutant "mutant")
    ((err e) (do (assert false e) false))
    ((ok a) (let [(run (pairSecond a))]
              (do (assert (!= (pairFirst a) "") "the mutant emits")
                  (assert (or (!= run.exitCode 0) (!= run.stdout (want))) (str "a flat drop that skips the count test is caught under asanNotrace: " run.stderr))
                  true))))

fn ! testArena libs: rc/Libs dir: String -> Bool
  (match (build! libs dir (arenaFixture) "notrace" same "arena")
    ((err e) (do (assert false e) false))
    ((ok a) (do (assert (stringContains? (pairFirst a) "call tailcc %Val @aslRc.arenaRun(") "the arena module opens arenas")
                (refute (stringContains? (pairFirst a) "aslRcDropFlat_") "the pass is off in a module that opens arenas")
                true)))

fn ! clean dir: String -> Bool
  (let [(names (resultOr (dirList dir) (list)))]
    (do (fold (fn [(acc Bool) (n String)] -> Bool (and (ok? (pathRemove (str dir "/" n))) acc)) true names)
        (ok? (pathRemove dir))))

fn ! runTests -> Bool
  (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/rcDropSpecTest." (procSelf) "." (monotonicNs)))
        (made (dirCreate dir))]
    (do (assert (ok? made) "work directory created")
        (assert (testCost) "flat drops are counted exactly after the pass")
        (match (rc/runtimes!)
          ((err e) (assert false (str "runtimes: " e)))
          ((ok libs) (do (assert (testStats libs dir) "freed, fresh, reused and held equal the pass-off build")
                         (assert (testAsan libs dir) "the pass-on build is clean under ASan")
                         (assert (testMutant libs dir) "a helper that skips the count test is caught")
                         (assert (testArena libs dir) "an arena module keeps its generic drops"))))
        (assert (clean dir) "work directory removed")
        true))
