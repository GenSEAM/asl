(module asl-lint/loud
  :x [loudRuleNames loudSeverityOf loudSeverityName lintLoud loudRow]
  :i [(asl/packages/asl-lint/src/perf :a pl) (asl-syntax/core/tree :a tr)])

; (:m :ref LINT-LOUD :do "static detector of silent failure in ASL source: an err or none arm of an IO, parse, spawn or config result that returns a value without output or propagation, a mode fallback chosen without printing it, a cache keyed by path or name with no content stamp, and a dispatch that maps an unknown case to a literal; each hit is a PerfHit row, a fn marked (:m :loud ok :do ...) above it is counted but not listed")
fn loudRuleNames -> (List String)
  (list "silentErrArm" "silentDefault" "fallbackNoPrint" "unkeyedCache" "unknownCaseValue")

fn loudSeverityOf rule: String -> Int64
  (cond
    ((listContains? (list "silentErrArm" "fallbackNoPrint") rule) 3)
    ((listContains? (list "silentDefault" "unkeyedCache") rule) 2)
    (else 1))

fn loudSeverityName n: Int64 -> String
  (cond ((>= n 3) "high") ((= n 2) "medium") (else "low"))

fn lower s: String -> String
  (stringLower s)

fn ioHead? name: String -> Bool
  (listAny? (fn [(p String)] -> Bool (stringStartsWith? name p)) (list "file" "dir" "path" "fd" "spawn" "proc" "http" "socket" "read" "write" "run" "exec" "parse" "load" "realPath"))

; (:m :ref LOUD-FIX-1 :do "camelWords: the lowercase words of a camelCase name, so mode matches rcModeIn! and not modEnum or modelOf")
fn camelLoop name: String i: Int64 start: Int64 n: Int64 acc: (List String) -> (List String)
  (if (>= i n)
    (listAppend acc (list (lower (optionOr (stringSlice name start n) ""))))
    (let [(c (optionOr (stringSlice name i (+ i 1)) ""))]
      (if (and (> i start) (and (= c (stringUpper c)) (!= c (stringLower c))))
        (camelLoop name (+ i 1) i n (listAppend acc (list (lower (optionOr (stringSlice name start i) "")))))
        (camelLoop name (+ i 1) start n acc))))

fn camelWords name: String -> (List String)
  (let [(bare (stringReplace (stringReplace name "!" "") "?" ""))] (camelLoop bare 0 0 (stringLength bare) (list)))

fn configHead? name: String -> Bool
  (listAny? (fn [(w String)] -> Bool (listContains? (list "mode" "config" "configured" "level" "backend" "platform" "runtime" "fallback") w)) (camelWords name))

; (:m :ref LOUD-FIX-1 :do "a parse of a configured value, named xValue, that resultOr or optionOr turns into a default hides an invalid setting")
fn configValueHead? name: String -> Bool
  (match (listLast (camelWords name)) ((some w) (= w "value")) ((none) false))

fn outputHead? name: String -> Bool
  (or (listContains? (list "err" "println" "eprintln" "print" "assert" "refute" "trap" "die!" "unreachable") name)
      (or (stringEndsWith? name "say!") (or (stringEndsWith? name "sayErr!") (or (stringStartsWith? name "warn") (or (stringStartsWith? name "report") (stringStartsWith? name "note"))))))

fn callHead text: String e: tr/TreeElement -> String
  (match e
    ((tr/elemNode n) (if (= n.kind "list") (pl/headOf text n) ""))
    ((tr/elemToken _) ""))

fn mentions? text: String e: tr/TreeElement name: String -> Bool
  (match e
    ((tr/elemToken t) (and (= t.kind "symbol") (let [(s (pl/slice text t.start t.end))] (or (= s name) (stringStartsWith? s (str name "."))))))
    ((tr/elemNode n) (listAny? (fn [(c tr/TreeElement)] -> Bool (mentions? text c name)) n.children)))

fn literalBody? text: String e: tr/TreeElement -> Bool
  (match e
    ((tr/elemToken t) (if (= t.kind "symbol") (listContains? (list "true" "false") (pl/slice text t.start t.end)) true))
    ((tr/elemNode n)
      (let [(xs (pl/items n)) (h (pl/headOf text n))]
        (cond
          ((listEmpty? xs) true)
          ((and (= h "list") (= (listLength xs) 1)) true)
          ((and (= h "none") (= (listLength xs) 1)) true)
          ((and (= h "ok") (= (listLength xs) 2)) (literalBody? text (optionOr (listGet xs 1) e)))
          (else false)))))

fn armBody arm: tr/Node -> (Option tr/TreeElement)
  (let [(xs (pl/items arm))] (if (< (listLength xs) 2) (none) (listLast xs)))

