(module asl-tools/fleet/tests/diskGcTest
  :x [runTests]
  :i [(asl-tools/fleet/diskGc :a gc)])

; (:m :ref NATIVETEST-CACHE-GC-NODE2 :do "fixtures live in a scratch store under /tmp named by this process, removed before the test returns; the real stores are never named")
fn hex c: String -> String
  (stringRepeat c 64)

fn ! ageTree! path: String at: Int64 -> Bool
  (do (fold (fn [(acc Bool) (n String)] -> Bool (ageTree! (str path "/" n) at)) true (resultOr (dirList path) (list)))
      (ok? (fileUtime path at)))

fn ! slot! store: String fp: String c: String ageMin: Int64 -> String
  (let [(dir (str store "/" (hex fp) "/" (hex c)))
        (_ (dirCreate (str store "/" (hex fp))))
        (_ (dirCreate dir))
        (_ (fileWrite (str dir "/test") (stringRepeat "x" 4000)))
        (_ (ageTree! dir (- (nowNs) (* ageMin 60000000000))))]
    dir)

fn ! store! work: String name: String -> String
  (let [(d (str work "/" name)) (_ (dirCreate d))] d)

fn ! row! store: String budget: Int64 pinMin: Int64 dry: Bool -> gc/GcReceipt
  (match (gc/gcStore! store "hex64" 2 budget (* pinMin 60000000000) dry)
    ((ok r) r)
    ((err e) (gc/GcReceipt :store e :budgetBytes 0 :usedBytes 0 :freedBytes 0 :evicted -1 :kept -1 :failed 0 :dryRun dry)))

fn ! fill! store: String -> (List String)
  (list (slot! store "a" "1" 600) (slot! store "a" "2" 500) (slot! store "b" "3" 400)
        (slot! store "b" "4" 300) (slot! store "c" "5" 200) (slot! store "c" "6" 100))

fn ! lruCase! work: String -> String
  (let [(s (store! work "lru"))
        (p (fill! s))
        (r (row! s 12000 60 false))
        (gone (map (fn [(i Int64)] -> Bool (not (fileExists? (optionOr (listGet p i) "")))) (list 0 1 2)))
        (stay (map (fn [(i Int64)] -> Bool (fileExists? (optionOr (listGet p i) ""))) (list 3 4 5)))]
    (cond
      ((!= r.evicted 3) (str "evicted " (stringFromInt64 r.evicted)))
      ((!= r.freedBytes 12000) (str "freed " (stringFromInt64 r.freedBytes)))
      ((!= r.kept 3) (str "kept " (stringFromInt64 r.kept)))
      ((not (listAll? (fn [(b Bool)] -> Bool b) gone)) "the three oldest stayed")
      ((not (listAll? (fn [(b Bool)] -> Bool b) stay)) "a newer entry went")
      ((fileExists? (str s "/" (hex "a"))) "an emptied key dir stayed")
      ((not (stringContains? (gc/gcReceiptLine r) ":freedBytes 12000 :evicted 3 :kept 3")) (gc/gcReceiptLine r))
      (else "")))

fn ! pinCase! work: String -> String
  (let [(s (store! work "pin"))
        (p (fill! s))
        (r (row! s 0 250 false))
        (stay (map (fn [(i Int64)] -> Bool (fileExists? (optionOr (listGet p i) ""))) (list 4 5)))]
    (cond
      ((!= r.evicted 4) (str "only the entries older than the pin window go, evicted " (stringFromInt64 r.evicted)))
      ((not (listAll? (fn [(b Bool)] -> Bool b) stay)) "an entry touched inside the pin window went")
      (else "")))

fn ! leaseCase! work: String -> String
  (let [(s (store! work "lease"))
        (p (fill! s))
        (_ (fileUtime (optionOr (listGet p 0) "") (nowNs)))
        (r (row! s 0 60 false))]
    (cond
      ((not (fileExists? (optionOr (listGet p 0) ""))) "an old entry touched now was evicted")
      ((!= r.evicted 5) (str "evicted " (stringFromInt64 r.evicted)))
      (else "")))

fn ! dryCase! work: String -> String
  (let [(s (store! work "dry"))
        (p (fill! s))
        (r (row! s 12000 60 true))]
    (cond
      ((!= r.evicted 3) (str "dry run reports " (stringFromInt64 r.evicted)))
      ((!= r.freedBytes 12000) "dry run reports the bytes it would free")
      ((not r.dryRun) "dry flag not echoed")
      ((not (listAll? (fn [(x String)] -> Bool (fileExists? x)) p)) "dry run removed something")
      (else "")))

fn ! underCase! work: String -> String
  (let [(s (store! work "under"))
        (p (fill! s))
        (r (row! s 24000 1 false))]
    (cond
      ((or (!= r.evicted 0) (!= r.freedBytes 0)) "under budget evicted something")
      ((!= r.kept 6) "kept count")
      (else "")))

fn ! guardCase! work: String -> String
  (cond
    ((ok? (gc/gcStore! "/" "hex64" 2 0 0 true)) "the root store was accepted")
    ((ok? (gc/gcStore! (str work "/missing") "hex64" 2 0 0 true)) "a missing store was accepted")
    ((ok? (gc/gcStore! work "hex64" 0 0 0 true)) "depth 0 was accepted")
    ((ok? (gc/gcStore! work "" 2 0 0 true)) "an empty entry rule was accepted")
    ((ok? (gc/gcStore! work "any" 2 0 0 true)) "an unknown entry rule was accepted")
    (else ""))

