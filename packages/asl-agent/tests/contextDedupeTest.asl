(module aslAgent/tests/contextDedupeTest
  :x [runTests]
  :i [(aslAgent/core :a c) (aslAgent/context :a ctx) (aslAgent/dedupe :a dd) (asl-json/json :a j)])

; (:m :ref LEON-CONTEXT-DEDUPE :do "a gitLog resent for five turns keeps one full receipt and four (:same :as turnN) markers, older receipts clip to head, tail and a digest, three identical replies swap the transcript for the witness, and a turn's rendering is a byte prefix of the next turn's")
fn logBody -> String
  (stringJoin (map (fn [i] (str "commit " (stringFromInt64 i) "abcdef0123456789\\nAuthor: x\\nDate: d\\n\\n    change number " (stringFromInt64 i) " of the log")) (range 0 40)) "\\n")

fn logGot id: String -> String
  (str "(:step :op \"gitLog\" :path \".\" :limit 20)\n(:receipt :id \"" id "\" :op \"gitLog\" :status :ok :path \".\" :content \"" (logBody) "\")")

fn entry turn: Int64 got: String -> j/Json
  (j/jobj (list (pair "turn" (j/jint turn)) (pair "sent" (j/jstr "Task: t")) (pair "got" (j/jstr got))
    (pair "ops" (j/jstr "gitLog")) (pair "files" (j/jstr "")) (pair "gates" (j/jstr "")) (pair "wrote" (j/jstr "0"))))

fn grow history: (List j/Json) h: j/Json -> (List j/Json)
  (ctx/freezeTranscriptHistory (listAppend history (list h)) 8 1500 20000 20000)

fn render history: (List j/Json) -> String
  (ctx/renderTranscriptKept history 8 1500 50 20000 20000)

fn logRun n: Int64 -> (List j/Json)
  (fold (fn [acc t] (grow acc (entry t (logGot (str "g" (stringFromInt64 t)))))) (list) (range 1 (+ n 1)))

fn occurrences text: String needle: String -> Int64
  (- (listLength (stringSplit text needle)) 1)

fn tokens s: String -> Int64
  (/ (stringLength s) 4)

fn ! loopSource! -> String
  (resultOr (fileReadString "asl/packages/asl-agent/src/main.asl") "")

