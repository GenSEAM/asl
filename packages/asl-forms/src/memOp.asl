(module asl-forms/memOp :x [memStep! strictTouched flushTargets] :i [(asl-forms/kernel :a k) (asl-forms/vfs :a v) (asl-forms/taskLedger :a tl) (asl-forms/memFind :a mf) (asl-syntax/asl/asn :a asn) (asl-syntax/asl/paren :a prn) (asl-syntax/asl/lex :a lx) (asl-syntax/core/tree :a tr)])

(schema MemRow (:f raw String) (:f id String) (:f start Int64) (:f end Int64))

fn memHead id: Int64 -> String
  (str "  (:step :id " (stringFromInt64 id) " :op \"mem\"")

fn q s: String -> String
  (str "\"" (k/escapeAsnVal s) "\"")

fn fail id: Int64 code: String message: String -> k/EditOutcome
  (k/EditOutcome :lines (list (str (memHead id) " :status \"rejected\" :error-code \"" code "\" :message " (q message) ")")) :errCount 1)

fn keyName k: String -> String
  (if (stringStartsWith? k ":")
    (keyName (optionOr (stringSlice k 1 (stringLength k)) ""))
    k)

fn memOk id: Int64 body: String -> k/EditOutcome
  (k/EditOutcome :lines (list (str (memHead id) " :status \"ok\"" body ")")) :errCount 0)

fn isDelimB b: Int64 -> Bool
  (or (= b 32) (or (= b 9) (or (= b 10) (or (= b 13) (or (= b 40) (or (= b 41) (or (= b 91) (or (= b 93) (or (= b 123) (or (= b 125) (or (= b 34) (or (= b 59) (= b 44)))))))))))))

fn scanAtomEndB bs: Bytes len: Int64 i: Int64 -> Int64
  (if (>= i len)
    i
    (if (isDelimB (bytesGet bs i))
      i
      (scanAtomEndB bs len (+ i 1))))

fn skipStringB bs: Bytes len: Int64 i: Int64 -> Int64
  (if (>= i len)
    len
    (let [(b (bytesGet bs i))]
      (cond
        ((= b 34) (+ i 1))
        ((= b 92) (skipStringB bs len (min (+ i 2) len)))
        (else (skipStringB bs len (+ i 1))))))

fn skipCommentB bs: Bytes len: Int64 i: Int64 -> Int64
  (if (>= i len)
    len
    (if (or (= (bytesGet bs i) 10) (= (bytesGet bs i) 13))
      i
      (skipCommentB bs len (+ i 1))))

fn skipDelimsB bs: Bytes len: Int64 i: Int64 -> Int64
  (if (>= i len)
    len
    (let [(b (bytesGet bs i))]
      (cond
        ((or (= b 32) (or (= b 9) (or (= b 10) (= b 13)))) (skipDelimsB bs len (+ i 1)))
        ((= b 59) (skipDelimsB bs len (skipCommentB bs len (+ i 1))))
        (else i))))

fn idValueAt text: String bs: Bytes len: Int64 i: Int64 -> String
  (let [(j (skipDelimsB bs len i))]
    (if (>= j len)
      ""
      (let [(k (if (= (bytesGet bs j) 40) (skipDelimsB bs len (+ j 1)) j))]
        (if (>= k len)
          ""
          (if (= (bytesGet bs k) 34)
            (optionOr (stringSlice text (+ k 1) (- (skipStringB bs len (+ k 1)) 1)) "")
            (optionOr (stringSlice text k (scanAtomEndB bs len k)) ""))))))

fn rowIdScan text: String bs: Bytes len: Int64 i: Int64 -> String
  (if (>= i len)
    ""
    (let [(b (bytesGet bs i))]
      (cond
        ((= b 34) (rowIdScan text bs len (skipStringB bs len (+ i 1))))
        ((= b 59) (rowIdScan text bs len (skipCommentB bs len (+ i 1))))
        ((isDelimB b) (rowIdScan text bs len (+ i 1)))
        (else
          (let [(end (scanAtomEndB bs len i))]
            (if (= (optionOr (stringSlice text i end) "") ":id")
              (idValueAt text bs len end)
              (rowIdScan text bs len end)))))))

fn rowIdLexical text: String -> String
  (let [(bs (stringToBytes text))]
    (rowIdScan text bs (bytesLength bs) 0))

fn elemRaw text: String el: tr/TreeElement -> String
  (optionOr (stringSlice text (tr/elementStart el) (tr/elementEnd el)) "")

