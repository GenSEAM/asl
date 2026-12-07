(module asl/tools/tests/releaseReceiptTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a fr)])

; (:m :ref FABLE-CORE-04 :do "the real release command refuses a missing receipt, another sha, incomplete evidence or a knownRed mismatch before git tag; a complete receipt for the resolved commit tags exactly that commit")
fn ! runAt! dir: String argv: (List String) -> fr/Done
  (fr/runOneLimited (fr/job argv dir (fr/childEnv (list))) (fr/limits 90 16))

fn ! git! repo: String argv: (List String) -> fr/Done
  (runAt! repo (listAppend (list "git" "-c" "user.name=release-test" "-c" "user.email=release@test.invalid" "-c" "commit.gpgsign=false") argv))

fn knownRedText -> String
  "(:knownRed :v 1\n  (:suite \"redOne.asl\" :cause \"ASSERTION_FAILURE\" :failedAssertDigest \"abc\" :since \"def\")\n)\n"

fn receiptText sha: String -> String
  (str "(:releaseReceipt :v 1 :sha \"" sha "\"\n"
       "  :fullSuite (:suites 7 :executedAsserts 19 :knownRed (\"redOne.asl\"))\n"
       "  :seedFixpoint ((:platform \"macOS\" :status :pass) (:platform \"linux\" :status :pass))\n"
       "  :installSmoke (:status :pass))\n")

fn ! put! path: String text: String -> Bool
  (ok? (fileWrite path text))

fn ! setup! repo: String -> Bool
  (let [(made (= (runAt! "." (list "mkdir" "-p" (str repo "/.asl/mem/releases"))).exit 0))
        (init (= (git! repo (list "init" "-q" "-b" "main")).exit 0))
        (known (put! (str repo "/.asl/mem/knownRed.asn") (knownRedText)))
        (add (= (git! repo (list "add" ".asl/mem/knownRed.asn")).exit 0))
        (commit (= (git! repo (list "commit" "-q" "-m" "base")).exit 0))]
    (and made (and init (and known (and add commit)))))

fn ! head! repo: String -> String
  (stringTrim (git! repo (list "rev-parse" "HEAD")).out)

fn ! tool! workspace: String repo: String tag: String sha: String -> fr/Done
  (let [(cli (resultOr (realPath "asl/bin/asl") "asl/bin/asl"))]
    (runAt! workspace (list cli "run" "asl/tools/release.asl" "--repo" repo "--tag" tag "--sha" sha)))

fn ! receipt! repo: String sha: String text: String -> Bool
  (put! (str repo "/.asl/mem/releases/" sha ".asn") text)

fn ! runTests -> Bool
  (let [(workspace (resultOr (realPath ".") "."))
        (root (str workspace "/.asl/cache/releaseReceiptTest-" (stringFromInt64 (procSelf))))
        (_ (pathRemove root))
        (repo (str root "/repo"))
        (made (setup! repo))
        (sha (head! repo))
        (tagArgs (list "show-ref" "--verify" "--quiet" "refs/tags/v0.1.0"))
        (missing (tool! workspace repo "v-missing" sha))
        (wrongWritten (receipt! repo sha (stringReplace (receiptText sha) sha "0000000000000000000000000000000000000000")))
        (wrong (tool! workspace repo "v-wrong" sha))
        (wrongTagged (= (git! repo (list "show-ref" "--verify" "--quiet" "refs/tags/v-wrong")).exit 0))
        (redWritten (receipt! repo sha (stringReplace (receiptText sha) ":knownRed (\"redOne.asl\")" ":knownRed ()")))
        (redMismatch (tool! workspace repo "v-red" sha))
        (seedWritten (receipt! repo sha (stringReplace (receiptText sha) "(:platform \"macOS\" :status :pass)" "(:platform \"macOS\" :status :fail)")))
        (seedRefused (tool! workspace repo "v-seed" sha))
        (smokeWritten (receipt! repo sha (stringReplace (receiptText sha) ":installSmoke (:status :pass)" ":installSmoke (:status :fail)")))
        (smokeRefused (tool! workspace repo "v-smoke" sha))
        (countWritten (receipt! repo sha (stringReplace (receiptText sha) ":executedAsserts 19" ":executedAsserts 0")))
        (countRefused (tool! workspace repo "v-count" sha))
        (parseWritten (receipt! repo sha "(:releaseReceipt"))
        (parseRefused (tool! workspace repo "v-parse" sha))
        (validWritten (receipt! repo sha (receiptText sha)))
        (valid (tool! workspace repo "v0.1.0" sha))
        (tagged (= (git! repo tagArgs).exit 0))
        (tagSha (stringTrim (git! repo (list "rev-parse" "v0.1.0^{commit}")).out))
        (badCall (tool! workspace repo "" ""))
        (removed (ok? (pathRemove root)))]
    (do (assert made "fixture repo commits its knownRed ledger")
        (assert (= (stringLength sha) 40) "fixture head is a full sha")
        (assert (!= missing.exit 0) "a missing receipt exits non-zero")
        (assert wrongWritten "wrong-sha receipt written")
        (assert (!= wrong.exit 0) "a receipt of another sha exits non-zero")
        (assert (not wrongTagged) "a wrong-sha refusal creates no tag")
        (assert redWritten "knownRed mismatch receipt written")
        (assert (!= redMismatch.exit 0) "a receipt that omits a known red exits non-zero")
        (assert seedWritten "missing seed evidence receipt written")
        (assert (!= seedRefused.exit 0) "a failed macOS seedFixpoint exits non-zero")
        (assert smokeWritten "missing install smoke receipt written")
        (assert (!= smokeRefused.exit 0) "a failed clean-machine install smoke exits non-zero")
        (assert countWritten "zero assertions receipt written")
        (assert (!= countRefused.exit 0) "a full-suite receipt with zero assertions exits non-zero")
        (assert parseWritten "malformed receipt written")
        (assert (!= parseRefused.exit 0) "a malformed receipt exits non-zero")
        (assert validWritten "complete receipt written")
        (assert (= valid.exit 0) (str "a complete exact-sha receipt tags: " valid.out))
        (assert tagged "the accepted release tag exists")
        (assert (= tagSha sha) "the tag resolves to the receipt sha")
        (assert (!= badCall.exit 0) "a bad invocation exits non-zero")
        (assert removed "fixture repo removed")
        true))
