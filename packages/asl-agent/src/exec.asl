(module aslAgent/exec
  :x [Val Receipt ExecEnv ExecOut
      vStr vInt vBool vStrs vPair vNone vRecs
      makeExecEnv aliasedOp fileFormHeads opSynonymNames withNet withGateSame withCreated withRereadCap execOp! execGateOp! sweepRevertBackups! intentReceipt execNoteOp hideHarnessEntries hiddenTouched harnessTouched opWords
      formatOpReceipt formatGateRun gateTail gateOutcome escapeAsn pyStr truthyVal
      opShapes acceptedOpsForMode terminalForms undeclaredAnswer collectProseStrings moduleMismatch!
      recGet recSet serVal serRec kvToVal aslRunner! hiddenEnv! rawRequiredBytes noteMaxChars deliverables]
  :i [(aslAgent/core :a c)
      (aslAgent/aslOps :a o)
      (aslAgent/txn :a t)
      (aslAgent/gitOps :a g)
      (aslAgent/runOps :a r)
      (aslAgent/reply :a rp)
      (aslAgent/plan :a p)
      (aslAgent/claims :a cl)
      (aslAgent/remoteOps :a rr)
      (asl-syntax/core/bytesText :a bt)
      (aslAgent/grounding :a gr)
      (aslAgent/firstError :a fe)])

enum Val
  (vStr text: String)
  (vInt n: Int64)
  (vBool b: Bool)
  (vStrs xs: (List String))
  (vPair first: Int64 second: Int64)
  (vNone)
  (vRecs recs: (List (List (Pair String Val))))

(schema ExecEnv
  (:f root String)
  (:f repoRoot String)
  (:f mode String)
  (:f owns (List String))
  (:f writesPersisted Bool)
  (:f defaultBase String)
  (:f gates (List String))
  (:f effects (List (Pair String String)))
  (:f hiddenRaw String)
  (:f hiddenValues (List (Pair String String)))
  (:f readCap Int64)
  (:f runTimeout Int64)
  (:f deadlineAt (Option Float64))
  (:f session String)
  (:f env (Option (List String)))
  (:f net Bool :default false)
  (:f gateSame (List (List (Pair String Val))) :default (list))
  (:f created (List String) :default (list))
  (:f rereadCap Bool :default false))

(schema ExecOut
  (:f rec (List (Pair String Val)))
  (:f procs r/Procs))

fn makeExecEnv root: String repoRoot: String mode: String owns: (List String) writesPersisted: Bool defaultBase: String gates: (List String) effects: (List (Pair String String)) hiddenRaw: String hiddenValues: (List (Pair String String)) readCap: Int64 runTimeout: Int64 deadlineAt: (Option Float64) session: String env: (Option (List String)) -> ExecEnv
  (ExecEnv :root root :repoRoot repoRoot :mode mode :owns owns :writesPersisted writesPersisted :defaultBase defaultBase
    :gates gates :effects effects :hiddenRaw hiddenRaw :hiddenValues hiddenValues :readCap readCap :runTimeout runTimeout
    :deadlineAt deadlineAt :session session :env env)

; (:m :ref LEON-RUN-HOME-JAIL :do "the unit's :net true, from the run arguments; without it run and manage children have no network beyond loopback")
fn withNet env: ExecEnv net: Bool -> ExecEnv
  (with env :net net)

; (:m :ref LOOP-BASELINE-STORED-GATE :do "the gate verdicts still valid for this turn, one record per gate (cmd exit stdout stderr since): the loop passes them only when the owned tree is the one they were taken on and the turn holds no step that can change it; a gate step answers each gate found here from it, marked :same true :since N, and starts a process only for the others")
fn withGateSame env: ExecEnv recs: (List (List (Pair String Val))) -> ExecEnv
  (with env :gateSame recs)

; (:m :ref EDIT-BY-SYMBOL :do "the paths this session itself created, from the run journal: a whole write of such a file is never refused as a rewrite of an existing one, the model is still building it")
fn withCreated env: ExecEnv paths: (List String) -> ExecEnv
  (with env :created paths)

; (:m :ref LEON-READSTREAK-PIN :do "the read and query cap of the run: set when the repeats since the last write ignored the reread ask, so liveExecOps! refuses further reads and queries and the turn is forced to edit or escalate")
fn withRereadCap env: ExecEnv due: Bool -> ExecEnv
  (with env :rereadCap due)

fn gateSameFor env: ExecEnv cmd: String -> (Option (List (Pair String Val)))
  (listHead (filter (fn [rec] (= (recGet rec "cmd") (some (vStr cmd)))) env.gateSame))

; (:m :adopted NormativeAndEmpiricalAreNotMixed)
fn rawRequiredBytes -> Int64
  400

; (:m :adopted NormativeAndEmpiricalAreNotMixed)
fn noteMaxChars -> Int64
  2400

fn gateTailLines -> Int64
  20

fn gateTailChars -> Int64
  2000

fn gitNoteChars -> Int64
  600

fn deliverables -> (List String)
  (list "findings" "patch" "plan" "verdict")

fn gitOpNames -> (List String)
  (list "gitDiff" "gitLog" "gitShow" "gitStatus")

fn aslOpNames -> (List String)
  (list "write" "edit" "replaceDef" "read" "check" "diff" "flush" "discard" "query" "q" "know" "test" "tree" "fix" "tools" "help" "observe"
        "outline" "intel" "search" "research" "crawl")


fn recGet rec: (List (Pair String Val)) k: String -> (Option Val)
  (match (listHead (filter (fn [p] (= (pairFirst p) k)) rec))
    ((some p) (some (pairSecond p)))
    ((none) (none)))

fn recSet rec: (List (Pair String Val)) k: String v: Val -> (List (Pair String Val))
  (if (listAny? (fn [p] (= (pairFirst p) k)) rec)
    (map (fn [p] (if (= (pairFirst p) k) (pair k v) p)) rec)
    (listAppend rec (list (pair k v))))

fn has? rec: (List (Pair String Val)) k: String -> Bool
  (some? (recGet rec k))

fn vs k: String v: String -> (Pair String Val)
  (pair k (vStr v))

fn serVal v: Val -> String
  (match v
    ((vStr s) (c/serString s))
    ((vInt n) (stringFromInt64 n))
    ((vBool b) (if b "true" "false"))
    ((vStrs xs) (str "(" (stringJoin (map c/serString xs) " ") ")"))
    ((vPair a b) (str "(" (stringFromInt64 a) " " (stringFromInt64 b) ")"))
    ((vNone) "none")
    ((vRecs rs) (str "(" (stringJoin (map serRec rs) " ") ")")))

fn serRec rec: (List (Pair String Val)) -> String
  (str "(r" (c/joinAll (map (fn [p] (str " (" (pairFirst p) " " (serVal (pairSecond p)) ")")) rec)) ")")

fn pyStr v: Val -> String
  (match v
    ((vStr s) s)
    ((vInt n) (stringFromInt64 n))
    ((vBool b) (if b "True" "False"))
    ((vStrs xs) (str "[" (stringJoin (map g/pyRepr xs) ", ") "]"))
    ((vPair a b) (str "[" (stringFromInt64 a) ", " (stringFromInt64 b) "]"))
    ((vNone) "None")
    ((vRecs rs) (str "[" (stringJoin (map (fn [x] "{...}") rs) ", ") "]")))

fn truthyVal v: Val -> Bool
  (match v
    ((vStr s) (not (stringEmpty? s)))
    ((vInt n) (!= n 0))
    ((vBool b) b)
    ((vStrs xs) (not (listEmpty? xs)))
    ((vPair _ _) true)
    ((vNone) false)
    ((vRecs rs) (not (listEmpty? rs))))

fn truthyField rec: (List (Pair String Val)) k: String -> Bool
  (match (recGet rec k) ((some v) (truthyVal v)) ((none) false))

fn notNone rec: (List (Pair String Val)) k: String -> Bool
  (match (recGet rec k) ((some v) (match v ((vNone) false) (_ true))) ((none) false))

fn fieldStr rec: (List (Pair String Val)) k: String dflt: String -> String
  (match (recGet rec k) ((some v) (pyStr v)) ((none) dflt))

; (:m :ref FIX-B3 :do "a repair a write, edit or replaceDef did, in the receipt as :repaired (ROWS :left ()): the note (:repaired ROWS ...) of aslOps.repairNote or indentRepairNote loses its head and gains the wrapping paren")
fn repairedText note: String -> String
  (if (stringStartsWith? note "(:repaired ")
    (str " :repaired (" (optionOr (stringSlice note 11 (stringLength note)) ""))
    (str " :repaired " note))

fn fromAsl v: o/RVal -> Val
  (match v
    ((o/rStr s) (vStr s))
    ((o/rInt n) (vInt n))
    ((o/rBool b) (vBool b))
    ((o/rList xs) (vStrs xs))
    ((o/rPair a b) (vPair a b))
    ((o/rNone) (vNone)))

fn fromTxn v: t/RVal -> Val
  (match v
    ((t/rStr s) (vStr s))
    ((t/rInt n) (vInt n))
    ((t/rBool b) (vBool b))
    ((t/rList xs) (vStrs xs))
    ((t/rNone) (vNone)))

fn fromGit v: g/RVal -> Val
  (match v
    ((g/rStr s) (vStr s))
    ((g/rInt n) (vInt n))
    ((g/rBool b) (vBool b))
    ((g/rNull) (vNone))
    ((g/rPair a b) (vPair a b)))

