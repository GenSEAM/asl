(module asl-target-llvm/tests/rcVerifyTest
  :x [runTests]
  :i [(asl-ir/link :a lk)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/rcVerify :a rcv)
      (asl-target-llvm/tests/rcTest :a rc)])

fn fixture name: String -> String
  (str "asl/packages/asl-target-llvm/tests/fixtures/rcVerify/" name ".asl")

fn mainHead -> String
  "define tailcc %Val @rcVerifySeed$2Emain("

; (:m :ref GCR-RCVERIFY :do "a fixture compiled as the verify mode will be: the notraceStats module, then the verify text pass; seed edits the notraceStats text first, standing in for an RC pass that miscounts")
fn ! emit! name: String -> (Result String String)
  (match (lk/linkEntry! (fixture name))
    ((err ds) (err (str name " links: " (rc/diagText ds))))
    ((ok m) (match (llvm/emitLlvmProgramNativeWith! m (str m.name ".main") "notraceStats")
              ((err ds) (err (str name " emits under notraceStats: " (rc/diagText ds))))
              ((ok code) (ok code)))))

fn ! runText! libs: rc/Libs dir: String tag: String code: String -> (Result rc/Captured String)
  (let [(ll (str dir "/" tag ".ll")) (exe (str dir "/" tag))]
    (match (fileWrite ll code)
      ((err e) (err (str "cannot write " ll ": " e)))
      ((ok _) (let [(linked (rc/sh (rc/linkCmd libs "notraceStats" ll exe)))]
                (if (!= linked.exitCode 0)
                  (err (str tag " links: " linked.stderr))
                  (ok (rc/sh (rc/shellQuote exe))))))))

fn ! verified! libs: rc/Libs dir: String tag: String code: String -> (Result (Pair String rc/Captured) String)
  (match (rcv/verifyText code)
    ((err e) (err (str tag " verify pass: " e)))
    ((ok v) (match (runText! libs dir tag v)
              ((err e) (err e))
              ((ok run) (ok (pair v run))))))

fn mainSpan code: String -> (Option (Pair Int64 Int64))
  (match (stringIndexOf code (mainHead))
    ((none) (none))
    ((some a) (match (stringIndexOf (optionOr (stringSlice code a (stringLength code)) "") "\n}")
                ((none) (none))
                ((some e) (some (pair a (+ a e)))))))

fn mainLine code: String needle: String -> String
  (match (mainSpan code)
    ((none) "")
    ((some s) (optionOr (listHead (filter (fn [(l String)] -> Bool (stringContains? l needle))
                                          (stringLines (optionOr (stringSlice code (pairFirst s) (pairSecond s)) ""))))
                        "")))

fn inMain code: String old: String new: String -> String
  (match (mainSpan code)
    ((none) code)
    ((some s) (str (optionOr (stringSlice code 0 (pairFirst s)) "")
                   (stringReplace (optionOr (stringSlice code (pairFirst s) (pairSecond s)) "") old new)
                   (optionOr (stringSlice code (pairSecond s) (stringLength code)) ""))))

fn operand line: String -> String
  (match (stringIndexOf line "(%Val ")
    ((none) "")
    ((some at) (stringReplace (optionOr (stringSlice line (+ at 6) (stringLength line)) "") ")" "")))

fn dropOfP code: String -> String
  (mainLine code "= call tailcc i64 @aslRcDrop(%Val ")

fn keepCall code: String -> String
  (mainLine code "@rcVerifySeed$2Ekeep(")

fn doubleDrop code: String -> String
  (let [(d (dropOfP code))]
    (inMain code d (str d "\n  %seed.again = call tailcc i64 @aslRcDrop(%Val " (operand d) ")")))

fn lateUse code: String -> String
  (let [(d (dropOfP code)) (k (keepCall code))]
    (inMain code k (str k "\n  %seed.late = call tailcc i64 @aslRcDup(%Val " (operand d) ")")))

fn noDrop code: String -> String
  (inMain code (str (dropOfP code) "\n") "")

; (:m :ref GCR-RCVERIFY :do "the ordinal a fault names is read back from the site store the pass put on the line before the seeded call, so the gate pins the exact call, not a count")
fn siteBefore v: String marker: String -> Int64
  (let [(ls (stringLines v))
        (at (optionOr (listIndexOf (map (fn [(l String)] -> Bool (stringContains? l marker)) ls) true) 0))
        (prev (optionOr (listGet ls (- at 1)) ""))
        (num (stringReplace (stringReplace prev "  store i64 " "") ", ptr @aslRcV.site" ""))]
    (if (and (> at 0) (stringContains? prev "ptr @aslRcV.site"))
      (mod (optionOr (stringToInt64 num) -1) 16777216)
      -1))

fn ! testClean libs: rc/Libs dir: String -> Bool
  (match (emit! "clean")
    ((err e) (do (assert false e) false))
    ((ok code) (match (verified! libs dir "clean" code)
                 ((err e) (do (assert false e) false))
                 ((ok vr) (let [(run (pairSecond vr))]
                            (do (assert (= run.exitCode 0) (str "the clean fixture exits 0 under verify: " run.stdout run.stderr))
                                (assert (stringContains? run.stderr "(:rcVerify :ok :cells ") (str "the clean fixture prints (:rcVerify :ok): " run.stderr))
                                (refute (stringContains? run.stderr ":leak ") (str "the clean fixture lists no leak: " run.stderr))
                                true))))))

