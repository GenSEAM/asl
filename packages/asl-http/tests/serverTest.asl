(module asl-http/tests/serverTest
  :x [runTests]
  :i [(asl-http/server :a s)])

fn testReasonPhrases -> Bool
  (do
    (assert (= (s/reasonPhraseFor 200) "OK") "200 OK")
    (assert (= (s/reasonPhraseFor 201) "Created") "201 Created")
    (assert (= (s/reasonPhraseFor 400) "Bad Request") "400 Bad Request")
    (assert (= (s/reasonPhraseFor 405) "Method Not Allowed") "405")
    (assert (= (s/reasonPhraseFor 431) "Request Header Fields Too Large") "431")
    (assert (= (s/reasonPhraseFor 505) "HTTP Version Not Supported") "505")
    (assert (= (s/reasonPhraseFor 799) "Unknown") "unlisted code is Unknown, not a guess")
    true)

fn testKeepAlive -> Bool
  (do
    (assert (s/keepAliveFor "HTTP/1.1" (list)) "HTTP/1.1 keeps by default")
    (assert (not (s/keepAliveFor "HTTP/1.1" (list (pair "Connection" "close")))) "HTTP/1.1 Connection: close closes")
    (assert (not (s/keepAliveFor "HTTP/1.1" (list (pair "connection" "Keep-Alive, Close")))) "token list, any case, with close closes")
    (assert (s/keepAliveFor "HTTP/1.1" (list (pair "Connection" "keep-alive"))) "HTTP/1.1 keep-alive keeps")
    (assert (not (s/keepAliveFor "HTTP/1.0" (list))) "HTTP/1.0 closes by default")
    (assert (s/keepAliveFor "HTTP/1.0" (list (pair "Connection" "Keep-Alive"))) "HTTP/1.0 Keep-Alive keeps")
    (assert (not (s/keepAliveFor "HTTP/0.9" (list))) "unknown version closes")
    true)

fn testClassify -> Bool
  (do
    (assert (= (s/classifyParseError "ERR_HTTP_MALFORMED_REQUEST_LINE").statusCode 400) "malformed request line is 400")
    (assert (= (s/classifyParseError "ERR_HTTP_INVALID_CHUNK_SIZE").statusCode 400) "bad chunk size is 400")
    (assert (= (s/classifyParseError "ERR_HEADER_TOO_LARGE").statusCode 431) "oversize header is 431")
    (assert (= (s/classifyParseError "ERR_HTTP_INVALID_VERSION").statusCode 505) "bad version is 505")
    (assert (= (s/classifyParseError "ERR_HTTP_MALFORMED_REQUEST_LINE").code "ERR_HTTP_MALFORMED_REQUEST_LINE") "the code is carried, typed")
    true)

fn testReplyBytes -> Bool
  (let [(ok200 (s/makeReply 200 (list (pair "Content-Type" "text/plain")) "hi"))]
    (assert (= (s/replyBytes ok200 false false) "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 2\r\nConnection: keep-alive\r\n\r\nhi") "GET reply bytes, keep-alive")
    (assert (= (s/replyBytes ok200 false true) "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 2\r\nConnection: close\r\n\r\nhi") "closing reply says Connection: close")
    (assert (= (s/replyBytes ok200 true false) "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 2\r\nConnection: keep-alive\r\n\r\n") "HEAD keeps Content-Length, drops the body")
    (assert (= (s/replyBytes (s/makeReply 204 (list) "x") false false) "HTTP/1.1 204 No Content\r\nContent-Length: 1\r\nConnection: keep-alive\r\n\r\n") "204 never carries a body")
    (assert (= (s/replyBytes (s/makeReply 200 (list (pair "content-length" "2") (pair "Connection" "close")) "hi") false false) "HTTP/1.1 200 OK\r\ncontent-length: 2\r\nConnection: close\r\n\r\nhi") "explicit headers are kept, not doubled")
    true)

fn testErrorReply -> Bool
  (let [(r (s/errorReply (s/classifyParseError "ERR_HTTP_HEADER_NO_COLON")))]
    (assert (= r.statusCode 400) "error reply status")
    (assert (= r.body "ERR_HTTP_HEADER_NO_COLON") "error reply names the code")
    (assert (stringContains? (s/replyBytes r false true) "Connection: close") "error reply closes")
    true)

fn ! runTests -> Bool
  (do
    (assert (testReasonPhrases) "reason phrases")
    (assert (testKeepAlive) "keep-alive rules")
    (assert (testClassify) "parse error classes")
    (assert (testReplyBytes) "reply bytes")
    (assert (testErrorReply) "error reply")
    true)
