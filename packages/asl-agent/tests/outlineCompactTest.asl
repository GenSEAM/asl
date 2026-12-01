(module aslAgent/tests/outlineCompactTest
  :x [runTests]
  :i [(aslAgent/aslOps :a o)
      (aslAgent/txn :a t)
      (aslAgent/context :a cx)
      (aslAgent/core :a c)])

; (:m :ref TP-OUTLINE-IMPACT :do "the receipt below is the live (:intel :op outline) answer for an ASL file since compact rows: Leon's read-outline, widen and prefetch paths must read its ranges exactly as they read (:item ...) forms from other languages")
fn compactReceipt -> String
  "(:intel :subop \"outline\" :receipt\n(:outline\n  :status :ok\n  :file \"big.asl\"\n  :module \"fx/big\"\n  :itemsCount 3\n  :row \"name start-end kind :x=exported\" :more \"asl intel outline F --sig\"\n  :items [\"Pt 2-2 schema\" \"dispatch 3-40 fn :x\" \"!glued 41-60 fn\"]))"

fn ! tempDir -> String
  (let [path (str "/tmp/asl-outline-compact-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (monotonicNs)))]
    (do (dirCreate path) path))

fn fakeRun form: String root: String -> t/AslRun
  (if (stringContains? form ":intel :op outline")
    (t/aslRun 0 (compactReceipt) "")
    (t/aslRun 0 "(:read :file \"f\" :start 1 :content \"BODY\")" ""))

fn ! runTests -> Bool
  (let [root (tempDir)
        big (stringJoin (map (fn [i] (str "line " (stringFromInt64 i) " filler filler filler\n")) (range 1 800)) "")
        _a (fileWrite (str root "/big.asl") big)
        rows (t/outlineRows (compactReceipt))
        read (o/serReceipt (o/execAslOpCustom! (c/parseKv "(:step :op \"read\" :file \"big.asl\")") (list) root (fn [] "rid") (fn [f] true) fakeRun 8000 none))
        block (cx/prefetchBlock! (some "edit big.asl") (list "big.asl") root 100000 0 (list) (fn [f] (pair 0 (compactReceipt))))
        _r (pathRemove (str root "/big.asl"))
        _d (pathRemove root)]
    (do
      (assert (= (listLength rows) 3) (str "every compact row is read: " (stringFromInt64 (listLength rows))))
      (assert (listAny? (fn [w] (match w ((t/widenItem a b nm kd) (and (= a 3) (and (= b 40) (and (= nm "dispatch") (= kd "fn"))))))) rows) "a row gives start, end, name and kind; the export mark is not part of the kind")
      (assert (listAny? (fn [w] (match w ((t/widenItem a b nm kd) (= nm "!glued")))) rows) "a glued bang name survives")
      (assert (stringContains? read "3-40 fn dispatch") (str "a large-file read outlines through the compact rows: " read))
      (assert (stringContains? (pairFirst block) "3-40 fn dispatch") (str "prefetch outlines a large owned ASL file from compact rows: " (pairFirst block)))
      (assert (= (listLength (t/outlineRows "(:outline (:item :name \"outer\" :kind \"def\" :start 2 :end 30))")) 1) "(:item ...) forms are still read first")
      true))