fn fromRun v: r/RVal -> Val
  (match v
    ((r/rStr s) (vStr s))
    ((r/rInt n) (vInt n))
    ((r/rBool b) (vBool b))
    ((r/rList xs) (vStrs xs)))

fn mapRec rec: (List (Pair String T)) conv: (fn [T] -> Val) -> (List (Pair String Val))
  (map (fn [p] (pair (pairFirst p) (conv (pairSecond p)))) rec)


fn kvToVal v: c/KvVal -> Val
  (match v
    ((c/kvStr s) (vStr s))
    ((c/kvInt d) (match (stringToInt64 d) ((some n) (vInt n)) ((none) (vStr d)))))

fn kvText v: c/KvVal -> String
  (match v ((c/kvStr s) s) ((c/kvInt d) (pyStr (kvToVal (c/kvInt d)))))

fn opGet op: (List (Pair String c/KvVal)) k: String -> (Option c/KvVal)
  (c/dictGet op k)

fn opStr op: (List (Pair String c/KvVal)) k: String dflt: String -> String
  (match (opGet op k) ((some v) (kvText v)) ((none) dflt))

fn opTruthy op: (List (Pair String c/KvVal)) k: String -> Bool
  (match (opGet op k) ((some v) (truthyVal (kvToVal v))) ((none) false))

fn opFirst op: (List (Pair String c/KvVal)) keys: (List String) dflt: String -> String
  (match (listHead (filter (fn [k] (opTruthy op k)) keys))
    ((some k) (opStr op k ""))
    ((none) dflt))

fn opIsStr op: (List (Pair String c/KvVal)) k: String -> Bool
  (match (opGet op k) ((some v) (match v ((c/kvStr _) true) ((c/kvInt _) false))) ((none) true))

fn opVal op: (List (Pair String c/KvVal)) k: String dflt: Val -> Val
  (match (opGet op k) ((some v) (kvToVal v)) ((none) dflt))


fn isCont b: Int64 -> Bool
  (and (>= b 128) (< b 192))

fn cpCount bs: Bytes n: Int64 i: Int64 acc: Int64 -> Int64
  (if (>= i n) acc (cpCount bs n (+ i 1) (if (isCont (bytesGet bs i)) acc (+ acc 1))))

fn cpLen s: String -> Int64
  (let [bs (stringToBytes s)] (cpCount bs (bytesLength bs) 0 0))

fn cpIndex bs: Bytes n: Int64 i: Int64 k: Int64 -> Int64
  (cond
    ((>= i n) n)
    ((isCont (bytesGet bs i)) (cpIndex bs n (+ i 1) k))
    ((<= k 0) i)
    (else (cpIndex bs n (+ i 1) (- k 1))))

fn cpTake s: String k: Int64 -> String
  (let [bs (stringToBytes s)] (c/sliceOf s 0 (cpIndex bs (bytesLength bs) 0 k)))

fn cpTail s: String k: Int64 -> String
  (let [len (cpLen s)
        bs (stringToBytes s)]
    (if (<= len k) s (c/sliceOf s (cpIndex bs (bytesLength bs) 0 (- len k)) (bytesLength bs))))


fn escapeAsn s: String -> String
  (c/escapeAsn s)

fn escVal v: Val -> String
  (match v ((vNone) "") (_ (c/escapeAsn (pyStr v))))

fn escField rec: (List (Pair String Val)) k: String -> String
  (match (recGet rec k) ((some v) (escVal v)) ((none) ""))

fn strItems v: Val -> (List String)
  (match v ((vStrs xs) xs) ((vStr s) (stringChars s)) (_ (list)))

fn quotedList v: Val -> String
  (stringJoin (map (fn [x] (str "\"" (c/escapeAsn x) "\"")) (strItems v)) " ")

fn itemAt v: Val i: Int64 -> String
  (match v
    ((vPair a b) (stringFromInt64 (if (= i 0) a b)))
    ((vStrs xs) (optionOr (listGet xs i) "None"))
    (_ "None"))

fn isStatsRow line: String -> Bool
  (let [t (g/pyStrip line)]
    (or (stringStartsWith? t "(:bench") (or (stringStartsWith? t "(:jobserver") (stringStartsWith? t "(:know"))))

fn gateOutput gate: (List (Pair String Val)) -> String
  (let [out (if (truthyField gate "stdout") (fieldStr gate "stdout" "") "")
        errText (if (truthyField gate "stderr") (fieldStr gate "stderr" "") "")]
    (str out "\n" errText))

; (:m :ref LEON-TOOLS-SMALL :do "a failed gate receipt leads with :firstError, the first ERR_/FAIL/assertion line, and the tail drops trailing stats rows (:bench :jobserver :know) that pushed the error out of the last 20 lines")
fn gateFirstError gate: (List (Pair String Val)) -> String
  (match (fe/firstErrorLine (gateOutput gate))
    ((some l) (str " :firstError \"" (c/escapeAsn l) "\""))
    ((none) ""))

fn gateTail gate: (List (Pair String Val)) -> String
  (let [out (if (truthyField gate "stdout") (fieldStr gate "stdout" "") "")
        errText (if (truthyField gate "stderr") (fieldStr gate "stderr" "") "")
        combined (g/pyStrip (str out "\n" errText))
        ls (filter (fn [l] (not (isStatsRow l))) (g/pySplitLines combined false))
        n (listLength ls)
        last (optionOr (listSlice ls (max 0 (- n (gateTailLines))) n) (list))]
    (cpTail (stringJoin last "\n") (gateTailChars)))

fn gateOutcome gate: (List (Pair String Val)) -> String
  (if (truthyField gate "timeout")
    (str ":timeout true :seconds " (fieldStr gate "seconds" "None"))
    (str ":exit " (fieldStr gate "exit" "None")))

fn formatGateRun gate: (List (Pair String Val)) -> String
  (let [n (if (notNone gate "n") (str ":n " (fieldStr gate "n" "") " ") "")]
    (str "(" n ":cmd \"" (escField gate "cmd") "\" " (gateOutcome gate)
      (if (truthyField gate "same") (str " :same true :since " (fieldStr gate "since" "0")) "")
      (gateFirstError gate)
      " :tail \"" (c/escapeAsn (gateTail gate)) "\")"))

fn capped s: String cap: Int64 cut: Int64 tail: String -> String
  (if (> (cpLen s) cap) (str (cpTake s cut) tail) s)

fn gateRunsOf v: Val -> (List (List (Pair String Val)))
  (match v ((vRecs rs) rs) (_ (list)))

fn formatOpReceipt rec: (List (Pair String Val)) readCap: Int64 -> String
  (let [op (fieldStr rec "op" "")
        isGit (listContains? (gitOpNames) op)
        contentCap (cond
                     ((listContains? (list "read" "outline" "intel") op) (+ readCap 200))
                     (isGit (+ readCap (gitNoteChars)))
                     (else 2000))
        diffCap (if isGit (+ readCap (gitNoteChars)) 2000)
        field (fn [k] (optionOr (recGet rec k) (vNone)))
        parts (list
                (str "(:receipt :id \"" (fieldStr rec "id" "") "\" :op \"" op "\" :status :" (fieldStr rec "status" "ok"))
                (if (truthyField rec "file") (str " :file \"" (escField rec "file") "\"") "")
                (if (truthyField rec "path") (str " :path \"" (escField rec "path") "\"") "")
                (if (truthyField rec "seenTurn") (str " :turn " (fieldStr rec "seenTurn" "")) "")
                (if (notNone rec "totalLines")
                  (str " :lines (" (itemAt (field "lines") 0) " " (itemAt (field "lines") 1) ") :totalLines " (fieldStr rec "totalLines" "")
                    " :totalChars " (fieldStr rec "totalChars" "None"))
                  "")
                (if (truthyField rec "span") (str " :lines (" (itemAt (field "span") 0) " " (itemAt (field "span") 1) ")") "")
                (if (truthyField rec "near") (str " :near (" (itemAt (field "near") 0) " " (itemAt (field "near") 1) ")") "")
                (if (= op "note")
                  (str " :chars " (fieldStr rec "chars" "0") (if (truthyField rec "cap") (str " :cap " (fieldStr rec "cap" "")) ""))
                  "")
                (if (and (= op "intent") (truthyField rec "deliver")) (str " :deliver :" (fieldStr rec "deliver" "")) "")
                (if (notNone rec "content")
                  (str " :content \"" (c/escapeAsn (capped (fieldStr rec "content" "") contentCap contentCap "\n... [truncated]")) "\"")
                  "")
                (if (notNone rec "hits")
                  (str " :hits (" (capped (fieldStr rec "hits" "") 2000 2000 " ... [truncated]") ")")
                  "")
                (if (notNone rec "diff")
                  (str " :diff \"" (c/escapeAsn (capped (fieldStr rec "diff" "") diffCap 2000 "\n... [truncated]")) "\"")
                  "")
                (if (and (not (listContains? (list "write" "edit" "flush") op))
                         (and (truthyField rec "stdout")
                              (and (not (notNone rec "content")) (and (not (notNone rec "hits")) (not (notNone rec "diff"))))))
                  (str " :out \"" (c/escapeAsn (capped (g/pyStrip (fieldStr rec "stdout" "")) 2000 2000 "\n... [truncated]")) "\"")
                  "")
                (if (truthyField rec "owns") (str " :owns (" (quotedList (field "owns")) ")") "")
                (if (truthyField rec "flushed") (str " :flushed (" (quotedList (field "flushed")) ")") "")
                (if (truthyField rec "error") (str " :error :" (lstripColons (fieldStr rec "error" ""))) "")
                (if (truthyField rec "message") (str " :message \"" (escField rec "message") "\"") "")
                (if (truthyField rec "canonical") (str " :canonical \"" (escField rec "canonical") "\"") "")
                (if (truthyField rec "resolvedFrom") (str " :resolvedFrom \"" (escField rec "resolvedFrom") "\"") "")
                (if (truthyField rec "warning") (str " :warning \"" (escField rec "warning") "\"") "")
                (if (notNone rec "line") (str " :line " (fieldStr rec "line" "")) "")
                (if (notNone rec "arrived") (str " :arrived \"" (escField rec "arrived") "\"") "")
                (if (notNone rec "hint") (str " :hint \"" (escField rec "hint") "\"") "")
                (if (truthyField rec "echoed") " :echoed true" "")
                (if (and (truthyField rec "repaired") (listContains? (list "write" "edit" "replaceDef") op))
                  (repairedText (fieldStr rec "repaired" ""))
                  (if (truthyField rec "rawPlace") " :repaired (:raw adjacent)" ""))
                (if (notNone rec "balance") (str " :balance \"" (escField rec "balance") "\"") "")
                (if (truthyField rec "nearest") (str " :nearest \"" (escField rec "nearest") "\"") "")
                (if (truthyField rec "terminal") (str " :terminal (" (quotedList (field "terminal")) ")") "")
                (if (has? rec "red") (str " :rev \"" (escField rec "rev") "\" :red " (if (truthyField rec "red") "true" "false") " :restored " (if (truthyField rec "revertRestored") "true" "false")) "")
                (if (truthyField rec "revertRuns") (str " :revertGates (" (stringJoin (map formatGateRun (gateRunsOf (field "revertRuns"))) " ") ")") "")
                (if (truthyField rec "gateRuns") (str " :gates (" (stringJoin (map formatGateRun (gateRunsOf (field "gateRuns"))) " ") ")") "")
                (if (and (= op "run") (has? rec "exit")) (str " :cmd \"" (escField rec "cmd") "\" :exit " (fieldStr rec "exit" "")) "")
                (if (= op "manage")
                  (str " :action :" (fieldStr rec "action" "") (if (has? rec "exit") (str " :exit " (fieldStr rec "exit" "")) ""))
                  "")
                (if (truthyField rec "restored") (str " :restored (" (quotedList (field "restored")) ")") "")
                ")")]
    (c/joinAll parts))

