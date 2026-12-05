(module aslGateway/researchClean
  :x [CleanResult cleanPage cleanHtml cleanReason isYouTubeWatch isPdfBytes isBinaryType isWafChallenge isSpaShell
      stripBlocks stripJsonBlobs stripAllTags collapseLines noiseLine?]
  :i [(pyText :a pt)])

(schema CleanResult (:f text String) (:f skipped Bool) (:f reason String))

fn findLit bs: Bytes n: Int64 lit: String from: Int64 -> Int64
  (pt/findFrom bs n (stringToBytes lit) (stringLength lit) from)

fn findCi bs: Bytes n: Int64 lit: String from: Int64 -> Int64
  (pt/findFromCi bs n (stringToBytes lit) (stringLength lit) from)

fn stripTagLoop html: String bs: Bytes n: Int64 open: String close: String i: Int64 seg: Int64 acc: (List String) -> String
  (let [(k (findCi bs n open i))]
    (if (< k 0)
      (pt/treeJoin (listReverse (cons (pt/sliceB html seg n) acc)))
      (let [(e (findLit bs n ">" (+ k (stringLength open))))]
        (if (< e 0)
          (pt/treeJoin (listReverse (cons (pt/sliceB html seg n) acc)))
          (let [(c (findCi bs n close (+ e 1)))]
            (if (< c 0)
              (stripTagLoop html bs n open close (+ k 1) seg acc)
              (stripTagLoop html bs n open close (+ c (stringLength close)) (+ c (stringLength close)) (cons " " (cons (pt/sliceB html seg k) acc)))))))))

fn stripTag html: String tag: String -> String
  (let [(bs (stringToBytes html)) (n (bytesLength bs))]
    (stripTagLoop html bs n (str "<" tag) (str "</" tag ">") 0 0 (list)))

fn stripBlocks html: String -> String
  (fold (fn [(acc String) (tag String)] -> String (stripTag acc tag))
        html
        (list "script" "style" "noscript" "svg" "nav" "header" "footer" "template" "iframe"))

fn braceEnd bs: Bytes n: Int64 j: Int64 depth: Int64 inStr: Bool esc: Bool -> Int64
  (if (>= j n)
    n
    (let [(c (bytesGet bs j))]
      (cond
        (esc (braceEnd bs n (+ j 1) depth inStr false))
        ((= c 92) (braceEnd bs n (+ j 1) depth inStr true))
        ((= c 34) (braceEnd bs n (+ j 1) depth (not inStr) false))
        (inStr (braceEnd bs n (+ j 1) depth inStr false))
        ((= c 123) (braceEnd bs n (+ j 1) (+ depth 1) inStr false))
        ((= c 125) (if (= depth 1) (+ j 1) (braceEnd bs n (+ j 1) (- depth 1) inStr false)))
        (else (braceEnd bs n (+ j 1) depth inStr false)))))

fn stripJsonLoop html: String bs: Bytes n: Int64 marker: String i: Int64 seg: Int64 acc: (List String) -> String
  (let [(k (findCi bs n marker i))]
    (if (< k 0)
      (pt/treeJoin (listReverse (cons (pt/sliceB html seg n) acc)))
      (let [(b (findLit bs n "{" (+ k (stringLength marker))))]
        (if (< b 0)
          (pt/treeJoin (listReverse (cons (pt/sliceB html seg n) acc)))
          (let [(e (braceEnd bs n (+ b 1) 1 false false))]
            (stripJsonLoop html bs n marker e e (cons " " (cons (pt/sliceB html seg k) acc))))))))

fn stripJsonAfter html: String marker: String -> String
  (let [(bs (stringToBytes html)) (n (bytesLength bs))]
    (stripJsonLoop html bs n marker 0 0 (list)))

fn stripJsonBlobs html: String -> String
  (fold (fn [(acc String) (m String)] -> String (stripJsonAfter acc m))
        html
        (list "ytBootstrapConfig" "ytcfg.set" "CLIENT_CANARY_STATE" "__INITIAL_STATE__" "__NEXT_DATA__" "topic_list"))

