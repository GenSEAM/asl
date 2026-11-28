(module asl-tools/tests/linkMemoTest
  :x [runTests]
  :i [(asl-tools/nativeTest :a nt) (asl-tools/fleet/run :a fr) (asl-compiler/checkCache :a cc)])

fn units -> (List (Pair String String))
  (list (pair "/w/a.asl" "/c/m/aaa") (pair "/w/b.asl" "/c/m/bbb"))

fn ! testRoundTrip -> Bool
  (let [(text (nt/linkMemoText "dig1" "/c/m/prelude-full-k" (list "a.asl" "b.asl") (units)))
        (back (nt/linkMemoParse text))]
    (do (assert (some? back) "a written link memo parses")
        (match back
          ((none) false)
          ((some m) (do (assert (= m.digest "dig1") "digest round-trips")
                        (assert (= m.prelude "/c/m/prelude-full-k") "prelude stem round-trips")
                        (assert (= m.deps (list "a.asl" "b.asl")) "deps round-trip in order")
                        (assert (= m.units (units)) "unit paths and object stems round-trip in order")
                        true)))))

fn ! testMalformed -> Bool
  (let [(text (nt/linkMemoText "dig1" "/c/m/p" (list "a.asl") (units)))]
    (do (assert (none? (nt/linkMemoParse (stringReplace text "end\n" ""))) "a memo cut before its end line is refused")
        (assert (none? (nt/linkMemoParse (stringReplace text "aslLinkMemo 1" "aslLinkMemo 2"))) "another memo version is refused")
        (assert (none? (nt/linkMemoParse (stringReplace text "digest dig1" "dig1"))) "a memo without its digest line is refused")
        (assert (none? (nt/linkMemoParse (nt/linkMemoText "dig1" "/c/m/p" (list) (list)))) "a memo with no units is refused")
        true))

fn ! testTryFailsClosed work: String -> Bool
  (let [(entry (resultOr (realPath "asl/tools/tests/linkMemoTest.asl") ""))
        (cDir (str work "/cache"))
        (fp "fp1")
        (file (nt/linkMemoFile! cDir "toolT" fp (nt/optLevelFor "run") entry))
        (none0 (nt/linkMemoTry! cDir "toolT" entry (str work "/slot") fp "run"))
        (made (dirCreate (str cDir "/linkMemo")))
        (w (fileWrite file (nt/linkMemoText "not-the-closure-digest" (nt/linkMemoPrelude! cDir fp) (list "x") (units))))
        (none1 (nt/linkMemoTry! cDir "toolT" entry (str work "/slot") fp "run"))
        (m (cc/closureMemoWith! (str work "/closureMemo") "toolT" entry))
        (w2 (fileWrite file (nt/linkMemoText m.digest (nt/linkMemoPrelude! cDir fp) (list "x") (units))))
        (none2 (nt/linkMemoTry! cDir "toolT" entry (str work "/slot") fp "run"))]
    (do (assert (none? none0) "no memo file is a miss")
        (assert (and (ok? made) (ok? w) (ok? w2)) "fixture memo files written")
        (assert (not (stringEmpty? m.digest)) "the entry has a closure digest")
        (assert (none? none1) "a memo under another closure digest is a miss")
        (assert (none? none2) "the right digest with missing objects is a miss")
        true))

fn ! runTests -> Bool
  (let [(made (fr/shellOut "d=$(mktemp -d) && cd \"$d\" && pwd -P" 10000))
        (work (stringTrim (resultOr made "")))]
    (do (assert (and (ok? made) (not (stringEmpty? work))) "mktemp -d makes a work directory")
        (assert (testRoundTrip) "testRoundTrip")
        (assert (testMalformed) "testMalformed")
        (assert (testTryFailsClosed work) "testTryFailsClosed")
        (assert (ok? (fr/shellOut (str "rm -rf '" work "'") 10000)) "work directory removed")
        true))