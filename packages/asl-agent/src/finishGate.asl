(module aslAgent/finishGate
  :x [Hunk hunkOf LogEntry logOf GateRun gateRunOf FnUse fnUseOf Facts factsOf finishRow briefAtoms atomTokens atomsUndone noEditOrUnrun redBeforeMissing outsideOwns unwired checkFails finishBlocks])

; (:m :ref LEON-FINISH-GATE :do "pure finish checks over a session's facts, each returning finishBlock rows with kind, why and fix or none; they mirror the defect kinds found at review on node2 in 48 h (leonLoss-20261126.asn :miss rows); the loop builds Facts and calls finishBlocks, nothing here reads the disk or runs a process")
enum Hunk
  (hunkOf path: String added: String removed: String)

; (:m :do "op is edit or read or gate or note; seq orders entries of one session")
enum LogEntry
  (logOf seq: Int64 op: String path: String)

; (:m :do "reverted marks a run with the change reverted (the red-before run)")
enum GateRun
  (gateRunOf seq: Int64 cmd: String exit: Int64 asserts: Int64 reverted: Bool)

; (:m :do "callers counts uses outside tests, from the unwired check (gateIntegrity unwiredFnsFor, (:observe :dim callers))")
enum FnUse
  (fnUseOf name: String path: String exported: Bool callers: Int64)

enum Facts
  (factsOf brief: String owns: (List String) diff: (List Hunk) log: (List LogEntry) gates: (List GateRun) gateCmds: (List String) newFns: (List FnUse) checkExit: Int64 checkOut: String)

fn quoteSafe s: String -> String
  (stringReplace (stringReplace s "\"" "'") "\n" " ")

fn finishRow kind: String why: String fix: String -> String
  (str "(:finishBlock :kind " kind " :why \"" (quoteSafe why) "\" :fix \"" (quoteSafe fix) "\")")

fn cutText s: String n: Int64 -> String
  (optionOr (stringSlice s 0 (min n (stringLength s))) "")

fn digitsOnly? s: String -> Bool
  (and (> (stringLength s) 0)
    (match (stringToInt64 s) ((some _) true) ((none) false)))

; (:m :do "position after the list marker of an item line, or none")
fn itemStart line: String -> (Option Int64)
  (cond
    ((or (stringStartsWith? line "- ") (stringStartsWith? line "* ")) (some 2))
    (else
      (let [dot (stringIndexOf line ". ")
            paren (stringIndexOf line ") ")
            at (match dot ((some i) (some i)) ((none) paren))]
        (match at
          ((some i) (if (and (> i 0) (and (<= i 3) (digitsOnly? (cut line 0 i)))) (some (+ i 2)) (none)))
          ((none) (none))))))

fn cut s: String a: Int64 b: Int64 -> String
  (optionOr (stringSlice s a b) "")

fn oddParts parts: (List String) -> (List String)
  (let [rest (listDrop parts 1)]
    (if (listEmpty? rest) (list)
      (cons (optionOr (listHead rest) "") (oddParts (listDrop rest 1)))))

; (:m :do "the quoted strings of a (:do ('a' 'b')) entry")
fn doStrings text: String -> (List String)
  (match (stringIndexOf text ":do (")
    ((none) (list))
    ((some i)
      (let [rest (cut text (+ i 5) (stringLength text))
            end (match (stringIndexOf rest "\")") ((some e) (+ e 1)) ((none) (stringLength rest)))
            seg (cut rest 0 end)]
        (filter (fn [s] (not (stringEmpty? (stringTrim s)))) (oddParts (stringSplit seg "\""))))))

; (:m :do "the intent atoms of a brief: list items, then (:do (...)) strings")
fn briefAtoms brief: String -> (List String)
  (let [items (fold (fn [acc raw]
                (let [line (stringTrim raw)]
                  (match (itemStart line)
                    ((some k) (listAppend acc (list (stringTrim (cut line k (stringLength line))))))
                    ((none) acc))))
                (list) (stringLines brief))]
    (listAppend items (doStrings brief)))

