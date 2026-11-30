(module asl-http/upload
  :x [httpResumableUpload! uploadInitUrl uploadContentRange uploadServerOffset]
  :i [(asl-http/http11 :a h) (asl-http/client :a c)])

; (:m :ref HTTP-RESUMABLE-UPLOAD :do "Google-style resumable upload client over httpRequest!: POST ?uploadType=resumable gives the session URI in Location, chunks go by PUT with Content-Range, and after a failed chunk the client asks the session for its offset (PUT Content-Range bytes */TOTAL, 308 plus Range) and resumes there, never from a guess. Every failure is an err ERR_UPLOAD_<STEP>: text")
fn maxStrikes -> Int64
  5

fn minInt a: Int64 b: Int64 -> Int64
  (if (< a b) a b)

fn uploadInitUrl url: String -> String
  (cond ((stringContains? url "uploadType=") url)
        ((stringContains? url "?") (str url "&uploadType=resumable"))
        (else (str url "?uploadType=resumable")))

; (:m :ref HTTP-RESUMABLE-UPLOAD :do "Content-Range value: bytes FIRST-LAST/TOTAL for a chunk (last is inclusive), bytes */TOTAL for the offset query when first > last")
fn uploadContentRange first: Int64 last: Int64 total: Int64 -> String
  (if (> first last)
    (str "bytes */" (stringFromInt64 total))
    (str "bytes " (stringFromInt64 first) "-" (stringFromInt64 last) "/" (stringFromInt64 total)))

; (:m :ref HTTP-RESUMABLE-UPLOAD :do "the next byte the server expects from a 308 reply: Range bytes=0-N gives N+1, no Range header means nothing is stored yet (0); a malformed Range is an err")
fn uploadServerOffset r: h/HttpResponse -> (Result Int64 String)
  (match (h/getHeaderFromHeaders r.headers "range")
    ((none) (ok 0))
    ((some v)
      (match (listLast (stringSplit (stringTrim v) "-"))
        ((none) (err (str "ERR_UPLOAD_RANGE: unparsable Range header " v)))
        ((some lastText)
          (match (stringToInt64 (stringTrim lastText))
            ((none) (err (str "ERR_UPLOAD_RANGE: unparsable Range header " v)))
            ((some n) (if (< n 0) (err (str "ERR_UPLOAD_RANGE: negative Range end " v)) (ok (+ n 1)))))))))

fn rangeHeaders headers: (List (Pair String String)) value: String -> (List (Pair String String))
  (listAppend headers (list (pair "Content-Range" value)))

fn offsetOk total: Int64 next: Int64 -> (Result Int64 String)
  (if (> next total) (err (str "ERR_UPLOAD_RANGE: server offset " (stringFromInt64 next) " is past the total " (stringFromInt64 total))) (ok next))

fn done? r: h/HttpResponse -> Bool
  (or (= r.statusCode 200) (= r.statusCode 201))

fn ! sessionOffset! session: String headers: (List (Pair String String)) total: Int64 connectMs: Int64 totalMs: Int64 -> (Result (Pair Int64 (Option h/HttpResponse)) String)
  (match (c/httpRequest! "PUT" session (rangeHeaders headers (uploadContentRange 0 -1 total)) (some "") connectMs totalMs)
    ((err e) (err (str "ERR_UPLOAD_QUERY: " e)))
    ((ok r)
      (cond
        ((done? r) (ok (pair total (some r))))
        ((= r.statusCode 308)
          (match (uploadServerOffset r)
            ((err e) (err e))
            ((ok n) (match (offsetOk total n) ((err e) (err e)) ((ok k) (ok (pair k (none))))))))
        (else (err (str "ERR_UPLOAD_QUERY: status " (stringFromInt64 r.statusCode)))))))

fn chunkTemp -> String
  (str (optionOr (envGet "TMPDIR") "/tmp") "/asl_http_chunk_" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs)))

fn removeQuiet! p: String -> Unit
  (match (pathRemove p) ((err _) ()) ((ok _) ()))

; (:m :ref HTTP-RESUMABLE-UPLOAD :do "one chunk: bytes [offset,end) are read from the file as Bytes, written to a 0600 temp file and sent from it by curl, so binary data is never held in a String; the temp file is removed on every path")
fn ! sendChunk! session: String headers: (List (Pair String String)) path: String total: Int64 offset: Int64 end: Int64 connectMs: Int64 totalMs: Int64 -> (Result h/HttpResponse String)
  (match (fileReadRange path offset (- end offset))
    ((err e) (err (str "ERR_UPLOAD_READ: " e)))
    ((ok bytes)
      (if (!= (bytesLength bytes) (- end offset))
        (err (str "ERR_UPLOAD_READ: " path " is shorter than its size at offset " (stringFromInt64 offset)))
        (let [(tmp (chunkTemp))]
          (match (c/httpWritePrivate! tmp "")
            ((err e) (err (str "ERR_UPLOAD_READ: chunk file " e)))
            ((ok _)
              (let [(r (match (fileWrite tmp bytes)
                         ((err e) (err (str "ERR_UPLOAD_READ: chunk file " e)))
                         ((ok _) (c/httpRequestBodyFile! "PUT" session (rangeHeaders headers (uploadContentRange offset (- end 1) total)) tmp connectMs totalMs))))]
                (do (removeQuiet! tmp) r))))))))

