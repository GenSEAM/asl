(module asl-tools/coord/tests/sharedPathDotslashTest
  :x [runTests]
  :i [(asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr)])

; (:m :ref COND-DOC-CLAIM-SHARED :do "a leading ./ is absent for sharedPath?: a ./-prefixed package doc.asn, an asl-know card and missing.asn are shared like their bare forms, while asl/doc/tools.asn and a doc.asn under src stay exclusive")
fn testPredicate -> Bool
  (do (assert (st/sharedPath? "./asl/packages/asl-text/doc.asn") "a ./-prefixed package doc.asn is shared")
      (assert (st/sharedPath? "asl/packages/asl-text/doc.asn") "the bare package doc.asn is shared")
      (assert (st/sharedPath? "./asl/packages/asl-know/cards/x.asn") "a ./-prefixed card is shared")
      (assert (st/sharedPath? "./asl/packages/asl-know/missing.asn") "a ./-prefixed missing.asn is shared")
      (assert (not (st/sharedPath? "./asl/doc/tools.asn")) "a ./-prefixed asl/doc/tools.asn stays exclusive")
      (assert (not (st/sharedPath? "./asl/packages/x/src/doc.asn")) "a ./-prefixed doc.asn under src stays exclusive")
      (assert (not (st/sharedPath? "asl/doc/tools.asn")) "the bare asl/doc/tools.asn stays exclusive")
      true)

fn ! scratch name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/sharedPathDotslashTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! sh argv: (List String) -> fr/Done
  (fr/runOneLimited (fr/job argv "." (fr/childEnv (list))) (fr/limits 60 4))

fn ! cleanup dir: String -> Unit
  (let [(_ (sh (list "rm" "-rf" dir)))] ())

fn task id: String owns: (List String) -> st/Task
  (st/Task :id id :owns owns :reads (list) :gate "" :channel "free" :model "" :base "main" :after (list) :st "queued" :epoch 0 :receipt "")

; (:m :ref COND-DOC-CLAIM-SHARED :do "a ./-prefixed card and its bare form never clash: both units are granted, the shared path is skipped on both sides")
fn ! testClaim -> Bool
  (let [(dir (scratch "claim"))
        (_ (cleanup dir))
        (_ (st/put! dir (task "A" (list "./asl/packages/asl-know/cards/x.asn"))))
        (_ (st/put! dir (task "B" (list "asl/packages/asl-know/cards/x.asn"))))
        (a (st/claim! dir "A" "h1" 60000))
        (b (st/claim! dir "B" "h2" 60000))
        (_ (cleanup dir))]
    (do (assert (ok? a) "the ./-prefixed card is claimable")
        (assert (ok? b) "the bare card beside it is claimable, the shared path never clashes")
        true))

fn ! runTests -> Bool
  (let [(pred (testPredicate))
        (claim (testClaim))]
    (do (assert pred "a leading ./ is absent for sharedPath?")
        (assert claim "a ./-prefixed shared path never clashes")
        true))
