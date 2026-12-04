(module asl-tools/coord/tests/journalViewTest
  :x [runTests]
  :i [(asl-tools/coord/journalView :a jv) (asl-tools/coord/journal :a cj) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref COND-JOURNAL-READONCE :do "gate: the per-unit journal view of a 50k-row journal over 20 units equals a whole-file filter for every unit; a later sync reads at most twice the appended bytes and an unchanged journal none; a torn tail row appears once completed; a replaced shorter journal is reparsed in full")
fn unitId i: Int64 -> String
  (str "U" (stringFromInt64 (mod i 20)))

fn rowOf i: Int64 -> String
  (cond ((= (mod i 5) 0) (str "(:t :unit \"" (unitId i) "\" :from ready :to writing :stage claim :model \"\" :tokens 0 :at " (stringFromInt64 i) ")"))
        ((= (mod i 5) 1) (str "(:await :unit " (unitId i) " :why \"x\" :at " (stringFromInt64 i) ")"))
        ((= (mod i 5) 2) (str "(:aliasSpend :alias \"a\" :n " (stringFromInt64 i) ")"))
        ((= (mod i 5) 3) (str "(:slots :n 4 :at " (stringFromInt64 i) ")"))
        (else (str "(:mergeRed :unit \"" (unitId i) "\" :action fixRound :key \"k\" :at " (stringFromInt64 i) ")")))

fn rows from: Int64 to: Int64 -> String
  (str (stringJoin (map rowOf (range from to)) "\n") "\n")

fn ! oracleEq? dir: String -> Bool
  (let [(all (cj/tolerant (resultOr (fileReadString (str dir "/journal.asn")) "")))]
    (and (listAll? (fn [(k Int64)] -> Bool (let [(id (unitId k))] (= (jv/unitLines! dir id) (filter (fn [(l String)] -> Bool (= (jv/unitOfLine l) id)) all)))) (range 0 20))
         (= (jv/allLines! dir) all)))

fn ! runTests -> Bool
  (let [(root (pf/scratch "journalView" "v"))
        (_ (pf/cleanup root))
        (dir (str root "/store"))
        (_ (dirCreate dir))
        (jpath (str dir "/journal.asn"))
        (_ (fileWrite jpath (rows 0 50000)))
        (size0 (resultOr (fileSize jpath) 0))
        (first (jv/syncView! dir))
        (eq0 (oracleEq? dir))
        (idle (jv/syncView! dir))
        (_ (fileAppend jpath (rows 50000 50200)))
        (grown (- (resultOr (fileSize jpath) 0) size0))
        (inc (jv/syncView! dir))
        (eq1 (oracleEq? dir))
        (_ (fileAppend jpath "(:t :unit \"U3\" :from a :to b :stage torn"))
        (tornSeen (listAny? (fn [(l String)] -> Bool (stringContains? l "stage torn")) (jv/unitLines! dir "U3")))
        (_ (fileAppend jpath " :at 1)\n"))
        (tornDone (listAny? (fn [(l String)] -> Bool (stringContains? l "stage torn")) (jv/unitLines! dir "U3")))
        (_ (fileWrite jpath (rows 7 400)))
        (size2 (resultOr (fileSize jpath) 0))
        (rebuilt (jv/syncView! dir))
        (eq2 (oracleEq? dir))
        (_ (pf/cleanup root))]
    (do (assert (and (> size0 1000000) (>= first size0)) (str "the first sync reads the whole journal: " (stringFromInt64 first) " of " (stringFromInt64 size0)))
        (assert eq0 "every unit's view equals a whole-file filter")
        (assert (= idle 0) (str "an unchanged journal reads no bytes: " (stringFromInt64 idle)))
        (assert (and (> grown 0) (<= inc (* 2 grown))) (str "a later sync reads at most twice the appended bytes: read " (stringFromInt64 inc) " appended " (stringFromInt64 grown)))
        (assert eq1 "the view equals a whole-file filter after the append")
        (assert (and (not tornSeen) tornDone) "a torn tail row is invisible until its line is complete")
        (assert (and (>= rebuilt size2) eq2) (str "a replaced shorter journal is reparsed in full: " (stringFromInt64 rebuilt) " of " (stringFromInt64 size2)))
        true))
