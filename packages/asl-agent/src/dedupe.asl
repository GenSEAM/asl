(module aslAgent/dedupe
  :x [replyOfGot sameReplyStreak breakerCap witnessForm witnessSig freshEpoch freshLooks freshTranscript withWitness hasWitness]
  :i [(aslAgent/core :a c) (aslAgent/context :a ctx) (asl-json/json :a j)])

; (:m :ref LEON-CONTEXT-DEDUPE :do "third identical reply with nothing written is where a model stops learning from the transcript; the cap is the limitCycle rule's 3")
fn breakerCap -> Int64
  3

fn entryStr e: j/Json k: String -> String
  (match (ctx/jget e k) ((some v) (ctx/pyStr v)) ((none) ""))

fn withoutId line: String -> String
  (if (stringStartsWith? line "(:receipt :id \"")
    (match (stringIndexOf line "\" :op \"") ((some k) (c/sliceOf line (+ k 1) (stringLength line))) ((none) line))
    line)

; (:m :do "the model's own reply inside a stored turn text: everything before the first receipt line")
fn replyOfGot got: String -> String
  (stringTrim (match (stringIndexOf got "\n(:receipt ") ((some k) (c/sliceOf got 0 k)) ((none) (if (stringStartsWith? got "(:receipt ") "" got))))

; (:m :do "the receipt lines of a stored turn text with each call id removed, so two calls with the same args and output compare equal")
fn seenOfGot got: String -> String
  (stringJoin (map withoutId (filter (fn [l] (stringStartsWith? l "(:receipt ")) (stringSplit got "\n"))) "\n")

fn beforeContent line: String -> String
  (match (stringIndexOf line " :content ") ((some k) (c/sliceOf line 0 k)) ((none) line))

; (:m :ref LEON-WITNESS-KEY :do "what a turn did, independent of its wording: each receipt's op, status and args with the call id and the :content body removed; a reply that ran no op falls back to its own text, so the key is empty only for a silent reply")
fn turnKey got: String -> String
  (let [acts (stringJoin (map (fn [l] (beforeContent (withoutId l))) (filter (fn [l] (stringStartsWith? l "(:receipt ")) (stringSplit got "\n"))) "\n")]
    (if (stringEmpty? acts) (replyOfGot got) acts))

fn turnSig e: j/Json -> String
  (turnKey (entryStr e "got"))

fn leadWhile keep: (fn [j/Json] -> Bool) xs: (List j/Json) -> (List j/Json)
  (match (listHead xs)
    ((none) (list))
    ((some x) (if (keep x) (cons x (leadWhile keep (listDrop xs 1))) (list))))

fn quietTurn? e: j/Json -> Bool
  (= (entryStr e "wrote") "0")

; (:m :ref LEON-WITNESS-KEY :do "how many turns in a row, this one included, did the same ops with the same args and persisted nothing, whatever the reply wording (0 fires in 11225 turns when the key was the reply text); a turn with no ops and no text counts 0 so a silent model is left to the malformed-reply stop")
fn sameReplyStreak history: (List j/Json) current: j/Json -> Int64
  (let [key (turnKey (entryStr current "got"))]
    (if (or (stringEmpty? key) (not (quietTurn? current)))
      0
      (+ 1 (listLength (leadWhile (fn [e] (and (quietTurn? e) (= (turnKey (entryStr e "got")) key))) (listReverse history))))))

fn clipTo s: String n: Int64 -> String
  (if (> (stringLength s) n) (str (c/sliceOf s 0 n) "...") s)

; (:m :do "a short stable signature of the repeated reply and what it saw")
fn witnessSig current: j/Json -> String
  (c/sliceOf (bytesSha256 (stringToBytes (turnSig current))) 0 12)

; (:m :ref LEON-CONTEXT-DEDUPE :do "the artefact that replaces the transcript at the third repeat: what was tried, what came back, the signature; the next turn starts from the brief and this, with no model or role knowledge, and no other history")
fn witnessForm current: j/Json times: Int64 -> String
  (let [seen (seenOfGot (entryStr current "got"))]
    (str "(:witness :times " (stringFromInt64 times) " :turn " (entryStr current "turn")
      " :tried \"" (c/escapeAsn (clipTo (replyOfGot (entryStr current "got")) 400))
      "\" :seen \"" (c/escapeAsn (clipTo seen 600))
      "\" :sig \"" (witnessSig current) "\" :do \"the same reply repeated and nothing changed; try a different step, or escalate naming what is missing\")"))

fn hasWitness e: j/Json -> Bool
  (not (stringEmpty? (entryStr e "witness")))

fn withWitness e: j/Json w: String -> j/Json
  (match e
    ((j/jobj fields) (j/jobj (listAppend fields (list (pair "witness" (j/jstr w))))))
    (_ e))

fn freshLooks history: (List j/Json) -> Int64
  (listLength (filter hasWitness history))

; (:m :ref LEON-CONTEXT-DEDUPE :do "the turns after the latest witness: the transcript of the fresh context; older turns stay in the history for the gates and counters that read it, never in the prompt")
fn freshEpoch history: (List j/Json) -> (Pair (List j/Json) (List j/Json))
  (let [rev (listReverse history)
        recent (leadWhile (fn [e] (not (hasWitness e))) rev)
        n (listLength recent)
        cut (- (listLength history) n)]
    (pair (optionOr (listSlice history 0 cut) (list)) (listReverse recent)))

; (:m :do "the latest witness, or empty when the run never took a fresh look")
fn freshTranscript history: (List j/Json) -> String
  (match (listHead (filter hasWitness (listReverse history)))
    ((some e) (entryStr e "witness"))
    ((none) ""))