fn rowFromElem text: String el: tr/TreeElement -> MemRow
  (let [(raw (elemRaw text el))]
    (MemRow :raw raw :id (rowIdLexical raw) :start (tr/elementStart el) :end (tr/elementEnd el)))

fn meaningfulKids kids: (List tr/TreeElement) -> (List tr/TreeElement)
  (filter (fn [(e tr/TreeElement)] -> Bool
            (and (not (prn/isTriviaElement e))
                 (match e
                   ((tr/elemToken tok) (not (listContains? (list "lparen" "rparen" "lbracket" "rbracket" "lbrace" "rbrace") tok.kind)))
                   ((tr/elemNode _) true))))
          kids)

fn allNodes? kids: (List tr/TreeElement) -> Bool
  (listAll? (fn [(e tr/TreeElement)] -> Bool (match e ((tr/elemNode _) true) ((tr/elemToken _) false))) kids)

fn wrapperRows text: String forms: (List tr/TreeElement) -> (Option (List tr/TreeElement))
  (if (!= (listLength forms) 1)
    (none)
    (match (listHead forms)
      ((none) (none))
      ((some el)
        (match el
          ((tr/elemToken _) (none))
          ((tr/elemNode node)
            (if (not (= node.kind "list"))
              (none)
              (let [(kids (meaningfulKids node.children))]
                (match (listHead kids)
                  ((none) (none))
                  ((some head)
                    (if (not (= (elemRaw text head) ":ledger"))
                      (none)
                      (let [(rows (optionOr (listTail kids) (list)))]
                        (if (and (not (listEmpty? rows)) (allNodes? rows))
                          (some rows)
                          (none)))))))))))))

fn rowStructOk? row: String -> Bool
  (let [(root (prn/parseString row))]
    (and (not (prn/hasErrors root)) (= (listLength (prn/topLevelForms root)) 1)))

fn ledgerRows text: String -> (Result (List MemRow) String)
  (let [(root (prn/parseString text))]
    (if (prn/hasErrors root)
      (err "invalid ASN ledger")
      (let [(forms (prn/topLevelForms root))
            (rows (optionOr (wrapperRows text forms) forms))]
        (ok (map (fn [(el tr/TreeElement)] -> MemRow (rowFromElem text el)) rows)))))

fn listFilesLoop! dir: String rel: String names: (List String) acc: (List String) -> (Result (List String) String)
  (match (listHead names)
    ((none) (ok acc))
    ((some name)
      (let [(full (k/joinPath dir name)) (r (if (stringEmpty? rel) name (str rel "/" name)))
            (tail (optionOr (listTail names) (list)))]
        (if (and (k/isDir! full) (not (v/isLink? full)))
          (match (listFiles! full r)
            ((err e) (err e))
            ((ok nested) (listFilesLoop! dir rel tail (listAppend acc nested))))
          (listFilesLoop! dir rel tail (if (and (stringEndsWith? name ".asn") (k/isFile! full)) (listAppend acc (list r)) acc))))))

fn listFiles! dir: String rel: String -> (Result (List String) String)
  (if (and (stringEmpty? rel) (not (k/isDir! dir)))
    (ok (list))
    (listFilesIn! dir rel))

fn listFilesIn! dir: String rel: String -> (Result (List String) String)
  (match (dirList dir)
    ((err e) (err e))
    ((ok names) (listFilesLoop! dir rel names (list))))

fn safeRel? path: String -> Bool
  (and (not (stringEmpty? path)) (not (stringStartsWith? path "/")) (not (listContains? (stringSplit path "/") "..")) (not (stringStartsWith? path "~")))

fn ! noLinkParts? current: String parts: (List String) -> Bool
  (match (listHead parts)
    ((none) true)
    ((some part)
      (let [(next (k/joinPath current part))]
        (and (not (v/isLink? next)) (noLinkParts? next (optionOr (listTail parts) (list)))))))

fn ! safeMemRel? root: String rel: String -> Bool
  (let [(aslDir (k/joinPath root ".asl")) (base (memPath root ""))]
    (and (not (v/isLink? aslDir)) (not (v/isLink? base))
         (or (stringEmpty? rel) (and (safeRel? rel) (noLinkParts? base (stringSplit rel "/"))))))

fn listDirRel dir: String -> (Option String)
  (cond
    ((or (stringEmpty? dir) (= dir ".asl/mem")) (some ""))
    ((stringStartsWith? dir ".asl/mem/")
      (let [(rel (optionOr (stringSlice dir 9 (stringLength dir)) ""))]
        (if (safeRel? rel) (some rel) (none))))
    ((safeRel? dir) (some dir))
    (else (none)))