fn ! siblingCase! work: String -> String
  (let [(s (store! work "sib"))
        (p (fill! s))
        (_ (dirCreate (str s "/leonServeWarm")))
        (_ (dirCreate (str s "/leonServeWarm/store")))
        (_ (fileWrite (str s "/leonServeWarm/store/big") (stringRepeat "y" 9000)))
        (_ (dirCreate (str s "/ephemeral")))
        (_ (dirCreate (str s "/ephemeral/run.1.2")))
        (_ (fileWrite (str s "/ephemeral/run.1.2/f") "z"))
        (_ (dirCreate (str s "/holds")))
        (_ (dirCreate (str s "/" (hex "a") "/notAnEntry")))
        (_ (ageTree! (str s "/leonServeWarm") (- (nowNs) 36000000000000)))
        (_ (ageTree! (str s "/ephemeral") (- (nowNs) 36000000000000)))
        (r (row! s 0 1 false))]
    (cond
      ((!= r.evicted 6) (str "evicted " (stringFromInt64 r.evicted)))
      ((not (fileExists? (str s "/leonServeWarm/store/big"))) "a non-entry sibling was removed")
      ((not (fileExists? (str s "/ephemeral/run.1.2/f"))) "ephemeral scratch was removed")
      ((not (fileExists? (str s "/holds"))) "holds/ was removed")
      ((not (fileExists? (str s "/ephemeral"))) "ephemeral/ was removed")
      ((not (fileExists? (str s "/" (hex "a") "/notAnEntry"))) "a non-hex dir under a key dir was removed")
      (else "")))

fn ! tombstoneCase! work: String -> String
  (let [(s (store! work "tomb"))
        (young (slot! s "a" "1" 2))
        (old (slot! s "b" "2" 600))
        (cy (gc/Cand :path young :stamp 0 :bytes 0))
        (co (gc/Cand :path old :stamp 0 :bytes 0))
        (ry (gc/evictOne! s cy 3600000000000 false))
        (ro (gc/evictOne! s co 3600000000000 false))
        (names (resultOr (dirList (str s "/" (hex "a"))) (list)))]
    (cond
      ((!= (gc/tombstoneOf "/p/x" 7) "/p/x.gc.7") "tombstone name")
      ((!= ry 0) (str "a fresh entry was evicted: " (stringFromInt64 ry)))
      ((not (fileExists? young)) "a fresh entry was not restored")
      ((!= names (list (hex "1"))) (str "the fresh entry's parent holds " (stringJoin names ",")))
      ((!= ro 1) (str "a stale entry returned " (stringFromInt64 ro)))
      ((fileExists? old) "a stale entry stayed")
      ((fileExists? (gc/tombstoneOf old (procSelf))) "a tombstone was left")
      ((not (fileExists? s)) "the store root was removed")
      (else "")))

fn ! configCase! -> String
  (let [(t "(:config :native (:parts 4 :diskGcBudget 8G :diskGcPinMin \"30\"))")]
    (cond
      ((!= (gc/configWord t ":diskGcBudget") (some "8G")) "budget word")
      ((!= (gc/configWord t ":diskGcPinMin") (some "30")) "pin word")
      ((!= (gc/configWord t ":absent") (none)) "absent key")
      ((!= (gc/configWord "(:native (:xdiskGcBudget 1G))" ":diskGcBudget") (none)) "a key matched inside a longer name")
      ((!= (gc/configWord "(:native (:diskGcBudgetX 1G))" ":diskGcBudget") (none)) "a key matched as a prefix")
      ((!= (gc/configWord "(:native\n :diskGcBudget\t2G)" ":diskGcBudget") (some "2G")) "a newline or tab separated key")
      (else "")))

fn ! runTests -> Bool
  (let [(work (str "/tmp/aslDiskGcTest." (stringFromInt64 (procSelf)) "." (stringFromInt64 (monotonicNs))))
        (made (dirCreate work))
        (a (lruCase! work)) (b (pinCase! work)) (c (leaseCase! work)) (d (dryCase! work))
        (e (underCase! work)) (f (guardCase! work)) (g (configCase!)) (h (siblingCase! work)) (i (tombstoneCase! work))
        (_ (pathRemove work))]
    (do (assert (ok? made) "the scratch store exists")
        (assert (stringEmpty? a) (str "oldest entries go first until the budget holds: " a))
        (assert (stringEmpty? b) (str "nothing inside the pin window goes: " b))
        (assert (stringEmpty? c) (str "a touched entry survives: " c))
        (assert (stringEmpty? d) (str "dry run removes nothing and reports: " d))
        (assert (stringEmpty? e) (str "under budget nothing goes: " e))
        (assert (stringEmpty? f) (str "bad stores are refused: " f))
        (assert (stringEmpty? g) (str "config words are read: " g))
        (assert (stringEmpty? h) (str "only named entries are touched: " h))
        (assert (stringEmpty? i) (str "eviction goes through a tombstone: " i))
        (assert (not (fileExists? work)) "the scratch store is removed")
        true))
