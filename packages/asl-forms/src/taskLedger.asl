(module asl-forms/taskLedger :x [taskStates taskIssues taskFieldIssue knownState? valText moveAllowed? journalRel] :i [(asl-syntax/asl/asn :a asn)])

fn taskStates -> (List String)
  (list "open" "claimed" "writing" "review" "landed" "closedUnmerged" "superseded" "parked")

fn knownState? s: String -> Bool
  (listContains? (taskStates) s)

fn keyName k: String -> String
  (if (stringStartsWith? k ":") (optionOr (stringSlice k 1 (stringLength k)) "") k)

fn valText v: asn/AsnValue -> String
  (match v ((asn/asnStr _) (optionOr (asn/asnStringValue v) "")) ((asn/asnSym name) name) ((asn/asnKw name) name) ((asn/asnNil) "") (_ (asn/asnWrite v)))

fn fieldOf fs: (List asn/AsnField) name: String -> String
  (match (listHead (filter (fn [(f asn/AsnField)] -> Bool (= (keyName f.key) name)) fs))
    ((some f) (valText f.val))
    ((none) ""))

fn anyOf fs: (List asn/AsnField) names: (List String) -> String
  (match (listHead names)
    ((none) "")
    ((some n) (let [(t (fieldOf fs n))] (if (stringEmpty? t) (anyOf fs (optionOr (listTail names) (list))) t))))

fn missing label: String t: String -> (List String)
  (if (stringEmpty? t) (list (str "missing " label)) (list))

fn stateIssue s: String -> (List String)
  (if (or (stringEmpty? s) (knownState? s)) (list) (list (str "unknown state " s)))

fn taskIssues fs: (List asn/AsnField) -> (List String)
  (listAppend
    (listAppend (missing ":id" (fieldOf fs "id")) (missing ":what or :do" (anyOf fs (list "what" "do"))))
    (listAppend (listAppend (missing ":why or :src" (anyOf fs (list "why" "src"))) (missing ":p" (fieldOf fs "p")))
      (listAppend (missing ":state" (fieldOf fs "state")) (stateIssue (fieldOf fs "state")))))

fn taskFieldIssue field: String t: String -> (List String)
  (cond
    ((= field "state") (if (knownState? t) (list) (list (str "unknown state " t))))
    ((listContains? (list "id" "what" "do" "why" "src" "p") field) (missing (str ":" field) t))
    (else (list)))

fn terminalState? s: String -> Bool
  (listContains? (list "landed" "closedUnmerged" "superseded") s)

fn moveAllowed? from: String to: String -> Bool
  (cond
    ((terminalState? from) false)
    ((= from "open") (listContains? (list "claimed" "landed" "superseded" "parked") to))
    ((= from "claimed") (listContains? (list "writing" "superseded" "parked") to))
    ((= from "writing") (listContains? (list "review" "superseded" "parked") to))
    ((= from "review") (listContains? (list "landed" "closedUnmerged" "superseded" "parked") to))
    ((= from "parked") (listContains? (list "open" "superseded") to))
    (else false))

fn journalRel rel: String -> String
  (if (stringEndsWith? rel ".asn")
    (str (optionOr (stringSlice rel 0 (- (stringLength rel) 4)) rel) ".journal.asn")
    (str rel ".journal.asn"))