fn memPath root: String rel: String -> String
  (k/joinPath (k/joinPath (k/joinPath root ".asl") "mem") rel)

fn readRows! path: String -> (Result (Pair String (List MemRow)) String)
  (match (fileReadString path) ((err e) (err e)) ((ok text) (match (ledgerRows text) ((err e) (err e)) ((ok rs) (ok (pair text rs))))))

fn fileRows! root: String rel: String -> (Result (Pair String (List MemRow)) String)
  (if (not (safeMemRel? root rel)) (err "memory path must stay under .asl/mem: give work/SH/x.asn or .asl/mem/work/SH/x.asn") (readRows! (memPath root rel)))

fn countFiles! root: String fs: (List String) -> (Result (List String) String)
  (match (listHead fs)
    ((none) (ok (list)))
    ((some rel)
      (match (fileRows! root rel)
        ((err e)
          (match (countFiles! root (optionOr (listTail fs) (list)))
            ((err later) (err later))
            ((ok rest) (ok (cons (str "(:file " (q rel) " :error " (q e) ")") rest)))))
        ((ok pair)
          (match (countFiles! root (optionOr (listTail fs) (list)))
            ((err e) (err e))
            ((ok rest) (ok (cons (str "(:ledger :file " (q rel) " :rows " (stringFromInt64 (listLength (pairSecond pair))) " )") rest))))))))

fn dirOf rel: String -> String
  (let [(parts (stringSplit rel "/"))]
    (stringJoin (listTake parts (- (listLength parts) 1)) "/"))

fn dirTotals fs: (List String) -> (List String)
  (let [(counts (fold (fn [(acc (Map String Int64)) (f String)] -> (Map String Int64)
                        (let [(d (dirOf f))] (mapSet acc d (+ 1 (optionOr (mapGet acc d) 0)))))
                      (mapEmpty) fs))]
    (map (fn [(d String)] -> String (str "(:dir " (q d) " :ledgers " (stringFromInt64 (optionOr (mapGet counts d) 0)) ")")) (listSort (mapKeys counts))))

fn findRow rows: (List MemRow) id: String -> (Option MemRow)
  (match (listHead rows) ((none) (none)) ((some r) (if (= r.id id) (some r) (findRow (optionOr (listTail rows) (list)) id))))

fn ! getOp id: Int64 root: String kw: (Map String String) -> k/EditOutcome
  (let [(rel (k/kwOr kw "file" "")) (key (k/kwOr kw "id" ""))]
    (if (or (not (safeRel? rel)) (stringEmpty? key)) (fail id ":ERR_INVALID_ARG" "get requires :id and a :file under .asl/mem: give work/SH/x.asn or .asl/mem/work/SH/x.asn")
      (match (fileRows! root rel) ((err e) (fail id ":ERR_MEM_READ" e)) ((ok pair)
        (match (findRow (pairSecond pair) key) ((none) (fail id ":ERR_NOT_FOUND" "memory row not found")) ((some row) (memOk id (str " :file " (q rel) " :row " (q row.raw)))))))))

fn queryRows rows: (List MemRow) text: String limit: Int64 acc: (List String) -> (List String)
  (if (or (<= limit 0) (listEmpty? rows)) (listReverse acc)
    (let [(r (optionOr (listHead rows) (MemRow :raw "" :id "" :start 0 :end 0))) (tail (optionOr (listTail rows) (list)))]
      (if (stringContains? r.raw text) (queryRows tail text (- limit 1) (cons r.raw acc)) (queryRows tail text limit acc))))

fn ! queryOp id: Int64 root: String kw: (Map String String) -> k/EditOutcome
  (let [(text (k/kwOr kw "text" "")) (rel (k/kwOr kw "file" "")) (lim (match (stringToInt64 (k/kwOr kw "limit" "100")) ((some n) (max 0 n)) ((none) 100)))
        (files (if (stringEmpty? rel) (listFiles! (memPath root "") "") (ok (list rel))))]
    (if (and (not (stringEmpty? rel)) (not (safeRel? rel))) (fail id ":ERR_BOUNDARY_VIOLATION" "memory path must stay under .asl/mem")
      (match files
        ((err e) (fail id ":ERR_MEM_READ" e))
        ((ok fs) (match (queryFiles root fs text lim (list))
          ((err e) (fail id ":ERR_MEM_READ" e))
          ((ok matches) (memOk id (str " :count " (stringFromInt64 (listLength matches)) " :rows [" (stringJoin matches " ") "]"))))))))