fn ! sendFrom! session: String headers: (List (Pair String String)) path: String total: Int64 offset: Int64 chunkSize: Int64 strikes: Int64 connectMs: Int64 totalMs: Int64 -> (Result h/HttpResponse String)
  (let [(end (minInt total (+ offset chunkSize)))]
    (match (sendChunk! session headers path total offset end connectMs totalMs)
      ((err e) (resumeAfter! session headers path total offset chunkSize strikes connectMs totalMs e))
      ((ok r)
        (cond
          ((done? r) (if (>= end total) (ok r) (err (str "ERR_UPLOAD_CHUNK: server finished at " (stringFromInt64 end) " of " (stringFromInt64 total)))))
          ((= r.statusCode 308)
            (match (uploadServerOffset r)
              ((err e) (err e))
              ((ok n0)
                (match (offsetOk total n0)
                  ((err e) (err e))
                  ((ok next) (advance! session headers path total offset next chunkSize strikes connectMs totalMs))))))
          (else (err (str "ERR_UPLOAD_CHUNK: status " (stringFromInt64 r.statusCode) " at offset " (stringFromInt64 offset))))))))

fn ! advance! session: String headers: (List (Pair String String)) path: String total: Int64 offset: Int64 next: Int64 chunkSize: Int64 strikes: Int64 connectMs: Int64 totalMs: Int64 -> (Result h/HttpResponse String)
  (cond
    ((>= next total) (err (str "ERR_UPLOAD_CHUNK: server reports all " (stringFromInt64 next) " bytes but did not answer 200 or 201")))
    ((> next offset) (sendFrom! session headers path total next chunkSize 0 connectMs totalMs))
    ((>= (+ strikes 1) (maxStrikes)) (err (str "ERR_UPLOAD_STALLED: server offset " (stringFromInt64 next) " did not pass " (stringFromInt64 offset))))
    (else (sendFrom! session headers path total next chunkSize (+ strikes 1) connectMs totalMs)))

fn ! resumeAfter! session: String headers: (List (Pair String String)) path: String total: Int64 offset: Int64 chunkSize: Int64 strikes: Int64 connectMs: Int64 totalMs: Int64 cause: String -> (Result h/HttpResponse String)
  (if (>= (+ strikes 1) (maxStrikes))
    (err (str "ERR_UPLOAD_RESUME_LIMIT: " cause))
    (match (sessionOffset! session headers total connectMs totalMs)
      ((err e) (err (str e " after chunk failure " cause)))
      ((ok q)
        (match (pairSecond q)
          ((some r) (ok r))
          ((none) (sendFrom! session headers path total (pairFirst q) chunkSize (+ strikes 1) connectMs totalMs))))))

fn locationOf r: h/HttpResponse -> (Result String String)
  (match (h/getHeaderFromHeaders r.headers "location")
    ((none) (err "ERR_UPLOAD_INIT: no Location header in the session reply"))
    ((some l)
      (let [(loc (stringTrim l))]
        (if (or (stringStartsWith? loc "http://") (stringStartsWith? loc "https://"))
          (ok loc)
          (err "ERR_UPLOAD_INIT: Location is not an absolute http URL")))))
fn ! startSession! url: String headers: (List (Pair String String)) path: String total: Int64 chunkSize: Int64 connectMs: Int64 totalMs: Int64 -> (Result h/HttpResponse String)
  (match (c/httpRequest! "POST" (uploadInitUrl url) (listAppend headers (list (pair "X-Upload-Content-Length" (stringFromInt64 total)))) (some "") connectMs totalMs)
    ((err e) (err (str "ERR_UPLOAD_INIT: " e)))
    ((ok r)
      (if (not (done? r))
        (err (str "ERR_UPLOAD_INIT: status " (stringFromInt64 r.statusCode)))
        (match (locationOf r)
          ((err e) (err e))
          ((ok session) (sendFrom! session headers path total 0 chunkSize 0 connectMs totalMs))))))

; (:m :ref HTTP-RESUMABLE-UPLOAD :do "upload the file at path (any bytes, e.g. a video) in chunkSize-byte chunks to the session that url?uploadType=resumable opens; headers (auth) go on every request; ok is the final 200 or 201 reply; err is ERR_UPLOAD_ARGUMENT, _INIT, _READ, _CHUNK, _QUERY, _RANGE, _STALLED or _RESUME_LIMIT, each naming the step; at most 5 failed or non-advancing attempts in a row")
fn ! httpResumableUpload! url: String headers: (List (Pair String String)) path: String chunkSize: Int64 connectMs: Int64 totalMs: Int64 -> (Result h/HttpResponse String)
  (if (<= chunkSize 0)
    (err "ERR_UPLOAD_ARGUMENT: chunkSize must be positive")
    (match (fileStat path)
      ((err e) (err (str "ERR_UPLOAD_ARGUMENT: " e)))
      ((ok st)
        (if (or (not st.isFile) (<= st.size 0))
          (err "ERR_UPLOAD_ARGUMENT: path is not a non-empty file")
          (startSession! url headers path st.size chunkSize connectMs totalMs)))))
