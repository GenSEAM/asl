(module aslAgent/tests/journalReceiptsTest
  :x [runTests]
  :i [(aslAgent/main :a m) (aslAgent/core :a c) (aslHarness/tests/agentLoopRecorderKit :a rk) (aslAgent/tests/gitInitKit :a gk)])

fn replies -> (List String)
  (list "(:step :op \"read\" :file \"subject.txt\") (:step :op \"write\" :file \"bad.asl\" :content \"(module bad :x [f])\\n\\nfn f x: Int64 -> Int64\\n  (+ (x [1)\\n\")"
        "(:step :op \"write\" :file \"good.asl\" :content \"(module good :x [f])\\n\\nfn f x: Int64 -> Int64\\n  (+ x 1)\\n\")"
        "(:step :op \"write\" :file \"worse.asl\" :content \"(module worse :x [total])\\n\\nfn total xs: (List Int64) -> Int64\\n  (fold (fn [(a Int64) (x Int64) -> Int64\\n          (+ a x))\\n        0 xs)\\n\") (:done)")

fn turnForm num: Int64 reply: String -> String
  (str "    (:turn :num " (stringFromInt64 num) " :reply \"" (c/escapeAsn reply) "\")\n")

fn ! runTests -> Bool
  (let [(root (rk/freshRecorderRoot! "journalReceipts"))
        (seeded (and (ok? (fileWrite (str root "/subject.txt") "seed\n")) (gk/initGitRepo! root "journalReceiptsTest" "journal-receipts@example.invalid")))
        (fixtureDir (str root "/tests/fixtures/agentLoop/mvp"))
        (_ (dirCreate fixtureDir))
        (turns (map (fn [p] (turnForm (+ (pairFirst p) 1) (pairSecond p))) (enumerate (replies))))
        (_ (fileWrite (str fixtureDir "/journalReceipts.asn") (str "(:script :id \"journalReceipts\" :mode :scout\n  :turns (\n" (stringJoin turns "") "  )\n)\n")))
        (form (str "(:agent :task \"write good.asl\" :backend \"script/journalReceipts\" :root \"" (c/escapeAsn root)
                   "\" :mode \"scout\" :owns (\"bad.asl\" \"good.asl\" \"worse.asl\") :budget 6 :contextTokens 8000)"))
        (_ (m/main (list form)))
        (journalDir (str root "/.asl/run/agentLoop"))
        (name (optionOr (listHead (filter (fn [n] (stringEndsWith? n ".journal")) (resultOr (dirList journalDir) (list)))) ""))
        (journal (resultOr (fileReadString (str journalDir "/" name)) ""))
        (lines (stringSplit journal "\n"))
        (obs (fn [n] (optionOr (listHead (filter (fn [l] (stringStartsWith? l (str "(:turn " (stringFromInt64 n) " :observation \""))) lines)) "")))
        (has (fn [n part] (stringContains? (obs n) (c/escapeAsn part))))
        (badText (resultOr (fileReadString (str root "/bad.asl")) "<unreadable>"))
        (worseOnDisk (fileExists? (str root "/worse.asl")))
        (_ (pathRemove root))]
    (do
      (assert seeded "the fixture repo is seeded")
      (assert (has 1 ":op \"write\" :status :ok :file \"bad.asl\"") "turn 1: the unbalanced write is repaired from indentation and leaves an ok receipt")
      (assert (has 1 ":repaired (") "turn 1: the receipt in the journal names the repair it made")
      (assert (has 1 ":by :indent :left ())") "and says it came from indentation with nothing left")
      (assert (= badText "(module bad :x [f])\n\nfn f x: Int64 -> Int64\n  (+ (x [1]))\n") (str "the file holds the indentation-repaired text, got " badText))
      (assert (has 3 ":op \"write\" :status :rejected :file \"worse.asl\"") "turn 3: a write whose delimiters indentation cannot repair leaves a rejected receipt in the journal")
      (assert (has 3 ":error :ERR_TXN_ABORTED") "the receipt keeps the error code")
      (assert (not worseOnDisk) "and the refused file is not written")
      (assert (not (has 1 ":op \"read\"")) "a read receipt stays out of the observation row")
      (assert (has 2 ":op \"write\" :status :ok :file \"good.asl\"") "turn 2: the accepted write leaves its receipt")
      true))
