(module asl-intel/symIndex
  :x [DefRow Lookup IndexStats defsFor! indexKey textId entryPath entryText parseEntry noStats addLookup statsText defaultStore]
  :i [])

; (:m :ref TP-SYMINDEX :do "a content-keyed cache of the definitions a builder finds in one file: the key hashes the builder tag, the language and the whole text, so an edited file, a new extractor (new tag) or a renamed language is a new key and an old entry can never answer; entries are immutable and safe to share across worktrees and agents")
(schema DefRow (:f line Int64) (:f name String))

(schema Lookup (:f rows (List DefRow)) (:f hit Bool) (:f rebuilt Bool) (:f pinned Bool) (:f writeError String))

(schema IndexStats (:f unpinned Int64) (:f hits Int64) (:f built Int64) (:f rebuilt Int64) (:f writeErrors Int64) (:f lastError String) (:f store String))

; (:m :ref TP-SYMINDEX :do "contentId names the exact bytes the rows were built from: a git blob oid of the raw file (git hash-object --no-filters) or a sha256 of the text; a builder tag and the language complete the key")
fn indexKey tag: String lang: String contentId: String -> String
  (bytesSha256 (stringToBytes (str "symIndex/1\x00" tag "\x00" lang "\x00" contentId)))

fn textId text: String -> String
  (str "sha256:" (bytesSha256 (stringToBytes text)))

fn defaultStore home: String -> String
  (if (stringEmpty? home) "" (str home "/.asl/cache/symIndex/v1"))

fn entryPath store: String key: String -> String
  (str store "/" (optionOr (stringSlice key 0 2) "xx") "/" key ".asn")

fn esc s: String -> String
  (stringReplace (stringReplace (stringReplace s "\\" "\\\\") "\"" "\\\"") "\n" "\\n")

fn unesc s: String -> String
  (stringReplace (stringReplace (stringReplace (stringReplace s "\\\\" "\x01") "\\n" "\n") "\\\"" "\"") "\x01" "\\")

fn entryText key: String rows: (List DefRow) -> String
  (str "(:symIndex :key \"" key "\" :rows " (stringFromInt64 (listLength rows)) ")\n"
       (stringJoin (map (fn [(r DefRow)] -> String (str "(:d " (stringFromInt64 r.line) " \"" (esc r.name) "\")\n")) rows) ""))

fn parseRow line: String -> (Option DefRow)
  (if (not (and (stringStartsWith? line "(:d ") (stringEndsWith? line "\")")))
    (none)
    (let [(body (optionOr (stringSlice line 4 (- (stringLength line) 2)) ""))]
      (match (stringIndexOf body " \"")
        ((none) (none))
        ((some sp) (match (stringToInt64 (optionOr (stringSlice body 0 sp) ""))
                     ((none) (none))
                     ((some n) (some (DefRow :line n :name (unesc (optionOr (stringSlice body (+ sp 2) (stringLength body)) ""))))))))))

; (:m :ref TP-SYMINDEX :do "an entry answers only when its header names the requested key and its row count matches the rows read; anything else (a truncated write, another key, a hand edit) is a miss that rebuilds, never old rows")
fn parseEntry key: String text: String -> (Option (List DefRow))
  (let [(lines (filter (fn [(l String)] -> Bool (not (stringEmpty? l))) (stringSplit text "\n")))
        (head (optionOr (listHead lines) ""))
        (prefix (str "(:symIndex :key \"" key "\" :rows "))]
    (if (not (and (stringStartsWith? head prefix) (stringEndsWith? head ")")))
      (none)
      (let [(want (stringToInt64 (optionOr (stringSlice head (stringLength prefix) (- (stringLength head) 1)) "")))
            (parsed (map parseRow (optionOr (listTail lines) (list))))
            (rows (map (fn [(o (Option DefRow))] -> DefRow (optionOr o (DefRow :line 0 :name ""))) parsed))]
        (if (and (= want (some (listLength parsed))) (listAll? some? parsed))
          (some rows)
          (none)))))

fn ! writeEntry! store: String key: String rows: (List DefRow) -> String
  (let [(path (entryPath store key))
        (dir (optionOr (stringSlice path 0 (- (stringLength path) (+ (stringLength key) 5))) store))
        (tmp (str path ".tmp" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (nowNs))))]
    (match (dirCreate dir)
      ((err e) (str "symIndex dir " dir ": " e))
      ((ok _) (match (fileWrite tmp (entryText key rows))
                ((err e) (str "symIndex write " tmp ": " e))
                ((ok _) (match (pathRename tmp path)
                          ((err e) (str "symIndex rename " path ": " e (match (pathRemove tmp) ((ok _) "") ((err e2) (str "; temp left: " e2)))))
                          ((ok _) "")))))))

; (:m :ref TP-SYMINDEX :do "an empty key means the content could not be pinned (it moved while it was hashed): rows are built and used once, never stored")
fn ! defsFor! store: String key: String text: String build: (fn [String] -> (List DefRow)) -> Lookup
  (if (or (stringEmpty? store) (stringEmpty? key))
    (Lookup :rows (build text) :hit false :rebuilt false :pinned (not (stringEmpty? key)) :writeError "")
    (let [(path (entryPath store key))
          (cached (match (fileReadString path) ((ok t) (some (parseEntry key t))) ((err _) (none))))]
      (match (optionOr cached (none))
        ((some rows) (Lookup :rows rows :hit true :rebuilt false :pinned true :writeError ""))
        ((none) (let [(rows (build text))]
                  (Lookup :rows rows :hit false :rebuilt (some? cached) :pinned true :writeError (writeEntry! store key rows)))))))

fn noStats store: String -> IndexStats
  (IndexStats :unpinned 0 :hits 0 :built 0 :rebuilt 0 :writeErrors 0 :lastError "" :store store)

fn addLookup s: IndexStats l: Lookup -> IndexStats
  (with s :unpinned (+ s.unpinned (if l.pinned 0 1))
          :hits (+ s.hits (if l.hit 1 0))
          :built (+ s.built (if l.hit 0 1))
          :rebuilt (+ s.rebuilt (if l.rebuilt 1 0))
          :writeErrors (+ s.writeErrors (if (stringEmpty? l.writeError) 0 1))
          :lastError (if (stringEmpty? l.writeError) s.lastError l.writeError))

; (:m :ref TP-SYMINDEX :do "every query says how its definitions were found: from the index, built now, rebuilt over a bad entry, or with no store at all; a write that failed is named, the answer itself is still computed from the file")
fn statsText s: IndexStats -> String
  (cond
    ((= (+ s.unpinned (+ s.hits s.built)) 0) "")
    ((stringEmpty? s.store) " :index (:store :none)")
    (else
      (str " :index (:hits " (stringFromInt64 s.hits) " :built " (stringFromInt64 s.built)
         (if (> s.unpinned 0) (str " :unpinned " (stringFromInt64 s.unpinned)) "")
         (if (> s.rebuilt 0) (str " :rebuilt " (stringFromInt64 s.rebuilt)) "")
         (if (> s.writeErrors 0) (str " :writeErrors " (stringFromInt64 s.writeErrors) " :lastError \"" (esc s.lastError) "\"") "")
         ")")))