fn stripAllLoop html: String bs: Bytes n: Int64 i: Int64 seg: Int64 acc: (List String) -> String
  (let [(k (findLit bs n "<" i))]
    (if (< k 0)
      (pt/treeJoin (listReverse (cons (pt/sliceB html seg n) acc)))
      (let [(e (findLit bs n ">" (+ k 1)))]
        (if (< e 0)
          (pt/treeJoin (listReverse (cons (pt/sliceB html seg n) acc)))
          (stripAllLoop html bs n (+ e 1) (+ e 1) (cons " " (cons (pt/sliceB html seg k) acc)))))))

fn stripAllTags html: String -> String
  (let [(bs (stringToBytes html)) (n (bytesLength bs))]
    (stripAllLoop html bs n 0 0 (list)))

fn noiseLine? l: String -> Bool
  (let [(u (pt/pyLower (pt/pyStrip l)))]
    (or (stringEmpty? u)
        (< (stringLength u) 2)
        (listContains? (list "skip to content" "skip to main content" "menu" "home" "sign in" "log in" "search"
                             "cookie" "cookies" "accept all" "accept cookies" "privacy policy" "terms of use"
                             "subscribe" "newsletter" "share" "follow us" "advertisement")
                       u)))

fn collapseLines s: String -> String
  (pt/joinSep (filter (fn [(l String)] -> Bool (not (noiseLine? l)))
                      (map (fn [(l String)] -> String (pt/pyStrip (pt/collapseWs l))) (stringSplit s "\n")))
              "\n")

fn cleanHtml html: String -> String
  (collapseLines (pt/htmlUnescape (stripAllTags (stripJsonBlobs (stripBlocks html)))))

fn isYouTubeWatch url: String -> Bool
  (let [(u (pt/pyLower url))]
    (or (pt/hasSubstr u "youtube.com/watch") (pt/hasSubstr u "youtu.be/")))

fn isPdfBytes body: String -> Bool
  (stringStartsWith? body "%PDF-")

fn isBinaryType ct: String -> Bool
  (let [(c (pt/pyLower (pt/pyStrip ct)))]
    (or (stringStartsWith? c "image/")
        (stringStartsWith? c "audio/")
        (stringStartsWith? c "video/")
        (stringStartsWith? c "font/")
        (stringStartsWith? c "application/pdf")
        (stringStartsWith? c "application/octet-stream")
        (stringStartsWith? c "application/zip")
        (stringStartsWith? c "application/gzip")
        (stringStartsWith? c "application/x-gzip")
        (stringStartsWith? c "application/x-tar")
        (stringStartsWith? c "application/msword")
        (stringStartsWith? c "application/vnd.ms-")
        (stringStartsWith? c "application/vnd.openxmlformats-")
        (stringStartsWith? c "application/x-7z-compressed")
        (stringStartsWith? c "application/x-rar-compressed")))

fn isWafChallenge status: Int64 body: String -> Bool
  (or (listContains? (list 403 503 429) status)
      (let [(u (pt/pyLower body))]
        (or (pt/hasSubstr u "just a moment...")
            (pt/hasSubstr u "checking your browser")
            (pt/hasSubstr u "attention required! | cloudflare")
            (pt/hasSubstr u "cf-chl-bypass")
            (pt/hasSubstr u "please complete the security check"))))

fn isSpaShell html: String clean: String -> Bool
  (and (< (pt/cpCount clean) 300)
       (or (pt/hasSubstr html "id=\"root\"") (pt/hasSubstr html "id='root'")
           (pt/hasSubstr html "id=\"app\"") (pt/hasSubstr html "id='app'")
           (pt/hasSubstr html "id=\"__next\"") (pt/hasSubstr html "id='__next'")))

fn cleanReason status: Int64 url: String contentType: String body: String -> String
  (cond
    ((isYouTubeWatch url) "youtubeWatch")
    ((isPdfBytes body) "pdf")
    ((isBinaryType contentType) "binaryContentType")
    ((isWafChallenge status body) "wafChallenge")
    (else ""))

fn cleanPage status: Int64 url: String contentType: String body: String -> CleanResult
  (let [(reason (cleanReason status url contentType body))]
    (if (not (stringEmpty? reason))
      (CleanResult :text "" :skipped true :reason reason)
      (let [(text (cleanHtml body))]
        (if (isSpaShell body text)
          (CleanResult :text "" :skipped true :reason "spaShell")
          (CleanResult :text text :skipped false :reason "")))))
