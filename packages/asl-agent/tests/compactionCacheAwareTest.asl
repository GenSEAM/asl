(module aslAgent/tests/compactionCacheAwareTest
  :x [runTests]
  :i [(aslAgent/context :a ctx) (asl-json/json :a j)])

; (:m :ref COMPACTION-CACHE-AWARE :do "the cascade principle as a gate: a 60-turn write unit keeps the prompt head (Task, early turns) byte-identical across every compaction cut, the frozen summary is a pinned head that drops from its tail and never the front, a kept turn's bytes survive the cut, and the cut is late and rare. Red on base: contextCompactStep 4 re-renders the kept window at the first fill and renderTranscriptKept front-drops past maxOlderLines")
fn histTurn n: Int64 -> j/Json
  (j/jobj
    (list
      (pair "turn" (j/jint n))
      (pair "sent" (j/jstr (str "sent-" (stringFromInt64 n))))
      (pair "got" (j/jstr (stringJoin (map (fn [i] (str "line " (stringFromInt64 i) " of turn " (stringFromInt64 n) " ")) (range 0 120)) "")))
      (pair "ops" (j/jstr "write"))
      (pair "files" (j/jstr "src/x.asl"))
      (pair "gates" (j/jstr "1/1 green"))
      (pair "wrote" (j/jstr "1"))))

fn history n: Int64 -> (List j/Json)
  (map histTurn (range 1 (+ n 1)))

fn grown n: Int64 -> (List j/Json)
  (fold (fn [acc h] (ctx/freezeTranscriptHistory (listAppend acc (list h)) 8 300 100 4000)) (list) (history n))

fn renderOf hist: (List j/Json) -> String
  (ctx/renderTranscriptKept hist 8 300 10 100 4000)

fn frozenPartOf text: String -> String
  (match (stringIndexOf text "(:turn ")
    ((some k) (optionOr (stringSlice text 0 k) ""))
    ((none) text))

fn hasSummary text: String turn: Int64 -> Bool
  (stringContains? text (str "(:turnSummary :turn " (stringFromInt64 turn) " "))

fn hasWhole text: String turn: Int64 -> Bool
  (stringContains? text (str "(:turn " (stringFromInt64 turn) " :sent "))

fn largeKept n: Int64 -> Int64
  (let [lines (filter (fn [l] (stringStartsWith? l "(:turn ")) (stringSplit (renderOf (grown n)) "\n"))
        kept (optionOr (listSlice lines 0 (- (listLength lines) 1)) (list))]
    (listLength (filter (fn [l] (> (stringLength l) 1000)) kept)))

fn headStable c: Int64 -> Bool
  (stringStartsWith? (renderOf (grown c)) (frozenPartOf (renderOf (grown (- c 1)))))

fn allHeadsStable -> Bool
  (listAll? headStable (list 16 24 32 40 48 56))

fn ! runTests -> Bool
  (let [r60 (renderOf (grown 60))
        r9 (renderOf (grown 9))]
    (do
      (assert (hasSummary r60 1) "at 60 turns the first summary line is still present: the drop never removes the head")
      (assert (not (hasSummary r60 11)) "turn 11 is past the 10 pinned survivors and is dropped from the tail of the older section")
      (assert (not (hasSummary r60 48)) "turn 48 is dropped too, just before the live window (the cut is at 48)")
      (assert (hasWhole r60 49) "turn 49 is the oldest whole turn still in the live window")
      (assert (allHeadsStable) "the frozen head is byte-identical across every compaction cut: no front drop, only a batched append at the boundary")
      (assert (= (largeKept 9) (- (ctx/contextCompactStep) 1)) (str "at the first fill no kept turn is re-rendered: step-1 keep a latest-cap rendering, got " (stringFromInt64 (largeKept 9))))
      (assert (stringContains? r9 "(:turn 1 :sent ") "at the first fill turn 1 is still a whole turn, not summarised")
      (assert (>= (ctx/contextCompactStep) 8) (str "contextCompactStep is late and rare, got " (stringFromInt64 (ctx/contextCompactStep))))
      (assert (= (ctx/compactionCut 20 8 (ctx/contextCompactStep)) 8) "the cut does not move at turn 20 (it moves at 16 and 24), unlike the old step-4 boundary at 20")
      true))
