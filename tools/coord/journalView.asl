(module asl-tools/coord/journalView
  :x [syncView! unitLines! allLines! unitOfLine viewBase]
  :i [(asl-syntax/core/bytesText :a bt) (asl-tools/coord/journal :a cj) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr)])

(schema ViewState
  (:f off Int64) (:f pend Int64) (:f head String))

; (:m :ref COND-JOURNAL-READONCE :do "an incremental per-unit view of the append-only conductor journal, <store>/jview: u/ID.asn holds every good row whose first :unit is ID in journal order, state.asn the byte offset consumed and a digest of the journal's first 4 KB. A call reads only the bytes appended since that offset (through the last complete line; rows cj/tolerant rejects are dropped as before); a shrunk journal, a changed head digest or an interrupted sync (pend differs from off) rebuilds the view from byte 0. Replaces the whole-journal read a per-unit site did, 550 reads and 12 GB per tick on node2 2026-12-04")
fn viewBase dir: String -> String
  (str dir "/jview")

fn statePath dir: String -> String
  (str (viewBase dir) "/state.asn")

fn allPath dir: String -> String
  (str (viewBase dir) "/all.asn")

fn unitPath dir: String id: String -> String
  (str (viewBase dir) "/u/" id ".asn")

fn chunkBytes -> Int64
  8388608

fn idChar? c: String -> Bool
  (or (and (>= c "0") (<= c "9")) (or (and (>= c "A") (<= c "Z")) (or (and (>= c "a") (<= c "z")) (or (= c "-") (or (= c "_") (= c "."))))))

fn idOk? id: String -> Bool
  (and (not (stringEmpty? id)) (and (not (stringStartsWith? id ".")) (listAll? (fn [(i Int64)] -> Bool (idChar? (optionOr (stringSlice id i (+ i 1)) ""))) (range 0 (stringLength id)))))

; (:m :ref COND-JOURNAL-READONCE :do "the unit a journal row is about: the value of its first :unit key, quoted or bare, empty when it has none")
fn unitOfLine line: String -> String
  (match (stringIndexOf line " :unit ")
    ((none) "")
    ((some i)
      (let [(rest (optionOr (stringSlice line (+ i 7) (stringLength line)) ""))
            (bare (if (stringStartsWith? rest "\"") (optionOr (stringSlice rest 1 (stringLength rest)) "") rest))
            (cut (fn [(s String) (m String)] -> String (optionOr (listHead (stringSplit s m)) "")))]
        (cut (cut (cut bare "\"") " ") ")"))))

fn ! headDigest path: String -> String
  (match (fileReadRange path 0 4096)
    ((ok bs) (bytesSha256 bs))
    ((err _) ""))

fn ! readState dir: String -> ViewState
  (let [(raw (resultOr (fileReadString (statePath dir)) ""))]
    (match (st/rowFields (stringTrim raw) "jview")
      ((err _) (ViewState :off -1 :pend -1 :head ""))
      ((ok fs) (ViewState :off (st/intField fs "off") :pend (st/intField fs "pend") :head (st/textField fs "head")))))

fn ! writeState! dir: String off: Int64 pend: Int64 head: String -> Bool
  (ok? (fileWrite (statePath dir) (str "(:jview :off " (stringFromInt64 off) " :pend " (stringFromInt64 pend) " :head " (st/q head) ")\n")))

fn ! wipe! dir: String -> Bool
  (let [(r (fr/runOneLimited (fr/job (list "rm" "-rf" (viewBase dir)) "." (fr/childEnv (list))) (fr/limits 120 0)))]
    (= r.exit 0))

