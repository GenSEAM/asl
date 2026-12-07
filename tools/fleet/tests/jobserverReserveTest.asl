(module asl-tools/fleet/tests/jobserverReserveTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a fr) (asl-tools/fleet/jobserver :a js)])

; (:m :ref MERGE-TOKEN-RESERVE :do "5 tokens, reserve (:rankMax 1 :n 2): three live writers hold 3 tokens (fabricated owner pid 1), a fourth writer waits, a merge request is granted; without the row the fourth writer is granted. Files live in a scratch dir, never the machine jobserver")
fn ! scratch name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/jobserverReserveTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! seedToken dir: String i: Int64 cls: String -> Bool
  (ok? (fileWrite (str dir "/tokens/tok" i) (str "(:tok :ownerPid 1 :ownerStart \"\" :childPid 0 :startNs " (monotonicNs) " :class \"" cls "\")\n")))

fn ! setup name: String cfg: String -> String
  (let [(dir (scratch name))
        (_ (rmDir dir))
        (_ (dirCreate dir))
        (_ (dirCreate (str dir "/tokens")))
        (_ (dirCreate (str dir "/wait")))
        (_ (fileWrite (str dir "/config.asn") cfg))
        (_ (seedToken dir 0 "writer"))
        (_ (seedToken dir 1 "writer"))
        (_ (seedToken dir 2 "writer"))]
    dir)

fn ! testReserve -> Bool
  (let [(dir (setup "r" "(:jobserver :tokens 5 :reserve (:rankMax 1 :n 2))\n"))
        (w4 (js/want dir "writer" "w4" 20000))
        (m (js/want dir "merge" "m1" 20000))
        (_ (js/releaseIdxs dir m.idxs))
        (_ (rmDir dir))]
    (do (assert (= w4.state "wait") (str "fourth writer waits behind the reserve: " w4.state))
        (assert (= m.state "ready") (str "merge takes a reserved token: " m.state))
        true))

fn ! testNoReserve -> Bool
  (let [(dir (setup "n" "(:jobserver :tokens 5)\n"))
        (w4 (js/want dir "writer" "w4" 20000))
        (_ (js/releaseIdxs dir w4.idxs))
        (_ (rmDir dir))]
    (do (assert (= w4.state "ready") (str "without a reserve the fourth writer is granted: " w4.state))
        true))

fn ! testHighHolders -> Bool
  (let [(dir (setup "h" "(:jobserver :tokens 5 :reserve (:rankMax 1 :n 2))\n"))
        (_ (seedToken dir 3 "merge"))
        (w5 (js/want dir "writer" "w5" 20000))
        (_ (rmDir dir))]
    (do (assert (= w5.state "wait") (str "merge holds 1 of the reserve, one free token stays reserved for the second: " w5.state))
        (assert (= (listLength (js/reserveOf "(:jobserver :tokens 5 :reserve (:rankMax 1 :n 2))")) 2) "reserve row parses to rankMax and n")
        (assert (listEmpty? (js/reserveOf "(:jobserver :tokens 5)")) "no row, no reserve")
        true))

fn ! testAdmit -> Bool
  (let [(dir (setup "a" "(:jobserver :tokens 5 :reserve (:rankMax 1 :n 2))\n"))
        (a4 (js/want dir "admit" "a4" 20000))
        (free (- (js/tokenCount dir) (js/heldCount dir)))
        (_ (rmDir dir))]
    (do (assert (= a4.state "wait") (str "fourth admit (rank 2) waits behind the reserve: " a4.state))
        (assert (>= free 1) (str "tokens stay free for the conductor merge launch (tokenCount - heldCount): " free))
        true))

fn ! runTests -> Bool
  (do (assert (testAdmit) "admit never takes the reserved tokens, stageTokensFree stays above zero")
      (assert (testReserve) "reserve keeps the last tokens for merge")
      (assert (testNoReserve) "no reserve row keeps today's grant")
      (assert (testHighHolders) "high-rank holders count against the reserve")
      true)

fn ! rmDir dir: String -> Bool
  (let [(d (fr/runOneLimited (fr/job (list "rm" "-rf" dir) "." (fr/childEnv (list))) (fr/limits 60 0)))] (= d.exit 0))
