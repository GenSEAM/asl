(module asl-forms/tests/parinferWriteE2eTest :x [runTests] :i [(asl-forms/kernel :a k) (asl-forms/tests/formsDriver :a fd) (asl-tools/fleet/run :a fr) (asl-forms/tests/parinferCorpus :a pc)])

; (:m :ref PARINFER-WRITE :do "the corpus gate through the real path: every broken edit goes through (:write) and (:flush) into a scratch root, and at least 95% land on disk with the intended tree while the rest are refused naming the item; an edit, a balanced write, (:check) and (:test) of an unbalanced file are driven the same way")
fn scratchDir! tag: String -> String
  (str (optionOr (envGet "TMPDIR") "/tmp/") tag "_" (stringFromInt64 (mod (nowNs) 1000000000)))

fn formsRun! root: String payload: String -> fr/Done
  (let [(repo (resultOr (realPath ".") ""))
        (host (fd/formsBin! repo))
        (env (listAppend (list (str "PATH=" (optionOr (envGet "PATH") "")) (str "HOME=" root) (str "ASL_VFS_DIR=" (k/joinPath root ".asl/vfs"))) (fr/cacheEnv!)))]
    (fr/runOneLimited (fr/job (list host "--root" root payload) repo env) (fr/limits 60 16)))

fn esc s: String -> String
  (stringReplace (stringReplace s "\\" "\\\\") "\"" "\\\"")

fn writeForm file: String text: String -> String
  (str "(:write :file \"" file "\" :content \"" (esc text) "\")")

; (:m :ref PARINFER-WRITE :do "one fresh root per run: the file named is seeded with the given text first when it is not empty, then the payload runs and the root is removed; the receipt and the file's final bytes come back")
fn runIn! tag: String file: String seed: String payload: String -> (Pair String String)
  (let [(root (scratchDir! tag))
        (made (dirCreate root))
        (seeded (if (stringEmpty? seed) true (ok? (fileWrite (k/joinPath root file) seed))))
        (out (formsRun! root payload))
        (disk (resultOr (fileReadString (k/joinPath root file)) ""))
        (_ (pathRemove root))]
    (pair (if seeded out.out "seed failed") disk))

fn outcome! kase: pc/Case -> String
  (let [(f (pc/fileOf kase))
        (r (runIn! "aslPiwCase" f "" (str (writeForm f kase.broken) " (:flush)")))
        (out (pairFirst r))
        (persisted (stringContains? out ":persisted true"))]
    (cond
      ((and persisted (= (pc/squash (pairSecond r)) (pc/squash kase.intended))) "landed")
      (persisted "wrong")
      ((and (stringContains? out "ERR_") (stringContains? out ":item (:kind")) "rejected")
      (else (str "unnamed " (optionOr (stringSlice out 0 (min 300 (stringLength out))) out)))))

fn named ks: (List pc/Case) os: (List String) pred: (fn [String] -> Bool) -> String
  (stringJoin (map (fn [(i Int64)] -> String (str (optionOr (optionMap (fn [(x pc/Case)] -> String x.name) (listGet ks i)) "") " => " (optionOr (listGet os i) "")))
                   (filter (fn [(i Int64)] -> Bool (pred (optionOr (listGet os i) ""))) (range 0 (listLength ks))))
              "; ")

fn testCorpusThroughWrite! -> Bool
  (let [(ks (pc/cases))
        (os (map outcome! ks))
        (n (listLength ks))
        (landed (listLength (filter (fn [(o String)] -> Bool (= o "landed")) os)))]
    (do
      (assert (>= n 30) (str "the corpus holds at least 30 broken edits: " (stringFromInt64 n)))
      (assert (listAll? (fn [(o String)] -> Bool (or (= o "landed") (= o "rejected"))) os) (str "every write lands on the intended tree or is refused naming the item: " (named ks os (fn [(o String)] -> Bool (not (or (= o "landed") (= o "rejected")))))))
      (assert (>= (* landed 100) (* n 95)) (str "at least 95% land: " (stringFromInt64 landed) "/" (stringFromInt64 n) "; refused: " (named ks os (fn [(o String)] -> Bool (= o "rejected")))))
      true))