fn ! queryFiles root: String files: (List String) text: String limit: Int64 acc: (List String) -> (Result (List String) String)
  (if (or (listEmpty? files) (>= (listLength acc) limit)) (ok acc)
    (let [(f (optionOr (listHead files) "")) (tail (optionOr (listTail files) (list)))]
      (match (fileRows! root f)
        ((err e) (err e))
        ((ok p)
          (let [(found (queryRows (pairSecond p) text (- limit (listLength acc)) (list)))
                (tagged (map (fn [(r String)] -> String (str "(:row :file " (q f) " :value " (q r) ")")) found))]
            (queryFiles root tail text limit (listAppend acc tagged)))))))

fn replaceRows text: String rows: (List MemRow) id: String newRow: String -> String
  (let [(matching (findRow rows id))]
    (match matching ((none) (str (if (stringEndsWith? text "\n") text (str text "\n")) newRow "\n"))
      ((some target)
        (str (optionOr (stringSlice text 0 target.start) "") newRow
             (optionOr (stringSlice text target.end (stringLength text)) "")))))

fn countRows rows: (List MemRow) id: String -> Int64
  (match (listHead rows)
    ((none) 0)
    ((some r) (+ (if (= r.id id) 1 0) (countRows (optionOr (listTail rows) (list)) id))))

fn putOp! id: Int64 root: String kw: (Map String String) -> k/EditOutcome
  (let [(rel (k/kwOr kw "file" "")) (row (k/kwOr kw "row" "")) (parsed (asn/asnRead row))]
    (cond
      ((not (safeRel? rel)) (fail id ":ERR_BOUNDARY_VIOLATION" "memory path must stay under .asl/mem: give work/SH/x.asn or .asl/mem/work/SH/x.asn"))
      ((stringEmpty? row) (fail id ":ERR_MISSING_ARG" "put requires :row"))
      ((err? parsed) (strictFail id (rowIdLexical row) row "put"))
      (else (let [(key (rowIdLexical row))]
        (if (stringEmpty? key) (fail id ":ERR_INVALID_ROW" "row must have an id")
          (stageRow! id root rel key row false))))))

fn atomToken? s: String -> Bool
  (and (not (stringEmpty? (stringTrim s))) (not (listContains? (list "(" ")" "[" "]" "{" "}") s)) (not (stringStartsWith? s "\"")) (not (stringStartsWith? s ";")))

fn badAtom? s: String -> Bool
  (and (atomToken? s) (err? (asn/asnRead (str "(:u :v " s ")"))))

fn errTokenText raw: String -> (Option String)
  (listHead (filter (fn [(s String)] -> Bool (badAtom? s)) (map (fn [(t tr/Token)] -> String (optionOr (stringSlice raw t.start t.end) "")) (lx/tokenize raw))))

fn strictDetail raw: String -> String
  (match (errTokenText raw)
    ((some tok) (str ": token " tok " is not strict ASN, quote it as " (q tok)))
    ((none) ": unbalanced or malformed form"))

fn strictFail id: Int64 key: String raw: String what: String -> k/EditOutcome
  (fail id ":ERR_INVALID_ROW" (str what " row " (if (stringEmpty? key) "(no id)" key) " is not strict ASN" (strictDetail raw)))

fn stagedRows! root: String rel: String path: String -> (Result (Pair String (List MemRow)) String)
  (match (v/vfsContext! root)
    ((err _) (fileRows! root rel))
    ((ok vs)
      (match (v/stagedContent! vs path)
        ((none) (fileRows! root rel))
        ((some text) (match (ledgerRows text) ((err e) (err e)) ((ok rs) (ok (pair text rs))))))))

fn stageRow! id: Int64 root: String rel: String key: String row: String requireNew: Bool -> k/EditOutcome
  (let [(path (memPath root rel)) (current (stagedRows! root rel path))]
    (match current
      ((err e) (fail id ":ERR_MEM_READ" e))
      ((ok p)
        (cond
          ((> (countRows (pairSecond p) key) 1) (fail id ":ERR_DUPLICATE_ID" "memory ledger already has two rows with this id"))
          ((and requireNew (some? (findRow (pairSecond p) key))) (fail id ":ERR_DUPLICATE_ID" "memory ledger already has a row with this id"))
          (else
            (match (v/vfsContext! root)
              ((err e) (fail id ":ERR_STAGE_FAILED" e))
              ((ok vs)
                (match (v/stage! vs path (replaceRows (pairFirst p) (pairSecond p) key row))
                  ((err e) (fail id ":ERR_STAGE_FAILED" e))
                  ((ok _) (memOk id (str " :file " (q rel) " :rowId " (q key) " :staged true")))))))))))

