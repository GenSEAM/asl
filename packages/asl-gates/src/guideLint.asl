(module asl-gates/guideLint
  :x [cmdGuides! cardNames cardSigs guideChecks! depsOf pkgNameOf debtNames requiredWithoutGuide debtProblems PkgInfo]
  :i [(asl-gates/auditGates :a ag) (asl-target-sh/guides :a gd)])

(schema PkgInfo (:f dir String) (:f name String) (:f public Bool) (:f deps (List String)))

fn debtPath -> String
  ".asl/mem/guideDebt.asn"

fn firstQuotedAfter text: String key: String -> String
  (match (stringIndexOf text key)
    ((none) "")
    ((some i)
      (let [(rest (optionOr (stringSlice text (+ i (stringLength key)) (stringLength text)) ""))]
        (optionOr (listGet (stringSplit rest "\"") 0) ""))))

; (:m :ref PKG-USAGE-GUIDES :do "the package name of a manifest: the word after (:package, empty when the text has none")
fn pkgNameOf manifest: String -> String
  (match (stringIndexOf manifest "(:package ")
    ((none) "")
    ((some i)
      (let [(rest (optionOr (stringSlice manifest (+ i 10) (stringLength manifest)) ""))]
        (optionOr (listHead (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit (stringReplace rest "\n" " ") " "))) ""))))

; (:m :ref PKG-USAGE-GUIDES :do "the quoted names of a manifest :dependencies vector, in order")
fn depsOf manifest: String -> (List String)
  (match (stringIndexOf manifest ":dependencies [")
    ((none) (list))
    ((some i)
      (let [(rest (optionOr (stringSlice manifest (+ i 15) (stringLength manifest)) ""))
            (body (optionOr (listGet (stringSplit rest "]") 0) ""))
            (parts (stringSplit body "\""))]
        (fold (fn [(acc (List String)) (k Int64)] -> (List String)
                (match (listGet parts k) ((some w) (listAppend acc (list w))) ((none) acc)))
              (list) (oddFrom 1 (listLength parts))))))

fn oddFrom i: Int64 n: Int64 -> (List Int64)
  (if (>= i n) (list) (cons i (oddFrom (+ i 2) n)))

fn debtNames text: String -> (List String)
  (fold (fn [(acc (List String)) (l String)] -> (List String)
          (if (stringStartsWith? (stringTrim l) "(:noGuide ")
            (listAppend acc (list (firstQuotedAfter l ":pkg \"")))
            acc))
        (list) (stringSplit text "\n"))

fn packageInfos! root: String -> (List PkgInfo)
  (fold (fn [(acc (List PkgInfo)) (d String)] -> (List PkgInfo)
          (match (ag/readText! (str root "/asl/packages/" d "/manifest.asn"))
            ((none) acc)
            ((some m) (listAppend acc (list (PkgInfo :dir d :name (pkgNameOf m) :public (stringContains? m ":public true") :deps (depsOf m)))))))
        (list) (match (dirList (str root "/asl/packages")) ((ok names) (listSort names)) ((err _) (list))))

fn importedBy? infos: (List PkgInfo) p: PkgInfo -> Bool
  (listAny? (fn [(o PkgInfo)] -> Bool (and (not (= o.dir p.dir)) (listContains? o.deps p.name))) infos)

fn hasSkill? skillDirs: (List String) p: PkgInfo -> Bool
  (listAny? (fn [(d String)] -> Bool (stringStartsWith? d (str "asl/packages/" p.dir "/skills/"))) skillDirs)

; (:m :ref PKG-USAGE-GUIDES :do "packages that must carry a skill.asn: the manifest marks them public or another package depends on them; those without one and not in the debt ledger are returned by directory")
fn requiredWithoutGuide infos: (List PkgInfo) skillDirs: (List String) debt: (List String) -> (List String)
  (map (fn [(p PkgInfo)] -> String p.dir)
    (filter (fn [(p PkgInfo)] -> Bool
              (and (or p.public (importedBy? infos p))
                   (and (not (hasSkill? skillDirs p)) (not (listContains? debt p.dir)))))
            infos))

