(module asl-target-llvm/tests/costLensTest
  :x [runTests]
  :i [(asl-ir/link :a lk)
      (asl-ir/types :a ty)
      (asl-target-llvm/costLens :a lens)])

fn fixture -> String
  "asl/packages/asl-target-llvm/tests/fixtures/costLens/costShapes.asl"

fn rowOf rows: (List lens/CostRow) name: String -> (Option lens/CostRow)
  (listHead (filter (fn [(c lens/CostRow)] -> Bool (= c.name name)) rows))

fn shape c: lens/CostRow -> String
  (lens/rowText c "T" "K" "")

fn ! rows! -> (List lens/CostRow)
  (match (lk/linkEntry! (fixture))
    ((err ds) (do (assert false (str "costShapes links: " (listLength ds) " diagnostics")) (list)))
    ((ok m) (match (lens/lensModule m)
              ((err ds) (do (assert false (str "costShapes routes: " (listLength ds) " diagnostics")) (list)))
              ((ok after) (lens/costRowsOf after)))))

fn ! expectRow rows: (List lens/CostRow) name: String want: String -> Bool
  (match (rowOf rows name)
    ((none) (do (assert false (str name " has a cost row")) false))
    ((some c) (do (assert (= (shape c) want) (str name " row: got " (shape c) " want " want)) true)))

; (:m :ref PERF-STATIC-LENS :do "exact rows for six known shapes after rcModule: makePoint allocates one record, applyTwice calls its closure argument, depth recurses, grow folds with listAppend through its closureSpec clone, twice dups its argument, second reads by index; the counts were read off the post-rc SSA of costShapes on the unit base")
fn ! testShapes rows: (List lens/CostRow) -> Bool
  (do (expectRow rows "costShapes.makePoint" "(:cost :fn \"costShapes.makePoint\" :instrs 5 :dups 0 :drops 0 :allocs 1 :reuse 0 :calls 0 :indirect 0 :loops 0 :boundsChecks 0 :quad 0 :inline (:yes) :tree T :tc K)")
      (expectRow rows "costShapes.applyTwice" "(:cost :fn \"costShapes.applyTwice\" :instrs 6 :dups 0 :drops 1 :allocs 0 :reuse 0 :calls 0 :indirect 1 :loops 0 :boundsChecks 0 :quad 0 :inline (:no :why hof) :tree T :tc K)")
      (expectRow rows "costShapes.depth" "(:cost :fn \"costShapes.depth\" :instrs 8 :dups 0 :drops 0 :allocs 0 :reuse 0 :calls 1 :indirect 0 :loops 0 :boundsChecks 0 :quad 0 :inline (:no :why rec) :tree T :tc K)")
      (expectRow rows "costShapes.grow" "(:cost :fn \"costShapes.grow\" :instrs 2 :dups 0 :drops 0 :allocs 0 :reuse 0 :calls 1 :indirect 0 :loops 0 :boundsChecks 0 :quad 1 :inline (:yes) :tree T :tc K)")
      (expectRow rows "costShapes.twice" "(:cost :fn \"costShapes.twice\" :instrs 2 :dups 1 :drops 0 :allocs 1 :reuse 0 :calls 0 :indirect 0 :loops 0 :boundsChecks 0 :quad 0 :inline (:yes) :tree T :tc K)")
      (expectRow rows "costShapes.second" "(:cost :fn \"costShapes.second\" :instrs 7 :dups 1 :drops 1 :allocs 0 :reuse 0 :calls 0 :indirect 0 :loops 0 :boundsChecks 1 :quad 0 :inline (:yes) :tree T :tc K)")
      true)

fn ! runTests -> Bool
  (let [(rows (rows!))]
    (do (assert (> (listLength rows) 4) (str "costShapes yields a row per function, got " (listLength rows)))
        (testShapes rows)))