fn rowFields v: asn/AsnValue -> (Option (List asn/AsnField))
  (match v
    ((asn/asnCtor _ fs) (some fs))
    ((asn/asnTagged _ fs _) (some fs))
    ((asn/asnRec fs) (some fs))
    (_ (none)))

fn withFields v: asn/AsnValue fs: (List asn/AsnField) -> asn/AsnValue
  (match v
    ((asn/asnCtor t _) (asn/asnCtor t fs))
    ((asn/asnTagged t _ ch) (asn/asnTagged t fs ch))
    (_ (asn/asnRec fs)))

fn keyFor fs: (List asn/AsnField) field: String -> String
  (match (listHead fs)
    ((some f) (if (stringStartsWith? f.key ":") (str ":" field) field))
    ((none) (str ":" field)))

fn setFieldIn fs: (List asn/AsnField) field: String val: asn/AsnValue -> (List asn/AsnField)
  (if (listAny? (fn [(f asn/AsnField)] -> Bool (= (keyName f.key) field)) fs)
    (map (fn [(f asn/AsnField)] -> asn/AsnField (if (= (keyName f.key) field) (asn/AsnField :key f.key :val val) f)) fs)
    (listAppend fs (list (asn/AsnField :key (keyFor fs field) :val val))))

fn parseValue text: String -> (Result asn/AsnValue String)
  (match (asn/asnRead (str "(:u :v " text ")"))
    ((err e) (err e))
    ((ok w)
      (match (rowFields w)
        ((some fs) (if (= (listLength fs) 1) (ok (match (listHead fs) ((some f) f.val) ((none) (asn/asnNil)))) (err "value must be one ASN value")))
        ((none) (err "value must be one ASN value")))))

fn setOp! id: Int64 root: String kw: (Map String String) -> k/EditOutcome
  (let [(rel (k/kwOr kw "file" "")) (key (k/kwOr kw "id" "")) (field (keyName (k/kwOr kw "field" "")))
        (hasVal (some? (mapGet kw "value"))) (parsed (parseValue (optionOr (mapGet kw "value") "")))]
    (cond
      ((not (safeRel? rel)) (fail id ":ERR_BOUNDARY_VIOLATION" "memory path must stay under .asl/mem: give work/SH/x.asn or .asl/mem/work/SH/x.asn"))
      ((or (stringEmpty? key) (stringEmpty? field) (not hasVal)) (fail id ":ERR_MISSING_ARG" "set requires :file :id :field :value"))
      ((= field "state") (fail id ":ERR_USE_MOVE" "state changes only through (:mem :op move)"))
      ((err? parsed) (fail id ":ERR_INVALID_ARG" (str "set :value is not strict ASN" (strictDetail (optionOr (mapGet kw "value") "")))))
      (else
        (match (stagedRows! root rel (memPath root rel))
          ((err e) (fail id ":ERR_MEM_READ" e))
          ((ok p)
            (match (findRow (pairSecond p) key)
              ((none) (fail id ":ERR_NOT_FOUND" "memory row not found"))
              ((some row)
                (match (asn/asnRead row.raw)
                  ((err _) (strictFail id key row.raw "stored"))
                  ((ok rv)
                    (match (rowFields rv)
                      ((none) (fail id ":ERR_INVALID_ROW" "row has no keyword fields"))
                      ((some fs)
                        (let [(newVal (resultOr parsed (asn/asnNil))) (issues (fieldIssues rv field newVal))]
                          (if (listEmpty? issues)
                            (stageRow! id root rel key (asn/asnWrite (withFields rv (setFieldIn fs field newVal))) false)
                            (fail id ":ERR_TASK_SCHEMA" (str "task row refused: " (stringJoin issues ", "))))))))))))))))

fn taskFields v: asn/AsnValue -> (Option (List asn/AsnField))
  (match v
    ((asn/asnTagged t fs _) (if (= (keyName t) "u") (some fs) (none)))
    ((asn/asnCtor t fs) (if (= (keyName t) "u") (some fs) (none)))
    (_ (none)))

fn rowIssues v: asn/AsnValue -> (List String)
  (match (taskFields v) ((some fs) (tl/taskIssues fs)) ((none) (list)))

fn fieldIssues rv: asn/AsnValue field: String val: asn/AsnValue -> (List String)
  (match (taskFields rv) ((some _) (tl/taskFieldIssue field (tl/valText val))) ((none) (list)))

