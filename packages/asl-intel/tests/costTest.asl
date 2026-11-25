(module asl-intel/tests/costTest
  :x [runTests]
  :i [(asl-intel :a intel)
      (asl-intel/cost :a co)])

fn quadSrc -> String
  "(module q/cn :x [moduleCallNames])\n\nfn moduleCallNames forms: (List String) -> (List String)\n  (fold (fn [(acc (List String)) (f String)] -> (List String)\n          (listAppend acc (list f)))\n        (list) forms)\n"

fn linearSrc -> String
  "(module q/cn :x [moduleCallNames])\n\nfn moduleCallNames forms: (List String) -> (List String)\n  (listReverse (fold (fn [(acc (List String)) (f String)] -> (List String)\n                       (cons f acc))\n                     (list) forms))\n"

fn strKeySrc -> String
  "(module q/sk :x [index])\n\nfn index names: (List String) -> (Map String Int64)\n  (fold (fn [(m (Map String Int64)) (n String)] -> (Map String Int64)\n          (mapSet m n 1))\n        (mapEmpty) names)\n"

fn resplitSrc -> String
  "(module q/rs :x [count])\n\nfn count text: String ids: (List String) -> Int64\n  (fold (fn [(a Int64) (i String)] -> Int64\n          (+ a (listLength (stringLines text))))\n        0 ids)\n"

fn indexSrc -> String
  "(module q/ix :x [total])\n\nfn total xs: (List Int64) -> Int64\n  (fold (fn [(a Int64) (i Int64)] -> Int64\n          (+ a (optionOr (listGet xs i) 0)))\n        0 xs)\n"

fn lenSrc -> String
  "(module q/ln :x [walk])\n\nfn walk xs: (List Int64) i: Int64 -> Int64\n  (if (>= i (listLength xs)) 0\n    (+ 1 (walk xs (+ i 1))))\n"

fn kindsOf src: String -> (List String)
  (map (fn [(h co/CostHint)] -> String h.kind) (co/costHintsOfSource "f.asl" src))

fn ! testQuadAppendFlaggedAndLinearRewriteClean -> Bool
  (let [(quad (co/costHintsOfSource "f.asl" (quadSrc)))
        (lin (co/costHintsOfSource "f.asl" (linearSrc)))]
    (do (assert (= (listLength quad) 1) (str "one quadAppend hint on the fold+listAppend fixture: " (listLength quad)))
        (assert (= (map (fn [(h co/CostHint)] -> String h.kind) quad) (list "quadAppend")) "kind is quadAppend")
        (assert (= (map (fn [(h co/CostHint)] -> Int64 h.line) quad) (list 5)) "the hint points at the listAppend line")
        (assert (= (map (fn [(h co/CostHint)] -> String h.fnName) quad) (list "moduleCallNames")) "the hint names the fn")
        (assert (listEmpty? lin) "the cons+reverse rewrite is not flagged")
        true))

fn ! testOtherKinds -> Bool
  (do (assert (= (kindsOf (strKeySrc)) (list "strKeyMap")) "mapSet keyed by a String lambda param in a fold is strKeyMap")
      (assert (= (kindsOf (resplitSrc)) (list "resplit")) "stringLines of a fn parameter inside a fold is resplit")
      (assert (= (kindsOf (indexSrc)) (list "indexLoop")) "listGet of the fn parameter list inside a fold is indexLoop")
      (assert (= (kindsOf (lenSrc)) (list "lenLoop")) "listLength in the test of a recursive if is lenLoop")
      true)

fn ! testDispatchOnFile -> Bool
  (let [(base (optionOr (envGet "TMPDIR") "/tmp"))
        (dir (str base "/asl-intel-cost-" (stringFromInt64 (monotonicNs))))
        (made (dirCreate dir))
        (path (str dir "/quad.asl"))
        (written (fileWrite path (quadSrc)))
        (o (intel/runIntel! (intel/makeCtx!) (list "cost" path)))
        (cleaned (pathRemove dir))]
    (do (assert (ok? written) "write fixture")
        (assert (= o.code 0) (str "intel cost exits 0: " o.err))
        (assert (stringContains? o.out ":costHint") (str "row printed: " o.out))
        (assert (stringContains? o.out ":kind quadAppend") (str "kind printed: " o.out))
        (assert (stringContains? o.out ":line 5") (str "line printed: " o.out))
        (assert (ok? cleaned) "remove fixture dir")
        true))

fn ! testTraceIsAbsentNotFabricated -> Bool
  (let [(o (intel/runIntel! (intel/makeCtx!) (list "trace" "--target" "asl/packages/asl-intel")))
        (j (intel/runIntel! (intel/makeCtx!) (list "trace" "--json")))]
    (do (assert (!= o.code 0) "trace no longer exits 0 with numbers")
        (assert (stringContains? o.out "ERR_CAPABILITY_ABSENT") (str "trace answers the absent code: " o.out))
        (assert (stringContains? o.out "PERF-COUNTERS") "fallback names PERF-COUNTERS")
        (assert (stringContains? o.out "/usr/bin/sample") "fallback names /usr/bin/sample")
        (assert (not (stringContains? o.out "totalInvocations")) "no fabricated invocation count")
        (assert (not (stringContains? o.out "calls,")) "no fabricated per-function calls")
        (assert (stringContains? j.out "ERR_CAPABILITY_ABSENT") "json format answers the same")
        true))

fn ! runTests -> Bool
  (and (testQuadAppendFlaggedAndLinearRewriteClean)
       (and (testOtherKinds)
            (and (testDispatchOnFile) (testTraceIsAbsentNotFabricated))))
