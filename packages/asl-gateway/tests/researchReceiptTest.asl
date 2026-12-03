(module aslGateway/tests/researchReceiptTest
  :x [runTests]
  :i [(asl-json/json :a j) (pyText :a pt) (research :a rs)])

fn strs v: j/Json -> (List String)
  (match v ((j/jarr xs) (map (fn [(x j/Json)] -> String (pt/pyStr x)) xs)) (_ (list)))

fn auditRow alias: String batch: Int64 accepted: Int64 rejected: (List String) -> j/Json
  (j/jobj (list (pair "batch" (j/jint batch)) (pair "outcome" (j/jstr "ok"))
                (pair "alias" (j/jstr alias)) (pair "model" (j/jstr (str "m-" alias)))
                (pair "wallMs" (j/jint 120)) (pair "accepted" (j/jint accepted))
                (pair "rejected" (j/jarr (map (fn [(s String)] -> j/Json (j/jstr s)) rejected)))))

fn report -> j/Json
  (j/jobj (list
    (pair "topic" (j/jstr "niche audience"))
    (pair "status" (j/jstr "verified"))
    (pair "plan" (j/jobj (list (pair "spent" (j/jobj (list (pair "searches" (j/jint 14)) (pair "fetches" (j/jint 37)) (pair "modelCalls" (j/jint 18))))))))
    (pair "facts" (j/jarr (list)))
    (pair "sources" (j/jarr (list)))
    (pair "rejected" (j/jarr (list (j/jstr "fact-7: auditor unsupported: the text does not state it")
                                   (j/jstr "fact-8: auditor unsupported: the text states a weaker version"))))
    (pair "rejectedCount" (j/jint 2))
    (pair "auditCalls" (j/jarr (list
      (auditRow "A" 1 22 (list "fact-7"))
      (auditRow "A" 2 11 (list "fact-8")))))))

fn asnOf r: j/Json -> String
  (match (rs/formatResearchAsn r false) ((ok s) s) ((err e) (str "format failed: " e.msg)))

fn ! runTests -> Bool
  (let [(pageFrontiers "https://www.frontiersin.org/journals/communication/articles/10.3389/fcomm.2020.581349/full")
        (pageTaylor "https://www.tandfonline.com/doi/full/10.1080/21548455.2026.2616740")
        (pageEpj "https://www.epj-conferences.org/articles/epjconf/pdf/2019/05/epjconf_ise2a2017_01004.pdf")
        (resolver "https://doi.org/10.3389/fcomm.2020.581349")
        (hostDoi "https://example.com/papers/10.1234/abcd.5678")
        (plain "https://example.com/papers/audience-notes")
        (asn (asnOf (report)))
        (rep (report))]
    (do
      (assert (and (= (rs/classifySourceKind pageFrontiers) "peerReviewed")
                   (= (rs/classifySourceKind pageTaylor) "peerReviewed")
                   (= (rs/classifySourceKind pageEpj) "peerReviewed")
                   (= (rs/classifySourceKind resolver) "peerReviewed"))
              "a publisher landing page or PDF of a DOI-bearing work is peer reviewed, not unverifiedWeb")
      (assert (and (= (rs/classifySourceKind hostDoi) "peerReviewed") (= (rs/classifySourceKind plain) "unverifiedWeb"))
              "a resolvable DOI in the path is peer reviewed on any host; a URL without one is not")
      (assert (pt/hasSubstr asn "  :searches 14 :fetches 37") "the header carries the run totals from :plan :spent")
      (assert (not (pt/hasSubstr asn ":searched"))
              ":searched is retired, so one quantity has one label")
      (assert (pt/hasSubstr asn ":rejectedCount 2")
              "the stated rejection count equals the length of :rejected")
      (assert (match (optionOr (pt/jget rep "rejected") (j/jnull)) ((j/jarr xs) (= (listLength xs) 2)) (_ false)) "the source list has two rejections")
      (assert (pt/hasSubstr asn ":auditCalls ((:batch 1 :alias \"A\" :model \"m-A\" :outcome :ok :wallMs 120 :accepted 22 :rejected (\"fact-7\"))")
              "every audit call names alias, model, wall time and the ids it rejected")
      (assert (pt/hasSubstr asn "(:batch 2 :alias \"A\" :model \"m-A\" :outcome :ok :wallMs 120 :accepted 11 :rejected (\"fact-8\"))")
              "one row per audited batch, so status verified is evidenced by a named successful call")
      true))