fn ! warnDup out: k/EditOutcome warn: String -> k/EditOutcome
  (if (> out.errCount 0) out
    (let [(l (optionOr (listHead out.lines) "")) (n (stringLength l))]
      (do (eprintln (str "asl: mem add: likely duplicate " warn))
          (k/EditOutcome :lines (list (str (optionOr (stringSlice l 0 (- n 1)) "") " :dedup \"warn\" :dedupSees \"disk and rows staged in this transaction\" " warn ")")) :errCount 0))))

fn addOp! id: Int64 root: String kw: (Map String String) -> k/EditOutcome
  (let [(rel (k/kwOr kw "file" "")) (row (k/kwOr kw "row" "")) (parsed (asn/asnRead row))]
    (cond
      ((not (safeRel? rel)) (fail id ":ERR_BOUNDARY_VIOLATION" "memory path must stay under .asl/mem: give work/SH/x.asn or .asl/mem/work/SH/x.asn"))
      ((stringEmpty? row) (fail id ":ERR_MISSING_ARG" "add requires :row"))
      ((err? parsed) (strictFail id (rowIdLexical row) row "add"))
      (else (let [(key (rowIdLexical row))]
        (if (stringEmpty? key) (fail id ":ERR_INVALID_ROW" "row must have an id")
          (let [(issues (rowIssues (resultOr parsed (asn/asnNil))))]
            (if (listEmpty? issues) (let [(staged (match (stagedRows! root rel (memPath root rel)) ((ok p) (pairFirst p)) ((err _) "")))
                  (hits (mf/dupOpen! root rel staged row key (k/kwOr kw "overrides" "")))
                  (mode (k/kwOr kw "dedup" "warn"))]
              (cond
                ((listEmpty? hits) (stageRow! id root rel key row true))
                ((= mode "refuse") (mf/dupRefusal id (listTake hits (min 3 (listLength hits)))))
                (else (warnDup (stageRow! id root rel key row true) (mf/dupWarn (listTake hits (min 3 (listLength hits))))))))
              (fail id ":ERR_TASK_SCHEMA" (str "task row refused: " (stringJoin issues ", "))))))))))


fn fieldValue fs: (List asn/AsnField) name: String -> asn/AsnValue
  (match (listHead (filter (fn [(f asn/AsnField)] -> Bool (= (keyName f.key) name)) fs))
    ((some f) f.val)
    ((none) (asn/asnNil)))

fn journalRow id: String from: String to: String by: String at: String ev: String why: String -> String
  (str "(:t :id " (q id) " :from " from " :to " to " :by " (q by) " :at " at " :ev " ev (if (stringEmpty? why) "" (str " :why " (q why))) ")")

fn appendJournal! root: String rel: String line: String -> (Result Unit String)
  (let [(path (memPath root rel))]
    (match (v/vfsContext! root)
      ((err e) (err e))
      ((ok vs)
        (let [(base (match (v/stagedContent! vs path)
                      ((some t) t)
                      ((none) (resultOr (fileReadString path) ""))))]
          (v/stage! vs path (str (if (or (stringEmpty? base) (stringEndsWith? base "\n")) base (str base "\n")) line "\n"))))))

