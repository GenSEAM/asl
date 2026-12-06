(module asl-index/store
  :x [Store Got indexerId defaultRoot! storeAt rowPath rowGet! rowPut! rowFor!]
  :i [(asl-index/row :a row)])

; (:m :ref IDX-ROWS :do "a row is a function of its blob, the file kind its path names and the indexer id, so the store key carries all three (the same blob at a .gitkeep and at an .asl is two rows): when the package's own closure or derived.asn changes, every row is re-keyed and no old row can be read as a new one")
(schema Store (:f root String) (:f indexer String))

(schema Got (:f row row/Row) (:f reused Bool))

; (:m :ref IDX-ROWS :do "the indexer id is the digest of the blobs the package's own closure is made of and of the derived.asn blob; the caller passes both lists in, since reading derived.asn is another unit's job")
fn indexerId derivedBlob: String closureBlobs: (List String) -> String
  (bytesSha256 (stringToBytes (str "indexer/1\nderived " derivedBlob "\n" (stringJoin (listSort closureBlobs) "\n"))))

; (:m :ref IDX-ROWS :do "the default store is shared by every worktree and agent on the machine; the root is always a parameter, so a test points at a scratch dir and nothing reads an environment variable for it")
fn ! defaultRoot! -> (Result String String)
  (match (getHomeDir)
    ((ok h) (ok (str h "/.asl/run/index")))
    ((err e) (err (str "index root: " e))))

fn storeAt root: String indexer: String -> Store
  (Store :root root :indexer indexer)

fn rowDir s: Store blob: String -> String
  (str s.root "/rows/" (optionOr (stringSlice blob 0 2) blob))

fn rowPath s: Store blob: String kind: String -> String
  (str (rowDir s blob) "/" blob "-" kind "-" s.indexer ".asn")

fn blobOk? blob: String -> Bool
  (and (>= (stringLength blob) 4) (not (listAny? (fn [(c String)] -> Bool (stringContains? blob c)) (list "/" ".." " " "\n"))))

; (:m :ref IDX-ROWS :do "a missing row (no file) is (ok (none)); a row that exists and cannot be statted or read, fails its sum or its shape, or names another blob, kind or indexer is an err that names the blob")
fn ! rowGet! s: Store blob: String kind: String -> (Result (Option row/Row) String)
  (if (not (blobOk? blob))
    (err (str "index row: blob id " blob " is not a safe key"))
    (let [(p (rowPath s blob kind))]
      (match (fileStat p)
        ((err e) (if (stringStartsWith? e "notFound") (ok (none)) (err (str "index row " blob " cannot be statted at " p ": " e))))
        ((ok _)
         (match (fileReadString p)
           ((err e) (err (str "index row " blob " unreadable: " e)))
           ((ok text)
            (match (row/rowParse text)
              ((err e) (err (str "index row " blob " corrupt at " p ": " e)))
              ((ok r)
               (if (and (= r.blob blob) (and (= r.kind kind) (= r.indexer s.indexer)))
                 (ok (some r))
                 (err (str "index row " blob " corrupt at " p ": names blob " r.blob " kind " r.kind " indexer " r.indexer " where blob " blob " kind " kind " indexer " s.indexer " was asked")))))))))))

fn ! publish! tmp: String dest: String -> (Result Unit String)
  (match (pathRename tmp dest)
    ((ok _) (ok ()))
    ((err e) (do (pathRemove tmp) (err (str "index row publish " dest ": " e)))))

; (:m :ref IDX-ROWS :do "a row is written to a temp file beside its place and renamed in, so a reader sees the whole row or none; two writers of one key write identical bytes, so the second rename is harmless")
fn ! rowPut! s: Store r: row/Row -> (Result Unit String)
  (match (dirCreate (rowDir s r.blob))
    ((err e) (err (str "index row " r.blob " dir: " e)))
    ((ok _)
     (let [(p (rowPath s r.blob r.kind))
           (tmp (str p ".tmp." (stringFromInt64 (procSelf)) "." (stringFromInt64 (monotonicNs))))]
       (match (fileWrite tmp (row/rowText r))
         ((err e) (do (pathRemove tmp) (err (str "index row " r.blob " write: " e))))
         ((ok _) (publish! tmp p))))))

; (:m :ref IDX-ROWS :do "a hit reads the stored row and parses nothing; a miss parses the source once and stores the row, so a second worktree at another path, holding the same blob, reuses it")
fn ! rowFor! s: Store blob: String path: String src: String -> (Result Got String)
  (match (rowGet! s blob (row/kindOfPath path))
    ((err e) (err e))
    ((ok (some r)) (ok (Got :row r :reused true)))
    ((ok (none))
     (let [(r (row/buildRow s.indexer blob path src))]
       (match (rowPut! s r)
         ((err e) (err e))
         ((ok _) (ok (Got :row r :reused false)))))))
