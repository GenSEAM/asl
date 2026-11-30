(module asl-gates/tests/guideLintTest
  :x [runTests]
  :i [(asl-gates/guideLint :a gl) (asl-gates/auditGates :a ag)])

; (:m :ref PKG-USAGE-GUIDES :do "the coverage rule over fixtures (a public or depended-on package needs a skill unless the shrink-only ledger lists it, a ledger row for a package that has a skill or is public is stale) and the real tree: every check of audit guides passes")
fn info dir: String name: String public: Bool deps: (List String) -> gl/PkgInfo
  (gl/PkgInfo :dir dir :name name :public public :deps deps)

fn fixtureInfos -> (List gl/PkgInfo)
  (list (info "alpha" "alpha" true (list "beta"))
        (info "beta" "betaPkg" false (list "alpha"))
        (info "gamma" "gamma" false (list "betaPkg"))
        (info "delta" "delta" false (list)))

fn testParsers -> Bool
  (do (assert (= (gl/pkgNameOf "(:package asl-forms\n :version \"1\")") "asl-forms") "package name")
      (assert (= (gl/pkgNameOf "no package here") "") "no name")
      (assert (= (gl/depsOf "(:package p\n :dependencies [\"a\" \"b-c\" \"d\"]\n :x 1)") (list "a" "b-c" "d")) "dependency names in order")
      (assert (= (gl/depsOf "(:package p :dependencies [])") (list)) "empty dependencies")
      (assert (= (gl/depsOf "(:package p)") (list)) "no dependencies key")
      (assert (= (gl/debtNames "(:guideDebt :method \"m\")\n(:noGuide :pkg \"x\")\n(:noGuide :pkg \"y-z\")\n") (list "x" "y-z")) "ledger rows")
      true)

fn testCoverage -> Bool
  (let [(infos (fixtureInfos))
        (none (gl/requiredWithoutGuide infos (list) (list)))
        (withSkill (gl/requiredWithoutGuide infos (list "asl/packages/alpha/skills/alpha") (list)))
        (withDebt (gl/requiredWithoutGuide infos (list) (list "alpha" "beta")))]
    (do (assert (= none (list "alpha" "beta")) (str "public alpha and depended-on betaPkg need a skill, gamma and delta do not: " (stringJoin none " ")))
        (assert (= withSkill (list "beta")) "a skill removes the requirement")
        (assert (= withDebt (list)) "a ledger row removes the requirement")
        true))

fn testDebtLedger -> Bool
  (let [(infos (fixtureInfos))
        (stale (gl/debtProblems infos (list "asl/packages/beta/skills/b") (list "beta" "ghost" "alpha" "delta")))]
    (do (assert (listAny? (fn [(p String)] -> Bool (stringContains? p "beta: has a skill")) stale) "a row for a package with a skill is stale")
        (assert (listAny? (fn [(p String)] -> Bool (stringContains? p "ghost: no such package")) stale) "a row for a missing package is stale")
        (assert (listAny? (fn [(p String)] -> Bool (stringContains? p "alpha: is public")) stale) "a row for a public package is stale")
        (assert (not (listAny? (fn [(p String)] -> Bool (stringContains? p "delta")) stale)) "a live row is not stale")
        true))

fn failedIds checks: (List ag/Check) -> (List String)
  (map (fn [(c ag/Check)] -> String c.id) (filter (fn [(c ag/Check)] -> Bool (!= c.status ":passed")) checks))

fn testRealTree -> Bool
  (match (ag/discoverRoot! ".")
    ((err e) (do (assert false e) false))
    ((ok root)
      (let [(checks (gl/guideChecks! (stringTrim root)))
            (bad (failedIds checks))]
        (do (assert (listEmpty? bad) (str "audit guides fails on the tree: " (stringJoin bad " ")))
            (assert (> (listLength checks) 8) "coverage, ledger and every skill are checked")
            true))))

fn testCards -> Bool
  (let [(card "(:card \"p\" :purpose \"x\")\n(:sym \"BlockContext\" :mod \"m\" :kind type :sig \"(schema BlockContext (:f sender Str))\" :pit (record))\n(:sym \"isValid\" :mod \"m\" :kind fn :sig \"isValid addr: Str -> Bool\")\n")]
    (do (assert (= (gl/cardNames card) (list "BlockContext" "isValid")) "card symbol names")
        (assert (= (gl/cardSigs card) (list "(schema BlockContext (:f sender Str))" "isValid addr: Str -> Bool")) "card signatures")
        (assert (= (gl/cardNames "") (list)) "no card, no names")
        true))

fn runTests -> Bool
  (do (assert (testParsers) "testParsers")
      (assert (testCoverage) "testCoverage")
      (assert (testDebtLedger) "testDebtLedger")
      (assert (testRealTree) "testRealTree")
      (assert (testCards) "testCards")
      true)