fn moveOp! id: Int64 root: String kw: (Map String String) -> k/EditOutcome
  (let [(rel (k/kwOr kw "file" "")) (key (k/kwOr kw "id" "")) (to (keyName (k/kwOr kw "to" "")))
        (by (k/kwOr kw "by" "")) (why (k/kwOr kw "why" ""))
        (at (k/kwOr kw "at" (stringFromInt64 (/ (nowNs) 1000000))))
        (evParsed (parseValue (k/kwOr kw "ev" "()")))]
    (cond
      ((not (safeRel? rel)) (fail id ":ERR_BOUNDARY_VIOLATION" "memory path must stay under .asl/mem: give work/SH/x.asn or .asl/mem/work/SH/x.asn"))
      ((or (stringEmpty? key) (stringEmpty? to)) (fail id ":ERR_MISSING_ARG" "move requires :file :id :to"))
      ((not (tl/knownState? to)) (fail id ":ERR_TASK_SCHEMA" (str "unknown state " to)))
      ((err? evParsed) (fail id ":ERR_INVALID_ARG" (str "move :ev is not strict ASN" (strictDetail (k/kwOr kw "ev" "")))))
      ((and (= to "superseded") (stringEmpty? by)) (fail id ":ERR_TASK_SCHEMA" "move to superseded requires :by (the superseding id)"))
      ((and (= to "parked") (stringEmpty? why)) (fail id ":ERR_TASK_SCHEMA" "move to parked requires :why"))
      (else
        (match (stagedRows! root rel (memPath root rel))
          ((err e) (fail id ":ERR_MEM_READ" e))
          ((ok p)
            (match (findRow (pairSecond p) key)
              ((none) (fail id ":ERR_NOT_FOUND" "memory row not found"))
              ((some row)
                (match (asn/asnRead row.raw)
                  ((err _) (strictFail id key row.raw "stored"))
                  ((ok rv)
                    (match (taskFields rv)
                      ((none) (fail id ":ERR_INVALID_ROW" "move needs a (:u ...) task row"))
                      ((some fs)
                        (let [(from (tl/valText (fieldValue fs "state")))]
                          (if (not (tl/moveAllowed? from to))
                            (fail id ":ERR_ILLEGAL_TRANSITION" (str "no move from " (if (stringEmpty? from) "none" from) " to " to))
                            (let [(fs1 (setFieldIn fs "state" (asn/asnSym to)))
                                  (fs2 (if (= to "superseded") (setFieldIn fs1 "by" (asn/asnSym by)) fs1))
                                  (fs3 (if (= to "parked") (setFieldIn fs2 "parkedWhy" (asn/asnStr (q why))) fs2))
                                  (jr (journalRow key from to (if (stringEmpty? by) "agent" by) at (asn/asnWrite (resultOr evParsed (asn/asnNil))) why))]
                              (let [(out (stageRow! id root rel key (asn/asnWrite (withFields rv fs3)) false))]
                                (if (> out.errCount 0) out
                                  (match (appendJournal! root (tl/journalRel rel) jr)
                                    ((err e) (fail id ":ERR_STAGE_FAILED" (str "ledger staged, journal failed, discard: " e)))
                                    ((ok _) (memOk id (str " :file " (q rel) " :rowId " (q key) " :from " from " :to " to " :journal " (q (tl/journalRel rel)) " :staged true"))))))))))))))))))))

fn auditLines rows: (List MemRow) limit: Int64 -> (Pair Int64 (List String))
  (let [(bad (filter (fn [(x String)] -> Bool (not (stringEmpty? x))) (map (fn [(r MemRow)] -> String
                (match (asn/asnRead r.raw)
                  ((ok v) (let [(is (rowIssues v))] (if (listEmpty? is) "" (str "(:row :id " (q r.id) " :issues " (q (stringJoin is ", ")) ")"))))
                  ((err _) (str "(:row :id " (q r.id) " :issues \"not valid ASN\")")))) rows)))]
    (pair (listLength bad) (listTake bad limit)))

fn taskCount rows: (List MemRow) -> Int64
  (listLength (filter (fn [(r MemRow)] -> Bool (match (asn/asnRead r.raw) ((ok v) (some? (taskFields v))) ((err _) false))) rows))

fn auditOp! id: Int64 root: String kw: (Map String String) -> k/EditOutcome
  (let [(rel (k/kwOr kw "file" "")) (lim (match (stringToInt64 (k/kwOr kw "limit" "20")) ((some n) (max 0 n)) ((none) 20)))]
    (if (not (safeRel? rel)) (fail id ":ERR_BOUNDARY_VIOLATION" "memory path must stay under .asl/mem: give work/SH/x.asn or .asl/mem/work/SH/x.asn")
      (match (stagedRows! root rel (memPath root rel))
        ((err e) (fail id ":ERR_MEM_READ" e))
        ((ok p)
          (let [(res (auditLines (pairSecond p) lim))]
            (memOk id (str " :file " (q rel) " :rows " (stringFromInt64 (listLength (pairSecond p))) " :tasks " (stringFromInt64 (taskCount (pairSecond p))) " :invalid " (stringFromInt64 (pairFirst res)) " :shown " (stringFromInt64 (listLength (pairSecond res))) " :page [" (stringJoin (pairSecond res) " ") "]")))))))

; (:m :ref TASK-LEDGER :do "a staged .asl/mem ledger about to be flushed: the first row the strict reader rejects and the disk file did not already hold byte for byte; empty when every touched row is strict, so legacy rows already on disk never block an unrelated edit")
fn strictTouched rel: String staged: String before: String -> String
  (match (ledgerRows staged)
    ((err e) (match (ledgerRows before) ((ok _) (str " :file " (q rel) " :strictRow \"(ledger)\" :checkMessage " (q e))) ((err _) "")))
    ((ok rows)
      (let [(old (match (ledgerRows before) ((ok bs) (map (fn [(r MemRow)] -> String r.raw) bs)) ((err _) (list))))
            (bad (listHead (filter (fn [(r MemRow)] -> Bool (and (err? (asn/asnRead r.raw)) (not (listContains? old r.raw)))) rows)))]
        (match bad
          ((none) "")
          ((some r) (str " :file " (q rel) " :strictRow " (q (if (stringEmpty? r.id) "(no id)" r.id)) " :checkMessage " (q (str "row " r.id " is not strict ASN" (strictDetail r.raw)))))))))

