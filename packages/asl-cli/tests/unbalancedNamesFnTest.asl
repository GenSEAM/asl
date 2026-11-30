(module asl-cli/tests/unbalancedNamesFnTest :x [runTests] :i [(asl-cli/check :a chk) (asl-forms/gate :a g) (asl-forms/kernel :a k)])

fn ! tempRoot -> String
  (str (resultOr (realPath (optionOr (envGet "TMPDIR") "/tmp")) "/tmp") "/unbalancedNamesFnTest_" (stringFromInt64 (monotonicNs)))

fn fixture -> String
  "(module t/over :x [f] :i [])\n\nfn f x: Int64 -> Int64\n  (+ x 1))\n"

fn unclosedFixture -> String
  "(module t/un :x [a b] :i [])\n\nfn a x: Int64 -> Int64\n  (+ x 1\n\nfn b y: Int64 -> Int64\n  (+ y 1)\n"

fn msgOf r: (Result String String) -> String
  (match r ((ok s) (str "PASSED " s)) ((err e) e))

fn testMessage -> Bool
  (let [(m (msgOf (chk/checkSourceWithFix "t/over.asl" (fixture) false)))]
    (do
      (assert (stringContains? m "ERR_UNBALANCED") (str "the message is ERR_UNBALANCED: " m))
      (assert (stringContains? m "fn f") (str "it names the enclosing fn: " m))
      (assert (stringContains? m "lines 3-4") (str "it names the fn line range: " m))
      (assert (stringContains? m "expected 1 closer") (str "it names the expected closer count: " m))
      (assert (stringContains? m "found 2") (str "it names the found closer count: " m))
      (assert (stringContains? m "(:fix :file \"t/over.asl\" :by :indent)") (str "it prints the exact fix form: " m))
      true))

fn testUnclosed -> Bool
  (let [(m (msgOf (chk/checkSourceWithFix "t/un.asl" (unclosedFixture) false)))]
    (do
      (assert (stringContains? m "ERR_UNBALANCED") (str "the message is ERR_UNBALANCED: " m))
      (assert (stringContains? m "fn a") (str "it names the enclosing fn, not the last item: " m))
      (assert (not (stringContains? m "fn b")) (str "it does not name the swallowed fn b: " m))
      true))

fn testFix -> Bool
  (let [(dir (tempRoot))
        (made (ok? (dirCreate dir)))
        (path (str dir "/over.asl"))
        (wrote (ok? (fileWrite path (fixture))))
        (env (g/GateEnv :root dir :rootDir dir :binDir "" :host "" :staged (list)))
        (p (k/parseStep (str "(:fix :file \"" path "\" :by :indent :apply true)")))
        (o (g/runGate! env (fn [(i Int64) (f String)] -> (Pair (List String) Int64) (pair (list) 0)) 1 p.op p.kwargs p.args))
        (line (stringJoin o.lines "\n"))
        (staged (match o.stage ((some sp) (pairSecond sp)) ((none) "")))
        (fixed (msgOf (chk/checkSourceWithFix path staged false)))
        (gone (ok? (pathRemove dir)))]
    (do
      (assert (and made wrote) "fixture written")
      (assert gone "scratch removed")
      (assert (= o.errCount 0) (str "the fix op succeeds: " line))
      (assert (stringContains? line ":by :indent") (str "as an indent repair: " line))
      (assert (stringContains? line ":balanced true") (str "whose edits balance the file: " line))
      (assert (some? o.stage) (str "and stages the result: " line))
      (assert (stringContains? fixed "Semantic check passed cleanly") (str "the fixed text checks green: " fixed))
      true))

fn ! runTests -> Bool
  (and (testMessage) (testUnclosed) (testFix))
