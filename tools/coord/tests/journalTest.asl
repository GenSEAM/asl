(module asl-tools/coord/tests/journalTest
  :x [runTests]
  :i [(asl-tools/coord/journal :a cj)])

; (:m :ref JOURNAL-INTEGRITY :do "node2 2026-12-03 shapes: a slots row cut mid-number with the next row glued on, two wip rows cut into each other, an escalate row with raw newlines; the good rows around them parse and every torn one is quarantined with its byte offset")
fn good1 -> String
  "(:slots :n 8 :goodput 0.0 :load 0.26 :at 1793776069348)"

fn good2 -> String
  "(:t :unit \"CSV-WRITE\" :from ready :to writing :stage claim :verdict \"fail: (:agent \\\"x\\\"\" :at 1)"

fn tornCut -> String
  "(:slots :n 8 :goodput 0.0 :load 0.97 :at 179(:slots :n 8 :at 2)"

fn tornWip -> String
  "(:wip :(:wip :unit \"LL\" :reason \"leaseLost\" :committed 0)"

fn fixture -> String
  (str (good1) "\n" (tornCut) "\n" (good2) "\n" (tornWip) "\n\n" "(:escalate :unit X :why \"<html>" "\n" "  <head>" "\n" "</html>\")" "\n" (good1) "\n")

fn ! scratch name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/journalTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! runTests -> Bool
  (let [(sc (scanRows0))
        (rows (pairFirst sc))
        (bad (pairSecond sc))
        (p (scratch "j.asn"))
        (q (cj/quarantinePath p))
        (_ (fileWrite p (stringToBytes (str (good1) "\n" (tornCut)))))
        (a1 (cj/appendRow! p "(:t :unit \"A\" :to ready)"))
        (a2 (cj/appendRow! p (str "(:escalate :unit \"B\" :why \"<html>\n  <head>\r\n</html>\")")))
        (a3 (cj/appendRow! p "(:t :unit \"C\" :why \"cut"))
        (written (resultOr (fileReadString p) ""))
        (wl (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines written)))
        (_ (fileWrite p (stringToBytes (str (fixture)))))
        (r1 (cj/repair! p 77))
        (r2 (cj/repair! p 78))
        (after (resultOr (fileReadString p) ""))
        (qtext (resultOr (fileReadString q) ""))
        (_ (pathRemove p))
        (_ (pathRemove q))]
    (do (assert (= (listLength rows) 3) (str "fixture: 3 good rows survive, got " (listLength rows)))
        (assert (= (listLength bad) 5) (str "fixture: 5 torn lines (cut, wip, 3 lines of one multi-line escalate) are quarantined, got " (listLength bad)))
        (assert (= (pairFirst (optionOr (listGet bad 0) (pair 0 ""))) (+ (stringLength (good1)) 1)) "the first torn row carries its byte offset")
        (assert (cj/rowOk? (good2)) "a verdict holding unbalanced parens inside a string is a good row")
        (assert (not (cj/rowOk? (tornCut))) "a row with a second row glued on is torn")
        (assert (not (cj/rowOk? "(:t :x")) "an open form is torn")
        (assert (not (cj/rowOk? "(:t :x \"open)")) "an open string is torn")
        (assert (cj/rowOk? "(:a)") "the smallest row is good")
        (assert (and (ok? a1) (and (ok? a2) (ok? a3))) "appends succeed and sync")
        (assert (= (listLength wl) 5) (str "a torn tail does not swallow the next row: good, the tear, then 3 appended rows, got " (listLength wl)))
        (assert (= (listGet wl 2) (some "(:t :unit \"A\" :to ready)")) "the appended row is one whole line")
        (assert (not (stringContains? (optionOr (listGet wl 3) "") "\r")) "raw newlines inside a row become spaces")
        (assert (stringStartsWith? (optionOr (listGet wl 4) "") "(:journalMalformed :row ") "an unbalanced row is kept as a malformed row, not dropped")
        (assert (= (cj/tolerant written) (list (good1) "(:t :unit \"A\" :to ready)" (optionOr (listGet wl 3) "") (optionOr (listGet wl 4) ""))) "the tolerant reader keeps every good row and drops only the tear")
        (assert (= (resultOr r1 -1) 5) "repair quarantines the 5 torn lines")
        (assert (= (resultOr r2 -1) 0) "a second repair over the same file adds nothing")
        (assert (stringContains? qtext ":torn :offset ") "the side file holds the torn rows with offsets")
        (assert (stringContains? after "(:journalRepair :torn 5 :new 5 :first ") "one loud journalRepair row is journalled")
        (assert (= (listLength (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:journalRepair ")) (stringLines after))) 1) "only one journalRepair row for two repairs")
        true))

fn scanRows0 -> (Pair (List String) (List (Pair Int64 String)))
  (cj/scanRows (fixture))