fn ! runTests -> Bool
  (let [src (loopSource!)
        h5 (logRun 5)
        h6 (logRun 6)
        out5 (render h5)
        raw5 (stringJoin (map (fn [t] (logGot (str "g" (stringFromInt64 t)))) (range 1 6)) "\n")
        mark "(:same :as turn1)"
        same (j/jobj (list (pair "turn" (j/jint 9)) (pair "got" (j/jstr "reply one\n(:receipt :id \"a\" :op \"gitLog\" :status :ok :content \"x\")"))))
        three (fn [t] (entry t "(:step :op \"read\" :file \"subject.txt\")\n(:receipt :id \"r1\" :op \"read\" :status :ok :file \"subject.txt\" :content \"a\")"))
        worded (fn [t w] (entry t (str w "\n(:step :op \"read\" :file \"subject.txt\")\n(:receipt :id \"w" (stringFromInt64 t) "\" :op \"read\" :status :ok :file \"subject.txt\" :content \"a\")")))
        wordedHist (list (worded 1 "I will read the file") (worded 2 "Let me look at subject.txt once more"))
        wordedCur (worded 3 "Reading subject.txt to see what to change")
        otherArgs (entry 2 "again\n(:receipt :id \"o\" :op \"read\" :status :ok :file \"other.txt\" :content \"a\")")
        hist3 (list (three 1) (three 2))
        cur (three 3)
        witness (dd/witnessForm cur 3)
        withW (listAppend hist3 (list (dd/withWitness cur witness)))
        longGot (stringJoin (map (fn [i] (str "line " (stringFromInt64 i) " of a long receipt")) (range 0 300)) "\n")
        clipped (ctx/renderTranscriptKept (list (entry 1 longGot) (entry 2 "(:step :op \"read\")") (entry 3 "(:step :op \"read\")")) 1 1500 50 1500 1500)
        bigLog (logGot "big")
        bigHist (ctx/freezeTranscriptHistory (list (entry 1 bigLog) (entry 2 bigLog)) 8 100 100 1000)
        bigOut (ctx/renderTranscriptKept bigHist 8 100 50 100 1000)
        _ (eprintln (str "dedupe tokens: five gitLog turns " (stringFromInt64 (tokens raw5)) " raw, " (stringFromInt64 (tokens out5)) " rendered"))]
    (do
      (assert (= (occurrences out5 "commit 39abcdef0123456789") 1) (str "one full gitLog copy among five turns, got " (stringFromInt64 (occurrences out5 "commit 39abcdef0123456789"))))
      (assert (= (occurrences out5 "(:same :as turn1)") 4) "four markers name turn 1")
      (assert (< (* 3 (tokens out5)) (tokens raw5)) "the five turns cost under a third of the raw receipts")
      (assert (stringStartsWith? (render h6) out5) "the rendering of five turns is a byte prefix of the rendering of six")
      (assert (stringStartsWith? (render (logRun 7)) (render h6)) "and six is a prefix of seven")
      (assert (not (stringContains? out5 (c/escapeAsn "(:receipt :id \"g2\" :op \"gitLog\" :status :ok :path \".\" :content \"commit"))) "a repeat receipt never carries its content")
      (assert (stringContains? out5 (c/escapeAsn "(:receipt :id \"g2\" :op \"gitLog\" :status :ok :content (:same :as turn1))")) "the marker keeps the receipt's own id and op")
      (assert (stringContains? clipped "more bytes clipped, digest ") "an old long receipt names its digest and the journal turn")
      (assert (and (stringContains? clipped "line 0 of") (stringContains? clipped "line 299 of")) "clipped to head and tail")
      (assert (stringContains? bigOut "more bytes clipped, digest ") "a large gitLog is clipped in its first kept rendering")
      (assert (stringContains? bigOut "(:same :as turn1)") "a large receipt clipped in its earlier rendering is still deduped on a repeat by its stored content digest")
      (assert (= (dd/sameReplyStreak hist3 cur) 3) "the third identical reply with nothing written is streak 3")
      (assert (= (dd/sameReplyStreak (list (three 1) (entry 2 "(:step :op \"tree\")")) cur) 1) "a different reply between breaks the streak")
      (assert (= (dd/sameReplyStreak wordedHist wordedCur) 3) "three replies with the same op and args but different wording are streak 3")
      (assert (= (dd/sameReplyStreak (list (worded 1 "a") otherArgs) wordedCur) 1) "a different file in between breaks the streak")
      (assert (= (dd/witnessSig wordedCur) (dd/witnessSig (worded 4 "yet another phrasing"))) "the witness signature ignores wording and call ids")
      (assert (stringContains? witness "(:witness :times 3 :turn 3 :tried \"(:step :op \\\"read\\\" :file \\\"subject.txt\\\")\" :seen \"") "the witness names what was tried and seen")
      (assert (stringContains? witness " :sig \"") "the witness carries a signature")
      (assert (not (stringContains? witness ":id \\\"r1")) "the witness leaves out call ids")
      (assert (= (dd/freshTranscript withW) witness) "the fresh context starts from the witness")
      (assert (listEmpty? (pairSecond (dd/freshEpoch withW))) "no turn of the old transcript follows the witness")
      (assert (= (dd/freshLooks withW) 1) "one fresh look taken")
      (assert (and (stringContains? src "dd/sameReplyStreak") (and (stringContains? src "dd/freshTranscript") (stringContains? src "dd/freshEpoch"))) "the live loop reads the streak, the witness and the epoch")
      (assert (and (stringContains? src ":signal :\" (if breakerFire \"freshLook\"") (stringContains? src "breakerStop")) "the live loop journals the fresh look and stops on a second streak")
      true))