fn lstripColons s: String -> String
  (if (stringStartsWith? s ":") (lstripColons (c/sliceOf s 1 (stringLength s))) s)


fn opShapes -> (List (Pair String String))
  (list
    (pair "write" "(:step :op \"write\" :file f :content :raw|s)")
    (pair "edit" "(:step :op \"edit\" :file f :old :raw|s :new :raw|s)")
    (pair "replaceDef" "(:step :op \"replaceDef\" :file f :symbol name :content :raw) ; :content is the whole definition from its head line to its last paren, nothing else")
    (pair "read" "(:step :op \"read\" :file f [:symbol name] [:anchor s] [:start n :end m])")
    (pair "query" "(:step :op \"query\" :query s [:in code|text|all] [:limit n])")
    (pair "know" "(:step :op \"know\" :q terms [:budget n]) ; L0/L1 asl-know cards for an intent, a package or a symbol")
    (pair "outline" "(:step :op \"outline\" :file f)")
    (pair "intel" "(:step :op \"intel\" :sub impact [:file f] [:symbol s])")
    (pair "check" "(:step :op \"check\" :file f)")
    (pair "diff" "(:step :op \"diff\")")
    (pair "flush" "(:step :op \"flush\")")
    (pair "discard" "(:step :op \"discard\")")
    (pair "test" "(:step :op \"test\" :file f)")
    (pair "tree" "(:step :op \"tree\" :path p)")
    (pair "fix" "(:step :op \"fix\" :file f)")
    (pair "txn" "(:txn :owns (f ...) ...)")
    (pair "tools" "(:step :op \"tools\")")
    (pair "help" "(:step :op \"help\" :name op)")
    (pair "findings" "(:findings (:claim s :file f))")
    (pair "evidence" "(:evidence (:receipt id [:exit n]))")
    (pair "escalate" "(:escalate :reason s :seen s :tried s)")
    (pair "need" "(:need :ctx path [:symbol s] | :owns path | :time sec)")
    (pair "done" "(:done [:commit s])")
    (pair "gitDiff" "(:step :op \"gitDiff\" :path p :base rev [:start n :end m])")
    (pair "gitLog" "(:step :op \"gitLog\" :path p :limit n [:start n :end m])")
    (pair "gitShow" "(:step :op \"gitShow\" :rev rev :path p [:start n :end m])")
    (pair "gitStatus" "(:step :op \"gitStatus\")")
    (pair "gate" "(:step :op \"gate\" [:n i] [:revert f [:rev r]])")
    (pair "run" "(:step :op \"run\" :argv \"cmd\")")
    (pair "delete" "(:step :op \"delete\" :file f)")
    (pair "manage" "(:step :op \"manage\" :action spawn|poll|tail|send|kill|list :id name [:cmd c] [:text s])")
    (pair "note" "(:step :op \"note\" :text s)")
    (pair "observe" "(:step :op \"observe\" :dim callers|status|coverage|tokenCost|memory|session [:symbol s] [:path p] [:spec p])")
    (pair "search" "(:step :op \"search\" :query s [:limit n])")
    (pair "research" "(:step :op \"research\" :topic s [:depth flash|deep|exhaustive])")
    (pair "crawl" "(:step :op \"crawl\" :url u [:distill text|asn] [:limit n])"))

fn scoutMutating -> (List String)
  (list "write" "edit" "replaceDef" "flush" "discard" "fix" "txn" "gate" "run" "manage" "delete")

fn acceptedOpsForMode mode: String effects: (List (Pair String String)) -> (List String)
  (let [local (map pairFirst (filter (fn [p] (= (pairSecond p) "local")) effects))]
    (cond
      ((= mode "scout") (filter (fn [o] (and (not (listContains? (scoutMutating) o)) (!= o "step"))) local))
      ((= mode "auto") (filter (fn [o] (!= o "step")) local))
      (else (filter (fn [o] (and (!= o "findings") (!= o "step"))) local))))

fn dedupe xs: (List String) -> (List String)
  (listReverse (fold (fn [acc x] (if (listContains? acc x) acc (cons x acc))) (list) xs))

fn terminalForms mode: String -> (List String)
  (if (= mode "auto")
    (dedupe (listAppend (c/terminalForms "implement") (c/terminalForms "scout")))
    (c/terminalForms mode))

fn undeclaredAnswer unknown: String mode: String effects: (List (Pair String String)) -> (List (Pair String Val))
  (let [nearest (c/nearestOp unknown (acceptedOpsForMode mode effects))]
    (if (stringEmpty? nearest)
      (list (pair "terminal" (vStrs (terminalForms mode))))
      (list (vs "nearest" nearest))))

; (:m :tags (claims))
fn collectProseStrings formText: String inEvidence: Bool out: (List String) planOn: Bool -> (List String)
  (listAppend out
    (cl/collectProseStringsInner formText inEvidence (cl/newStructuralKeys) planOn (list)))


fn isWs c: String -> Bool
  (c/isSpace c)

fn isWord c: String -> Bool
  (c/isWordByte c)

fn wsEnd s: String n: Int64 i: Int64 -> Int64
  (if (and (< i n) (isWs (c/ch s i))) (wsEnd s n (+ i 1)) i)

fn wordEnd s: String n: Int64 i: Int64 -> Int64
  (if (and (< i n) (isWord (c/ch s i))) (wordEnd s n (+ i 1)) i)

fn indexFrom s: String needle: String i: Int64 -> (Option Int64)
  (if (> i (stringLength s))
    (none)
    (match (stringIndexOf (c/sliceOf s i (stringLength s)) needle)
      ((some k) (some (+ i k)))
      ((none) (none))))

fn wordAfterKey s: String key: String i: Int64 -> (Option String)
  (match (indexFrom s key i)
    ((none) (none))
    ((some at)
      (let [n (stringLength s)
            w (wsEnd s n (+ at (stringLength key)))
            lead (and (< w n) (or (= (c/ch s w) ":") (= (c/ch s w) "\"")))
            e1 (if lead (wordEnd s n (+ w 1)) w)
            e0 (wordEnd s n w)]
        (cond
          ((= w (+ at (stringLength key))) (wordAfterKey s key (+ at 1)))
          ((and lead (> e1 (+ w 1))) (some (c/sliceOf s (+ w 1) e1)))
          ((> e0 w) (some (c/sliceOf s w e0)))
          (else (wordAfterKey s key (+ at 1)))))))

fn quotedEnd s: String n: Int64 j: Int64 -> Int64
  (cond
    ((>= j n) -1)
    ((= (c/ch s j) "\"") j)
    ((= (c/ch s j) "\\") (if (and (< (+ j 1) n) (!= (c/ch s (+ j 1)) "\n")) (quotedEnd s n (+ j 2)) -1))
    (else (quotedEnd s n (+ j 1))))

fn quotedAfterKey s: String key: String i: Int64 -> (Option String)
  (match (indexFrom s key i)
    ((none) (none))
    ((some at)
      (let [n (stringLength s)
            w (wsEnd s n (+ at (stringLength key)))
            e (if (and (> w (+ at (stringLength key))) (and (< w n) (= (c/ch s w) "\""))) (quotedEnd s n (+ w 1)) -1)]
        (if (>= e 0) (some (c/sliceOf s (+ w 1) e)) (quotedAfterKey s key (+ at 1))))))


