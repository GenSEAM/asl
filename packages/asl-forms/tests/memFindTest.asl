(module asl-forms/tests/memFindTest
  :x [runTests]
  :i [(asl-forms/memOp :a m)
      (asl-forms/kernel :a k)])

fn kw n: (List (Pair String String)) -> (Map String String)
  (fold (fn [(acc (Map String String)) (p (Pair String String))] -> (Map String String) (mapSet acc (pairFirst p) (pairSecond p))) (mapEmpty) n)

fn firstLine out: k/EditOutcome -> String
  (optionOr (listHead out.lines) "")

fn find root: String text: String extra: (List (Pair String String)) -> String
  (firstLine (m/memStep! root 1 (kw (listAppend (list (pair "op" "find") (pair "text" text)) extra)) (list) (list)))

fn ! runTests -> Bool
  (let [(root (str (resultOr (realPath "/tmp") "/tmp") "/memFindTest" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs))))
        (sh (k/joinPath (k/joinPath (k/joinPath (k/joinPath root ".asl") "mem") "work") "SH"))
        (tools (k/joinPath root "tools"))
        (mk1 (dirCreate sh))
        (mk2 (dirCreate tools))
        (w1 (fileWrite (k/joinPath sh "backlog-1.asn") "(:u :id ALPHA-ONE :status open :do \"rebuild the cache per tree before the build\")\n(:u :id BETA-TWO :status open\n  :do \"honor the stop file so the nodeWatch timer leaves the conductor alone\")\n(:u :id GAMMA-THREE :status done :do \"unrelated parser fix\")\n"))
        (w2 (fileWrite (k/joinPath tools "x.asl") "; (:m :ref DELTA-FOUR :do \"a paused node is stopped on purpose so nodeWatch never restarts the conductor\")\nfn a -> Int64\n  1\n"))
        (h1 (find root "pause nodeWatch conductor" (list)))
        (h2 (find root "rebuild cache" (list)))
        (h3 (find root "rebuild cache" (list (pair "in" "decisions"))))
        (h4 (find root "zzzz nothing" (list)))
        (h5 (find root "" (list)))
        (h6 (find root "conductor" (list (pair "top" "1"))))
        (cache (fileReadString (k/joinPath root ".asl/cache/memFindTags.txt")))
        (h7 (find root "pause nodeWatch conductor" (list)))
        (w3 (fileWrite (k/joinPath tools "x.asl") "; (:m :ref OMEGA-NINE :do \"a paused node is stopped on purpose so nodeWatch never restarts the conductor\")\nfn a -> Int64\n  1\n"))
        (h8 (find root "pause nodeWatch conductor" (list)))]
    (do
      (assert (and (ok? mk1) (ok? mk2) (ok? w1) (ok? w2)) "the fixture ledger and code file are written")
      (assert (stringContains? h1 ":id \"DELTA-FOUR\"") "a code (:m :ref) tag is found by a paraphrase of its text: pause nodeWatch conductor")
      (assert (and (stringContains? h1 ":file \"tools/x.asl\"") (stringContains? h1 ":line 1 ") (stringContains? h1 ":score ")) "a hit carries file, line and score")
      (assert (stringContains? h1 ":id \"BETA-TWO\"") "a backlog row sharing the terms is a hit too")
      (assert (stringStartsWith? (optionOr (stringSlice h2 (optionOr (stringIndexOf h2 ":hits [") 0) (stringLength h2)) "") ":hits [(:hit :id \"ALPHA-ONE\"") "the best match ranks first")
      (assert (stringContains? h3 ":count 0") ":in restricts the areas searched")
      (assert (stringContains? h4 ":count 0") "a query with no matching term returns no hits")
      (assert (stringContains? h5 "ERR_MISSING_ARG") "an empty query is rejected")
      (assert (= (listLength (stringSplit h6 "(:hit ")) 2) ":top caps the hit count")
      (assert (and (ok? cache) (stringContains? (resultOr cache "") "C\ttools/x.asl\t") (stringContains? (resultOr cache "") "G\tDELTA-FOUR\t1\t")) "the per-file tag cache is written")
      (assert (stringContains? h7 ":id \"DELTA-FOUR\"") "a query answered from the cache gives the same hit")
      (assert (and (stringContains? h8 ":id \"OMEGA-NINE\"") (not (stringContains? h8 "DELTA-FOUR"))) "a rewrite with the same length but other content gives fresh tags: the cache is keyed by content")
      true))