; (:m :ref GCR-RCVERIFY :do "control: without the pass the seeded double drop at best hits an anonymous trap that names no call, and the stale dup after keep runs to exit 0 on a cell that is a live Point by then")
fn ! testSilentWithout libs: rc/Libs dir: String code: String -> Bool
  (match (runText! libs dir "doubleDrop.plain" (doubleDrop code))
    ((err e) (do (assert false e) false))
    ((ok dd) (match (runText! libs dir "lateUse.plain" (lateUse code))
               ((err e) (do (assert false e) false))
               ((ok late) (do (refute (stringContains? dd.stderr "(:rcVerify") (str "control: the plain double drop names no site: " dd.exitCode " " dd.stderr))
                              (assert (= late.exitCode 0) (str "control: the plain stale dup passes silently: " late.exitCode " " late.stderr))
                              (refute (stringContains? late.stderr "(:rcVerify") (str "control: the plain build prints no verdict: " late.stderr))
                              true)))))

fn ! testDoubleDrop libs: rc/Libs dir: String code: String -> Bool
  (let [(seeded (doubleDrop code))]
    (match (verified! libs dir "doubleDrop" seeded)
      ((err e) (do (assert false e) false))
      ((ok vr) (let [(v (pairFirst vr)) (run (pairSecond vr))
                     (again (siteBefore v "%seed.again = "))
                     (first (siteBefore v (dropOfP code)))]
                 (do (assert (and (> again 0) (> again first)) (str "the seeded drop carries a site after p's drop: " first " " again))
                     (assert (!= run.exitCode 0) (str "a double drop traps: " run.exitCode))
                     (assert (stringContains? run.stderr (str "(:rcVerify :fault dropBelowZero :op drop :site \"rcVerifySeed.main#" again "\""))
                             (str "the double drop names its site rcVerifySeed.main#" again ": " run.stderr))
                     (assert (stringContains? run.stderr (str ":freedBy drop :freedAt \"rcVerifySeed.main#" first "\""))
                             (str "and the drop that freed the cell, rcVerifySeed.main#" first ": " run.stderr))
                     true)))))

fn ! testLateUse libs: rc/Libs dir: String code: String -> Bool
  (match (verified! libs dir "lateUse" (lateUse code))
    ((err e) (do (assert false e) false))
    ((ok vr) (let [(v (pairFirst vr)) (run (pairSecond vr)) (late (siteBefore v "%seed.late = "))]
               (do (assert (> late 0) (str "the seeded dup carries a site: " late))
                   (assert (!= run.exitCode 0) (str "a dup of a freed cell after a thousand live allocations of its class traps: " run.exitCode))
                   (assert (stringContains? run.stderr (str "(:rcVerify :fault useAfterFree :op dup :site \"rcVerifySeed.main#" late "\""))
                           (str "the use after free names its site rcVerifySeed.main#" late ": " run.stderr))
                   true))))

fn ! testLeak libs: rc/Libs dir: String code: String -> Bool
  (match (verified! libs dir "leak" (noDrop code))
    ((err e) (do (assert false e) false))
    ((ok vr) (let [(run (pairSecond vr))]
               (do (assert (= run.exitCode 70) (str "a leaked cell fails the run with exit 70: " run.exitCode " " run.stderr))
                   (assert (stringContains? run.stderr "(:rcVerify :leak :type record :refs 1 :op alloc :site \"rcVerifySeed.pointAt#")
                           (str "the leaked record is listed by type and alloc site: " run.stderr))
                   (assert (stringContains? run.stderr "(:rcVerify :leaks 2 ") (str "the record and its name string are the only leaks: " run.stderr))
                   (refute (stringContains? run.stderr "(:rcVerify :ok") (str "a leaking run is not ok: " run.stderr))
                   true))))

; (:m :ref GCR-RCVERIFY :do "fail loud: a real module whose obj check or free-path header lost the text the pass rewrites is refused with the anchor named, never verified half way")
fn ! testAnchors code: String -> Bool
  (let [(noObj (rcv/verifyText (stringReplace code "  %small = icmp ule i64 %ty8, 4" "  %small = icmp ule i64 %ty8, 5")))
        (noFree (rcv/verifyText (stringReplace code "  %h2 = or i64 %h1, 12884901888" "  %h2 = or i64 %h1, 0")))]
    (do (assert (stringContains? (match noObj ((err e) e) ((ok _) "")) "@aslRc.obj") (str "a module whose obj check moved is refused naming aslRc.obj: " (match noObj ((err e) e) ((ok _) "verified"))))
        (assert (stringContains? (match noFree ((err e) e) ((ok _) "")) "12884901888") (str "a module whose free path no longer stamps the node header is refused naming it: " (match noFree ((err e) e) ((ok _) "verified"))))
        true))

fn ! clean dir: String -> Bool
  (let [(names (resultOr (dirList dir) (list)))]
    (do (fold (fn [(acc Bool) (n String)] -> Bool (and (ok? (pathRemove (str dir "/" n))) acc)) true names)
        (ok? (pathRemove dir))))

fn ! runTests -> Bool
  (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/rcVerifyTest." (procSelf) "." (monotonicNs)))
        (made (dirCreate dir))]
    (do (assert (ok? made) "work directory created")
        (match (rc/runtimes!)
          ((err e) (assert false (str "runtimes: " e)))
          ((ok libs) (do (assert (testClean libs dir) "clean fixture verifies ok")
                         (match (emit! "seed")
                           ((err e) (assert false e))
                           ((ok code) (do (assert (and (not (stringEmpty? (dropOfP code))) (not (stringEmpty? (keepCall code)))) "the seed fixture still has p's drop and the keep call in main")
                                          (assert (testAnchors code) "anchors fail loud")
                                          (assert (testSilentWithout libs dir code) "control without the pass")
                                          (assert (testDoubleDrop libs dir code) "double drop")
                                          (assert (testLateUse libs dir code) "use after free")
                                          (assert (testLeak libs dir code) "leak listing")))))))
        (assert (clean dir) "work directory removed")
        true))
