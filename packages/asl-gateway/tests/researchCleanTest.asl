(module aslGateway/tests/researchCleanTest
  :x [runTests]
  :i [(asl-json/json :a j) (pyText :a pt) (search :a srch) (research :a rs) (researchClean :a rc)])

; (:m :ref U02-CRAWL-CLEAN :do "fixture pages shaped like the noise live deep runs fed the extractor (YouTube bootstrap JS cut mid-script, a %PDF-1.7 body, a GitHub SPA error stub, a Discourse topic_list JSON body, EUR-Lex style navigation) go through fetchResult, the seam the crawler uses; no network")
fn ytLike -> String
  (str "<html><head><script>var ytcfg={\"CLIENT_CANARY_STATE\":\"none\",\"INNERTUBE_API_KEY\":\"k\"};</script>"
       "<script nonce=\"x\">window.ytBootstrapConfig = {\"flags\":{\"a\":true,\"b\":false}};</script></head><body>"
       "<div id=\"meta\"><p>The rotor spins at 3000 rpm under load.</p></div>"
       "<div>{\"topic_list\":{\"users\":[{\"id\":1,\"name\":\"a\"}],\"more\":true}}</div>"
       "<div>ytcfg.set({\"EXPERIMENT_FLAGS\":{\"kevlar\":true,\"web_x\":false,\"web_y\":true}});var ytInitialData={\"contents\":{}};</div>"
       "<script>var note = \"Subscribe to the channel for more videos about pumps and rotors today\"\nvar ytInitialPlayerResponse = {\"streamingData\":{\"formats\":[{\"itag\":18")

fn navPage -> String
  (str "<html><body><div class=\"menu\">Home | Legislation | Case law | Cookie settings | Legal notice</div>"
       "<main><h1>Valve rules</h1><p>The beta valve leaks 3 millilitres per hour at 5 bar.</p></main>"
       "<div class=\"footer\">Privacy statement | Accessibility | Contact</div></body></html>")

fn spaStub -> String
  "<html><body><div class=\"error\">Sorry, something went wrong.</div><div>Loading</div></body></html>"

fn plain -> String
  "<html><body><p>Gamma seal wear reaches 2 microns per year.</p></body></html>"

fn pdfBody -> String
  "%PDF-1.7\n%\xe2\xe3\xcf\xd3\n1 0 obj << /Type /Catalog >> endobj JFIF stream"

fn json -> String
  "{\"topic_list\":{\"topics\":[{\"id\":7,\"title\":\"pump noise\"}]}}"

fn resp ctype: String body: String -> srch/HttpResult
  (srch/httpResp 200 "OK" (list (pair "Content-Type" ctype)) body)

fn ! fetched url: String ctype: String body: String -> j/Json
  (rs/fetchResult url (j/jstr "search snippet") (resp ctype body) (ok body))

fn text r: j/Json -> String
  (pt/pyStr (optionOr (pt/jget r "distilledText") (j/jstr "")))

fn note r: j/Json -> String
  (pt/pyStr (optionOr (pt/jget r "note") (j/jstr "")))

fn crawled? r: j/Json -> Bool
  (pt/pyEq (optionOr (pt/jget r "crawled") (j/jnull)) (j/jbool true))

fn noise? s: String -> Bool
  (listAny? (fn [(m String)] -> Bool (pt/hasSubstr s m)) (list "Subscribe to the channel" "ytcfg" "ytBootstrapConfig" "CLIENT_CANARY" "ytInitial" "topic_list" "streamingData" "EXPERIMENT_FLAGS" "%PDF" "JFIF" "Sorry, something went wrong" "Cookie settings" "Privacy statement"))

