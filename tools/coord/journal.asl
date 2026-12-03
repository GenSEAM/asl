(module asl-tools/coord/journal
  :x [rowOk? oneLine scanRows tolerant tolerantText appendRow! repair! tornRow quarantinePath]
  :i [])

; (:m :ref JOURNAL-INTEGRITY :do "the conductor journal is one ASN form per line; node2 2026-12-03 audit: 95 of 82266 rows were torn (a short write when the disk filled, two writers cut into each other, provider HTML with raw newlines in an escalate row) and a strict reader that stops at the first one left 79 percent of the file unparsed. Readers here drop a torn row and keep the rest, the writer appends one whole line and syncs it, and repair! keeps every dropped row in a side file with its byte offset")
; (:m :ref JOURNAL-INTEGRITY :do "scan one line as bytes: string and escape aware, true only when the line is exactly one balanced top-level form with nothing after it")
fn rowAt bs: Bytes i: Int64 n: Int64 depth: Int64 inStr: Bool esc: Bool done: Bool -> Bool
  (if (>= i n) (and done (not inStr))
    (let [(b (bytesGet bs i))]
      (cond
        (done (if (or (= b 32) (= b 9) (= b 13)) (rowAt bs (+ i 1) n depth inStr esc done) false))
        (inStr (cond (esc (rowAt bs (+ i 1) n depth true false false))
                     ((= b 92) (rowAt bs (+ i 1) n depth true true false))
                     ((= b 34) (rowAt bs (+ i 1) n depth false false false))
                     (else (rowAt bs (+ i 1) n depth true false false))))
        ((= b 34) (if (= depth 0) false (rowAt bs (+ i 1) n depth true false false)))
        ((= b 40) (rowAt bs (+ i 1) n (+ depth 1) false false false))
        ((= b 41) (if (<= depth 0) false (rowAt bs (+ i 1) n (- depth 1) false false (= depth 1))))
        ((and (= depth 0) (not (or (= b 32) (= b 9) (= b 13)))) false)
        (else (rowAt bs (+ i 1) n depth false false false)))))

fn rowOk? line: String -> Bool
  (let [(bs (stringToBytes line))] (rowAt bs 0 (bytesLength bs) 0 false false false))

; (:m :ref JOURNAL-INTEGRITY :do "a row is one line: raw newlines and returns inside it (provider HTML in an escalate row) become spaces, and a trailing newline is dropped; the caller adds exactly one")
fn oneLine row: String -> String
  (stringTrim (stringReplace (stringReplace row "\r" " ") "\n" " "))

; (:m :ref JOURNAL-INTEGRITY :do "journal text to (good rows, torn rows); a torn row is (:torn :offset BYTE :row TEXT) data as a Pair of byte offset and line, blank lines are neither; offsets count bytes of the original text")
fn scanAt lines: (List String) off: Int64 good: (List String) bad: (List (Pair Int64 String)) -> (Pair (List String) (List (Pair Int64 String)))
  (match (listHead lines)
    ((none) (pair (listReverse good) (listReverse bad)))
    ((some l)
      (let [(next (+ off (stringLength l) 1))
            (rest (optionOr (listTail lines) (list)))]
        (cond
          ((stringEmpty? (stringTrim l)) (scanAt rest next good bad))
          ((rowOk? l) (scanAt rest next (cons l good) bad))
          (else (scanAt rest next good (cons (pair off l) bad)))))))

fn scanRows text: String -> (Pair (List String) (List (Pair Int64 String)))
  (scanAt (stringLines text) 0 (list) (list))

fn tolerant text: String -> (List String)
  (pairFirst (scanRows text))

fn tolerantText text: String -> String
  (stringJoin (tolerant text) "\n")

fn tornRow off: Int64 line: String -> String
  (str "(:torn :offset " (stringFromInt64 off) " :len " (stringFromInt64 (stringLength line)) " :row \"" (stringReplace (stringReplace line "\\" "\\\\") "\"" "\\\"") "\")")