; (:m :tags (leon))
fn intentReceipt op: (List (Pair String c/KvVal)) rid: String -> (List (Pair String Val))
  (let [form (if (opTruthy op "form") (opStr op "form" "") "")
        deliver (optionOr (wordAfterKey form ":deliver" 0) "")]
    (if (not (listContains? (deliverables) deliver))
      (list (vs "id" rid) (vs "op" "intent") (vs "status" "rejected") (vs "error" "ERR_INVALID_ARG")
        (vs "message" (str ":deliver is one of " (stringJoin (deliverables) ", ") ", not '" deliver "'")))
      (list (vs "id" rid) (vs "op" "intent") (vs "status" "ok") (vs "deliver" deliver)
        (vs "why" (match (quotedAfterKey form ":why" 0) ((some w) (c/asnUnescape w)) ((none) "")))
        (vs "kind" (optionOr (wordAfterKey form ":kind" 0) "")))))

fn needsConfirmRec rid: String opName: String -> (List (Pair String Val))
  (list (vs "id" rid) (vs "op" opName) (vs "status" "needsConfirm") (pair "needsConfirm" (vBool true))
    (vs "message" (str "not executed: '" opName "' is an outward effect that needs the principal's confirmation; the run goes on")))

fn nodeAtom n: p/SexpNode -> (Option String)
  (match n ((p/sexpAtom a) (some a)) (_ (none)))

fn nodeStr n: p/SexpNode -> (Option String)
  (match n ((p/sexpStr s) (some s)) (_ (none)))

fn execNoteOp op: (List (Pair String c/KvVal)) rid: String -> (List (Pair String Val))
  (let [answer (c/noteStep (opStr op "form" "") (noteMaxChars))
        items (match (p/planTree answer)
                ((ok nodes) (match (listHead nodes) ((some nd) (match nd ((p/sexpList xs) xs) (_ (list)))) ((none) (list))))
                ((err _) (list)))
        status (optionOr (match (listGet items 1) ((some x) (nodeAtom x)) ((none) (none))) "")
        chars (match (listGet items 2) ((some x) (match (nodeAtom x) ((some a) (stringToInt64 a)) ((none) (none)))) ((none) (none)))
        text (match (listGet items 3) ((some x) (nodeStr x)) ((none) (none)))
        slot (match (listGet items 4) ((some x) (nodeStr x)) ((none) (none)))]
    (if (or (!= (listLength items) 5)
            (or (not (listContains? (list "ok" "rejected" "missing") status)) (or (none? chars) (or (none? text) (none? slot)))))
      (list (vs "id" rid) (vs "op" "note") (vs "status" "rejected") (vs "error" "ERR_CORE_HOST_MALFORMED")
        (vs "message" (cpTake (str "expected (note status chars text slot), got " answer) 200)))
      (let [k (optionOr chars 0)
            head (list (vs "id" rid) (vs "op" "note") (pair "chars" (vInt k)))]
        (cond
          ((= status "ok") (listAppend head (list (vs "status" "ok") (vs "noteText" (optionOr text "")) (vs "noteSlot" (optionOr slot "")))))
          ((= status "rejected")
            (listAppend head (list (vs "status" "rejected") (vs "error" "ERR_NOTE_TOO_LONG") (pair "cap" (vInt (noteMaxChars)))
                               (vs "message" (str "the note is " (stringFromInt64 k) " chars, over the cap of " (stringFromInt64 (noteMaxChars)) "; the note is unchanged")))))
          (else (listAppend head (list (vs "status" "rejected") (vs "error" "ERR_MISSING_ARG") (vs "message" "note needs :text s; the note is unchanged"))))))))


fn ! cwd! -> String
  (resultOr (realPath ".") ".")

fn ! absRoot! root: String -> String
  (let [r (if (stringEmpty? root) "." root)]
    (g/pyNormpath (if (stringStartsWith? r "/") r (str (cwd!) "/" r))))

; (:m :effect proc :tags (owns))
fn opWords op: (List (Pair String c/KvVal)) -> (List String)
  (let [named (map (fn [k] (opStr op k "")) (filter (fn [k] (opTruthy op k)) (list "file" "path" "scope")))
        split (fold (fn [acc k]
                      (if (opTruthy op k)
                        (let [v (opStr op k "")]
                          (listAppend acc (match (rp/shlexSplit v) ((ok ws) ws) ((err _) (list v)))))
                        acc))
                (list) (list "argv" "cmd"))]
    (listAppend named split))

fn namesVar w: String name: String i: Int64 -> Bool
  (match (indexFrom w "$" i)
    ((none) false)
    ((some at)
      (let [n (stringLength w)
            s0 (+ at 1)
            s1 (if (and (< s0 n) (= (c/ch w s0) "{")) (+ s0 1) s0)
            hit (fn [s] (and (= (c/sliceOf w s (min n (+ s (stringLength name)))) name)
                             (let [e (+ s (stringLength name))] (or (>= e n) (not (isWord (c/ch w e)))))))]
        (or (hit s1) (or (and (!= s1 s0) (hit s0)) (namesVar w name (+ at 1)))))))

fn ! hiddenTouched op: (List (Pair String c/KvVal)) env: ExecEnv -> Bool
  (let [names (r/hiddenVars env.hiddenRaw)
        words (opWords op)]
    (if (or (listEmpty? names) (listEmpty? words))
      false
      (or (listAny? (fn [nm] (listAny? (fn [w] (namesVar w nm 0)) words)) names)
          (let [dirs (filter (fn [d] (not (stringEmpty? d)))
                       (map (fn [nm] (match (listHead (filter (fn [p] (= (pairFirst p) nm)) env.hiddenValues))
                                       ((some p) (pairSecond p)) ((none) "")))
                         names))
                root (absRoot! env.root)]
            (and (not (listEmpty? dirs)) (listAny? (fn [w] (c/hiddenPath w dirs root)) words))))))

fn ! harnessTouched op: (List (Pair String c/KvVal)) root: String -> Bool
  (let [words (opWords op)
        abs (absRoot! root)]
    (and (not (listEmpty? words)) (listAny? (fn [w] (c/harnessPath w abs)) words)))

fn joinRel base: String e: String -> String
  (cond
    ((stringStartsWith? e "/") e)
    ((or (stringEmpty? base) (stringEndsWith? base "/")) (str base e))
    (else (str base "/" e)))

fn quotedRun s: String n: Int64 i: Int64 acc: (List String) -> (Pair (List String) Int64)
  (let [w (wsEnd s n i)]
    (if (and (< w n) (= (c/ch s w) "\""))
      (let [e (quotedEnd s n (+ w 1))]
        (if (>= e 0)
          (quotedRun s n (+ e 1) (cons (c/sliceOf s (+ w 1) e) acc))
          (pair (listReverse acc) i)))
      (pair (listReverse acc) i)))

fn entriesMatch s: String i: Int64 -> (Option (List Int64))
  (match (indexFrom s ":entries (" i)
    ((none) (none))
    ((some at)
      (let [n (stringLength s)
            g2 (+ at 10)
            run (quotedRun s n g2 (list))
            e2 (pairSecond run)
            w (wsEnd s n e2)]
        (if (and (< w n) (= (c/ch s w) ")"))
          (some (list at e2 (+ w 1)))
          (entriesMatch s (+ at 1))))))

fn ! hideHarnessEntries rec: (List (Pair String Val)) path: String root: String -> (List (Pair String Val))
  (let [out (if (truthyField rec "stdout") (fieldStr rec "stdout" "") "")]
    (match (entriesMatch out 0)
      ((none) rec)
      ((some m)
        (let [at (optionOr (listGet m 0) 0)
              e2 (optionOr (listGet m 1) 0)
              e3 (optionOr (listGet m 2) 0)
              n (stringLength out)
              entries (pairFirst (quotedRun out n (+ at 10) (list)))
              abs (absRoot! root)
              kept (filter (fn [e] (not (c/harnessPath (joinRel path (c/asnUnescape e)) abs))) entries)
              text (str (c/sliceOf out 0 (+ at 10)) (stringJoin (map (fn [e] (str "\"" e "\"")) kept) " ")
                     (c/sliceOf out e2 e3) (c/sliceOf out e3 n))]
          (recSet rec "stdout" (vStr text))))))


fn allDigits s: String -> Bool
  (and (not (stringEmpty? s)) (listAll? (fn [ch] (and (>= ch "0") (<= ch "9"))) (stringChars s)))

fn ! stepTimeout! env: ExecEnv -> Int64
  (o/stepTimeout env.runTimeout env.deadlineAt (o/nowMono))