; (:m :ref TASK-LEDGER :do "a :file or :dir may be written mem-relative (work/SH/x.asn) or repo-relative (.asl/mem/work/SH/x.asn); both resolve to the same ledger, and the refusals name both forms")
fn normMemPath s: String -> String
  (cond
    ((stringStartsWith? s "./") (normMemPath (optionOr (stringSlice s 2 (stringLength s)) "")))
    ((stringStartsWith? s ".asl/mem/") (optionOr (stringSlice s 9 (stringLength s)) ""))
    (else s))

; (:m :ref TASK-LEDGER :do "the repo-relative paths a mem write stages, so a :flush true on the same form lands exactly them: the ledger, and for move its journal")
fn flushTargets op: String file: String -> (List String)
  (let [(rel (normMemPath file))
        (main (str ".asl/mem/" rel))]
    (if (= op "move") (list main (str ".asl/mem/" (tl/journalRel rel))) (list main)))

fn fileDir rel: String -> String
  (let [(parts (stringSplit rel "/"))]
    (if (<= (listLength parts) 1) "." (stringJoin (listTake parts (- (listLength parts) 1)) "/")))

fn uniqDirs fs: (List String) -> (List String)
  (listReverse (fold (fn [(acc (List String)) (f String)] -> (List String) (if (listContains? acc (fileDir f)) acc (cons (fileDir f) acc))) (list) fs))

fn dirTotal fs: (List String) d: String -> String
  (str "(:dir " (q d) " :ledgers " (stringFromInt64 (listLength (filter (fn [(f String)] -> Bool (= (fileDir f) d)) fs))) ")")

; (:m :ref TASK-LEDGER :do "list pages ledger rows by :limit (default 50), reports :more and per-dir totals so the receipt stays small")
fn listOp! id: Int64 root: String kw: (Map String String) fs: (List String) -> k/EditOutcome
  (let [(lim (match (stringToInt64 (k/kwOr kw "limit" "50")) ((some n) (max 0 n)) ((none) 50)))
        (total (listLength fs))
        (shown (listTake fs lim))
        (totals (map (fn [(d String)] -> String (dirTotal fs d)) (uniqDirs fs)))]
    (match (countFiles! root shown)
      ((err e) (fail id ":ERR_MEM_READ" e))
      ((ok entries)
        (memOk id (str " :count " (stringFromInt64 total) " :shown " (stringFromInt64 (listLength shown)) " :more " (stringFromInt64 (- total (listLength shown))) " :dirs [" (stringJoin totals " ") "] :ledgers [" (stringJoin entries " ") "]")))))


fn memStep! root: String id: Int64 kw: (Map String String) args: (List String) held: (List String) -> k/EditOutcome
  (memStepIn! root id (mapSet (mapSet kw "file" (normMemPath (k/kwOr kw "file" ""))) "dir" (normMemPath (k/kwOr kw "dir" ""))) args held)

fn memStepIn! root: String id: Int64 kw: (Map String String) args: (List String) held: (List String) -> k/EditOutcome
  (let [(op (k/kwOr kw "op" (optionOr (listHead args) ""))) (memDir (memPath root ""))]
    (cond
      ((= op "list")
        (match (listDirRel (k/kwOr kw "dir" ""))
          ((none) (fail id ":ERR_BOUNDARY_VIOLATION" "ledger directory must stay under .asl/mem"))
          ((some relDir)
            (if (and (safeMemRel? root relDir) (not (v/isLink? memDir)))
              (match (listFiles! (memPath root relDir) relDir)
                ((err e) (fail id ":ERR_MEM_READ" e))
                ((ok fs) (listOp! id root kw fs)))
              (fail id ":ERR_BOUNDARY_VIOLATION" "ledger directory must stay under .asl/mem")))))
      ((= op "get") (getOp id root kw))
      ((= op "query") (queryOp id root kw))
      ((= op "put") (putOp! id root kw))
      ((= op "set") (setOp! id root kw))
      ((= op "find") (mf/findOp! id root kw))
      ((= op "add") (addOp! id root kw))
      ((= op "audit") (auditOp! id root kw))
      ((= op "move") (moveOp! id root kw))
      (else (fail id ":ERR_INVALID_OP" "mem op must be list, get, query, find, put, set, add, audit, or move"))))