; (:m :ref LINT-LOUD :do "armKind: the pattern head of a match arm, err or none or the wildcard")
fn armKind text: String arm: tr/Node -> String
  (match (listHead (pl/items arm))
    ((some p) (match p
                ((tr/elemNode pn) (pl/headOf text pn))
                ((tr/elemToken _) (pl/symOf text p))))
    ((none) ""))

fn armBound text: String arm: tr/Node -> String
  (match (listHead (pl/items arm))
    ((some p) (match p
                ((tr/elemNode pn) (match (listGet (pl/items pn) 1) ((some b) (pl/symOf text b)) ((none) "")))
                ((tr/elemToken _) "")))
    ((none) ""))

; (:m :ref LOUD-FIX-1 :do "a none arm whose body is none passes the absence to the caller, as a parser returning an Option does, so it is not a swallowed failure")
fn passesAbsence? text: String head: String arm: tr/Node -> Bool
  (and (not (listAny? (fn [(p String)] -> Bool (stringStartsWith? head p)) (list "file" "dir" "fd" "read" "write" "spawn" "proc" "run" "exec" "socket")))
       (= (armKind text arm) "none")
       (match (armBody arm)
         ((none) false)
         ((some b) (listContains? (list "none" "(none)") (stringTrim (pl/textOf text b))))))

; (:m :ref PERF-REPORT-FIX :do "the value an arm returns: the last form of a do block, so an error text built and thrown away (do (str e) false) is not a use of the bound error")
fn resultPos text: String e: tr/TreeElement -> tr/TreeElement
  (match e
    ((tr/elemNode n)
      (let [(xs (pl/items n))]
        (if (and (= (pl/headOf text n) "do") (> (listLength xs) 1)) (resultPos text (optionOr (listLast xs) e)) e)))
    ((tr/elemToken _) e))

; (:m :ref PERF-REPORT-FIX :do "an arm is loud only if it prints, returns (err ..), traps, or its returned value carries the bound error")
fn baseName head: String -> String
  (optionOr (listLast (stringSplit head "/")) head)

; (:m :ref PERF-REPORT-FIX :do "a call prints when its head is an output call, a known logging helper (logLine! writeErr! out! telemetry), writeAll! to fd 2, or a fn of the same file that itself calls an output head, one hop")
fn printsCall? text: String printers: (List String) c: tr/Node -> Bool
  (let [(h (pl/headOf text c)) (b (baseName h))]
    (or (outputHead? h)
        (or (outputHead? b)
            (or (listContains? (list "logLine!" "writeErr!" "out!" "telemetry") b)
                (or (listContains? printers b)
                    (and (= b "writeAll!") (match (pl/argAt c 0) ((some s) (= (stringTrim (pl/textOf text s)) "2")) ((none) false))))))))

fn printHead? name: String -> Bool
  (and (outputHead? name) (not (listContains? (list "err" "assert" "refute" "trap" "die!" "unreachable") name)))

fn printersOf text: String -> (List String)
  (map (fn [(d pl/FnDef)] -> String d.name)
       (filter (fn [(d pl/FnDef)] -> Bool (listAny? (fn [(c tr/Node)] -> Bool (printHead? (baseName (pl/headOf text c)))) (pl/listsOf d.body))) (pl/fnDefs text)))

fn silentArm? text: String printers: (List String) arm: tr/Node -> Bool
  (match (armBody arm)
    ((none) true)
    ((some body)
      (let [(bound (armBound text arm))
            (calls (pl/listsOf (list body)))]
        (and (not (listAny? (fn [(c tr/Node)] -> Bool (printsCall? text printers c)) calls))
             (or (stringEmpty? bound) (or (= bound "_") (not (mentions? text (resultPos text body) bound))))))))

fn arms n: tr/Node -> (List tr/Node)
  (fold (fn [(acc (List tr/Node)) (e tr/TreeElement)] -> (List tr/Node)
          (match e ((tr/elemNode a) (listAppend acc (list a))) ((tr/elemToken _) acc)))
        (list) (listDrop (pl/items n) 2))

fn mkHit rule: String off: Int64 name: String why: String fix: String -> pl/PerfHit
  (pl/PerfHit :rule rule :offset off :fnName name :why why :fix fix)

fn errOrNone? text: String arm: tr/Node -> Bool
  (listContains? (list "err" "none") (armKind text arm))

