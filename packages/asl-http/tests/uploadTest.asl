(module asl-http/tests/uploadTest
  :x [runTests]
  :i [(asl-http/upload :a u) (asl-http/http11 :a h)])

; (:m :ref HTTP-RESUMABLE-UPLOAD :do "gate for the resumable upload client against a loopback stub session: 3 chunks, the connection drops after chunk 2 is stored, the client asks the server for its offset and resumes there, and the stub proves it received every byte once, in order, equal to the source")
fn chunkBytes -> Int64
  5400

fn ! writeAll fd: Int64 data: String offset: Int64 -> (Result Unit String)
  (if (>= offset (stringLength data)) (ok ())
    (match (fdWrite fd (optionOr (stringSlice data offset (stringLength data)) ""))
      ((err e) (err e))
      ((ok n) (if (<= n 0) (err "ERR_WRITE_ZERO") (writeAll fd data (+ offset n))))))

fn ! reply client: Int64 status: String extra: String -> (Result Unit String)
  (writeAll client (str "HTTP/1.1 " status "\r\nContent-Length: 0\r\nConnection: close\r\n" extra "\r\n") 0)

fn headerValue lower: String name: String -> String
  (match (stringIndexOf lower name)
    ((none) "")
    ((some i)
      (let [(rest (optionOr (stringSlice lower (+ i (stringLength name)) (stringLength lower)) ""))]
        (match (stringIndexOf rest "\r\n")
          ((some j) (stringTrim (optionOr (stringSlice rest 0 j) "")))
          ((none) (stringTrim rest))))))

fn ! readBounded! client: Int64 acc: String -> (Result String String)
  (match (fdPoll (list (pair client 1)) 8000)
    ((err e) (err e))
    ((ok ready) (if (listEmpty? ready) (err (str "ERR_STUB_READ_TIMEOUT after " (stringFromInt64 (stringLength acc)) " bytes")) (fdRead client 65536))))

fn ! readRequest client: Int64 acc: String -> (Result (Pair String String) String)
  (match (stringIndexOf acc "\r\n\r\n")
    ((some i)
      (let [(head (optionOr (stringSlice acc 0 i) ""))
            (body (optionOr (stringSlice acc (+ i 4) (stringLength acc)) ""))
            (want (optionOr (stringToInt64 (headerValue (stringLower head) "\r\ncontent-length:")) 0))]
        (if (>= (stringLength body) want)
          (ok (pair head body))
          (match (readBounded! client acc)
            ((err e) (err e))
            ((ok more) (if (stringEmpty? more) (err "ERR_STUB_EOF_IN_BODY") (readRequest client (str acc more))))))))
    ((none)
      (match (readBounded! client acc)
        ((err e) (err e))
        ((ok more) (if (stringEmpty? more) (err "ERR_STUB_EOF_IN_HEAD") (readRequest client (str acc more)))))))

fn rangeReply stored: Int64 -> String
  (if (<= stored 0) "" (str "Range: bytes=0-" (stringFromInt64 (- stored 1)) "\r\n"))

fn ! acceptBounded! listener: Int64 -> (Result Int64 String)
  (match (fdPoll (list (pair listener 1)) 8000)
    ((err e) (err e))
    ((ok ready) (if (listEmpty? ready) (err "ERR_STUB_ACCEPT_TIMEOUT") (sockAccept listener))))

fn totalBytes -> Int64
  16000

; (:m :ref HTTP-RESUMABLE-UPLOAD :do "a chunk is good when it lies inside the file and its bytes, read back from the source file by range, equal the received bytes (length and sha256), so every byte value and invalid UTF-8 are compared as bytes")
fn ! chunkGood! src: String a: Int64 b: Int64 body: String -> Bool
  (if (or (< a 0) (or (< b a) (>= b (totalBytes))))
    false
    (match (fileReadRange src a (+ (- b a) 1))
      ((err _) false)
      ((ok want)
        (let [(got (stringToBytes body))]
          (and (= (bytesLength got) (bytesLength want)) (= (bytesSha256 got) (bytesSha256 want)))))))

fn ! replyDone! client: Int64 -> Unit
  (do (reply client "200 OK" "") (fdClose client) ())

