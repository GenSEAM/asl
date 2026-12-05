(module asl-forms/tests/memAddDedupTest
  :x [runTests]
  :i [(asl-forms/memOp :a m)
      (asl-forms/kernel :a k)])

fn kw n: (List (Pair String String)) -> (Map String String)
  (fold (fn [(acc (Map String String)) (p (Pair String String))] -> (Map String String) (mapSet acc (pairFirst p) (pairSecond p))) (mapEmpty) n)

fn firstLine out: k/EditOutcome -> String
  (optionOr (listHead out.lines) "")

fn add root: String id: Int64 row: String extra: (List (Pair String String)) -> k/EditOutcome
  (m/memStep! root id (kw (listAppend (list (pair "op" "add") (pair "file" "work/SH/backlog-1.asn") (pair "row" row)) extra)) (list) (list))

fn ! runTests -> Bool
  (let [(root (str (resultOr (realPath "/tmp") "/tmp") "/memAddDedupTest" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs))))
        (sh (k/joinPath (k/joinPath (k/joinPath (k/joinPath root ".asl") "mem") "work") "SH"))
        (mk (dirCreate sh))
        (wr (fileWrite (k/joinPath sh "backlog-1.asn") "(:u :id DEPLOY-PAUSED :do \"make the nodeWatch timer leave the conductor alone while a pause file exists on the node, deploy honors the same file\" :src \"s\" :p p1 :state open)\n(:u :id PARSER-FIX :do \"the parser rejects a trailing comma in a list literal with a position\" :src \"s\" :p p1 :state open)\n(:u :id CACHE-KEY :do \"key the build cache by content hash so a stale object is never linked\" :src \"s\" :p p1 :state open)\n(:u :id GATE-ASSERTS :do \"count executed assertions in every gate suite and fail when none ran\" :src \"s\" :p p1 :state open)\n"))
        (para (add root 1 "(:u :id NODEWATCH-HONOR-PAUSE :do \"while a pause file exists on the node the nodeWatch timer must leave the conductor alone, and deploy honors that file\" :src \"s\" :p p1 :state open)" (list)))
        (ref (add root 6 "(:u :id NODEWATCH-REF :do \"while a pause file exists on the node the nodeWatch timer must leave the conductor alone, and deploy honors that file\" :src \"s\" :p p1 :state open)" (list (pair "dedup" "refuse"))))
        (over (add root 2 "(:u :id NODEWATCH-OVER :do \"while a pause file exists on the node the nodeWatch timer must leave the conductor alone, and deploy honors that file\" :src \"s\" :p p1 :state open)" (list (pair "overrides" "DEPLOY-PAUSED NODEWATCH-HONOR-PAUSE"))))
        (wrong (add root 3 "(:u :id NODEWATCH-HONOR-PAUSE-2 :do \"while a pause file exists on the node the nodeWatch timer must leave the conductor alone, and deploy honors that file\" :src \"s\" :p p1 :state open)" (list (pair "overrides" "SOME-OTHER"))))
        (staged (add root 7 "(:u :id NODEWATCH-AGAIN :do \"while a pause file exists on the node the nodeWatch timer must leave the conductor alone and deploy honors that file\" :src \"s\" :p p1 :state open)" (list (pair "overrides" "DEPLOY-PAUSED"))))
        (fresh (add root 4 "(:u :id TLS-CERT :do \"renew the gateway tls certificate before it expires and alarm when the renewal fails\" :src \"s\" :p p1 :state open)" (list)))
        (dupId (add root 5 "(:u :id PARSER-FIX :do \"completely different words about disk quota\" :src \"s\" :p p1 :state open)" (list)))]
    (do
      (assert (ok? wr) "the fixture backlog is written")
      (assert (and (= para.errCount 0) (stringContains? (firstLine para) ":staged true") (stringContains? (firstLine para) "(:likelyDup :matches") (stringContains? (firstLine para) ":id \"DEPLOY-PAUSED\"")) "default mode warns: a paraphrase is added and the receipt carries a likelyDup warning naming the matched id")
      (assert (and (= ref.errCount 1) (stringContains? (firstLine ref) "ERR_LIKELY_DUP") (stringContains? (firstLine ref) ":id \"DEPLOY-PAUSED\"")) ":dedup refuse mode refuses and returns the matching row id")
      (assert (and (= over.errCount 0) (not (stringContains? (firstLine over) "likelyDup"))) ":overrides naming the matched id silences the warning")
      (assert (and (= wrong.errCount 0) (stringContains? (firstLine wrong) "likelyDup")) ":overrides naming another id does not silence the match")
      (assert (and (= staged.errCount 0) (stringContains? (firstLine staged) "likelyDup") (stringContains? (firstLine staged) "NODEWATCH-HONOR-PAUSE")) "dedup sees a row staged earlier in the same transaction")
      (assert (= fresh.errCount 0) "a row about a new subject is added")
      (assert (and (= dupId.errCount 1) (stringContains? (firstLine dupId) "ERR_DUPLICATE_ID")) "an existing id is still refused as a duplicate id")
      true))