fn quarantinePath path: String -> String
  (str path ".quarantine.asn")

; (:m :ref JOURNAL-INTEGRITY :do "a file whose last byte is not a newline ends in a torn row; the next row starts on its own line so the tear stays one quarantinable line")
fn ! endsOpen? path: String -> Bool
  (match (fileStat path)
    ((err _) false)
    ((ok st) (if (<= st.size 0) false
               (match (fileReadRange path (- st.size 1) 1)
                 ((ok bs) (and (> (bytesLength bs) 0) (!= (bytesGet bs 0) 10)))
                 ((err _) false)))))

; (:m :ref JOURNAL-INTEGRITY :do "periodic samples (slots, resource level, profile pick) are not synced: measured on node2 2026-12-03 an fsync costs 10.2 ms a row against 1 us unsynced, and 10.1k of 82k rows are samples a power cut may lose; every other row is synced")
fn telemetry? line: String -> Bool
  (or (stringStartsWith? line "(:slots ") (or (stringStartsWith? line "(:resource ") (stringStartsWith? line "(:profile ")))

; (:m :ref JOURNAL-INTEGRITY :do "one whole line, one O_APPEND write (fileAppend writes the full text in a loop on one descriptor), then fsync of the file so a power cut loses no acknowledged row; a row that is not one balanced form is kept as a (:journalMalformed :row TEXT) row instead of being dropped, and any write or sync failure is the returned error")
fn ! appendRow! path: String row: String -> (Result Unit String)
  (let [(one (oneLine row))
        (line (if (rowOk? one) one (str "(:journalMalformed :row \"" (stringReplace (stringReplace one "\\" "\\\\") "\"" "\\\"") "\")")))
        (lead (if (endsOpen? path) "\n" ""))]
    (match (fileAppend path (str lead line "\n"))
      ((err e) (err (str "journal append " path ": " e)))
      ((ok _) (if (telemetry? line) (ok ())
                (match (fileFsync path)
                  ((err e) (err (str "journal fsync " path ": " e)))
                  ((ok _) (ok ())))))))

; (:m :ref JOURNAL-INTEGRITY :do "load-time repair without rewriting the live file (appenders keep their O_APPEND position): every torn row not yet in the side file is appended there with its byte offset, then one (:journalRepair :torn N :new M :first OFFSET :quarantine PATH :at MS) row goes to the journal; a second call over the same file adds nothing, so a restart loop stays quiet; the result is the number of new rows")
fn ! repair! path: String nowMs: Int64 -> (Result Int64 String)
  (match (fileReadString path)
    ((err _) (ok 0))
    ((ok text)
      (let [(bad (pairSecond (scanRows text)))
            (qp (quarantinePath path))
            (seen (match (fileReadString qp) ((ok t) t) ((err _) "")))
            (fresh (filter (fn [(p (Pair Int64 String))] -> Bool (not (stringContains? seen (str "(:torn :offset " (stringFromInt64 (pairFirst p)) " :len " (stringFromInt64 (stringLength (pairSecond p))) " :row")))) bad))]
        (if (listEmpty? fresh) (ok 0)
          (match (fileAppend qp (str (stringJoin (map (fn [(p (Pair Int64 String))] -> String (tornRow (pairFirst p) (pairSecond p))) fresh) "\n") "\n"))
            ((err e) (err (str "quarantine " qp ": " e)))
            ((ok _) (match (appendRow! path (str "(:journalRepair :torn " (stringFromInt64 (listLength bad)) " :new " (stringFromInt64 (listLength fresh)) " :first " (stringFromInt64 (pairFirst (optionOr (listHead fresh) (pair 0 "")))) " :quarantine \"" qp "\" :at " (stringFromInt64 nowMs) ")"))
                      ((err e) (err e))
                      ((ok _) (ok (listLength fresh))))))))))