; (:m :ref PKG-USAGE-GUIDES :do "the debt ledger only shrinks: a row is a problem when its package does not exist, already has a skill, or is marked public, so a guide written or a package made public removes its row")
fn debtProblems infos: (List PkgInfo) skillDirs: (List String) debt: (List String) -> (List String)
  (fold (fn [(acc (List String)) (d String)] -> (List String)
          (match (listFind (fn [(p PkgInfo)] -> Bool (= p.dir d)) infos)
            ((none) (listAppend acc (list (str d ": no such package"))))
            ((some p)
              (cond
                ((hasSkill? skillDirs p) (listAppend acc (list (str d ": has a skill.asn, remove its row"))))
                (p.public (listAppend acc (list (str d ": is public, a public package has no debt"))))
                (else acc)))))
        (list) debt)

fn lookupIn root: String path: String -> (Option String)
  (ag/readText! (str root "/" path))

; (:m :ref PKG-USAGE-GUIDES :do "the knowledge card of the package a skill sits in, empty for a skill outside asl/packages or a package without a card")
fn cardOf root: String dir: String -> String
  (let [(parts (stringSplit dir "/"))]
    (if (and (= (optionOr (listGet parts 1) "") "packages") (= (optionOr (listGet parts 0) "") "asl"))
      (optionOr (ag/readText! (str root "/asl/packages/asl-know/cards/" (optionOr (listGet parts 2) "") ".asn")) "")
      ""))

fn symLines card: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:sym ")) (stringSplit card "\n"))

fn cardNames card: String -> (List String)
  (map (fn [(l String)] -> String (firstQuotedAfter l "(:sym \"")) (symLines card))

fn cardSigs card: String -> (List String)
  (filter (fn [(s String)] -> Bool (not (stringEmpty? s))) (map (fn [(l String)] -> String (firstQuotedAfter l ":sig \"")) (symLines card)))

fn guideCheck! root: String dir: String -> ag/Check
  (let [(id (str "guide:" dir))]
    (match (ag/readText! (str root "/" dir "/skill.asn"))
      ((none) (ag/failCheck id "ERR_GUIDE_UNREADABLE" (str dir "/skill.asn") (none) (none)))
      ((some text)
        (match (gd/guideOf text)
          ((err e) (ag/failCheck id "ERR_GUIDE_PARSE" e (none) (none)))
          ((ok g)
            (let [(card (cardOf root dir))
                  (problems (listAppend (gd/guideProblems (fn [(p String)] -> (Option String) (lookupIn root p)) g)
                                        (gd/cardProblems g (cardNames card) (cardSigs card))))]
              (if (listEmpty? problems)
                (ag/passCheck id (some (+ (listLength g.prefer) (+ (listLength g.fast) (listLength g.limits)))) (none))
                (ag/failCheck id "ERR_GUIDE_CLAIM" (stringJoin problems "; ") (none) (none)))))))))

; (:m :ref PKG-USAGE-GUIDES :do "audit guides: every skill.asn parses and each prefer, fast and limit row has its keys and a :ref that resolves, a fast cost is unmeasured or a dated number, and every public or depended-on package has a skill.asn unless the shrink-only ledger .asl/mem/guideDebt.asn lists it")
fn guideChecks! root: String -> (List ag/Check)
  (let [(dirs (gd/skillDirs! root))
        (infos (packageInfos! root))
        (debt (debtNames (optionOr (ag/readText! (str root "/" (debtPath))) "")))
        (missing (requiredWithoutGuide infos dirs debt))
        (stale (debtProblems infos dirs debt))
        (cov (if (listEmpty? missing)
               (ag/passCheck "coverage" (some (listLength infos)) (none))
               (ag/failCheck "coverage" "ERR_GUIDE_MISSING" (stringJoin missing " ") (none) (none))))
        (led (if (listEmpty? stale)
               (ag/passCheck "debtLedger" (some (listLength debt)) (none))
               (ag/failCheck "debtLedger" "ERR_GUIDE_DEBT" (stringJoin stale "; ") (none) (none))))]
    (cons cov (cons led (map (fn [(d String)] -> ag/Check (guideCheck! root d)) dirs))))

fn ! cmdGuides! root: String argv: (List String) -> ag/AuditRun
  (ag/emit "guides" (guideChecks! root) "" "" false)
