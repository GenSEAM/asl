(module aslGateway/researchClean
  :x [contentType binaryReason rawSkipReason dropRawBlocks mainHtml blobLine? dropBlobLines stubReason]
  :i [(pyText :a pt)])

; (:m :ref AUTOMATE-U03-CRAWL-NOISE :do "a fetched page is cleaned before fact extraction: live deep runs fed YouTube ytcfg JS, raw %PDF bytes, SPA stubs and Discourse JSON to the extractor and spent the wall on them; every skip names its reason so a report shows why a source held no text")
fn contentType hs: (List (Pair String String)) -> String
  (match (listHead (filter (fn [(h (Pair String String))] -> Bool (= (pt/asciiLower (pairFirst h)) "content-type")) hs))
    ((none) "")
    ((some h) (pt/asciiLower (stringTrim (pairFirst (pt/partition (pairSecond h) ";"))))))

fn hasNul bs: Bytes n: Int64 i: Int64 -> Bool
  (if (>= i n) false (if (= (bytesGet bs i) 0) true (hasNul bs n (+ i 1))))

; (:m :do "no PDF reader exists in the tree, so a PDF is skipped by name rather than parsed; the magic bytes win over a lying content type")
fn binaryReason ctype: String wide: Bool body: String -> String
  (let [(bs (stringToBytes body)) (n (min 1024 (bytesLength (stringToBytes body))))]
    (cond
      ((or (stringStartsWith? body "%PDF-") (= ctype "application/pdf")) "pdfNoReader")
      ((or (stringStartsWith? ctype "image/") (stringStartsWith? ctype "audio/") (stringStartsWith? ctype "video/") (stringStartsWith? ctype "font/")
           (listContains? (list "application/octet-stream" "application/zip" "application/gzip" "application/x-gzip") ctype))
        "binaryContentType")
      ((and (not wide) (hasNul bs n 0)) "binaryBytes")
      (else "")))

fn youtubeWatch? url: String -> Bool
  (let [(u (pt/asciiLower url))]
    (or (pt/hasSubstr u "://youtu.be/")
        (and (or (pt/hasSubstr u "://www.youtube.com/") (pt/hasSubstr u "://youtube.com/") (pt/hasSubstr u "://m.youtube.com/"))
             (pt/hasSubstr u "/watch"))))

; (:m :do "a JSON body (an API answer or a Discourse topic list) carries no prose; a YouTube watch page is a player shell whose text lives in bootstrap JS, so both are skipped before decoding")
; (:m :do "a JSON opener followed by a JSON token; prose that merely starts with a bracketed reference such as [1] is not JSON")
fn jsonHead? head: String -> Bool
  (let [(next (stringTrim (pt/sliceB head (min 1 (stringLength head)) (stringLength head))))]
    (or (and (stringStartsWith? head "{") (or (stringStartsWith? next "\"") (stringStartsWith? next "}")))
        (and (stringStartsWith? head "[") (or (stringStartsWith? next "{") (stringStartsWith? next "[") (stringStartsWith? next "\"")))))

; (:m :do "UTF-16 and UTF-32 text holds NUL bytes, so a declared wide charset is not binary")
fn wideText? hs: (List (Pair String String)) -> Bool
  (listAny? (fn [(h (Pair String String))] -> Bool (and (= (pt/asciiLower (pairFirst h)) "content-type") (or (pt/hasSubstr (pt/asciiLower (pairSecond h)) "utf-16") (pt/hasSubstr (pt/asciiLower (pairSecond h)) "utf-32")))) hs)

fn rawSkipReason url: String hs: (List (Pair String String)) body: String -> String
  (let [(ctype (contentType hs)) (bin (binaryReason (contentType hs) (wideText? hs) body)) (head (stringTrim (pt/sliceB body 0 (min 64 (stringLength body)))))]
    (cond
      ((not (stringEmpty? bin)) bin)
      ((pt/hasSubstr ctype "json") "jsonBody")
      ((jsonHead? head) "jsonBody")
      ((youtubeWatch? url) "youtubeWatch")
      (else "")))

; (:m :do "removes every <tag ...>...</tag> block; a block whose close tag is missing (the body is cut at 150 KB, often inside a megabyte of player JS) is dropped to the end instead of leaking as text")
fn dropTag s: String t: String -> String
  (let [(bs (stringToBytes s)) (n (bytesLength (stringToBytes s)))]
    (dropTagFrom s bs n (str "<" t) (str "</" t ">") 0 0 (list)))

