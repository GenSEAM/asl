(module asl-target-c/tests/rcCTest
  :x [runTests]
  :i [(asl-target-c/emit :a em)
      (asl-tools/fleet/run :a fr)])

; (:m :ref D161)
fn fixtureSource -> String
  (stringJoin (list
    "(module fx :x [main] :i [])"
    ""
    "(enum Shape (:c circle [(r Int64)] \"round\") (:c rect [(w Int64) (h Int64)] \"box\") (:c empty [] \"nothing\"))"
    ""
    "(enum Tree (:c leaf []) (:c node [(l Tree) (r Tree)]) (:c tag [(n Int64)]))"
    ""
    "(schema Box (:f n Int64) (:f label String))"
    ""
    "fn area s: Shape -> Int64"
    "  (match s ((circle r) (* r 3)) ((rect w h) (* w h)) ((empty) 0))"
    ""
    "fn grow s: Shape -> Shape"
    "  (match s ((circle r) (circle (+ r 1))) ((rect w h) (rect h w)) ((empty) (empty)))"
    ""
    "fn chop t: Tree -> Tree"
    "  (match t ((node l r) (node (tag 0) r)) ((tag n) (tag (+ n 1))) ((leaf) (leaf)))"
    ""
    "fn depth t: Tree -> Int64"
    "  (match t ((node l r) (+ (depth l) (depth r))) ((tag n) n) ((leaf) 0))"
    ""
    "fn named b: Box -> String"
    "  (stringConcat b.label (stringFromInt64 b.n))"
    ""
    "fn size xs: (List Int64) -> Int64"
    "  (if (listEmpty? xs) 0 1)"
    ""
    "fn ! main -> (Result Int64 String)"
    "  (let [(a (grow (circle 4))) (b (grow (rect 2 5))) (l (list (area a) (area b) 7)) (f (fn [(x Int64)] -> Int64 (+ x (area a)))) (bx (Box :n (f 1) :label \"box\")) (u (chop (node (node (tag 3) (tag 4)) (tag 5))))]"
    "    (do (println (named bx))"
    "        (println (stringFromInt64 (+ (size l) (area (grow b)))))"
    "        (println (stringFromInt64 (depth u)))"
    "        (ok 0)))")
    "\n")

fn expectedStdout -> String
  "box16\n11\n5\n"

fn workDir -> String
  ".asl/cache/c99RcTest"

fn ! runBuilt! tag: String flags: (List String) code: String -> fr/Done
  (let [(src (str (workDir) "/" tag ".c"))
        (exe (str (workDir) "/" tag))
        (_ (dirCreate (workDir)))]
    (match (fileWrite src code)
      ((err e) (fr/Done :idx 0 :exit 126 :out (str "write failed: " e) :ms 0 :verdict "writeFailed"))
      ((ok _)
        (let [(cc (fr/runOneLimited (fr/job (listAppend (list "/usr/bin/cc" "-std=gnu99" "-DASL_RC_REPORT") (listAppend flags (list "-o" exe src))) "." (list)) (fr/limits 300 32)))
              (run (if (!= cc.exit 0) cc (fr/runOneLimited (fr/job (list exe) "." (list)) (fr/limits 60 8))))
              (_ (pathRemove src))
              (_ (pathRemove exe))]
          run))))

fn emitFixture -> String
  (match (em/emitC11Source (fixtureSource) "rcFixture.asl")
    ((ok code) code)
    ((err m) m))

fn mutate code: String old: String new: String -> String
  (stringReplace code old new)

fn liveZero? out: String -> Bool
  (and (stringContains? out " live=0 ") (not (stringContains? out "allocs=0 ")))

fn leaks? d: fr/Done -> Bool
  (and (= d.exit 0) (and (stringStartsWith? d.out (expectedStdout)) (and (stringContains? d.out "asl-rc allocs=") (not (stringContains? d.out " live=0 ")))))

fn corrupts? d: fr/Done -> Bool
  (and (!= d.exit 0) (or (stringContains? d.out "asl-rc: ") (stringContains? d.out "AddressSanitizer")))

fn ! testCountedFixture -> Bool
  (let [(code (emitFixture))
        (asan (runBuilt! "asan" (list "-fsanitize=address") code))
        (pooled (runBuilt! "pooled" (list "-O1") code))]
    (do
      (assert (stringContains? code "fn_aslRcReset_") "the emitted program resets a unique cell into the construct that replaces it")
      (assert (and (stringContains? code "asl_rc_free_tree") (not (stringContains? code "asl_rt_gc"))) "the emitted program carries the counted release and no collector entry")
      (assert (= asan.exit 0) (str "the AddressSanitizer build links and runs clean: exit " asan.exit " " asan.out))
      (assert (stringStartsWith? asan.out (expectedStdout)) (str "stdout equals the interpreter's: " asan.out))
      (assert (liveZero? asan.out) (str "no counted object is live at exit under AddressSanitizer: " asan.out))
      (assert (= pooled.exit 0) (str "the pooled build runs clean: exit " pooled.exit " " pooled.out))
      (assert (stringStartsWith? pooled.out (expectedStdout)) (str "the pooled build prints the same stdout: " pooled.out))
      (assert (and (liveZero? pooled.out) (not (stringContains? pooled.out "reused=0"))) (str "the pooled build frees every object and reuses cells from its free lists: " pooled.out))
      true))

fn ! testMutantsAreKilled -> Bool
  (let [(code (emitFixture))
        (dropNoop (runBuilt! "mDrop" (list "-fsanitize=address") (mutate code "if (o) { asl_rc_drop_obj(o); } return 0; }" "(void)o; return 0; }")))
        (dupNoop (runBuilt! "mDup" (list "-fsanitize=address") (mutate code "if (o) { asl_rc_dup_obj(o); } return 0; }" "(void)o; return 0; }")))
        (resetKeeps (runBuilt! "mReset" (list "-fsanitize=address") (mutate code "    fn_aslRcDrop(o->slot[i]);" "    (void)i;")))]
    (do
      (assert (!= code (mutate code "if (o) { asl_rc_drop_obj(o); } return 0; }" "(void)o; return 0; }")) "the drop mutant changes the emitted runtime")
      (assert (!= code (mutate code "if (o) { asl_rc_dup_obj(o); } return 0; }" "(void)o; return 0; }")) "the dup mutant changes the emitted runtime")
      (assert (!= code (mutate code "    fn_aslRcDrop(o->slot[i]);" "    (void)i;")) "the reset mutant changes the emitted runtime")
      (assert (leaks? dropNoop) (str "a drop that frees nothing leaves live objects: " dropNoop.out))
      (assert (corrupts? dupNoop) (str "a dup that counts nothing frees a shared object early: " dupNoop.out))
      (assert (leaks? resetKeeps) (str "a reset that releases no kid leaves the dropped subtree live: " resetKeeps.out))
      true))

fn ! runTests -> Bool
  (do
    (assert (testCountedFixture) "testCountedFixture")
    (assert (testMutantsAreKilled) "testMutantsAreKilled")
    true)