fn ! execGateOp! n: (Option c/KvVal) env: ExecEnv newId: (fn [] -> String) -> (List (Pair String Val))
  (let [rid (newId)
        gates env.gates
        count (listLength gates)]
    (if (listEmpty? gates)
      (list (vs "id" rid) (vs "op" "gate") (vs "status" "rejected") (vs "error" "ERR_NO_GATES") (vs "message" "this run declares no :gates"))
      (let [all (match n ((none) true) ((some v) (match v ((c/kvStr s) (stringEmpty? s)) ((c/kvInt _) false))))
            i (match n
                ((none) 0)
                ((some v) (match v
                            ((c/kvInt d) (optionOr (stringToInt64 d) 0))
                            ((c/kvStr s) (if (allDigits s) (optionOr (stringToInt64 s) 0) 0)))))]
        (if (and (not all) (or (< i 1) (> i count)))
          (list (vs "id" rid) (vs "op" "gate") (vs "status" "rejected") (vs "error" "ERR_GATE_INDEX")
            (vs "message" (str ":n " (match n ((some v) (kvText v)) ((none) "")) " names no gate; the declared gates are 1 to " (stringFromInt64 count))))
          (let [picked (if all
                         (map (fn [k] (pair (+ k 1) (optionOr (listGet gates k) ""))) (range 0 count))
                         (list (pair i (optionOr (listGet gates (- i 1)) ""))))
                fresh (filter (fn [pk] (none? (gateSameFor env (pairSecond pk)))) picked)
                withIds (map (fn [pk] (pair (newId) (pairSecond pk))) fresh)
                ran (if (listEmpty? withIds) (list) (map (fn [run] (mapRec run fromGit)) (g/runGates! withIds env.root (stepTimeout! env) (none) (none))))
                runs (map (fn [k]
                            (match (gateSameFor env (pairSecond (optionOr (listGet picked k) (pair 0 ""))))
                              ((some rec) (recSet rec "same" (vBool true)))
                              ((none) (optionOr (listGet ran (listLength (filter (fn [pk] (none? (gateSameFor env (pairSecond pk)))) (listTake picked k)))) (list)))))
                       (range 0 (listLength picked)))
                recs (map (fn [k] (listAppend (optionOr (listGet runs k) (list))
                                    (list (pair "n" (vInt (pairFirst (optionOr (listGet picked k) (pair 0 ""))))))))
                       (range 0 (min (listLength picked) (listLength runs))))
                passed (listAll? (fn [rr] (= (recGet rr "exit") (some (vInt 0)))) recs)]
            (list (vs "id" rid) (vs "op" "gate") (vs "status" (if passed "ok" "failed")) (pair "gateRuns" (vRecs recs))))))))


; (:m :ref LEON-REVERT-NO-RESTORE :do "red on revert is one harness step: F is saved to a backup under .asl/run/revert, set to its text at :rev (default HEAD; removed when absent there), the gate runs, and F is written back and checked byte for byte before the step answers, so a run whose budget ends after this step never leaves the reverted file in the tree; the runs go under revertRuns, not gateRuns, so a pass on reverted code never backs a gate claim")
fn revertRejected rid: String rel: String code: String message: String -> (List (Pair String Val))
  (list (vs "id" rid) (vs "op" "gate") (vs "status" "rejected") (vs "error" code) (vs "file" rel) (vs "message" message))

fn ! putFile! full: String content: (Option Bytes) -> Bool
  (match content
    ((some b) (and (ok? (fileWrite full b)) (ok? (fileUtime full (+ (nowNs) 2000000000)))))
    ((none) (or (ok? (pathRemove full)) (not (ok? (fileStat full))))))

fn ! sameFile! full: String want: (Option Bytes) -> Bool
  (match want
    ((some b) (match (fileReadBytes full) ((ok now) (= (bt/bytesToString now) (bt/bytesToString b))) ((err _) false)))
    ((none) (not (ok? (fileStat full)))))

fn ! execRevertGate! n: (Option c/KvVal) rel0: String rev: String env: ExecEnv newId: (fn [] -> String) -> (List (Pair String Val))
  (let [rid (newId)
        root (absRoot! env.root)
        rel (if (stringStartsWith? rel0 (str root "/")) (c/sliceOf rel0 (+ (stringLength root) 1) (stringLength rel0)) rel0)
        full (str root "/" rel)
        t (stepTimeout! env)]
    (cond
      ((listEmpty? env.gates) (revertRejected rid rel "ERR_NO_GATES" "this run declares no :gates"))
      ((not (r/insideRoot! rel env.root)) (rootRec rid "gate" rel))
      ((not (c/checkOwns rel (c/effectiveOwns env.owns) root)) (ownsRec rid "gate" rel env.owns))
      ((not (match (g/runBounded! (list "git" "rev-parse" "--verify" "--quiet" (str rev "^{commit}")) (some root) (some t) env.env (none))
              ((ok b) (= (optionOr b.code 1) 0)) ((err _) false)))
        (revertRejected rid rel "ERR_REVERT_REV" (str ":rev " rev " names no commit")))
      (else
        (let [orig (match (fileReadBytes full) ((ok b) (some b)) ((err _) (none)))
              atRev (match (g/runBounded! (list "git" "show" (str rev ":" rel)) (some root) (some t) env.env (none))
                      ((ok b) (if (= (optionOr b.code 1) 0) (some (stringToBytes b.out)) (none)))
                      ((err _) (none)))
              same (match orig
                     ((some a) (match atRev ((some b) (= (bt/bytesToString a) (bt/bytesToString b))) ((none) false)))
                     ((none) (none? atRev)))]
          (if same
            (revertRejected rid rel "ERR_REVERT_UNCHANGED" (str rel " is the same as at " rev "; there is no change to revert"))
            (let [stem (revertStem root env.session rel)
                  lock (match (dirCreate (revertDir root)) ((ok _) (fileLock (str stem ".lock") true)) ((err e) (err e)))
                  saved (and (ok? lock)
                          (and (ok? (fileWrite (str stem ".path") rel))
                            (match orig
                              ((some b) (ok? (fileWrite (str stem ".bak") b)))
                              ((none) (ok? (fileWrite (str stem ".absent") ""))))))]
              (if (not saved)
                (do (match lock ((ok fd) (closeEntry! stem fd true)) ((err _) true))
                  (revertRejected rid rel "ERR_REVERT_BACKUP" (str "could not save " rel " before the revert; nothing was changed")))
                (let [reverted (putFile! full atRev)
                      gate (if reverted (execGateOp! n env newId) (list))
                      put (putFile! full orig)
                      restored (and put (sameFile! full orig))
                      closed (match lock ((ok fd) (closeEntry! stem fd restored)) ((err _) true))
                      runs (optionOr (recGet gate "gateRuns") (vRecs (list)))
                      gateStatus (fieldStr gate "status" "")
                      verdict (revertVerdict runs)
                      red (= verdict "red")]
                  (cond
                    ((not restored)
                      (list (vs "id" rid) (vs "op" "gate") (vs "status" "failed") (vs "error" "ERR_REVERT_RESTORE") (vs "file" rel)
                        (vs "message" (str rel " could not be written back after the revert run; its text is in " stem ".bak, and the next run's start restores it"))))
                    ((not reverted)
                      (revertRejected rid rel "ERR_REVERT_WRITE" (str rel " could not be set to its text at " rev "; it was restored and the gate did not run")))
                    ((= gateStatus "rejected") (recSet gate "file" (vStr rel)))
                    (else
                      (list (vs "id" rid) (vs "op" "gate") (vs "status" "ok") (vs "file" rel) (vs "rev" rev)
                        (pair "red" (vBool red)) (vs "verdict" verdict) (pair "revertRestored" (vBool true)) (pair "revertRuns" runs)
                        (vs "message" (cond
                                        (red (str "red on revert: the gate fails with " rel " as at " rev "; " rel " is restored"))
                                        ((= verdict "unknown") (str "unknown on revert: a gate timed out with " rel " as at " rev ", which proves nothing either way; raise :gateTimeout or run the suite alone; " rel " is restored"))
                                        (else (str "not red on revert: the gate passes with " rel " as at " rev ", so it does not prove the change; " rel " is restored")))))))))))))))

; (:m :ref LEON-REVERT-NO-RESTORE :do "grade M1: red needs a gate that exited nonzero without timing out; a timeout on the reverted file is unknown, as gateRevertVerdict rules for the integrity check")
fn revertVerdict runs: Val -> String
  (let [recs (gateRunsOf runs)
        timedOut (fn [r] (truthyField r "timeout"))
        failed (fn [r] (match (recGet r "exit") ((some v) (match v ((vInt e) (!= e 0)) (_ false))) ((none) false)))]
    (cond
      ((listAny? (fn [r] (and (failed r) (not (timedOut r)))) recs) "red")
      ((listAny? timedOut recs) "unknown")
      (else "pass")))

fn ! revertDir root: String -> String
  (str root "/.asl/run/revert")

fn ! revertStem root: String session: String rel: String -> String
  (str (revertDir root) "/" session "-" (stringJoin (stringSplit rel "/") "__"))

fn ! dropFiles! stem: String exts: (List String) -> Bool
  (fold (fn [acc ext] (and acc (or (ok? (pathRemove (str stem ext))) (not (ok? (fileStat (str stem ext)))))))
    true exts)

; (:m :ref LEON-REVERT-NO-RESTORE :do "grade low: an entry is dropped while its lock is still held (data files first, then the lock is released, then the lock file removed), so a sweep never sees a free lock beside a stale .path")
fn ! closeEntry! stem: String fd: Int64 drop: Bool -> Bool
  (let [data (if drop (dropFiles! stem (list ".path" ".bak" ".absent")) true)
        closed (ok? (fdClose fd))
        lockGone (if drop (dropFiles! stem (list ".lock")) true)]
    (and data (and closed lockGone)))

