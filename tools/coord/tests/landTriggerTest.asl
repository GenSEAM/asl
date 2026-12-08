(module asl-tools/coord/tests/landTriggerTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/automation :a au) (asl-tools/coord/store :a st) (asl-tools/coord/deployWindow :a dw) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref LAND-TRIGGER :do "gate: 3 finished units with :minBatch 3 start one batchLand row and one (:auto :act batchLand, reason minBatch) row; a live deploy window starts no batch and writes (:auto :act paused, reason deployWindow); a pending batch is not started twice; one unit past :maxWaitMin starts a batch (a mutant ignoring maxWaitMin is red); a red member named by its file is dropped and the rest land; a unit a pending batch names skips its merge train")
fn ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "landTriggerTest" :ttlMs 600000 :maxWait 30 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 8 8))

fn regOf text: String -> au/Registry
  (au/load "automation.asn" text)

fn row minBatch: String maxWaitMin: String -> String
  (str "(:auto :id landTrigger :on true :dry false :thresholds (:minBatch " minBatch " :maxWaitMin " maxWaitMin ") :method \"landall\" :date \"2026-11-30\")\n")

fn ! storeN root: String name: String ids: (List String) since: Int64 -> String
  (let [(dir (str root "/" name))
        (_ (dirCreate root))
        (_ (dirCreate dir))
        (_ (map (fn [(id String)] -> Bool (ok? (st/put! dir (with (pf/unitIn id "true") :owns (list (str id ".txt")))))) ids))
        (_ (map (fn [(id String)] -> Bool (ok? (cd/writeCUnit! dir (with (pf/cuIn id "merging" "" "") :since since)))) ids))]
    dir)

fn autoRows dir: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:auto ")) (stringLines (resultOr (fileReadString (cd/journalPath dir)) "")))

fn batchRows dir: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:batchLand ")) (stringLines (resultOr (fileReadString (cd/batchLandPath dir)) "")))

fn ! cuNow dir: String id: String -> cd/CUnit
  (optionOr (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) (pf/cuIn id "gone" "" ""))

fn ! testMinBatch root: String -> Bool
  (let [(dir (storeN root "min" (list "A" "B" "C") 1))
        (ctx (ctxOf dir))
        (reg (regOf (row "3" "30")))
        (n (cd/autoStep! ctx reg))
        (autos (autoRows dir))
        (batches (batchRows dir))
        (ids (cd/landBatchIds dir))]
    (do (assert (= n 1) (str "one automation acted: " (stringFromInt64 n)))
        (assert (= (listLength batches) 1) (str "one batchLand row: " (stringJoin batches "|")))
        (assert (= ids (list "A" "B" "C")) (str "the batch names the three finished units: " (stringJoin ids ",")))
        (assert (listAny? (fn [(l String)] -> Bool (and (stringContains? l ":act \"batchLand\"") (stringContains? l ":why \"minBatch\""))) autos) (str "the (:auto) row names batchLand and minBatch: " (stringJoin autos "|")))
        true))

fn ! testDeployWindow root: String -> Bool
  (let [(dir (storeN root "deploy" (list "A" "B" "C") 1))
        (ctx (ctxOf dir))
        (reg (regOf (row "3" "30")))
        (_ (dw/mark! dir "abc123" (/ (nowNs) 1000000) 600000))
        (n (cd/autoStep! ctx reg))
        (autos (autoRows dir))
        (batches (batchRows dir))]
    (do (assert (= n 1) (str "the paused row is one action: " (stringFromInt64 n)))
        (assert (listEmpty? batches) (str "no batch starts under a deploy window: " (stringJoin batches "|")))
        (assert (listAny? (fn [(l String)] -> Bool (and (stringContains? l ":act \"paused\"") (stringContains? l ":why \"deployWindow\""))) autos) (str "the (:auto) row names paused and deployWindow: " (stringJoin autos "|")))
        true))

fn ! testOneBatch root: String -> Bool
  (let [(dir (storeN root "one" (list "A" "B" "C") 1))
        (ctx (ctxOf dir))
        (reg (regOf (row "3" "30")))
        (_ (cd/autoStep! ctx reg))
        (first (listLength (batchRows dir)))
        (_ (cd/autoStep! ctx reg))
        (second (listLength (batchRows dir)))]
    (do (assert (= first 1) (str "the first tick starts one batch: " (stringFromInt64 first)))
        (assert (= second 1) (str "a pending batch is not started twice: " (stringFromInt64 second)))
        true))

fn ! testMaxWait root: String -> Bool
  (let [(dir (storeN root "wait" (list "A") (- (/ (nowNs) 1000000) (* 31 60000))))
        (ctx (ctxOf dir))
        (reg (regOf (row "3" "30")))
        (n (cd/autoStep! ctx reg))
        (batches (batchRows dir))]
    (do (assert (= n 1) (str "one unit past maxWaitMin starts a batch: " (stringFromInt64 n)))
        (assert (= (listLength batches) 1) (str "one batchLand row: " (stringJoin batches "|")))
        true))

fn ! testRedDrop root: String -> Bool
  (let [(dir (storeN root "red" (list "A" "B" "C") 1))
        (ctx (ctxOf dir))
        (reg (regOf (row "3" "30")))
        (_ (cd/autoStep! ctx reg))
        (ids (cd/landBatchIds dir))
        (n (cd/fastlandRun! ctx ids
              (fn [(landed (List String)) (members (List String))] -> (Pair Bool String)
                (if (listContains? members "B") (pair false "red: B.txt") (pair true "")))
              (fn [(landed (List String))] -> Bool true)))
        (a (cuNow dir "A"))
        (b (cuNow dir "B"))
        (c (cuNow dir "C"))]
    (do (assert (= ids (list "A" "B" "C")) (str "the trigger started the batch: " (stringJoin ids ",")))
        (assert (= n 2) (str "two land: " (stringFromInt64 n)))
        (assert (and (= a.st "merged") (= c.st "merged")) (str "A and C land: " a.st " " c.st))
        (assert (and (= b.st "ready") (= b.fails 1) (stringContains? b.sig "red: B.txt")) (str "B, the red member named by its file, returns: " b.st " " b.sig))
        true))

fn ! testBatchMember root: String -> Bool
  (let [(dir (storeN root "member" (list "A" "B") 1))
        (_ (cd/requestBatchLand! dir (list "A" "B")))
        (a (cd/landBatchMember? dir "A"))
        (c (cd/landBatchMember? dir "C"))]
    (do (assert a "a unit a pending batch names is a batch member")
        (assert (not c) "a unit the batch does not name is not")
        true))

fn ! runTests -> Bool
  (let [(root (pf/scratch "landTrigger" "t"))
        (_ (pf/cleanup root))
        (_ (dirCreate root))
        (minBatch (testMinBatch root))
        (deploy (testDeployWindow root))
        (one (testOneBatch root))
        (wait (testMaxWait root))
        (red (testRedDrop root))
        (member (testBatchMember root))
        (_ (pf/cleanup root))]
    (do (assert minBatch "3 finished units, minBatch 3: one batch started and journalled")
        (assert deploy "a deploy window pauses the trigger with a row and starts no batch")
        (assert one "at most one batch at a time")
        (assert wait "one unit past maxWaitMin starts a batch")
        (assert red "a red member named by its file is dropped and the rest land")
        (assert member "a unit a pending batch names skips its merge train")
        true))