; (:m :ref HTTP-RESUMABLE-UPLOAD :do "stub session by mode. drop2: 3 chunks, the connection is cut after chunk 2 is stored, the offset query reports 10800. complete: same cut, but the offset query answers 200 (already complete). stall: every chunk gets 308 with no Range, ends after 6 connections. limit: every chunk is cut, the query reports nothing stored, ends after 10 connections. stored counts verified bytes, a chunk at any other offset or with other bytes is answered 400 and is an err")
fn ! serveLoop listener: Int64 mode: String src: String stored: Int64 dropped: Bool conns: Int64 -> (Result Int64 String)
  (if (> conns 12)
    (err "ERR_STUB_TOO_MANY_CONNECTIONS")
    (match (acceptBounded! listener)
      ((err e) (err e))
      ((ok client)
        (match (readRequest client "")
          ((err e) (do (fdClose client) (err e)))
          ((ok req)
            (let [(range (headerValue (stringLower (pairFirst req)) "\r\ncontent-range: bytes "))
                  (more (+ conns 1))]
              (cond
                ((stringStartsWith? range "*/")
                  (cond
                    ((or (= mode "complete") (and (= mode "drop2") (= stored (totalBytes)))) (do (replyDone! client) (ok 0)))
                    (else (do (reply client "308 Resume Incomplete" (rangeReply stored)) (fdClose client) (serveLoop listener mode src stored dropped more)))))
                ((= mode "limit")
                  (do (fdClose client) (if (>= more 10) (ok 0) (serveLoop listener mode src stored dropped more))))
                ((= mode "stall")
                  (do (reply client "308 Resume Incomplete" "") (fdClose client) (if (>= more 6) (ok 0) (serveLoop listener mode src stored dropped more))))
                (else
                  (let [(ab (stringSplit (optionOr (listHead (stringSplit range "/")) "") "-"))]
                    (let [(a (optionOr (stringToInt64 (optionOr (listHead ab) "")) -1))
                          (b (optionOr (stringToInt64 (optionOr (listGet ab 1) "")) -1))]
                      (if (or (!= a stored) (not (chunkGood! src a b (pairSecond req))))
                        (do (reply client "400 Bad Request" "") (fdClose client)
                            (err (str "ERR_STUB_BAD_CHUNK: offset " (stringFromInt64 a) " but stored " (stringFromInt64 stored))))
                        (let [(next (+ b 1))]
                          (cond
                            ((and (= next (* 2 (chunkBytes))) (not dropped))
                              (do (fdClose client) (serveLoop listener mode src next true more)))
                            ((= next (totalBytes)) (do (replyDone! client) (ok 0)))
                            (else (do (reply client "308 Resume Incomplete" (rangeReply next)) (fdClose client) (serveLoop listener mode src next dropped more))))))))))))))))

fn ! serveWith listener: Int64 port: Int64 mode: String src: String -> (Result Int64 String)
  (match (acceptBounded! listener)
    ((err e) (err e))
    ((ok init)
      (match (readRequest init "")
        ((err e) (do (fdClose init) (err e)))
        ((ok req)
          (if (and (stringStartsWith? (pairFirst req) "POST ") (stringContains? (pairFirst req) "uploadType=resumable"))
            (do (reply init "200 OK" (str "Location: http://127.0.0.1:" (stringFromInt64 port) "/session\r\n")) (fdClose init) (serveLoop listener mode src 0 false 1))
            (do (reply init "400 Bad Request" "") (fdClose init) (err "ERR_STUB_BAD_INIT")))))))

fn ! testPure -> Bool
  (do
    (assert (= (u/uploadContentRange 0 5399 16000) "bytes 0-5399/16000") "chunk Content-Range")
    (assert (= (u/uploadContentRange 0 -1 16000) "bytes */16000") "query Content-Range")
    (assert (= (u/uploadInitUrl "http://h/up") "http://h/up?uploadType=resumable") "init url without query")
    (assert (= (u/uploadInitUrl "http://h/up?name=x") "http://h/up?name=x&uploadType=resumable") "init url with query")
    (assert (= (u/uploadInitUrl "http://h/up?uploadType=resumable") "http://h/up?uploadType=resumable") "init url keeps uploadType")
    (assert (match (u/uploadServerOffset (h/makeResponse 308 "Resume Incomplete" (h/makeHeaders (list (pair "Range" "bytes=0-10799"))) "")) ((ok n) (= n 10800)) ((err _) false)) "Range bytes=0-10799 means offset 10800")
    (assert (match (u/uploadServerOffset (h/makeResponse 308 "Resume Incomplete" (h/makeHeaders (list)) "")) ((ok n) (= n 0)) ((err _) false)) "no Range means offset 0")
    (assert (match (u/uploadServerOffset (h/makeResponse 308 "Resume Incomplete" (h/makeHeaders (list (pair "Range" "bytes=junk"))) "")) ((err e) (stringStartsWith? e "ERR_UPLOAD_RANGE")) ((ok _) false)) "malformed Range is ERR_UPLOAD_RANGE")
    true)

