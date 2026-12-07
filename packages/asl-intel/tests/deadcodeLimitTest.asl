(module asl-intel/tests/deadcodeLimitTest
  :x [runTests]
  :i [(asl-intel :a intel)
      (asl-intel/deadcode :a dc)])

fn ! fixtureDir! -> String
  (let [(base (optionOr (envGet "TMPDIR") "/tmp"))
        (dir (str base "/asl-intel-deadcode-limit-" (stringFromInt64 (monotonicNs))))
        (made (dirCreate dir))]
    (do (assert (ok? made) (str "dirCreate failed for fixture " dir))
        dir))

fn ! writeIn! dir: String rel: String text: String -> Bool
  (let [(path (str dir "/" rel))
        (parts (stringSplit rel "/"))
        (sub (stringJoin (listTake parts (- (listLength parts) 1)) "/"))
        (made (dirCreate (str dir "/" sub)))
        (written (fileWrite path text))]
    (do (assert (ok? made) (str "mkdir " sub))
        (assert (ok? written) (str "write " rel))
        true))

fn ! deadFixture -> String
  (str "(module app :x [main] :i [])\n\n"
       "fn main -> Int64\n  (liveCommand)\n\n"
       "fn liveCommand -> Int64\n  1\n\n"
       "fn deadOne -> Int64\n  2\n\n"
       "fn deadTwo -> Int64\n  3\n\n"
       "fn deadThree -> Int64\n  4\n")

fn ! countLinesWith text: String needle: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (stringContains? l needle)) (stringSplit text "\n")))

fn ! testTopLimit -> Bool
  (let [(dir (fixtureDir!))
        (w (writeIn! dir "src/app.asl" (deadFixture)))
        (r (dc/analyzeDeadcode! (intel/makeCtx!) dir ""))
        (cleaned (pathRemove dir))]
    (match r
      ((err e) (do (assert false (str "analyzeDeadcode! failed: " e)) false))
      ((ok res)
        (let [(asnAll (dc/formatDeadcodeAsn res))
              (sumAll (dc/formatDeadcodeSummary res))
              (asnTop (dc/formatDeadcodeAsnTop res 2))
              (sumTop (dc/formatDeadcodeSummaryTop res 2))]
          (do
            (assert (= (listLength res.dead) 3) (str "three dead private fns: " asnAll))
            (assert (= (countLinesWith asnAll ":file \"") 3) (str "default asn lists every dead symbol: " asnAll))
            (assert (not (stringContains? asnAll "Showing ")) "default asn has no truncation footer")
            (assert (= (countLinesWith asnTop ":file \"") 2) (str "asn honours top 2: " asnTop))
            (assert (stringContains? asnTop "Showing 2 of 3") (str "asn footer states shown and total: " asnTop))
            (assert (= (countLinesWith sumAll "  • ") 3) (str "default summary lists every dead symbol: " sumAll))
            (assert (not (stringContains? sumAll "Showing ")) "default summary has no truncation footer")
            (assert (= (countLinesWith sumTop "  • ") 2) (str "summary honours top 2: " sumTop))
            (assert (stringContains? sumTop "Showing 2 of 3") (str "summary footer states shown and total: " sumTop))
            (assert (ok? cleaned) "fixture removed")
            true)))))

fn ! runTests -> Bool
  (do (assert (testTopLimit) "deadcode honours a top limit and states shown/total in a footer")
      true)