; (:m :ref COND-JOURNAL-READONCE :do "one chunk: the complete lines of the bytes from off, good rows grouped by unit and appended to their files between the pend and off state writes; returns the offset consumed (off when the chunk holds no complete line)")
fn ! consume! dir: String path: String off: Int64 size: Int64 head: String -> Int64
  (let [(len (min (chunkBytes) (- size off)))]
    (match (fileReadRange path off len)
      ((err _) off)
      ((ok bs)
        (let [(text (bt/bytesToString bs))
              (parts (stringSplit text "\n"))
              (partial (optionOr (listLast parts) ""))
              (used (- len (bytesLength (stringToBytes partial))))
              (done (listTake parts (- (listLength parts) 1)))
              (good (cj/tolerant (stringJoin done "\n")))
              (groups (fold (fn [(m (Map String (List String))) (l String)] -> (Map String (List String))
                              (let [(u (unitOfLine l))]
                                (if (stringEmpty? u) m (mapSet m u (cons l (mapGetOr m u (list)))))))
                            (mapEmpty) good))
              (_ (writeState! dir off (+ off used) head))
              (_ (dirCreate (str (viewBase dir) "/u")))
              (_ (if (listEmpty? good) true (ok? (fileAppend (allPath dir) (str (stringJoin good "\n") "\n")))))
              (_ (map (fn [(u String)] -> Bool
                        (if (idOk? u) (ok? (fileAppend (unitPath dir u) (str (stringJoin (listReverse (mapGetOr groups u (list))) "\n") "\n"))) false))
                      (mapKeys groups)))
              (_ (writeState! dir (+ off used) (+ off used) head))]
          (+ off used)))))

fn ! consumeAll! dir: String path: String off: Int64 size: Int64 head: String -> Int64
  (if (>= off size) off
    (let [(next (consume! dir path off size head))]
      (if (<= next off) off (consumeAll! dir path next size head))))

; (:m :ref COND-JOURNAL-READONCE :do "bring the view up to the journal's size under the view lock and return the bytes read; a missing or invalid view is rebuilt from byte 0")
fn ! syncView! dir: String -> Int64
  (let [(path (journalFile dir))
        (size (resultOr (fileSize path) 0))]
    (if (<= size 0) 0
      (let [(_ (dirCreate (viewBase dir)))]
        (match (fileLockWait (str (viewBase dir) "/.lock") true 60000)
          ((err e) (do (eprintln (str "jview: lock refused: " e)) 0))
          ((ok fd)
            (let [(head (headDigest path))
                  (s0 (readState dir))
                  (valid (and (>= s0.off 0) (and (= s0.off s0.pend) (and (<= s0.off size) (= s0.head head)))))
                  (_ (if valid true (wipe! dir)))
                  (_ (if valid false (ok? (dirCreate (str (viewBase dir) "/u")))))
                  (from (if valid s0.off 0))
                  (_ (if valid true (writeState! dir 0 0 head)))
                  (end (consumeAll! dir path from size head))
                  (_ (fdClose fd))]
              (- end from)))))))

fn journalFile dir: String -> String
  (str dir "/journal.asn")

; (:m :ref COND-JOURNAL-READONCE :do "the good journal rows about one unit in journal order, after bringing the view up to date; an id the view cannot hold as a file name is answered from the whole journal, printed")
fn ! unitLines! dir: String id: String -> (List String)
  (if (not (idOk? id))
    (let [(_ (eprintln (str "jview: id not indexable, reading the whole journal: " id)))]
      (filter (fn [(l String)] -> Bool (= (unitOfLine l) id)) (cj/tolerant (resultOr (fileReadString (journalFile dir)) ""))))
    (let [(_ (syncView! dir))]
      (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines (resultOr (fileReadString (unitPath dir id)) "")))))

; (:m :ref COND-JOURNAL-READONCE :do "every good journal row in order, from the view's all file after a sync that reads only the appended bytes; the one whole-journal read a site without a unit makes is of the view file, never a reparse of journal.asn")
fn ! allLines! dir: String -> (List String)
  (let [(_ (syncView! dir))]
    (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringLines (resultOr (fileReadString (allPath dir)) ""))))
