(module asl-forms/memOp :x [memStep!] :i [(asl-forms/kernel :a k) (asl-forms/vfs :a v) (asl-syntax/asl/asn :a asn) (asl-syntax/asl/paren :a prn) (asl-syntax/core/tree :a tr)])

(schema MemRow (:f raw String) (:f id String) (:f start Int64) (:f end Int64))

fn memHead id: Int64 -> String
  (str "  (:step :id " (stringFromInt64 id) " :op \"mem\"")

fn q s: String -> String
  (str "\"" (k/escapeAsnVal s) "\"")

fn fail id: Int64 code: String message: String -> k/EditOutcome
  (k/EditOutcome :lines (list (str (memHead id) " :status \"rejected\" :error-code \"" code "\" :message " (q message) ")")) :errCount 1)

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
  (if (not (safeMemRel? root rel)) (err "memory path must be relative and confined to .asl/mem") (readRows! (memPath root rel)))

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

fn findRow rows: (List MemRow) id: String -> (Option MemRow)
  (match (listHead rows) ((none) (none)) ((some r) (if (= r.id id) (some r) (findRow (optionOr (listTail rows) (list)) id))))

fn ! getOp id: Int64 root: String kw: (Map String String) -> k/EditOutcome
  (let [(rel (k/kwOr kw "file" "")) (key (k/kwOr kw "id" ""))]
    (if (or (not (safeRel? rel)) (stringEmpty? key)) (fail id ":ERR_INVALID_ARG" "get requires confined :file and :id")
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
      ((not (safeRel? rel)) (fail id ":ERR_BOUNDARY_VIOLATION" "memory path must be relative under .asl/mem"))
      ((stringEmpty? row) (fail id ":ERR_MISSING_ARG" "put requires :row"))
      ((and (err? parsed) (not (rowStructOk? row))) (fail id ":ERR_INVALID_ROW" "put row is not valid ASN"))
      (else (let [(key (rowIdLexical row))]
        (if (stringEmpty? key) (fail id ":ERR_INVALID_ROW" "row must have an id")
          (let [(path (memPath root rel)) (current (fileRows! root rel))]
            (match current ((err e) (fail id ":ERR_MEM_READ" e)) ((ok p)
              (if (> (countRows (pairSecond p) key) 1) (fail id ":ERR_DUPLICATE_ID" "memory ledger already has two rows with this id")
                (match (v/vfsContext! root) ((err e) (fail id ":ERR_STAGE_FAILED" e)) ((ok vs)
                  (let [(next (replaceRows (pairFirst p) (pairSecond p) key row))]
                    (match (v/stage! vs path next) ((err e) (fail id ":ERR_STAGE_FAILED" e)) ((ok _) (memOk id (str " :file " (q rel) " :rowId " (q key) " :staged true"))))))))))))))))

fn memStep! root: String id: Int64 kw: (Map String String) args: (List String) held: (List String) -> k/EditOutcome
  (let [(op (k/kwOr kw "op" (optionOr (listHead args) ""))) (memDir (memPath root ""))]
    (cond
      ((= op "list")
        (match (listDirRel (k/kwOr kw "dir" ""))
          ((none) (fail id ":ERR_BOUNDARY_VIOLATION" "ledger directory must stay under .asl/mem"))
          ((some relDir)
            (if (and (safeMemRel? root relDir) (not (v/isLink? memDir)))
              (let [(dir (memPath root relDir))
                    (files (listFiles! dir relDir))]
                (match files
                  ((err e) (fail id ":ERR_MEM_READ" e))
                  ((ok fs)
                    (match (countFiles! root fs)
                      ((err e) (fail id ":ERR_MEM_READ" e))
                      ((ok entries)
                        (memOk id (str " :count " (stringFromInt64 (listLength fs)) " :ledgers [" (stringJoin entries " ") "]")))))))
              (fail id ":ERR_BOUNDARY_VIOLATION" "ledger directory must stay under .asl/mem")))))
      ((= op "get") (getOp id root kw))
      ((= op "query") (queryOp id root kw))
      ((= op "put") (putOp! id root kw))
      (else (fail id ":ERR_INVALID_OP" "mem op must be list, get, query, or put"))))