; (:m :ref PERF-REPORT-FIX :do "inside a fn that looks up configuration, a conversion (stringToInt64 and kin) whose failure arm yields a default hides an invalid setting; an unreadable file that makes a checker answer none (nothing found) is a failure, only a parser's none passes absence on")
fn matchHits text: String def: pl/FnDef cfgFn: Bool printers: (List String) n: tr/Node -> (List pl/PerfHit)
  (let [(head (match (pl/argAt n 0) ((some s) (callHead text s)) ((none) "")))
        (io (ioHead? head))
        (cfg (configHead? head))
        (conv (and cfgFn (stringStartsWith? head "stringTo")))
        (bad (filter (fn [(a tr/Node)] -> Bool (and (if cfg (= (armKind text a) "err") (errOrNone? text a)) (and (silentArm? text printers a) (not (passesAbsence? text head a))))) (arms n)))]
    (if (not (or io (or cfg conv)))
      (list)
      (map (fn [(a tr/Node)] -> pl/PerfHit
             (if (or cfg conv)
               (mkHit "fallbackNoPrint" a.start def.name "a failed mode or config lookup falls back to a value without saying so, so the run continues in a mode nobody chose" "print the fallback and its reason (stderr or the receipt), or return the error")
               (mkHit "silentErrArm" a.start def.name "the failure arm of an IO, parse or spawn result returns a value without output or propagation, so the failure is invisible" "return (err ...) or print the reason before the default")))
           bad)))

fn scrutHead text: String e: tr/TreeElement -> String
  (match e
    ((tr/elemNode n) (if (= (pl/headOf text n) "match") (match (pl/argAt n 0) ((some s) (callHead text s)) ((none) "")) ""))
    ((tr/elemToken _) ""))

fn cfgFnOf? text: String nodes: (List tr/Node) -> Bool
  (listAny? (fn [(c tr/Node)] -> Bool (configHead? (pl/headOf text c))) nodes)

fn defaultHits text: String def: pl/FnDef nodes: (List tr/Node) -> (List pl/PerfHit)
  (let [(cfgFn (cfgFnOf? text nodes))]
  (map (fn [(n tr/Node)] -> pl/PerfHit (mkHit "silentDefault" n.start def.name "resultOr or optionOr over an IO, parse or spawn result swallows the failure into a default" "match the result and return or print the error"))
       (filter (fn [(n tr/Node)] -> Bool
                 (and (listContains? (list "resultOr" "optionOr") (pl/headOf text n))
                      (match (pl/argAt n 0) ((some s) (let [(h (callHead text s))] (or (ioHead? h) (or (and cfgFn (configValueHead? h)) (configHead? (scrutHead text s)))))) ((none) false))))
               nodes)))

fn stampWords -> (List String)
  (list "hash" "digest" "sha" "mtime" "fingerprint" "checksum" "stamp" "stale" "fresh" "version" "filestat" "cachekey" "keyof")

; (:m :ref LOUD-FIX-1 :do "names that write, save, locate or hint at a cache do not serve a stale entry, so only the read side is judged; matched on whole camel words, so inputCache and pathCache stay judged")
fn nonServeWords -> (List String)
  (list "put" "write" "save" "hints" "off" "pid")

fn nonServe? name: String -> Bool
  (let [(ws (camelWords name))]
    (or (listAny? (fn [(w String)] -> Bool (listContains? (nonServeWords) w)) ws)
        (match (listLast ws) ((some w) (= w "path")) ((none) false))))

fn cacheHits text: String def: pl/FnDef -> (List pl/PerfHit)
  (let [(l (lower def.name))
        (keyed (listAny? (fn [(p String)] -> Bool (listContains? (list "path" "file" "name" "target") (lower p))) def.params))
        (body (lower (stringJoin (map (fn [(e tr/TreeElement)] -> String (pl/textOf text e)) def.body) " ")))]
    (if (and (or (stringContains? l "cache") (stringContains? l "memo")) (and (not (stringEndsWith? def.name "?")) (and (not (nonServe? def.name)) (and keyed (and (not (listEmpty? def.body)) (not (listAny? (fn [(w String)] -> Bool (stringContains? body w)) (stampWords))))))))
      (list (mkHit "unkeyedCache" def.start def.name "a cache or memo keyed by a path or name with no content hash, stamp or version of its inputs serves stale results after the input changes" "key the entry by a content hash (or size and mtime) of its inputs and refresh on mismatch"))
      (list)))

fn dispatchSym text: String clause: tr/Node -> String
  (match (listHead (pl/items clause))
    ((some t) (match t
                ((tr/elemNode tn) (if (and (= (pl/headOf text tn) "=") (match (pl/argAt tn 1) ((some l) (pl/strLit? l)) ((none) false))) (pl/symOf text (optionOr (pl/argAt tn 0) t)) ""))
                ((tr/elemToken _) "")))
    ((none) ""))