; (:m :ref LEON-REVERT-NO-RESTORE :do "grade M2: a run killed mid-revert leaves F at its :rev text with a .path/.bak (or .absent) entry whose .lock no live process holds; at a run's start every such entry puts F back (the .bak bytes, or removes F that did not exist) and is dropped; an entry whose lock is held belongs to a live run and is skipped; answers the restored paths")
fn ! sweepRevertBackups! root0: String -> (List String)
  (let [root (absRoot! root0)
        dir (revertDir root)
        stems (map (fn [n] (str dir "/" (c/sliceOf n 0 (- (stringLength n) 5))))
                (filter (fn [n] (stringEndsWith? n ".path")) (resultOr (dirList dir) (list))))]
    (fold (fn [acc stem]
            (match (fileLock (str stem ".lock") true)
              ((err _) acc)
              ((ok fd)
                (let [rel (resultOr (fileReadString (str stem ".path")) "")
                      full (str root "/" rel)
                      content (match (fileReadBytes (str stem ".bak")) ((ok b) (some b)) ((err _) (none)))
                      absent (ok? (fileStat (str stem ".absent")))
                      put (cond
                            ((stringEmpty? rel) false)
                            ((some? content) (putFile! full content))
                            (absent (putFile! full (none)))
                            (else false))
                      closed (closeEntry! stem fd put)]
                  (if put (listAppend acc (list rel)) acc)))))
      (list) stems))

; (:m :ref TOOLCARD-B :do "(:step :op help :name N) for a builtin that is not an op answers the checker's signature line locally, so a model asks the harness instead of the web; an op name keeps the op help")
fn builtinHelp name: String -> String
  (if (or (stringEmpty? name) (listAny? (fn [p] (= (pairFirst p) name)) (opShapes)))
    ""
    (gr/sigLine name))

fn rootRec rid: String opName: String path: String -> (List (Pair String Val))
  (list (vs "id" rid) (vs "op" opName) (vs "status" "rejected") (vs "error" "ERR_ROOT") (vs "file" path)
    (vs "message" (str "'" path "' is outside :root; nothing in this step was written; the run goes on")))

fn ownsRec rid: String opName: String path: String owns: (List String) -> (List (Pair String Val))
  (list (vs "id" rid) (vs "op" opName) (vs "status" "rejected") (vs "error" "ERR_OWNS") (vs "file" path)
    (pair "owns" (vStrs owns)) (vs "message" (str "'" path "' is outside :owns; nothing in this step was written; the run goes on")))

; (:m :ref LEON-RAW-PROTOCOL :do "a plain :content string is written as sent whatever its size and escapes; a :raw field no fenced block bound, or a step that carries an :error code the model copied from a receipt, is answered with the exact accepted shape for its target as :hint, and an echoed code also gets :echoed true, which the loop does not count as a repeated attempt")
; (:m :ref ABSORB-AGENT-LOWS :do "a raw step left unbound refuses its whole reply, so the model is told that nothing ran and every step goes again")
fn rawMissingMessage -> String
  "no step of this reply was run: its raw blocks did not bind by place; send every step again, each block right after its own step"

fn rawShape opName: String target: String -> String
  (if (= opName "edit")
    (str "(:step :op \"edit\" :file \"" (c/escapeAsn target) "\" :old :raw :new :raw)\n```\n<old text>\n```\n```\n<new text>\n```")
    (str "(:step :op \"write\" :file \"" (c/escapeAsn target) "\" :content :raw)\n```\n<file text>\n```\n(each block right after its own step; a text that holds ``` lines goes in a longer fence: ````)"))

; (:m :ref ABSORB-AGENT-K1-K2-K4 :do "a whole .asl write whose module header and path disagree about tests is refused before anything is written: a src file with a tests module or a tests file with a src module (node2 2026-11-17, 3 of 109 writes, the model swapped the test and the source). Empty when the write fits or is not an .asl write with a header")
fn testsSeg? s: String -> Bool
  (listContains? (stringSplit s "/") "tests")

; (:m :ref ABSORB-AGENT-K1-K2-K4 :do "fix round on 91785f92b: a tests/ file may carry a module without tests (fixtures, cases, package tests named pkg/xTest: 739 of 4012 tracked files), so that side is refused only for a plain swap, a header naming the module of the existing src file of the same package, the src file this text came from")
fn ! swappedSrc! root: String target: String m: String -> String
  (let [cut (if (stringStartsWith? target "tests/") (some 0) (match (stringIndexOf target "/tests/") ((some i) (some (+ i 1))) ((none) none)))]
    (match cut
      ((none) "")
      ((some i) (let [src (str (c/sliceOf target 0 i) "src/" (optionOr (listLast (stringSplit m "/")) "") ".asl")
                      full (if (stringStartsWith? src "/") src (str root "/" src))]
                  (if (= (t/moduleOf (resultOr (fileReadString full) "")) m) src "")))))

fn ! moduleMismatch! root: String opName: String target: String content: String -> String
  (let [m (t/moduleOf content)
        swapped (if (or (stringEmpty? m) (or (testsSeg? m) (not (testsSeg? target)))) "" (swappedSrc! root target m))]
    (cond
      ((or (!= opName "write") (or (not (stringEndsWith? target ".asl")) (stringEmpty? m))) "")
      ((and (testsSeg? m) (not (testsSeg? target))) (str "module '" m "' is a test module but " target " is not under tests/; nothing was written: a test goes in a tests/ file, and this file keeps a module without tests"))
      ((not (stringEmpty? swapped)) (str "module '" m "' is the module of " swapped " but " target " is its test; nothing was written: this text goes in " swapped ", and the test keeps its own module"))
      (else "")))

; (:m :ref LEON-OWNS-ONE-RULE-20261018 :do "no :owns on the session means the session may write anywhere inside :root; c/effectiveOwns is the one place that normalization happens, shared with main.asl's liveExecOps! instead of each keeping its own if-empty-then-** copy")
; (:m :ref EDIT-BY-SYMBOL :do "a whole-file write over an existing file of more than this many lines is refused: node2 2026-11-22, 389 of 508 whole-file writes failed; adopted")
fn wholeWriteLines -> Int64
  80

fn ! writeCheck op: (List (Pair String c/KvVal)) opName: String env: ExecEnv newId: (fn [] -> String) -> (Option (List (Pair String Val)))
  (let [target (opStr op "file" "")
        field (if (or (= opName "write") (= opName "replaceDef")) "content" "new")
        form (opStr op "form" "")
        isRaw (fn [k] (match (opGet op k)
                        ((some v) (or (= v (c/kvStr ":raw")) (and (= v (c/kvStr "raw")) (stringContains? form (str ":" k " :raw")))))
                        ((none) false)))
        echoed (stringStartsWith? (opStr op "error" "") "ERR_")
        unbound (or (isRaw "content") (or (isRaw "old") (or (isRaw "new") (and echoed (none? (opGet op field))))))
        owns env.owns
        effOwns (c/effectiveOwns owns)
        full (if (stringStartsWith? target "/") target (str (absRoot! env.root) "/" target))
        existing (resultOr (fileSize full) 0)
        existingLines (if (and (= opName "write") (> existing 0)) (listLength (t/splitLines (resultOr (fileReadString full) ""))) 0)
        sessionMade (listContains? env.created (t/normPath target))
        wholeFile (and (= opName "write") (and (not sessionMade) (or (> existing 4096) (> existingLines (wholeWriteLines)))))
        modWhy (moduleMismatch! (absRoot! env.root) opName target (opStr op "content" ""))]
    (cond
      (unbound
        (some (listAppend (list (vs "id" (newId)) (vs "op" opName) (vs "status" "rejected") (vs "error" "ERR_RAW_MISSING") (vs "file" target)
                (vs "hint" (rawShape opName target)) (vs "message" (rawMissingMessage)))
                (if echoed (list (pair "echoed" (vBool true))) (list)))))
      ((not (opTruthy op "file"))
        (some (list (vs "id" (newId)) (vs "op" opName) (vs "status" "rejected") (vs "error" "ERR_MISSING_ARG") (vs "message" (str opName " needs :file")))))
      ((not (r/insideRoot! target env.root)) (some (rootRec (newId) opName target)))
      ((not (c/checkOwns target effOwns (absRoot! env.root))) (some (ownsRec (newId) opName target owns)))
      (wholeFile
        (some (list (vs "id" (newId)) (vs "op" opName) (vs "status" "rejected") (vs "error" "ERR_WRITE_WHOLE_FILE")
          (vs "file" target) (pair "bytes" (vInt existing))
          (vs "message" (str "(:refused :why \"a whole-file write overwrites an existing file of " (stringFromInt64 existingLines) " lines (" (stringFromInt64 existing) " bytes); resending it is how delimiters break\" :fix \"replaceDef the one definition that changes, or edit it\")"))
          (vs "hint" "(:step :op \"replaceDef\" :file \"F\" :symbol \"S\" :content :raw) swaps one definition, or (:step :op \"edit\" :file \"F\" :old \"...\" :new \"...\") on the fn that changes, or (:step :op \"read\" :file \"F\" :symbol \"S\") first"))))
      ((not (stringEmpty? modWhy))
        (some (list (vs "id" (newId)) (vs "op" opName) (vs "status" "rejected") (vs "error" "ERR_MODULE_PATH") (vs "file" target) (vs "message" modWhy))))
      (else (none))))

fn ! aslRunner! repoRoot: String transport: String env: (Option (List String)) runTimeout: Int64 deadlineAt: (Option Float64) -> (fn [String String] -> t/AslRun)
  (fn [f rootDir]
    (let [res (o/runAsl repoRoot f rootDir (o/stepTimeout runTimeout deadlineAt (o/nowMono)) env transport)]
      (t/aslRun (o/runExit res) (o/runStdout res) (o/runStderr res))))

fn ! hiddenEnv! raw: String -> (List (Pair String String))
  (map (fn [nm] (pair nm (optionOr (envGet nm) ""))) (r/hiddenVars raw))

fn eo rec: (List (Pair String Val)) procs: r/Procs -> ExecOut
  (ExecOut :rec rec :procs procs)

