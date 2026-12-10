(module asl-forms/tests/builtinUnionTest
  :x [runTests]
  :i [(asl-forms/tools :a t)])

fn b name: String sec: String type: String doc: String -> t/Builtin
  (t/Builtin :name name :sec sec :type type :doc doc)

fn names entries: (List t/Builtin) -> (List String)
  (map (fn [(e t/Builtin)] -> String e.name) entries)

fn find name: String entries: (List t/Builtin) -> (Option t/Builtin)
  (listHead (filter (fn [(e t/Builtin)] -> Bool (= e.name name)) entries))

fn typeOf name: String entries: (List t/Builtin) -> String
  (match (find name entries)
    ((none) "<missing>")
    ((some e) e.type))

fn secOf name: String entries: (List t/Builtin) -> String
  (match (find name entries)
    ((none) "<missing>")
    ((some e) e.sec))

fn docOf name: String entries: (List t/Builtin) -> String
  (match (find name entries)
    ((none) "<missing>")
    ((some e) e.doc))

; (:m :do "the help catalogue's builtin union: a checker signature overrides the prelude type while the prelude name, section and doc stay; a checker-only builtin is added only when the prelude registers it; a registered name neither source lists is appended; an :absent name is dropped; the result is sorted by name")
fn ! runTests -> Bool
  (let [(prelude (list (b "alpha" "A" "Int64" "prelude alpha")
                       (b "beta" "B" "String" "prelude beta")))
        (checker (list (b "alpha" "" "Bool" "checker alpha")
                       (b "gamma" "" "Int64" "checker gamma")
                       (b "epsilon" "" "Int64" "unregistered checker")))
        (registered (list (b "alpha" "" "" "")
                          (b "beta" "" "" "")
                          (b "gamma" "" "" "")
                          (b "delta" "" "" "")
                          (b "aardvark" "" "" "")))
        (absent (list "delta"))
        (out (t/builtinUnion prelude checker registered absent))
        (noBeta (t/builtinUnion prelude checker registered (list "beta" "aardvark")))]
    (do
      (assert (= (names out) (list "aardvark" "alpha" "beta" "gamma"))
              (str "the union is sorted by name and drops :absent names: " (stringJoin (names out) ",")))
      (assert (= (listLength (names out)) 4) "the union keeps no duplicate names")
      (assert (= (typeOf "alpha" out) "Bool") "a checker signature overrides the prelude type")
      (assert (= (secOf "alpha" out) "A") "the prelude section is kept under an override")
      (assert (= (docOf "alpha" out) "prelude alpha") "the prelude doc is kept under an override")
      (assert (= (typeOf "beta" out) "String") "a prelude builtin the checker does not list keeps its type")
      (assert (= (typeOf "gamma" out) "Int64") "a checker-only builtin the prelude registers is added")
      (assert (= (docOf "gamma" out) "checker gamma") "the added builtin keeps the checker doc")
      (assert (= (typeOf "aardvark" out) "") "a registered name neither source lists is appended")
      (assert (= (typeOf "delta" out) "<missing>") "an :absent name is dropped")
      (assert (= (typeOf "epsilon" out) "<missing>") "a checker builtin the prelude does not register is dropped")
      (assert (= (names noBeta) (list "alpha" "delta" "gamma")) "an :absent prelude name and an :absent registered name are both dropped while a registered name that is not absent stays")
      (assert (= (typeOf "alpha" (t/builtinUnion prelude (list (b "alpha" "" "Bool" "first") (b "alpha" "" "Int64" "second")) registered absent)) "Bool") "the first checker entry for a name wins")
      true))
