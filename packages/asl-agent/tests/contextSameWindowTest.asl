(module aslAgent/tests/contextSameWindowTest
  :x [runTests]
  :i [(aslAgent/context :a ctx) (asl-json/json :a j)])

fn readGot id: String -> String
  (str "(:step :op \"read\" :file \"subject.txt\")\n(:receipt :id \"" id "\" :op \"read\" :status :ok :file \"subject.txt\" :content \"alpha body of the file\")")

fn entry turn: Int64 got: String -> j/Json
  (j/jobj (list (pair "turn" (j/jint turn)) (pair "sent" (j/jstr "Task: t")) (pair "got" (j/jstr got))
    (pair "ops" (j/jstr "read")) (pair "files" (j/jstr "")) (pair "gates" (j/jstr "")) (pair "wrote" (j/jstr "0"))))

fn grow keep: Int64 history: (List j/Json) h: j/Json -> (List j/Json)
  (ctx/freezeTranscriptHistory (listAppend history (list h)) keep 1500 20000 20000)

fn runW keep: Int64 n: Int64 -> String
  (let [h (fold (fn [acc t] (grow keep acc (entry t (if (or (= t 1) (= t n)) (readGot (str "r" (stringFromInt64 t))) "(:step :op \"note\")")))) (list) (range 1 (+ n 1)))]
    (ctx/renderTranscriptKept h keep 1500 50 20000 20000))

fn occ text: String needle: String -> Int64
  (- (listLength (stringSplit text needle)) 1)

fn ! runTests -> Bool
  (let [near (runW 8 3)
        far (runW 2 30)]
    (do
      (assert (stringContains? near "(:same :turn 1)") "reread inside the kept window is a (:same :turn 1) marker")
      (assert (= (occ near "alpha body of the file") 1) "inside the window the body is shown once")
      (assert (not (stringContains? far "(:same :turn 1)")) "reread after turn 1 left the kept window carries no marker")
      (assert (>= (occ far "alpha body of the file") 1) "after the cut the reread returns the full body")
      true))