fn clauses n: tr/Node -> (List tr/Node)
  (fold (fn [(acc (List tr/Node)) (e tr/TreeElement)] -> (List tr/Node)
          (match e ((tr/elemNode a) (listAppend acc (list a))) ((tr/elemToken _) acc)))
        (list) (listDrop (pl/items n) 1))

fn defaultWhy -> String
  "an unknown case is mapped to a literal value instead of an error, so a new or misspelled case passes silently"

fn defaultFix -> String
  "return (err ...) or print the unknown case in the default arm"

fn caseHits text: String def: pl/FnDef n: tr/Node -> (List pl/PerfHit)
  (let [(h (pl/headOf text n))]
    (cond
      ((= h "cond")
        (let [(cs (clauses n))
              (syms (filter (fn [(s String)] -> Bool (not (stringEmpty? s))) (map (fn [(c tr/Node)] -> String (dispatchSym text c)) cs)))
              (first (optionOr (listHead syms) ""))
              (same (listLength (filter (fn [(s String)] -> Bool (= s first)) syms)))
              (dflt (filter (fn [(c tr/Node)] -> Bool (and (= (armKind text c) "else") (match (armBody c) ((some b) (literalBody? text b)) ((none) false)))) cs))]
          (if (>= same 3) (map (fn [(c tr/Node)] -> pl/PerfHit (mkHit "unknownCaseValue" c.start def.name (defaultWhy) (defaultFix))) dflt) (list))))
      ((= h "match")
        (let [(as (arms n))
              (named (filter (fn [(a tr/Node)] -> Bool (!= (armKind text a) "_")) as))
              (dflt (filter (fn [(a tr/Node)] -> Bool (and (= (armKind text a) "_") (match (armBody a) ((some b) (literalBody? text b)) ((none) false)))) as))]
          (if (>= (listLength named) 3) (map (fn [(a tr/Node)] -> pl/PerfHit (mkHit "unknownCaseValue" a.start def.name (defaultWhy) (defaultFix))) dflt) (list))))
      (else (list))))

fn dedupe hits: (List pl/PerfHit) -> (List pl/PerfHit)
  (listReverse
    (pairSecond
      (fold (fn [(acc (Pair (List Int64) (List pl/PerfHit))) (h pl/PerfHit)] -> (Pair (List Int64) (List pl/PerfHit))
              (if (listContains? (pairFirst acc) h.offset) acc (pair (cons h.offset (pairFirst acc)) (cons h (pairSecond acc)))))
            (pair (list) (list)) hits)))

fn fnLoud text: String printers: (List String) def: pl/FnDef -> (List pl/PerfHit)
  (let [(nodes (pl/listsOf def.body))
        (matches (filter (fn [(n tr/Node)] -> Bool (= (pl/headOf text n) "match")) nodes))
        (viaMatch (fold (fn [(a (List pl/PerfHit)) (n tr/Node)] -> (List pl/PerfHit) (listAppend a (matchHits text def (cfgFnOf? text nodes) printers n))) (list) matches))
        (fallback (filter (fn [(h pl/PerfHit)] -> Bool (= h.rule "fallbackNoPrint")) viaMatch))
        (rest (filter (fn [(h pl/PerfHit)] -> Bool (!= h.rule "fallbackNoPrint")) viaMatch))
        (cases (fold (fn [(a (List pl/PerfHit)) (n tr/Node)] -> (List pl/PerfHit) (listAppend a (caseHits text def n))) (list) nodes))]
    (dedupe (listAppend fallback (listAppend rest (listAppend (defaultHits text def nodes) (listAppend (cacheHits text def) cases))))))

fn lintLoud text: String -> (List pl/PerfHit)
  (lintLoudWith text (printersOf text))

fn lintLoudWith text: String printers: (List String) -> (List pl/PerfHit)
  (fold (fn [(acc (List pl/PerfHit)) (d pl/FnDef)] -> (List pl/PerfHit)
          (let [(hits (fnLoud text printers d))]
            (listAppend acc (if (pl/markedAbove text d.start "(:m :loud ok :do ") (map (fn [(h pl/PerfHit)] -> pl/PerfHit (with h :supp true)) hits) hits))))
        (list) (pl/fnDefs text))

fn loudRow path: String text: String h: pl/PerfHit -> String
  (let [(lc (pl/lineColOf text h.offset))]
    (str "(:loudLint :rule " h.rule " :at " (pl/quoted (str path ":" (stringFromInt64 (pairFirst lc)) ":" (stringFromInt64 (pairSecond lc)))) " :fn " (pl/quoted h.fnName) " :why " (pl/quoted h.why) " :fix " (pl/quoted h.fix) " :sev " (loudSeverityName (loudSeverityOf h.rule)) (if h.supp " :supp true" "") ")"))
