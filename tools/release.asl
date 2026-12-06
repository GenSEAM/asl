(module asl-tools/release
  :x [ReleaseBundle MilestoneReceipt makeReleaseBundle makeMilestoneReceipt buildReleasePackage superviseClosureGate release_bundle milestone_receipt validateReleaseReceipt main]
  :i [(asl-parser/reader :a rd) (asl-grammar/asnData :a ad) (asl-tools/fleet/run :a fr)])

(schema ReleaseBundle
  (:f version Str)
  (:f milestone Str)
  (:f merkleRoot Str)
  (:f totalPackages Int64)
  (:f isCertified Bool)
  (:f timestamp Int64))

(schema MilestoneReceipt
  (:f milestone Str)
  (:f status Str)
  (:f passedTiers Int64)
  (:f totalTiers Int64)
  (:f merkleRoot Str)
  (:f sealedBy Str)
  (:f sealedAt Int64))

fn makeReleaseBundle version: Str milestone: Str merkleRoot: Str totalPackages: Int64 isCertified: Bool timestamp: Int64 -> ReleaseBundle
  (ReleaseBundle :version version :milestone milestone :merkleRoot merkleRoot :totalPackages totalPackages :isCertified isCertified :timestamp timestamp)

fn makeMilestoneReceipt milestone: Str status: Str passedTiers: Int64 totalTiers: Int64 merkleRoot: Str sealedBy: Str sealedAt: Int64 -> MilestoneReceipt
  (MilestoneReceipt :milestone milestone :status status :passedTiers passedTiers :totalTiers totalTiers :merkleRoot merkleRoot :sealedBy sealedBy :sealedAt sealedAt)

fn buildReleasePackage version: Str milestone: Str rootHash: Str packageCount: Int64 certified: Bool -> (Result ReleaseBundle Str)
  (if (and certified (> (stringLength rootHash) 0))
      (ok (makeReleaseBundle version milestone rootHash packageCount true 1789459200000))
      (err "Release package creation failed: uncertified state or missing root hash"))

fn superviseClosureGate passedTiers: Int64 totalTiers: Int64 rootHash: Str -> (Result MilestoneReceipt Str)
  (if (and (= passedTiers totalTiers) (> (stringLength rootHash) 0))
      (ok (makeMilestoneReceipt "M09" "CERTIFIED" passedTiers totalTiers rootHash "agent:antigravity:sovereign" 1789459200000))
      (err "Supervise closure gate failed: incomplete tiers or unsealed root hash"))

fn release_bundle version: Str milestone: Str merkleRoot: Str totalPackages: Int64 isCertified: Bool timestamp: Int64 -> ReleaseBundle
  (makeReleaseBundle version milestone merkleRoot totalPackages isCertified timestamp)

fn milestone_receipt milestone: Str status: Str passedTiers: Int64 totalTiers: Int64 merkleRoot: Str sealedBy: Str sealedAt: Int64 -> MilestoneReceipt
  (makeMilestoneReceipt milestone status passedTiers totalTiers merkleRoot sealedBy sealedAt)

; (:m :ref FABLE-CORE-04 :do "asl run asl/tools/release.asl --repo DIR --tag TAG --sha REV resolves REV, requires DIR/.asl/mem/releases/FULLSHA.asn with full-suite totals and the exact knownRed set, passing macOS and Linux seedFixpoint rows and a passing install smoke, then creates the local tag; missing, malformed, stale or incomplete receipts exit 1 and bad arguments exit 2")
fn asnHead? v: ad/AsnValue name: String -> Bool
  (match (listHead (ad/asnItems v))
    ((some h) (= (ad/asnKeyword h) (some name)))
    ((none) false))

fn stringField v: ad/AsnValue key: String -> String
  (match (ad/asnField v key)
    ((some x) (optionOr (ad/asnString x) ""))
    ((none) ""))

fn intField v: ad/AsnValue key: String -> Int64
  (match (ad/asnField v key)
    ((some x) (optionOr (ad/asnInt x) -1))
    ((none) -1))

fn passField? v: ad/AsnValue key: String -> Bool
  (match (ad/asnField v key)
    ((some x) (= (ad/asnKeyword x) (some "pass")))
    ((none) false))

fn childField v: ad/AsnValue key: String -> ad/AsnValue
  (optionOr (ad/asnField v key) (ad/asnList (list)))

fn asnStrings v: ad/AsnValue -> (List String)
  (fold (fn [(acc (List String)) (x ad/AsnValue)] -> (List String)
          (match (ad/asnString x)
            ((some s) (listAppend acc (list s)))
            ((none) acc)))
        (list) (ad/asnItems v))

fn knownRedRow row: ad/AsnValue -> (List String)
  (if (asnHead? row "suite")
    (match (listGet (ad/asnItems row) 1)
      ((some v) (match (ad/asnString v) ((some suite) (list suite)) ((none) (list))))
      ((none) (list)))
    (fold (fn [(acc (List String)) (child ad/AsnValue)] -> (List String)
            (listAppend acc (knownRedRow child)))
          (list) (ad/asnItems row)))

fn knownRedNames rows: (List ad/AsnValue) -> (List String)
  (fold (fn [(acc (List String)) (row ad/AsnValue)] -> (List String)
          (listAppend acc (knownRedRow row)))
        (list) rows)