fn wordSeps -> (List String)
  (list "\n" "\t" "(" ")" "[" "]" "{" "}" "," ";" "\"" "'" "`")

fn trimTail w: String -> String
  (if (and (> (stringLength w) 1) (or (stringEndsWith? w ".") (stringEndsWith? w ":")))
    (trimTail (cut w 0 (- (stringLength w) 1)))
    w)

fn citedName? w: String -> Bool
  (let [inner (cut w 1 (stringLength w))]
    (or (stringContains? w "/")
      (or (and (stringStartsWith? w ":") (>= (stringLength w) 4))
        (or (stringEndsWith? w ".asl") (or (stringEndsWith? w ".asn")
          (or (stringEndsWith? w "!") (or (stringEndsWith? w "?")
            (or (!= inner (stringLower inner))
              (and (stringContains? w "-") (= w (stringUpper w)))))))))))

; (:m :do "names, paths, keywords and ids a brief atom cites, in the atom's own spelling")
fn atomTokens atom: String -> (List String)
  (filter (fn [w] (and (>= (stringLength w) 4) (citedName? w)))
    (map trimTail (stringSplit (fold (fn [acc sep] (stringReplace acc sep " ")) atom (wordSeps)) " ")))

fn hunkHay hunks: (List Hunk) -> String
  (stringLower (stringJoin (map (fn [h] (match h ((hunkOf p a r) (str p "\n" a "\n" r)))) hunks) "\n"))

fn hunkPaths hunks: (List Hunk) -> (List String)
  (map (fn [h] (match h ((hunkOf p _ _) p))) hunks)

fn gateNamed? atom: String gates: (List GateRun) -> Bool
  (listAny? (fn [g]
    (match g ((gateRunOf _ cmd _ _ _)
      (or (and (not (stringEmpty? cmd)) (stringContains? atom cmd))
        (listAny? (fn [t] (and (stringContains? t "Test") (stringContains? cmd t))) (atomTokens atom))))))
    gates)

; (:m :do "an atom with a cited name that no hunk carries and no gate run names is undone")
fn atomsUndone brief: String diff: (List Hunk) gates: (List GateRun) -> (List String)
  (if (listEmpty? diff) (list)
    (let [hay (hunkHay diff)]
      (map (fn [atom] (finishRow "atomsUndone" (str "intent atom has no hunk and names no gate: " (cutText atom 160)) "make the change the atom asks for, or name the gate that proves it; then note the hunk"))
        (filter (fn [atom]
          (let [toks (atomTokens atom)]
            (and (not (listEmpty? toks))
              (and (not (listAny? (fn [t] (stringContains? hay (stringLower t))) toks))
                (not (gateNamed? atom gates))))))
          (briefAtoms brief)))))

fn maxSeq xs: (List Int64) -> Int64
  (fold (fn [a b] (max a b)) 0 xs)

fn plainRuns gates: (List GateRun) -> (List GateRun)
  (filter (fn [g] (match g ((gateRunOf _ _ _ _ reverted) (not reverted)))) gates)

fn revertedRuns gates: (List GateRun) -> (List GateRun)
  (filter (fn [g] (match g ((gateRunOf _ _ _ _ reverted) reverted))) gates)

; (:m :do "an empty diff, or no run of a gate command after the last edit of a changed file; a session that declared no gate and ran none has no run to ask for, so it is not blocked for one")
fn noEditOrUnrun diff: (List Hunk) log: (List LogEntry) gates: (List GateRun) gateCmds: (List String) -> (List String)
  (if (listEmpty? diff)
    (list (finishRow "noEditOrUnrun" "empty diff: the session changed no file" "make the edit the brief asks for, then run the gate"))
    (if (and (listEmpty? gateCmds) (listEmpty? (plainRuns gates))) (list)
    (let [paths (hunkPaths diff)
          lastEdit (maxSeq (map (fn [e] (match e ((logOf s op p) (if (and (= op "edit") (listContains? paths p)) s 0)))) log))
          after (filter (fn [g] (match g ((gateRunOf s cmd _ _ _) (and (> s lastEdit) (or (listEmpty? gateCmds) (listContains? gateCmds cmd)))))) (plainRuns gates))]
      (if (listEmpty? after)
        (list (finishRow "noEditOrUnrun" (str "no gate run after the last edit (seq " (stringFromInt64 lastEdit) ")") "run the unit gate again on the final tree"))
        (list)))))

