(module asl-gateway/tests/researchCleanTest
  :x [runTests]
  :i [(researchClean :a rc) (pyText :a pt)])

fn ! runTests -> Bool
  (let [(yt (rc/cleanPage 200 "https://www.youtube.com/watch?v=abc" "text/html"
                          "<html><body><p>Real text here</p></body></html>"))
        (pdf (rc/cleanPage 200 "https://example.com/paper" "application/pdf" "%PDF-1.7\n1 0 obj"))
        (bin (rc/cleanPage 200 "https://example.com/img" "image/png" "PNG"))
        (spa (rc/cleanPage 200 "https://github.com/x/y" "text/html"
                          "<html><body><div id=\"root\"></div><script src=\"x.js\"></script></body></html>"))
        (disc (rc/cleanPage 200 "https://forum.test/t/1" "text/html"
                            "<html><script>window.__INITIAL_STATE__ = {\"topic_list\":{\"topics\":[]}};</script><body><p>Topic body text</p></body></html>"))
        (eur (rc/cleanPage 200 "https://eur-lex.test/reg" "text/html"
                           "<html><body><nav>Skip to content</nav><p>The regulation applies from January 2020.</p></body></html>"))
        (real (rc/cleanPage 200 "https://docs.test/a1" "text/html"
                            "<html><body><p>The alpha rotor delivers 40 newton metres.</p><script>var secret = 1;</script></body></html>"))]
    (do
      (assert (and yt.skipped (= yt.reason "youtubeWatch")) "a youtube watch page is skipped with a named reason")
      (assert (and pdf.skipped (= pdf.reason "pdf")) "PDF magic bytes are skipped with a named reason")
      (assert (and bin.skipped (= bin.reason "binaryContentType")) "a binary content type is skipped with a named reason")
      (assert (and spa.skipped (= spa.reason "spaShell")) "an SPA stub is skipped with a named reason")
      (assert (and (not disc.skipped) (pt/hasSubstr disc.text "Topic body text") (not (pt/hasSubstr disc.text "topic_list"))) "a Discourse topic keeps its body and drops the embedded JSON")
      (assert (and (not eur.skipped) (pt/hasSubstr eur.text "The regulation applies from January 2020.") (not (pt/hasSubstr eur.text "Skip to content"))) "EUR-Lex nav boilerplate is dropped and real text kept")
      (assert (and (not real.skipped) (pt/hasSubstr real.text "The alpha rotor delivers 40 newton metres.") (not (pt/hasSubstr real.text "var secret"))) "a real text page keeps its text and drops script content")
      (assert (and (rc/isPdfBytes "%PDF-1.7") (not (rc/isPdfBytes "hello"))) "PDF magic detection")
      (assert (and (rc/isBinaryType "image/png") (not (rc/isBinaryType "text/html"))) "binary content type detection")
      (assert (and (rc/isYouTubeWatch "https://www.youtube.com/watch?v=abc") (not (rc/isYouTubeWatch "https://example.com/a"))) "youtube watch detection")
      (assert (and (rc/isWafChallenge 403 "ok") (not (rc/isWafChallenge 200 "normal page"))) "WAF challenge detection")
      (assert (and (rc/noiseLine? "Cookie") (not (rc/noiseLine? "The alpha rotor delivers 40 newton metres."))) "boilerplate line detection")
      true))