fn testWriteReceiptAndBytes! -> Bool
  (let [(r (runIn! "aslPiwRcpt" "t.asl" "" (str (writeForm "t.asl" (pc/breakAt (pc/p1) "(- z 1)))" "(- z 1))))")) " (:flush)")))]
    (do
      (assert (stringContains? (pairFirst r) ":repaired ((:line 6 :was \"))))\" :now \")))\")) :by :indent") (str "the receipt names the line and its closers before and after: " (pairFirst r)))
      (assert (= (pairSecond r) (pc/p1)) (str "the file on disk is the intended program byte for byte: " (pairSecond r)))
      true))

fn testEditOverClose! -> Bool
  (let [(r (runIn! "aslPiwEdit" "t.asl" (pc/p3) "(:edit :file \"t.asl\" :old \"(print (classify 5))\" :new \"(print (classify 5)))\") (:flush)"))]
    (do
      (assert (stringContains? (pairFirst r) ":by :indent") (str "the edit is repaired from indentation: " (pairFirst r)))
      (assert (= (pairSecond r) (pc/p3)) (str "and lands byte for byte: " (pairSecond r)))
      true))

fn testBalancedWriteUntouched! -> Bool
  (let [(r (runIn! "aslPiwBal" "t.asl" "" (str (writeForm "t.asl" (pc/p5)) " (:flush)")))]
    (do
      (assert (stringContains? (pairFirst r) ":persisted true") (str "a balanced write flushes: " (pairFirst r)))
      (refute (stringContains? (pairFirst r) ":repaired") (str "with nothing repaired: " (pairFirst r)))
      (assert (= (pairSecond r) (pc/p5)) "and its bytes are kept")
      true))

fn testRefusalNamesItem! -> Bool
  (let [(r (runIn! "aslPiwRej" "t.asl" "" (writeForm "t.asl" (pc/breakAt (pc/p6) "[(a Int64) (x Int64)]" "[(a Int64) (x Int64)"))))
        (out (pairFirst r))]
    (do
      (assert (stringContains? out "ERR_UNREPAIRABLE") (str "a write indentation cannot decide is refused: " out))
      (assert (stringContains? out ":item (:kind \"fn\" :name \"total\" :lines (1 4)) :closerDelta 1") (str "naming the fn, its lines and the closer its end lacks: " out))
      (assert (stringContains? out ":fix \"(:fix :file \\\"t.asl\\\" :apply true :by indent)\"") (str "and the form that stages the indentation repair: " out))
      true))

fn testCheckAndTestNameItem! -> Bool
  (let [(broken (pc/breakAt (pc/p3) "\"small\"))))" "\"small\")))"))
        (c (runIn! "aslPiwChk" "u.asl" broken "(:check :file \"u.asl\")"))
        (t (runIn! "aslPiwTst" "u.asl" broken "(:test :file \"u.asl\")"))
        (item ":item (:kind \"fn\" :name \"classify\" :lines (1 7)) :closerDelta 1")
        (fix ":fix \"(:fix :file \\\"u.asl\\\" :apply true :by indent)\"")]
    (do
      (assert (stringContains? (pairFirst c) "ERR_UNBALANCED_DELIMITERS") (str "check refuses the unbalanced file: " (pairFirst c)))
      (assert (and (stringContains? (pairFirst c) item) (stringContains? (pairFirst c) fix)) (str "naming the item and the fix: " (pairFirst c)))
      (assert (stringContains? (pairFirst t) "ERR_UNBALANCED") (str "test refuses it before running it: " (pairFirst t)))
      (assert (and (stringContains? (pairFirst t) item) (stringContains? (pairFirst t) fix)) (str "naming the item and the fix: " (pairFirst t)))
      true))

fn runTests -> Bool
  (and (testWriteReceiptAndBytes!) (testEditOverClose!) (testBalancedWriteUntouched!) (testRefusalNamesItem!) (testCheckAndTestNameItem!) (testCorpusThroughWrite!))
