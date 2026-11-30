(module asl-tools/coord/tests/briefReadBatchTest
  :x [runTests]
  :i [(asl-tools/coord/brief :a b)])

; (:m :ref TP-3-READ-BATCH :do "recorded journal fixture of the claim: a task naming alphaOne in the owned source and betaTwo in a named source, each source a 362 line file of ten line definitions, definition i spanning lines 2+10i to 3+10i")
fn defBlock name: String -> String
  (str "fn " name " -> Int64\n  0\n\n\n\n\n\n\n\n\n")

fn fillers n: Int64 -> String
  (stringJoin (map (fn [(i Int64)] -> String (defBlock (str "filler" (stringFromInt64 i)))) (range 0 n)) "")

fn fixtureTask -> String
  "Repair alphaOne in the owned file and betaTwo in the named file."

fn fixtureOwned -> String
  (str "(module fx :x [] :i [])\n" (defBlock "alphaOne") (fillers 35))

fn fixtureNamed -> String
  (str "(module fx :x [] :i [])\n" (defBlock "betaTwo") (fillers 35))

fn fixtureSources -> (List (Pair String String))
  (list (pair "own.asl" (fixtureOwned)) (pair "named.asl" (fixtureNamed)))

fn countOf s: String sub: String -> Int64
  (- (listLength (stringSplit s sub)) 1)

; (:m :ref TP-3-READ-BATCH :do "replay against the worktree: the brief of a task naming ownedFact carries its exact body from the owned brief.asl and the outline of the long owned conductor.asl; at base outlineFor! carries no body, so this asserts the claim, not the file's existence")
fn testWorktreeBrief -> Bool
  (let [(brief (b/outlineFor! "." (list "asl/tools/coord/brief.asl" "asl/tools/coord/conductor.asl") "repair ownedFact please"))]
    (do (assert (stringContains? brief "(:namedBody :file \"asl/tools/coord/brief.asl\" :symbol ownedFact") (str "named body carried: " brief))
        (assert (stringContains? brief "fn ownedFact path: String lines: Int64 -> String") "exact body lines carried")
        (assert (stringContains? brief "(:outline :file \"asl/tools/coord/conductor.asl\" :lines ") "owned outline carried")
        true))

; (:m :ref TP-3-READ-BATCH :do "the bodies block on the fixture: the named owned symbol's header and exact lines, no non-owned or unnamed definition, the owned outline beside it, and no block when the task names nothing")
fn testBriefBodies -> Bool
  (let [(task (fixtureTask))
        (ownedSrcs (list (pair "own.asl" (fixtureOwned))))
        (allSrcs (fixtureSources))
        (bodies (b/bodiesFor task ownedSrcs))
        (brief (str (b/outlineFor task allSrcs) bodies))]
    (do (assert (stringContains? bodies "(:namedBody :file \"own.asl\" :symbol alphaOne :from 2 :to 3)") (str "body header: " bodies))
        (assert (stringContains? bodies "fn alphaOne -> Int64\n  0") (str "body lines: " bodies))
        (assert (not (stringContains? bodies "betaTwo")) "named non-owned symbol not carried in the brief")
        (assert (not (stringContains? bodies "filler0")) "unnamed definitions not carried")
        (assert (stringContains? brief "(:outline :file \"own.asl\" :lines 362") (str "owned outline beside the bodies: " brief))
        (assert (= (b/bodiesFor "nothing named here" allSrcs) "") "no named symbols gives no block")
        true))

; (:m :ref TP-3-READ-BATCH :do "the first read receipt's offer on the fixture: exactly the remaining named symbols as read steps of one reply form, all remaining in one form when nothing is carried, and no offer when nothing remains or nothing is named")
fn testReadOffer -> Bool
  (let [(task (fixtureTask))
        (srcs (fixtureSources))
        (offer (b/readOffer task srcs (list (pair "own.asl" "alphaOne"))))
        (all (b/readOffer task srcs (list)))
        (rest (b/readOffer task srcs (list (pair "own.asl" "alphaOne") (pair "named.asl" "betaTwo"))))]
    (do (assert (= offer "(:offer :reads ((:read :file \"named.asl\" :symbol betaTwo)))") (str "remaining offer: " offer))
        (assert (= (countOf all "(:offer") 1) "one reply form for all remaining")
        (assert (stringContains? all "(:read :file \"own.asl\" :symbol alphaOne)") (str "first remaining read: " all))
        (assert (stringContains? all "(:read :file \"named.asl\" :symbol betaTwo)") (str "second remaining read: " all))
        (assert (= rest "") "nothing remaining gives no offer")
        (assert (= (b/readOffer "nothing named here" srcs (list)) "") "no named symbols gives no offer")
        true))

fn ! runTests -> Bool
  (do (assert (testWorktreeBrief) "brief carries named bodies and owned outline")
      (assert (testBriefBodies) "named symbol bodies block")
      (assert (testReadOffer) "first read offer of remaining named symbols")
      true)
