(module aslGateway/tests/vaultTest
  :x [runTests]
  :i [(aslGateway/vault :a v)])

fn ! scratch! -> String
  (let [(d (str "/tmp/gwVaultTest-" (procSelf) "-" (nowNs)))
        (_ (dirCreate d))]
    d)

fn ! drop! dir: String -> Bool
  (let [(names (resultOr (dirList dir) (list)))
        (_ (map (fn [(n String)] -> Bool (ok? (pathRemove (str dir "/" n)))) names))]
    (ok? (pathRemove dir)))

fn errOf r: (Result String String) -> String
  (match r ((err e) e) ((ok x) (str "UNEXPECTED-OK:" x)))

fn okOf r: (Result String String) -> String
  (match r ((ok x) x) ((err _) ""))

fn ! runTests -> Bool
  (let [(dir (scratch!))
        (secretA "tok-VAULT-A-91ab34cd %x y")
        (secretB "tok-VAULT-B-77ee01ff")
        (refA (okOf (v/vaultPutSecretRef! dir "clientAlpha" "apiKey" secretA)))
        (refB (okOf (v/vaultPutSecretRef! dir "clientBeta" "apiKey" secretB)))
        (ownA (v/vaultGetSecretRef! dir "clientAlpha" refA))
        (ownB (v/vaultGetSecretRef! dir "clientBeta" refB))
        (crossAB (v/vaultGetSecretRef! dir "clientBeta" refA))
        (crossBA (v/vaultGetSecretRef! dir "clientAlpha" refB))
        (revokeByOther (match (v/vaultRevoke! dir "clientBeta" refA) ((err e) e) ((ok _) "UNEXPECTED-OK")))
        (stillOwn (v/vaultGetSecretRef! dir "clientAlpha" refA))
        (revoked (match (v/vaultRevoke! dir "clientAlpha" refA) ((err e) e) ((ok _) "")))
        (afterRevoke (v/vaultGetSecretRef! dir "clientAlpha" refA))
        (unknown (v/vaultGetSecretRef! dir "clientAlpha" "vr1doesNotExist"))
        (badArgs (v/vaultPutSecretRef! dir "" "n" "v"))
        (refA2 (okOf (v/vaultPutSecretRef! dir "clientAlpha" "apiKey" "second-VAULT-value")))
        (refA3 (okOf (v/vaultPutSecretRef! dir "clientAlpha" "apiKey" "third-VAULT-value")))
        (replaced (v/vaultGetSecretRef! dir "clientAlpha" refA2))
        (stCheck (match (fileLstat (v/vaultPath dir)) ((ok st) (= (& st.mode 63) 0)) ((err _) false)))
        (log (stringJoin (list refA refB (errOf crossAB) (errOf crossBA) revokeByOther revoked (errOf afterRevoke) (errOf unknown) (errOf badArgs) (errOf replaced)) "\n"))
        (cleaned (drop! dir))]
    (do
      (assert (and (not (stringEmpty? refA)) (not (= refA refB))) "two puts return distinct non-empty refs")
      (assert (= (okOf ownA) secretA) "the value round-trips for its owner, special characters intact")
      (assert (= (okOf ownB) secretB) "the other client round-trips its own value")
      (assert (stringContains? (errOf crossAB) "ERR_VAULT_SCOPE") (str "client B cannot resolve client A's ref: " (errOf crossAB)))
      (assert (stringContains? (errOf crossBA) "ERR_VAULT_SCOPE") "client A cannot resolve client B's ref")
      (assert (stringContains? revokeByOther "ERR_VAULT_SCOPE") "another client cannot revoke a ref")
      (assert (= (okOf stillOwn) secretA) "a refused revoke leaves the value resolvable")
      (assert (= revoked "") "the owner revokes its ref")
      (assert (stringContains? (errOf afterRevoke) "ERR_VAULT_REVOKED") (str "a revoked ref fails typed: " (errOf afterRevoke)))
      (assert (stringContains? (errOf unknown) "ERR_VAULT_SCOPE") "an unknown ref is refused without the value")
      (assert (stringContains? (errOf badArgs) "ERR_VAULT_ARGS") "an empty client id is refused")
      (assert (= (okOf replaced) "") "a name stored again revokes its previous ref")
      (assert (not (= refA3 "")) "the replacement ref exists")
      (assert (not (or (stringContains? refA "clientAlpha") (or (stringContains? refA "apiKey") (stringContains? refB "clientBeta")))) "a ref carries neither client id nor name")
      (assert stCheck "the vault file is not readable by group or other")
      (assert (not (or (stringContains? log secretA) (or (stringContains? log secretB) (or (stringContains? log "VAULT-A") (stringContains? log "second-VAULT"))))) "refs, errors and receipts of all calls hold no raw value")
      (assert cleaned "the scratch dir is removed")
      true))
