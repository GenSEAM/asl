(module asl-know/tests/registerGroupsTest
  :x [runTests]
  :i [(asl-know/render :a r)])

fn groupsText -> String
  (str "(:knowGroups :rule \"x\")\n"
       "(:group :id \"runtime\" :purpose \"stores\" :members \"asl-net asl-store asl-store-fs\")\n"
       "(:group :id \"agent\" :purpose \"agents\" :members \"asl-agent asl-mem\")\n")

; (:m :ref NEWPKG-REGISTER :do "gate: a package no group lists is added to the group of its nearest sibling (asl-store-sqlite joins asl-store), a name near nothing is left out for knowCardsTest to name, and a second run changes nothing; red when registration is removed")
fn ! runTests -> Bool
  (let [(text (groupsText))
        (groups (r/groupsOf text))
        (next (r/registerGroupsText text (list "asl-store-sqlite")))
        (none (r/registerGroupsText text (list "zzz-lone")))]
    (do (assert (= (r/registerGroupOf groups "asl-store-sqlite") "runtime") (str "nearest group by shared leading segments: " (r/registerGroupOf groups "asl-store-sqlite")))
        (assert (= (r/registerGroupOf groups "zzz-lone") "") "a name near no member has no group")
        (assert (stringContains? next "\"asl-net asl-store asl-store-fs asl-store-sqlite\")") (str "the member joins its group row: " next))
        (assert (stringContains? next "(:group :id \"agent\" :purpose \"agents\" :members \"asl-agent asl-mem\")") "other rows are unchanged")
        (assert (stringEndsWith? next "\n") "the file keeps its final newline")
        (assert (= none text) "an unplaceable id leaves the text as it was")
        (assert (= (listLength (filter (fn [(m String)] -> Bool (= m "asl-store-sqlite")) (listFlatMap (fn [(g r/Group)] -> (List String) g.members) (r/groupsOf next)))) 1) "the id is a member once")
        true))
