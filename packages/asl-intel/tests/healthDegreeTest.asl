(module aslIntel/tests/healthDegreeTest :x [TestInDegreeIndexBuiltOnce TestInDegreeIndexDegrees TestBlastRadiusUsesIndex runTests] :i [(health :a h) (symbolGraph :a g)])

fn makeNode id: Str name: Str exp: Bool -> g/GraphNode
  (g/GraphNode :id id :name name :kind "fn" :file (str "src/" id ".asl") :startLine 1 :endLine 10 :signature "[]" :exported exp)

fn makeEdge src: Str dst: Str -> g/GraphEdge
  (g/GraphEdge :src src :dst dst :kind (g/edgeCalls) :file (str "src/" src ".asl") :line 10)

fn TestInDegreeIndexBuiltOnce -> Bool
  (let [(nodes (list (makeNode "a" "a" false) (makeNode "b" "b" false) (makeNode "c" "c" false) (makeNode "d" "d" false) (makeNode "e" "e" false))) (edges (list (makeEdge "a" "b") (makeEdge "c" "b") (makeEdge "b" "c") (makeEdge "d" "e"))) (graph (g/SymbolGraph :nodes nodes :edges edges)) (idx (h/buildInDegreeIndex graph))] (assert (= idx.buildCount 1) "indegree index must be built exactly once for N nodes") (assert (= (listLength (h/inDegreesForNodes idx nodes)) 5) "one index must serve all N nodes") true)

fn TestInDegreeIndexDegrees -> Bool
  (let [(nodes (list (makeNode "a" "a" false) (makeNode "b" "b" false) (makeNode "c" "c" false))) (edges (list (makeEdge "a" "b") (makeEdge "c" "b") (makeEdge "b" "c"))) (graph (g/SymbolGraph :nodes nodes :edges edges)) (idx (h/buildInDegreeIndex graph)) (degs (h/inDegreesForNodes idx nodes))] (assert (= (listLength degs) 3) "one index must yield a degree for every node") (assert (= (h/inDegreeFromMap idx.degrees (makeNode "a" "a" false)) 0) "node a has no incoming edges") (assert (= (h/inDegreeFromMap idx.degrees (makeNode "b" "b" false)) 2) "node b has two incoming edges") (assert (= (h/inDegreeFromMap idx.degrees (makeNode "c" "c" false)) 1) "node c has one incoming edge") true)

fn TestBlastRadiusUsesIndex -> Bool
  (let [(hub (makeNode "hub" "hub" true)) (n1 (makeNode "n1" "n1" false)) (n2 (makeNode "n2" "n2" false)) (n3 (makeNode "n3" "n3" false)) (n4 (makeNode "n4" "n4" false)) (n5 (makeNode "n5" "n5" false)) (n6 (makeNode "n6" "n6" false)) (n7 (makeNode "n7" "n7" false)) (n8 (makeNode "n8" "n8" false)) (n9 (makeNode "n9" "n9" false)) (n10 (makeNode "n10" "n10" false)) (edges (list (makeEdge "n1" "hub") (makeEdge "n2" "hub") (makeEdge "n3" "hub") (makeEdge "n4" "hub") (makeEdge "n5" "hub") (makeEdge "n6" "hub") (makeEdge "n7" "hub") (makeEdge "n8" "hub") (makeEdge "n9" "hub") (makeEdge "n10" "hub"))) (graph (g/SymbolGraph :nodes (list hub n1 n2 n3 n4 n5 n6 n7 n8 n9 n10) :edges edges)) (anoms (h/detectBlastRadiusHotspots graph 10)) (headOpt (listHead anoms))] (assert (= (listLength anoms) 1) "hub with 10 callers must yield one blast-radius anomaly") (assert (match headOpt ((none) false) ((some anom) (and (= anom.symbol "hub") (= anom.metric 10)))) "anomaly must name hub with metric 10") true)

fn runTests -> Bool
  (let [(t1 (TestInDegreeIndexBuiltOnce)) (t2 (TestInDegreeIndexDegrees)) (t3 (TestBlastRadiusUsesIndex))] (and t1 (and t2 t3)))