fn dropTagFrom s: String bs: Bytes n: Int64 open: String close: String i: Int64 seg: Int64 acc: (List String) -> String
  (let [(k (pt/findFromCi bs n (stringToBytes open) (stringLength open) i))]
    (if (< k 0)
      (pt/treeJoin (listReverse (cons (pt/sliceB s seg n) acc)))
      (let [(after (+ k (stringLength open)))
            (b (if (< after n) (bytesGet bs after) 62))]
        (if (not (or (= b 62) (= b 32) (= b 9) (= b 10) (= b 13) (= b 47)))
          (dropTagFrom s bs n open close after seg acc)
          (let [(c (pt/findFromCi bs n (stringToBytes close) (stringLength close) after))]
            (if (< c 0)
              (pt/treeJoin (listReverse (cons " " (cons (pt/sliceB s seg k) acc))))
              (let [(e (+ c (stringLength close)))]
                (dropTagFrom s bs n open close e e (cons " " (cons (pt/sliceB s seg k) acc))))))))))

; (:m :do "comments go first: a script tag named inside a comment must not swallow the page up to the next close tag")
fn dropComments s: String -> String
  (let [(bs (stringToBytes s)) (n (bytesLength (stringToBytes s)))]
    (dropCommentsFrom s bs n 0 (list)))

fn dropCommentsFrom s: String bs: Bytes n: Int64 i: Int64 acc: (List String) -> String
  (let [(k (pt/findFrom bs n (stringToBytes "<!--") 4 i))
        (c (if (< k 0) -1 (pt/findFrom bs n (stringToBytes "-->") 3 (+ k 4))))]
    (if (< c 0)
      (pt/treeJoin (listReverse (cons (pt/sliceB s i n) acc)))
      (dropCommentsFrom s bs n (+ c 3) (cons (pt/sliceB s i k) acc))))

fn dropRawBlocks html: String -> String
  (fold (fn [(acc String) (t String)] -> String (dropTag acc t)) (dropComments html) (list "script" "style" "noscript" "template"))

fn innerOf s: String t: String -> (Option String)
  (let [(bs (stringToBytes s)) (n (bytesLength (stringToBytes s)))
        (k (pt/findFromCi bs n (stringToBytes (str "<" t)) (+ 1 (stringLength t)) 0))]
    (if (< k 0)
      (none)
      (let [(e (pt/findFromCi bs n (stringToBytes ">") 1 k))
            (c (lastCi s bs n (str "</" t ">") 0 -1))]
        (if (or (< e 0) (<= c e))
          (none)
          (let [(inner (pt/sliceB s (+ e 1) c))]
            (if (stringEmpty? (stringTrim (pt/stripTagRegex inner " "))) (none) (some inner)))))))

fn lastCi s: String bs: Bytes n: Int64 lit: String i: Int64 best: Int64 -> Int64
  (let [(k (pt/findFromCi bs n (stringToBytes lit) (stringLength lit) i))]
    (if (< k 0) best (lastCi s bs n lit (+ k 1) k)))

; (:m :do "the main-content filter: with a <main> or an <article> the page keeps only that part, so site navigation, cookie banners and footers around it never reach the extractor")
fn mainHtml html: String -> String
  (let [(raw (dropRawBlocks html))]
    (match (innerOf raw "main")
      ((some m) m)
      ((none) (match (innerOf raw "article") ((some a) a) ((none) raw)))))

fn symbolCount bs: Bytes n: Int64 i: Int64 acc: Int64 -> Int64
  (if (>= i n)
    acc
    (let [(b (bytesGet bs i))]
      (symbolCount bs n (+ i 1) (if (listContains? (list 123 125 91 93 34 58 59 61 92) b) (+ acc 1) acc))))

; (:m :do "a line of embedded JSON or JS (ytcfg.set({...}), a topic_list dump) is dense in braces, quotes, colons and semicolons; prose almost never passes one such mark per six bytes over 60 bytes, and a line that opens with { or [ and closes with } or ] is data at any length over 20")
fn blobLine? line: String -> Bool
  (let [(bs (stringToBytes line)) (n (bytesLength (stringToBytes line))) (t (stringTrim line))]
    (or (and (>= n 60) (>= (* 6 (symbolCount bs n 0 0)) n))
        (and (>= (stringLength t) 20) (or (stringStartsWith? t "{") (stringStartsWith? t "["))
             (or (stringEndsWith? t "}") (stringEndsWith? t "]") (stringEndsWith? t ";")))))

fn dropBlobLines text: String -> String
  (pt/joinSep (filter (fn [(l String)] -> Bool (not (blobLine? l))) (stringSplit text "\n")) "\n")

; (:m :do "an SPA error or loading shell: little text, and that text is one of the stub phrases a client app shows before its JS runs; empty text after cleaning is a stub too")
fn stubReason text: String -> String
  (let [(low (pt/asciiLower text))]
    (cond
      ((stringEmpty? (stringTrim text)) "emptyAfterClean")
      ((and (< (pt/cpCount text) 400)
            (listAny? (fn [(p String)] -> Bool (pt/hasSubstr low p))
                      (list "sorry, something went wrong" "something went wrong" "loading..." "loading…" "enable javascript" "javascript is disabled" "javascript is required" "please wait while")))
        "spaStub")
      ((and (< (pt/cpCount text) 40) (= (stringTrim low) "loading")) "spaStub")
      (else "")))