fn ! runTests -> Bool
  (let [(yt (fetched "https://video.test/clip/1" "text/html; charset=utf-8" (ytLike)))
        (watch (fetched "https://www.youtube.com/watch?v=abc" "text/html; charset=utf-8" "<html><body><p>A video page.</p></body></html>"))
        (pdf (fetched "https://www.enisa.test/manual.pdf" "application/pdf" (pdfBody)))
        (pdfLying (fetched "https://files.test/doc" "text/html" (pdfBody)))
        (spa (fetched "https://github.test/o/r" "text/html" (spaStub)))
        (disc (fetched "https://forum.test/latest" "application/json" (json)))
        (discHtml (fetched "https://forum.test/raw" "text/html" (json)))
        (nav (fetched "https://eur-lex.test/doc" "text/html" (navPage)))
        (keep (fetched "https://rare.test/g3" "text/html; charset=utf-8" (plain)))]
    (do
      (assert (and (crawled? yt) (pt/hasSubstr (text yt) "3000 rpm") (not (noise? (text yt)))) (str "script blocks, an unclosed script cut by the body cap and JSON/JS blob lines leave the page; its prose stays: " (text yt)))
      (assert (and (not (crawled? watch)) (= (note watch) "youtubeWatch") (= (text watch) "search snippet")) (str "a youtube.com/watch page is skipped by name, the search snippet stands in: " (note watch)))
      (assert (and (not (crawled? pdf)) (= (note pdf) "pdfNoReader") (not (noise? (text pdf)))) (str "a PDF is skipped with a named reason, no bytes reach the extractor: " (note pdf)))
      (assert (= (note pdfLying) "pdfNoReader") (str "the %PDF- magic wins over a text/html content type: " (note pdfLying)))
      (assert (and (not (crawled? spa)) (= (note spa) "spaStub")) (str "an SPA error/loading stub is dropped: " (note spa)))
      (assert (and (= (note disc) "jsonBody") (= (note discHtml) "jsonBody")) (str "a JSON body is skipped, by content type or by its first byte: " (note disc) " " (note discHtml)))
      (assert (and (crawled? nav) (pt/hasSubstr (text nav) "3 millilitres") (not (noise? (text nav)))) (str "with a <main> only the main content is kept, navigation and footer go: " (text nav)))
      (assert (and (crawled? keep) (= (text keep) "Gamma seal wear reaches 2 microns per year.")) (str "a plain prose page keeps its text unchanged: " (text keep)))
      (assert (and (rc/blobLine? "ytcfg.set({\"EXPERIMENT_FLAGS\":{\"kevlar\":true,\"web_x\":false}});") (not (rc/blobLine? "The valve, rated at 5 bar, leaks 3 ml per hour; the seal (a nitrile ring) wears out.")))
              "a JS/JSON line counts as a blob and ordinary prose with commas, a semicolon and brackets does not")
      (assert (= (text (fetched "https://ok.test/c" "text/html" "<html><body><!-- a <script> tag named in a comment --><p>First valve line.</p><script>var a;</script><p>Second valve line.</p></body></html>")) "First valve line.\nSecond valve line.") "a script tag named inside a comment does not swallow the page")
      (assert (pt/hasSubstr (text (fetched "https://ok.test/s" "text/html" "<html><body><svg viewBox=\"0 0 1 1\"/><p>Text after an icon.</p></body></html>")) "Text after an icon.") "a self-closing svg does not drop the rest of the page")
      (assert (pt/hasSubstr (text (fetched "https://ok.test/m" "text/html" "<html><body><main id=\"x\"><div></div></main><p>Text outside an empty main.</p></body></html>")) "outside an empty main") "an empty <main> shell does not hide the page text")
      (assert (and (crawled? (fetched "https://ok.test/r" "text/plain" "[1] The valve leaks 3 ml.")) (stringEmpty? (rc/rawSkipReason "https://ok.test/u" (list (pair "Content-Type" "text/html; charset=utf-16")) (str "a" (pt/byteStr 0) "b")))) "a bracketed reference is prose and declared UTF-16 text is not binary")
      (assert (= (rc/rawSkipReason "https://ok.test/z" (list (pair "Content-Type" "text/html")) (str "a" (pt/byteStr 0) "b")) "binaryBytes") "undeclared NUL bytes are binary")
      (assert (let [(r (fetched "https://p.test/10" "text/html" "<p>   </p>"))] (and (not (crawled? r)) (= (note r) "emptyPage") (= (text r) "search snippet"))) "a page with no text is not reported as crawled; the snippet stands in and the note says why")
      (assert (= (rc/binaryReason "image/png" false "abc") "binaryContentType") "an image content type is binary")
      true))
