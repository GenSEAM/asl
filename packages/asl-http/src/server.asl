(module asl-http/server
  :x [HttpReply HttpParseError makeReply reasonPhraseFor keepAliveFor classifyParseError finalizeReply replyBytes errorReply]
  :i [(asl-http/http11 :a h)])

(schema HttpReply (:f statusCode Int64) (:f headers (List (Pair String String))) (:f body String))

(schema HttpParseError (:f statusCode Int64) (:f code String))

fn makeReply statusCode: Int64 headers: (List (Pair String String)) body: String -> HttpReply
  (HttpReply :statusCode statusCode :headers headers :body body)

fn reasonPhraseFor code: Int64 -> String
  (cond
    ((= code 100) "Continue") ((= code 101) "Switching Protocols")
    ((= code 200) "OK") ((= code 201) "Created") ((= code 202) "Accepted") ((= code 204) "No Content") ((= code 206) "Partial Content")
    ((= code 301) "Moved Permanently") ((= code 302) "Found") ((= code 304) "Not Modified") ((= code 307) "Temporary Redirect") ((= code 308) "Permanent Redirect")
    ((= code 400) "Bad Request") ((= code 401) "Unauthorized") ((= code 403) "Forbidden") ((= code 404) "Not Found") ((= code 405) "Method Not Allowed")
    ((= code 408) "Request Timeout") ((= code 409) "Conflict") ((= code 411) "Length Required") ((= code 413) "Content Too Large") ((= code 414) "URI Too Long")
    ((= code 415) "Unsupported Media Type") ((= code 422) "Unprocessable Content") ((= code 429) "Too Many Requests") ((= code 431) "Request Header Fields Too Large")
    ((= code 500) "Internal Server Error") ((= code 501) "Not Implemented") ((= code 502) "Bad Gateway") ((= code 503) "Service Unavailable") ((= code 505) "HTTP Version Not Supported")
    (else "Unknown"))

; (:m :ref WORKSPACE-HTTP-SERVER :do "RFC 9112 section 9.3: HTTP/1.1 keeps the connection unless Connection lists close; HTTP/1.0 closes unless it lists keep-alive; any other version closes")
fn keepAliveFor version: String headers: (List (Pair String String)) -> Bool
  (let [(tokens (map (fn [(t String)] -> String (stringLower (stringTrim t))) (stringSplit (optionOr (h/getHeaderFromHeaders (h/makeHeaders headers) "Connection") "") ",")))]
    (cond
      ((= version "HTTP/1.1") (not (listAny? (fn [(t String)] -> Bool (= t "close")) tokens)))
      ((= version "HTTP/1.0") (listAny? (fn [(t String)] -> Bool (= t "keep-alive")) tokens))
      (else false)))

; (:m :ref WORKSPACE-HTTP-SERVER :do "a parse failure code from the framing layer becomes one typed error: oversize header 431, unsupported version 505, unsupported transfer coding 501, everything else malformed 400")
fn classifyParseError code: String -> HttpParseError
  (cond
    ((stringStartsWith? code "ERR_HEADER_TOO_LARGE") (HttpParseError :statusCode 431 :code code))
    ((stringStartsWith? code "ERR_HTTP_INVALID_VERSION") (HttpParseError :statusCode 505 :code code))
    ((stringStartsWith? code "ERR_HTTP_UNSUPPORTED_TRANSFER_CODING") (HttpParseError :statusCode 501 :code code))
    (else (HttpParseError :statusCode 400 :code code)))

fn replyHeaders reply: HttpReply close: Bool -> (List (Pair String String))
  (let [(base (if (listAny? (fn [(p (Pair String String))] -> Bool (= (stringLower (stringTrim (pairFirst p))) "content-length")) reply.headers)
                reply.headers
                (listAppend reply.headers (list (pair "Content-Length" (stringFromInt64 (stringLength reply.body)))))))
        (hasConn (listAny? (fn [(p (Pair String String))] -> Bool (= (stringLower (stringTrim (pairFirst p))) "connection")) base))]
    (if hasConn base (listAppend base (list (pair "Connection" (if close "close" "keep-alive"))))))

; (:m :ref WORKSPACE-HTTP-SERVER :do "the reply as it goes on the wire: Content-Length and Connection filled in; a HEAD reply keeps the Content-Length of the body it would send and drops the body; 1xx, 204 and 304 never carry a body")
fn finalizeReply reply: HttpReply isHead: Bool close: Bool -> HttpReply
  (let [(noBody (or isHead (or (= reply.statusCode 204) (or (= reply.statusCode 304) (and (>= reply.statusCode 100) (< reply.statusCode 200))))))
        (hdrs (replyHeaders reply close))]
    (HttpReply :statusCode reply.statusCode :headers hdrs :body (if noBody "" reply.body)))

fn replyBytes reply: HttpReply isHead: Bool close: Bool -> String
  (let [(f (finalizeReply reply isHead close))]
    (h/formatHttpResponse (h/makeResponse f.statusCode (reasonPhraseFor f.statusCode) (h/makeHeaders f.headers) f.body)))

fn errorReply err: HttpParseError -> HttpReply
  (HttpReply :statusCode err.statusCode :headers (list (pair "Content-Type" "text/plain") (pair "Connection" "close")) :body err.code)
