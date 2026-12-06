(module aslIntel/tests/queryIndexTest :x [testIndexedLookupNoScan testIndexedLookupFindsNode testLinearLookupScans runTests] :i [(symbolGraph :a g) (query :a q)])

fn makeNode id: Str name: Str -> g/GraphNode
  (g/GraphNode :id id :name name :kind "fn" :file "test.asl" :startLine 1 :endLine 10 :signature "() -> Unit" :exported true)

fn buildTestGraph -> g/SymbolGraph
  (let [(g0 (g/graphCreate)) (g1 (g/graphAddNode g0 (makeNode "mod/leaf" "leaf"))) (g2 (g/graphAddNode g1 (makeNode "mod/mid" "mid"))) (g3 (g/graphAddNode g2 (makeNode "mod/root" "root")))] g3)

fn testIndexedLookupNoScan -> Bool
  (let [(graph (buildTestGraph)) (idx (q/buildNodeIndex graph)) (res (q/findNodeByIdIndexed idx "mod/mid"))]
    (assert (= (pairSecond res) 0) "indexed node lookup must scan 0 nodes")
    true)

fn testIndexedLookupFindsNode -> Bool
  (let [(graph (buildTestGraph)) (idx (q/buildNodeIndex graph)) (res (q/findNodeByIdIndexed idx "mod/mid"))]
    (match (pairFirst res) ((some node) (assert (= node.name "mid") "indexed lookup must return the node")) ((none) (assert false "indexed lookup must find mod/mid")))
    true)

fn testLinearLookupScans -> Bool
  (let [(graph (buildTestGraph)) (res (q/findNodeByIdLinear graph "mod/mid"))]
    (assert (>= (pairSecond res) 1) "linear lookup must scan nodes")
    true)

fn runTests -> Bool
  (do (assert (testIndexedLookupNoScan) "test-indexed-lookup-no-scan must pass") (assert (testIndexedLookupFindsNode) "test-indexed-lookup-finds-node must pass") (assert (testLinearLookupScans) "test-linear-lookup-scans must pass") true)