fn ! writePayload! path: String -> (Result Unit String)
  (let [(buf (bytesAlloc (totalBytes)))]
    (do
      (map (fn [(i Int64)] -> Unit (bytesSet buf i (- i (* (/ i 256) 256)))) (range 0 (totalBytes)))
      (fileWrite path buf)))

fn ! testArguments! src: String -> Bool
  (do
    (assert (match (u/httpResumableUpload! "http://127.0.0.1:9/x" (list) src 0 1000 1000) ((err e) (stringStartsWith? e "ERR_UPLOAD_ARGUMENT")) ((ok _) false)) "chunkSize 0 is ERR_UPLOAD_ARGUMENT")
    (assert (match (u/httpResumableUpload! "http://127.0.0.1:9/x" (list) "/nonexistent/asl-upload" 10 1000 1000) ((err e) (stringStartsWith? e "ERR_UPLOAD_ARGUMENT")) ((ok _) false)) "missing file is ERR_UPLOAD_ARGUMENT")
    (assert (match (u/httpResumableUpload! "http://127.0.0.1:9/x" (list) src 10 1000 1000) ((err e) (stringStartsWith? e "ERR_UPLOAD_INIT")) ((ok _) false)) "refused connection names the init step")
    true)

fn ! roleResult role: String r: (Result Int64 String) -> String
  (match r ((ok n) (if (= n 0) "ok" (str role " code " (stringFromInt64 n)))) ((err e) (str role " " e)))

; (:m :ref HTTP-RESUMABLE-UPLOAD :do "stub and client run as two forked workers of one parMap, the listener is bound before the fork so the client never races the stub, and every accept and read is poll-bounded so a dead peer fails the gate instead of hanging it; ok is (stub verdict, client verdict) as text")
fn ! scenario! mode: String src: String -> (Pair String String)
  (let [(ticks (/ (nowNs) 1000))
        (port (+ 30000 (- ticks (* (/ ticks 30000) 30000))))]
    (match (tcpListen port)
      ((err e) (pair (str "listen " e) ""))
      ((ok listener)
        (let [(outs (parMap (fn [(role Int64)] -> String
                              (if (= role 0)
                                (roleResult "stub" (serveWith listener port mode src))
                                (match (u/httpResumableUpload! (str "http://127.0.0.1:" (stringFromInt64 port) "/upload") (list) src (chunkBytes) 5000 10000)
                                  ((err e) e)
                                  ((ok r) (if (= r.statusCode 200) "ok" (str "status " (stringFromInt64 r.statusCode)))))))
                            (list 0 1) 2))]
          (do
            (fdClose listener)
            (pair (optionOr (listGet outs 0) "no stub verdict") (optionOr (listGet outs 1) "no client verdict")))))))

fn ! testScenarios! src: String -> Bool
  (let [(d (scenario! "drop2" src))
        (c (scenario! "complete" src))
        (s (scenario! "stall" src))
        (l (scenario! "limit" src))]
    (do
      (assert (= (pairFirst d) "ok") (str "stub got every byte once, in order, binary-equal: " (pairFirst d)))
      (assert (= (pairSecond d) "ok") (str "drop then resume ends 200: " (pairSecond d)))
      (assert (= (pairFirst c) "ok") (str "complete stub: " (pairFirst c)))
      (assert (= (pairSecond c) "ok") (str "offset query answering 200 succeeds without resending: " (pairSecond c)))
      (assert (= (pairFirst s) "ok") (str "stall stub: " (pairFirst s)))
      (assert (stringStartsWith? (pairSecond s) "ERR_UPLOAD_STALLED") (str "non-advancing offset is ERR_UPLOAD_STALLED: " (pairSecond s)))
      (assert (= (pairFirst l) "ok") (str "limit stub: " (pairFirst l)))
      (assert (stringStartsWith? (pairSecond l) "ERR_UPLOAD_RESUME_LIMIT") (str "a drop on every chunk is ERR_UPLOAD_RESUME_LIMIT: " (pairSecond l)))
      true))

fn ! runTests -> Bool
  (let [(src (str "/tmp/asl_upload_payload_" (stringFromInt64 (nowNs))))]
    (match (writePayload! src)
      ((err e) (do (assert false (str "payload file: " e)) false))
      ((ok _)
        (let [(ok1 (testPure))
              (ok2 (testArguments! src))
              (ok3 (testScenarios! src))]
          (do (pathRemove src) (assert ok1 "pure helpers") (assert ok2 "argument and init errors") (assert ok3 "scenarios") true)))))
