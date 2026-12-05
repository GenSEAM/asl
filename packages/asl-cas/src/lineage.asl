(module asl-cas/lineage
  :x [Edge Lineage lineageEmpty deriveKey derive ancestors descendants]
  :i [])

; (:m :do "an edge records one derivation: the key of the derived blob, the parent it came from, the op and the sha of the params")
(schema Edge (:f key String) (:f parent String) (:f op String) (:f paramsSha String))

; (:m :do "a lineage is the set of derivation edges, so two lineages that share edges share ancestry")
(schema Lineage (:f edges (List Edge)))

; (:m :do "the empty lineage has no ancestors and is the root of every chain")
fn lineageEmpty -> Lineage
  (Lineage :edges (list))

; (:m :do "the key of a derivation is the sha256 of parent, op and params sha joined by a pipe, so equal triples give equal keys")
fn deriveKey parent: String op: String paramsSha: String -> String
  (bytesSha256 (stringToBytes (stringJoin (list parent op paramsSha) "|")))

; (:m :do "derive appends an edge for a triple not yet present and returns the lineage with the key, so deriving the same triple twice keeps one edge")
fn derive lin: Lineage parent: String op: String paramsSha: String -> (Pair Lineage String)
  (let [(k (deriveKey parent op paramsSha))]
    (if (listAny? (fn [(e Edge)] -> Bool (= e.key k)) lin.edges)
        (pair lin k)
        (pair (Lineage :edges (listAppend lin.edges (list (Edge :key k :parent parent :op op :paramsSha paramsSha)))) k)))

; (:m :do "ancestors walks parent links from sha upward, nearest first, stopping at a name with no edge")
fn ancestors lin: Lineage sha: String -> (List String)
  (match (listFind (fn [(e Edge)] -> Bool (= e.key sha)) lin.edges)
    ((some e) (if (listAny? (fn [(x Edge)] -> Bool (= x.key e.parent)) lin.edges)
                   (cons e.parent (ancestors lin e.parent))
                   (list)))
    (none (list)))

; (:m :do "descendants collects the keys reachable below sha, in edge order")
fn descendants lin: Lineage sha: String -> (List String)
  (let [(kids (filter (fn [(e Edge)] -> Bool (= e.parent sha)) lin.edges))]
    (fold (fn [(acc (List String)) (e Edge)] -> (List String)
            (listAppend acc (cons e.key (descendants lin e.key))))
          (list) kids))
