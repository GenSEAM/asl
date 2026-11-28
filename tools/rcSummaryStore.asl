(module asl-tools/rcSummaryStore
  :x [RcSig sigLine sigOf parseSummary renderSummary summaryDigest summaryPathFor storeSummary! loadSummary! importerKey cacheableKey]
  :i [])

schema RcSig
  (:f fn String)
  (:f params (List String))
  (:f ret String)
  (:f proj (List String))
  (:f closureTarget Bool)

; (:m :ref GCR-SUMMARY-CACHE :do "one ASN row per function: (:rcSig :fn F :params (borrowed|owned ...) :ret owned|borrowed :proj (...) :closureTarget bool); the whole summary is these rows sorted by name, so its digest is the borrow interface and does not move when only a body changes")
fn sigLine s: RcSig -> String
  (str "(:rcSig :fn " s.fn " :params (" (stringJoin s.params " ") ") :ret " s.ret " :proj (" (stringJoin s.proj " ") ") :closureTarget " (if s.closureTarget "true" "false") ")")

fn modeOk? m: String -> Bool
  (or (= m "owned") (= m "borrowed"))

fn listBetween tokens: (List String) open: String close: String -> (Result (List String) String)
  (match (listIndexOf tokens open)
    ((none) (err (str "missing " open)))
    ((some i)
      (let [(rest (listDrop tokens (+ i 1)))]
        (match (listIndexOf rest close)
          ((none) (err (str "unclosed " open)))
          ((some j) (ok (listTake rest j))))))) 

fn sigOf line: String -> (Result RcSig String)
  (let [(spaced (stringReplace (stringReplace line "(" " ( ") ")" " ) "))
        (tokens (filter (fn [(t String)] -> Bool (not (stringEmpty? t))) (stringSplit spaced " ")))]
    (match (listIndexOf tokens ":fn")
      ((none) (err (str "rcSig without :fn: " line)))
      ((some i)
        (let [(name (optionOr (listGet tokens (+ i 1)) ""))
              (ret (match (listIndexOf tokens ":ret") ((some r) (optionOr (listGet tokens (+ r 1)) "")) ((none) "")))
              (ct (match (listIndexOf tokens ":closureTarget") ((some r) (optionOr (listGet tokens (+ r 1)) "")) ((none) "")))
              (after (fn [(key String)] -> (Result (List String) String)
                       (match (listIndexOf tokens key)
                         ((none) (err (str "rcSig without " key ": " line)))
                         ((some k) (listBetween (listDrop tokens (+ k 1)) "(" ")")))))]
          (match (after ":params")
            ((err e) (err e))
            ((ok params)
              (match (after ":proj")
                ((err e) (err e))
                ((ok proj)
                  (cond
                    ((stringEmpty? name) (err (str "rcSig with empty :fn: " line)))
                    ((not (all? modeOk? params)) (err (str "rcSig param not owned|borrowed: " line)))
                    ((not (modeOk? ret)) (err (str "rcSig :ret not owned|borrowed: " line)))
                    ((not (or (= ct "true") (= ct "false"))) (err (str "rcSig :closureTarget not a bool: " line)))
                    (true (ok (RcSig :fn name :params params :ret ret :proj proj :closureTarget (= ct "true")))))))))))))

fn renderSummary sigs: (List RcSig) -> String
  (stringJoin (listSort (map sigLine sigs)) "\n")

fn parseSummary text: String -> (Result (List RcSig) String)
  (fold (fn [(acc (Result (List RcSig) String)) (line String)] -> (Result (List RcSig) String)
          (match acc
            ((err e) (err e))
            ((ok rows) (if (stringEmpty? (stringTrim line)) acc
                         (match (sigOf (stringTrim line)) ((err e) (err e)) ((ok s) (ok (listAppend rows (list s)))))))))
        (ok (list)) (stringSplit text "\n"))

; (:m :ref GCR-SUMMARY-CACHE :do "the interface hash an importer folds into its own object key: sorted signature rows only, so an edit that keeps every borrow signature leaves it, and the importer's key, unchanged")
fn summaryDigest sigs: (List RcSig) -> String
  (bytesSha256 (stringToBytes (str "rcsum/1\n" (renderSummary sigs))))

fn summaryPathFor objPath: String -> String
  (str objPath ".rcsum")

fn ! storeSummary! objPath: String sigs: (List RcSig) -> (Result Unit String)
  (let [(path (summaryPathFor objPath))
        (tmp (str path ".tmp." (stringFromInt64 (procSelf)) "." (monotonicNs)))]
    (match (fileWrite tmp (str (renderSummary sigs) "\n"))
      ((err e) (err (str "storeSummary: " e)))
      ((ok _) (pathRename tmp path))))

; (:m :ref GCR-SUMMARY-CACHE :do "absent summary is (none), the producer (GCR-RC-SUMMARY) has not run for that unit, so the unit is not cacheable and the whole-program path is used; a present but unparsable file is an (err), never read as absent")
fn ! loadSummary! objPath: String -> (Result (Option (List RcSig)) String)
  (let [(path (summaryPathFor objPath))]
    (if (not (fileExists? path))
      (ok (none))
      (match (fileReadString path)
        ((err e) (err (str "loadSummary: " path ": " e)))
        ((ok text) (match (parseSummary text)
                     ((err e) (err (str "loadSummary: " path ": " e)))
                     ((ok sigs) (ok (some sigs))))))))

; (:m :ref GCR-SUMMARY-CACHE :do "importer key = module key (digest, mode) plus the summary digest of every import, sorted; a none import summary yields none, the importer is then not cacheable")
fn importerKey moduleKey: String importDigests: (List (Option String)) -> (Option String)
  (if (any? (fn [(d (Option String))] -> Bool (none? d)) importDigests)
    (none)
    (some (bytesSha256 (stringToBytes (str "rcimp/1\n" moduleKey "\n" (stringJoin (listSort (map (fn [(d (Option String))] -> String (optionOr d "")) importDigests)) "\n"))))))

fn cacheableKey key: (Option String) -> Bool
  (some? key)