fn ! runCtx! env: ExecEnv -> r/RunCtx
  (r/withNet (r/makeRunCtx env.root env.owns env.session (stepTimeout! env) (r/hiddenVars env.hiddenRaw) env.repoRoot) env.net)

fn ! aslOp! op: (List (Pair String c/KvVal)) env: ExecEnv newId: (fn [] -> String) snap: (fn [String] -> Bool) run: (fn [String String] -> t/AslRun) -> (List (Pair String Val))
  (mapRec (o/execAslOpMemo! op env.owns env.root env.session newId snap run env.readCap (o/budgetLeft env.deadlineAt (o/nowMono))) fromAsl)

; (:m :ref LEON-REMOTE-TOOLS :do "a step with :remote UNIT leaves the local root: the owns check still applies to write and edit, the rest is remoteOps over the relay")
fn ! remoteRec! op: (List (Pair String c/KvVal)) opName: String env: ExecEnv newId: (fn [] -> String) -> (List (Pair String Val))
  (let [refused (if (or (= opName "write") (or (= opName "edit") (= opName "replaceDef"))) (writeCheck op opName env newId) (none))]
    (match refused
      ((some rec) rec)
      ((none)
        (map (fn [p] (if (= (pairFirst p) "exit") (pair "exit" (vInt (optionOr (stringToInt64 (pairSecond p)) 1))) (vs (pairFirst p) (pairSecond p))))
          (rr/remoteOp! op opName (newId) (stepTimeout! env) env.readCap)))))

; (:m :ref LEON-WRITE-ALIAS :do "an op parsed from the (:write ...) / (:edit ...) shorthand carries :aliased; its receipt shows the canonical step form so the model learns it")
fn withCanonical op: (List (Pair String c/KvVal)) rec: (List (Pair String Val)) -> (List (Pair String Val))
  (let [canon (opStr op "aliased" "")]
    (if (stringEmpty? canon) rec (recSet rec "canonical" (vStr canon))))

; (:m :ref AGENT-AUDIT-FIX :do "a write, edit or txn whose :raw block was taken from before its form (reply.asl singleBlockText tags it :rawPlace adjacent) says so in its receipt, ok or refused, so the model can see which text was bound; reply.asl puts a step's tag first among its keys, and opStr reads the first, so a :rawPlace the model wrote itself does not hide it (grader L2)")
fn rawPlaceAdjacent? op: (List (Pair String c/KvVal)) opName: String -> Bool
  (or (= (opStr op "rawPlace" "") "adjacent")
    (and (= opName "txn") (stringEndsWith? (stringTrim (opStr op "form" "")) " :rawPlace \"adjacent\")")))

fn withRawPlace op: (List (Pair String c/KvVal)) opName: String rec: (List (Pair String Val)) -> (List (Pair String Val))
  (if (rawPlaceAdjacent? op opName) (recSet rec "rawPlace" (vStr "adjacent")) rec)

; (:m :ref LEON-OP-HINTS :do "HARNESS_PATH_REPEAT counted 62 refusals of the same blocked path written as ./p, p and the absolute p inside :root; the repeat key is the root-relative path so the three spellings are one path")
fn blockedKey op: (List (Pair String c/KvVal)) opName: String root: String -> String
  (let [p (opFirst op (list "file" "path") "")
        rootParts (pathSegs (absRoot! root))
        parts (pathSegs p)
        rel (if (and (stringStartsWith? p "/") (listAny? (fn [x] true) rootParts) (= (optionOr (listSlice parts 0 (listLength rootParts)) (list)) rootParts))
              (optionOr (listSlice parts (listLength rootParts) (listLength parts)) (list))
              parts)]
    (str "blocked:" opName "|" (c/joinSep rel "/")))

fn pathSegs p: String -> (List String)
  (listReverse
    (fold (fn [acc x]
            (cond
              ((or (= x "") (= x ".")) acc)
              ((= x "..") (if (listEmpty? acc) acc (c/restOf acc)))
              (else (cons x acc))))
      (list) (stringSplit p "/")))

fn ! blockedRepeat? procs: r/Procs op: (List (Pair String c/KvVal)) opName: String root: String -> Bool
  (listContains? procs.blocked (blockedKey op opName root))

fn blockedBump procs: r/Procs key: String -> r/Procs
  (if (listContains? procs.blocked key) procs (with procs :blocked (cons key procs.blocked)))

; (:m :ref ABSORB-AGENT-K1-K2-K4 :do "a form whose head is one a source file carries, (:m ...), (:f ...), (:doc ...), (:decl ...), (:yields ...) or (:receipt ...), sent as its own form is file text the model pasted, not an op; the answer says so and gives the write step (node2 2026-11-17, 54 turns answered with the effects registry)")
fn fileFormHeads -> (List String)
  (list "m" "f" "doc" "decl" "yields" "receipt")

fn fileFormHead? op: (List (Pair String c/KvVal)) opName: String -> Bool
  (and (listContains? (fileFormHeads) opName) (not (stringStartsWith? (opStr op "form" "") "(:step")))

fn fileFormMessage opName: String -> String
  (str "(:" opName " ...) is text from a source file, not a step; to put it in a file send (:step :op \"write\" :file \"PATH\" :content :raw) and the whole file in a ``` block after it")

; (:m :ref LEON-OP-HINTS :do "OP-ALIASES, node2 48h: ~190 turns lost on tool misuse; an op name a cheap model writes for a registered op (tests, ls, open, man) and the argument key it writes for the file or topic (:path, :target, :about) are read as the registered op and key, the receipt carries :canonical with the exact step form; a step naming no op answers ERR_NO_OP with the form its keys imply")
fn opSynonymTable -> (List (Pair String (List String)))
  (list
    (pair "test" (list "tests" "runtest" "runtests" "unittest" "testfile" "asltest"))
    (pair "tree" (list "ls" "list" "listdir" "dir" "listfiles" "listdirectory"))
    (pair "read" (list "open" "view" "readfile" "head" "type"))
    (pair "help" (list "man" "usage" "info" "?"))
    (pair "write" (list "writefile" "savefile" "newfile" "createfile"))
    (pair "edit" (list "editfile" "update"))
    (pair "check" (list "checkfile" "lint" "verify"))
    (pair "run" (list "exec" "shell" "bash" "sh" "cmd" "command")))

; (:m :ref LEON-OP-HINTS :do "a synonym never names a form head the loop reads as text or data (fileFormHeads, patch, txn, findings...), or a pasted (:doc ...) would run as help")
fn opSynonymNames -> (List String)
  (listFlatMap (fn [p] (pairSecond p)) (opSynonymTable))

fn opSynonym name: String -> String
  (let [n (stringLower name)]
    (match (listFind (fn [p] (listContains? (pairSecond p) n)) (opSynonymTable))
      ((some p) (pairFirst p))
      ((none) "")))

fn opKeyAliases opName: String -> (Pair String (List String))
  (cond
    ((listContains? (list "test" "check" "fix") opName) (pair "file" (list "path" "target" "filename" "spec" "suite" "name")))
    ((= opName "help") (pair "name" (list "about" "command" "cmd" "for" "what" "of" "subject" "tool" "target")))
    ((= opName "tree") (pair "path" (list "dir" "directory" "folder" "file" "target")))
    ((listContains? (list "read" "write" "edit") opName) (pair "file" (list "path" "filename" "target")))
    (else (pair "" (list))))

fn opSetStr op: (List (Pair String c/KvVal)) k: String v: String -> (List (Pair String c/KvVal))
  (listAppend (filter (fn [p] (!= (pairFirst p) k)) op) (list (pair k (c/kvStr v))))

fn withKeyAlias op: (List (Pair String c/KvVal)) opName: String -> (List (Pair String c/KvVal))
  (match (opKeyAliases opName)
    ((pair key aliases)
      (if (or (stringEmpty? key) (opTruthy op key))
        op
        (match (listFind (fn [k] (opTruthy op k)) aliases)
          ((some k) (opSetStr op key (opStr op k "")))
          ((none) op)))))

fn canonicalForm opName: String op: (List (Pair String c/KvVal)) -> String
  (let [arg (match (opKeyAliases opName) ((pair key _) key))
        v (if (stringEmpty? arg) "" (opStr op arg ""))]
    (if (stringEmpty? arg)
      (str "(:step :op \"" opName "\")")
      (str "(:step :op \"" opName "\" :" arg " \"" (c/escapeAsn v) "\")")))

fn aliasedOp op: (List (Pair String c/KvVal)) env: ExecEnv -> (List (Pair String c/KvVal))
  (let [isStep (= (opStr op "type" "raw") "step")
        opName (opStr op "op" "")
        syn (if (stringEmpty? opName) "" (opSynonym opName))
        undeclared (and (!= opName "") (match (t/checkEffect env.effects opName) ((t/effectUndeclared) true) (_ false)))
        renamed (if (and isStep (and undeclared (!= syn ""))) (opSetStr op "op" syn) op)
        name (opStr renamed "op" "")
        keyed (if isStep (withKeyAlias renamed name) renamed)]
    (if (and isStep (and (!= name "") (or (!= name opName) (!= (listLength keyed) (listLength renamed)))))
      (opSetStr keyed "aliased" (canonicalForm name keyed))
      keyed))

