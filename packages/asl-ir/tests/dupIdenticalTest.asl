(module asl-ir/tests/dupIdenticalTest
  :x [runTests]
  :i [(asl-ir/link :a lk) (asl-parser/ast :a ast) (asl-ir/types :a ty)])

fn src -> String
  "(module dupfx/lib :x [f])\n\nfn f -> Int64\n  1\n"

fn unit path: String name: String sha: String imports: (List (Pair String String)) -> (List lk/LinkUnit)
  (match (ast/parse (src))
    ((err _) (list))
    ((ok forms) (list (lk/LinkUnit :path path :name name :forms forms :positions (mapSet (mapEmpty) "@sha256" sha) :imports imports))))

fn codes ds: (List ty/IrDiag) -> (List String)
  (map (fn [(d ty/IrDiag)] -> String d.code) ds)

; (:m :ref LINK-DUP-MODULE-PARALLEL :do "a release copy and a staged mirror copy of one module with the same text are one unit; the importer of the mirror copy is pointed at the release path; a copy with other text still fails")
fn ! testIdentical -> Bool
  (let [(units (listAppend (listAppend (unit "/t/asl/lib.asl" "dupfx/lib" "aa" (list))
                                       (unit "/t/mirror/lib.asl" "dupfx/lib" "aa" (list)))
                           (unit "/t/mirror/user.asl" "dupfx/user" "bb" (list (pair "dupfx/lib" "/t/mirror/lib.asl")))))
        (deduped (lk/dedupeIdentical units))
        (clash (listAppend (unit "/t/asl/lib.asl" "dupfx/lib" "aa" (list)) (unit "/t/mirror/lib.asl" "dupfx/lib" "cc" (list))))]
    (do (assert (= (listLength units) 3) "three units are built")
        (assert (= (codes (lk/duplicateModules units)) (list "ERR_LINK_DUPLICATE_MODULE")) "control: the raw closure holds a duplicate module")
        (assert (= (listLength deduped) 2) "the identical copy is dropped")
        (assert (= (map (fn [(u lk/LinkUnit)] -> String u.path) deduped) (list "/t/asl/lib.asl" "/t/mirror/user.asl")) "the first path stays, closure order kept")
        (assert (= (map (fn [(u lk/LinkUnit)] -> String (stringJoin (map (fn [(i (Pair String String))] -> String (pairSecond i)) u.imports) ",")) deduped) (list "" "/t/asl/lib.asl")) "the importer of the dropped copy imports the kept path")
        (assert (= (codes (lk/duplicateModules deduped)) (list)) "no duplicate after dedupe")
        (assert (= (codes (lk/duplicateModules (lk/dedupeIdentical clash))) (list "ERR_LINK_DUPLICATE_MODULE")) "copies with other text stay a duplicate")
        true))

fn ! runTests -> Bool
  (do (assert (testIdentical) "testIdentical")
      true)