; (:m :do "a gate run with the change reverted must exist and be red")
fn redBeforeMissing diff: (List Hunk) gates: (List GateRun) -> (List String)
  (if (or (listEmpty? diff) (listEmpty? (plainRuns gates))) (list)
    (let [rev (revertedRuns gates)
          red (filter (fn [g] (match g ((gateRunOf _ _ exit _ _) (!= exit 0)))) rev)]
      (cond
        ((listEmpty? rev) (list (finishRow "redBeforeMissing" "the gate was never run with the change reverted" "revert the change, run the gate, see it fail, restore")))
        ((listEmpty? red)
          (list (finishRow "redBeforeMissing"
            (str "the gate passed on base: " (stringJoin (map (fn [g] (match g ((gateRunOf _ cmd _ n _) (str cmd " exit 0 with " (stringFromInt64 n) " executed asserts")))) rev) "; "))
            "assert what the change adds so the gate fails without it")))
        (else (list)))))

fn underOwns? path: String owns: (List String) -> Bool
  (listAny? (fn [o] (or (= path o)
    (stringStartsWith? path (if (stringEndsWith? o "/") o (str o "/"))))) owns)

fn cardPath? path: String -> Bool
  (stringContains? path "/cards/")

; (:m :do "changed paths outside :owns, and generated cards edited instead of appended; no :owns means anywhere")
fn outsideOwns owns: (List String) diff: (List Hunk) -> (List String)
  (let [bad (fold (fn [acc h]
              (match h ((hunkOf p _ r)
                (cond
                  ((and (not (listEmpty? owns)) (not (underOwns? p owns))) (listAppend acc (list (str p " is outside :owns"))))
                  ((and (cardPath? p) (not (stringEmpty? (stringTrim r)))) (listAppend acc (list (str p " card has removed lines, append only"))))
                  (else acc)))))
              (list) diff)]
    (if (listEmpty? bad) (list)
      (list (finishRow "outsideOwns" (stringJoin bad "; ") "revert those hunks; add rows to a card, never regenerate it"))))

; (:m :do "new fns nothing but tests call; an export the brief names word for word is the asked API")
fn unwired brief: String fns: (List FnUse) -> (List String)
  (let [bad (filter (fn [f] (match f ((fnUseOf name _ _ callers) (and (= callers 0) (not (stringContains? brief name)))))) fns)]
    (if (listEmpty? bad) (list)
      (list (finishRow "unwired" (str "new fns with no caller outside tests: " (stringJoin (map (fn [f] (match f ((fnUseOf name _ _ _) name))) bad) ", ")) "call them from the code path the brief names, or remove them"))))

; (:m :do "asl check output on the changed files: effects, undeclared symbols, syntax")
fn checkFails exit: Int64 out: String -> (List String)
  (if (= exit 0) (list)
    (let [first (optionOr (listHead (filter (fn [l] (not (stringEmpty? (stringTrim l)))) (stringLines out))) "asl check failed")]
      (list (finishRow "checkFails" (cutText first 200)
        (cond
          ((stringContains? (stringLower out) "effect") "declare the fn with ! when it does I/O")
          ((or (stringContains? (stringLower out) "undeclared") (stringContains? (stringLower out) "unknown")) "use a name from (:query), or declare it")
          (else "fix the reported form"))))))

fn finishBlocks facts: Facts -> (List String)
  (match facts
    ((factsOf brief owns diff log gates gateCmds newFns checkExit checkOut)
      (fold (fn [acc rows] (listAppend acc rows)) (list)
        (list (atomsUndone brief diff gates)
          (noEditOrUnrun diff log gates gateCmds)
          (redBeforeMissing diff gates)
          (outsideOwns owns diff)
          (unwired brief newFns)
          (checkFails checkExit checkOut)))))