fn inferStepForm op: (List (Pair String c/KvVal)) -> String
  (let [f (opFirst op (list "file" "path") "")]
    (cond
      ((and (!= f "") (opTruthy op "content")) (str "(:step :op \"write\" :file \"" (c/escapeAsn f) "\" :content :raw)"))
      ((and (!= f "") (and (opTruthy op "old") (opTruthy op "new"))) (str "(:step :op \"edit\" :file \"" (c/escapeAsn f) "\" :old :raw :new :raw)"))
      ((opTruthy op "query") (str "(:step :op \"query\" :query \"" (c/escapeAsn (opStr op "query" "")) "\")"))
      ((opTruthy op "argv") (str "(:step :op \"run\" :argv \"" (c/escapeAsn (opStr op "argv" "")) "\")"))
      ((opTruthy op "cmd") (str "(:step :op \"run\" :argv \"" (c/escapeAsn (opStr op "cmd" "")) "\")"))
      ((!= f "") (str "(:step :op \"read\" :file \"" (c/escapeAsn f) "\")"))
      ((opTruthy op "dir") (str "(:step :op \"tree\" :path \"" (c/escapeAsn (opStr op "dir" "")) "\")"))
      (else "")))

fn noOpReceipt op: (List (Pair String c/KvVal)) rid: String -> (List (Pair String Val))
  (let [fix (inferStepForm op)]
    (listAppend
      (list (vs "id" rid) (vs "op" "") (vs "status" "rejected") (vs "error" "ERR_NO_OP")
        (vs "message" "this step names no op; the op is a double-quoted name right after :op"))
      (if (stringEmpty? fix) (list) (list (vs "fix" fix)))))

fn ! execOp! opIn: (List (Pair String c/KvVal)) env: ExecEnv procs: r/Procs newId: (fn [] -> String) snap: (fn [String] -> Bool) onKeep: (fn [String (Option String) Int64] -> Bool) run: (fn [String String] -> t/AslRun) -> ExecOut
  (let [op (aliasedOp opIn env)
        opType (opStr op "type" "raw")
        opName (opStr op "op" opType)
        step (= opType "step")
        effect (if (and step (and (!= opName "intent") (not (stringEmpty? opName)))) (t/checkEffect env.effects opName) (t/effectAllowed))
        gates env.gates
        cmdText (g/pyStrip (opFirst op (list "argv" "cmd") ""))
        gateIdx (if (and step (and (= opName "run") (not (listEmpty? gates))))
                  (listHead (filter (fn [k] (= (g/pyStrip (optionOr (listGet gates k) "")) cmdText)) (range 0 (listLength gates))))
                  (none))]
    (cond
      ((and step (= opName "intent")) (eo (intentReceipt op (newId)) procs))
      ((match effect ((t/effectUndeclared) true) (_ false))
        (eo (list (vs "id" (newId)) (vs "op" opName) (vs "status" "rejected") (vs "error" "ERR_EFFECT_UNDECLARED")
              (vs "message" (if (fileFormHead? op opName) (fileFormMessage opName) (str "Operation '" opName "' not declared in effects registry"))))
          procs))
      ((match effect ((t/effectConfirm) true) (_ false)) (eo (needsConfirmRec (newId) opName) procs))
      ((and step (and (listContains? (rr/remoteOpNames) opName) (not (stringEmpty? (rr/remoteUnit op)))))
        (eo (remoteRec! op opName env newId) procs))
      ((and step (and (= opName "gate") (opTruthy op "revert")))
        (eo (execRevertGate! (opGet op "n") (opStr op "revert" "") (opStr op "rev" "HEAD") env newId) procs))
      ((and step (= opName "gate")) (eo (execGateOp! (opGet op "n") env newId) procs))
      ((some? gateIdx)
        (let [k (optionOr gateIdx 0)
              rec (execGateOp! (some (c/kvInt (stringFromInt64 (+ k 1)))) env newId)]
          (eo (recSet rec "message" (vStr (str "ran as declared gate " (stringFromInt64 (+ k 1))))) procs)))
      ((and step (hiddenTouched op env))
        (eo (list (vs "id" (newId)) (vs "op" opName) (vs "status" "rejected") (vs "error" "ERR_HIDDEN_PATH")
              (vs "message" "that path belongs to the evaluation, not the task; it is not read; declared gates run with (:step :op \"gate\") and after each write"))
          procs))
      ((and step (blockedRepeat? procs op opName env.root))
        (eo (list (vs "id" (newId)) (vs "op" opName) (vs "status" "rejected") (vs "error" "ERR_HARNESS_PATH_REPEAT")
              (vs "file" (opFirst op (list "file" "path") ""))
              (vs "message" "this exact op on this blocked path was already refused; it is not checked or run again"))
          procs))
      ((and step (harnessTouched op env.root))
        (eo (list (vs "id" (newId)) (vs "op" opName) (vs "status" "rejected") (vs "error" "ERR_HARNESS_PATH")
              (vs "file" (opFirst op (list "file" "path") ""))
              (pair "root" (vStr env.root))
              (pair "owns" (vStrs env.owns))
              (vs "hint" (str "task inputs live under .asl/mem/work; the allowed roots are :root \"" env.root "\" and :owns (" (stringJoin (map (fn [o] (str "\"" o "\"")) env.owns) " ") "); .asl/run holds this loop's own journals, agent files and patches, not the task; it is not read"))
              (vs "message" ".asl/run holds this loop's own journals, agent files and patches, not the task; it is not read"))
          (blockedBump procs (blockedKey op opName env.root))))
      ((and step (and (= opName "run") (opTruthy op "readHint")))
        (eo (list (vs "id" (newId)) (vs "op" "run") (vs "status" "rejected") (vs "error" "ERR_RUN_READ") (pair "cmd" (opVal op "argv" (vStr "")))
              (pair "message" (opVal op "message" (vNone))))
          procs))
      ((and step (= opName "run"))
        (let [res (r/execRunOp! op (runCtx! env) procs (newId) onKeep)]
          (eo (mapRec res.rec fromRun) res.procs)))
      ((and step (= opName "delete"))
        (eo (mapRec (r/execDeleteOp! op (runCtx! env) (newId) snap) fromRun) procs))
      ((and step (= opName "manage"))
        (let [res (r/execManageOp! op (runCtx! env) procs (newId) onKeep)]
          (eo (mapRec res.rec fromRun) res.procs)))
      ((and step (= opName "note")) (eo (execNoteOp op (newId)) procs))
      ((and step (and (= opName "help") (not (stringEmpty? (builtinHelp (opStr op "name" ""))))))
        (eo (list (vs "id" (newId)) (vs "op" "help") (vs "status" "ok") (vs "name" (opStr op "name" "")) (vs "content" (builtinHelp (opStr op "name" "")))) procs))
      (else (eo (withRawPlace op opName (withCanonical op (execRest! op opType opName env newId snap run))) procs))))

; (:m :ref LEONFIX-04 :do "a run of edits of one module that txn.asl replyUnits! folded into one op runs as one batch unit, before the per-op edit path reads :old and :new")
fn ! execRest! op: (List (Pair String c/KvVal)) opType: String opName: String env: ExecEnv newId: (fn [] -> String) snap: (fn [String] -> Bool) run: (fn [String String] -> t/AslRun) -> (List (Pair String Val))
  (let [step (= opType "step")
        refused (if (and step (or (= opName "write") (or (= opName "edit") (= opName "replaceDef")))) (writeCheck op opName env newId) (none))]
    (cond
      ((some? refused) (optionOr refused (list)))
      ((and step (= opName "txn"))
        (mapRec (t/execTxn! (opStr op "form" "") env.owns env.root env.effects newId snap run) fromTxn))
      ((and step (and (= opName "edit") (opTruthy op "unit")))
        (mapRec (t/execEditUnit! (opStr op "form" "") env.owns env.root newId snap run) fromTxn))
      ((and step (or (stringEmpty? opName) (= opName "step"))) (noOpReceipt op (newId)))
      ((and step (and (= opName "flush") env.writesPersisted))
        (list (vs "id" (newId)) (vs "op" "flush") (vs "status" "ok") (pair "exit" (vInt 0)) (vs "message" "no-op: writes already persisted")))
      ((and step (listContains? (gitOpNames) opName))
        (let [rid (newId)
              ctx (g/makeGitCtx env.root env.mode env.defaultBase (stepTimeout! env) env.readCap (none))]
          (mapRec (g/execGitOp! op ctx rid) fromGit)))
      ((or (= opType "done") (and step (= opName "done")))
        (listAppend
          (list (vs "id" (newId)) (vs "op" "done") (vs "type" "done") (vs "status" "ok") (pair "form" (opVal op "form" (vStr "(:done)"))))
          (if (opTruthy op "commit") (list (pair "commit" (opVal op "commit" (vNone)))) (list))))
      ((and step (= opName "tree"))
        (hideHarnessEntries (aslOp! op env newId snap run) (if (opTruthy op "path") (opStr op "path" "") ".") env.root))
      ((and step (= opName "need")) (list (vs "id" (newId)) (vs "type" "need") (pair "form" (opVal op "form" (vStr "")))))
      ((and step (listContains? (aslOpNames) opName)) (aslOp! op env newId snap run))
      ((= opType "evidence")
        (list (vs "id" (newId)) (vs "type" "evidence") (pair "cmd" (opVal op "cmd" (vStr ""))) (pair "exit" (opVal op "exit" (vInt 0)))))
      ((= opType "findings") (list (vs "id" (newId)) (vs "type" "findings") (pair "form" (opVal op "form" (vStr "")))))
      ((= opType "escalate") (list (vs "id" (newId)) (vs "type" "escalate") (pair "form" (opVal op "form" (vStr "")))))
      ((= opType "raw") (list (vs "id" (newId)) (vs "type" "raw") (pair "text" (opVal op "text" (vStr "")))))
      (else (list (vs "id" (newId)) (vs "op" opName) (vs "status" "recorded")))))