fn sameNames? a: (List String) b: (List String) -> Bool
  (and (= (listLength a) (listLength b))
       (and (listAll? (fn [(x String)] -> Bool (listContains? b x)) a)
            (listAll? (fn [(x String)] -> Bool (listContains? a x)) b)))

fn seedPass? rows: (List ad/AsnValue) platform: String -> Bool
  (listAny? (fn [(row ad/AsnValue)] -> Bool
              (and (= (stringField row "platform") platform) (passField? row "status"))) rows)

fn validateReceiptValue receipt: ad/AsnValue knownRows: (List ad/AsnValue) sha: String -> (Result Unit String)
  (let [(full (childField receipt "fullSuite"))
        (receiptReds (asnStrings (childField full "knownRed")))
        (expectedReds (knownRedNames knownRows))
        (seedRows (ad/asnItems (childField receipt "seedFixpoint")))]
    (cond
      ((not (asnHead? receipt "releaseReceipt")) (err "ERR_RELEASE_RECEIPT_KIND: want (:releaseReceipt ...)"))
      ((!= (intField receipt "v") 1) (err "ERR_RELEASE_RECEIPT_VERSION: want :v 1"))
      ((not (= sha (stringField receipt "sha"))) (err (str "ERR_RELEASE_RECEIPT_SHA: receipt names " (stringField receipt "sha") ", tag names " sha)))
      ((or (<= (intField full "suites") 0) (<= (intField full "executedAsserts") 0)) (err "ERR_RELEASE_RECEIPT_FULL_SUITE: suites and executedAsserts must be positive"))
      ((not (sameNames? receiptReds expectedReds)) (err "ERR_RELEASE_RECEIPT_KNOWN_RED: fullSuite knownRed differs from the release commit ledger"))
      ((not (and (seedPass? seedRows "macOS") (seedPass? seedRows "linux"))) (err "ERR_RELEASE_RECEIPT_SEED_FIXPOINT: macOS and linux must both pass"))
      ((not (passField? (childField receipt "installSmoke") "status")) (err "ERR_RELEASE_RECEIPT_INSTALL_SMOKE: clean-machine install smoke must pass"))
      (else (ok ()))))

fn validateReleaseReceipt text: String knownRedText: String sha: String -> (Result Unit String)
  (match (ad/asnParse text)
    ((err e) (err (str "ERR_RELEASE_RECEIPT_PARSE: " e)))
    ((ok receipt)
      (match (ad/asnParseAll knownRedText)
        ((err e) (err (str "ERR_RELEASE_KNOWN_RED_PARSE: " e)))
        ((ok knownRows) (validateReceiptValue receipt knownRows sha)))))

fn quote s: String -> String
  (str "\"" (stringReplace (stringReplace s "\\" "\\\\") "\"" "\\\"") "\"")

fn flagArg args: (List String) name: String -> String
  (match (listHead args)
    ((none) "")
    ((some a)
      (let [(rest (optionOr (listTail args) (list)))]
        (if (= a name)
          (optionOr (listHead rest) "")
          (flagArg rest name)))))

fn ! releaseGit! repo: String argv: (List String) -> (Result String String)
  (let [(r (fr/runOneLimited (fr/job (listAppend (list "git" "-C" repo) argv) repo (fr/childEnv (list))) (fr/limits 60 16)))]
    (if (= r.exit 0) (ok r.out) (err (str "git " (stringJoin argv " ") ": " (stringTrim r.out)))))

fn ! tagRelease! repo: String tag: String requestedSha: String -> (Result Unit String)
  (match (releaseGit! repo (list "rev-parse" "--verify" (str requestedSha "^{commit}")))
    ((err e) (err e))
    ((ok resolved)
      (let [(sha (stringTrim resolved))
            (receiptPath (str repo "/.asl/mem/releases/" sha ".asn"))]
        (match (fileReadString receiptPath)
          ((err e) (err (str "ERR_RELEASE_RECEIPT_MISSING: " receiptPath ": " e)))
          ((ok receiptText)
            (match (releaseGit! repo (list "show" (str sha ":.asl/mem/knownRed.asn")))
              ((err e) (err e))
              ((ok knownRedText)
                (match (validateReleaseReceipt receiptText knownRedText sha)
                  ((err e) (err e))
                  ((ok _)
                    (match (releaseGit! repo (list "tag" tag sha))
                      ((err e) (err e))
                      ((ok _) (ok ()))))))))))))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(repo0 (flagArg args "--repo"))
        (repo (if (stringEmpty? repo0) (resultOr (realPath ".") ".") repo0))
        (tag (flagArg args "--tag"))
        (sha (flagArg args "--sha"))]
    (if (or (stringEmpty? tag) (stringEmpty? sha))
      (do (eprintln "(:releaseTag :status :refused :error \"ERR_RELEASE_ARGS\" :usage \"asl run asl/tools/release.asl --repo DIR --tag TAG --sha REV\")")
          (ok 2))
      (match (tagRelease! repo tag sha)
        ((err e) (do (eprintln (str "(:releaseTag :status :refused :error " (quote e) ")")) (ok 1)))
        ((ok _)
          (let [(resolved (stringTrim (resultOr (releaseGit! repo (list "rev-parse" (str tag "^{commit}"))) "")))]
            (do (println (str "(:releaseTag :status :tagged :tag " (quote tag) " :sha " (quote resolved) ")"))
                (ok 0)))))))
