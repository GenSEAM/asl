(module aslGateway/vault
  :x [vaultPutSecretRef! vaultGetSecretRef! vaultRevoke! vaultPath]
  :i [])

; (:m :do "a client keeps secrets in the gateway under an opaque random ref; only the gateway process resolves it, only for the client that stored it, and a revoked ref keeps a tombstone so it fails typed instead of reading as unknown; the file is 0600 in the state dir the caller names, values are written only there, and no error or return value other than vaultGetSecretRef! carries one")
schema VaultRow
  (:f ref String)
  (:f client String)
  (:f name String)
  (:f live Bool)
  (:f value String)

fn vaultPath dir: String -> String
  (str dir "/vault.asn")

fn vaultErr code: String -> String
  (str "(:err :code " code ")")

fn escField s: String -> String
  (stringReplace (stringReplace (stringReplace (stringReplace (stringReplace s "%" "%25") " " "%20") "\t" "%09") "\r" "%0D") "\n" "%0A")

fn unescField s: String -> String
  (stringReplace (stringReplace (stringReplace (stringReplace (stringReplace s "%20" " ") "%09" "\t") "%0D" "\r") "%0A" "\n") "%25" "%")

fn rowLine r: VaultRow -> String
  (str r.ref " " (escField r.client) " " (escField r.name) " " (if r.live "a" "r") " " (if r.live (escField r.value) "%"))

fn rowParse line: String -> (Option VaultRow)
  (let [(f (stringSplit (stringTrim line) " "))
        (at (fn [(i Int64)] -> String (optionOr (listGet f i) "")))]
    (if (and (= (listLength f) 5) (or (= (at 3) "a") (= (at 3) "r")))
      (some (VaultRow :ref (at 0) :client (unescField (at 1)) :name (unescField (at 2)) :live (= (at 3) "a") :value (if (= (at 3) "a") (unescField (at 4)) "")))
      (none)))

fn ! vaultLoad! dir: String -> (Result (List VaultRow) String)
  (let [(p (vaultPath dir))]
    (match (fileLstat p)
      ((err _) (ok (list)))
      ((ok st)
        (cond
          (st.isSymlink (err (vaultErr "ERR_VAULT_FILE")))
          ((not (= (& st.mode 63) 0)) (err (vaultErr "ERR_VAULT_PERMS")))
          (else
            (match (fileReadString p)
              ((err _) (err (vaultErr "ERR_VAULT_FILE")))
              ((ok text)
                (let [(lines (filter (fn [(l String)] -> Bool (not (stringEmpty? (stringTrim l)))) (stringSplit text "\n")))
                      (rows (listFlatMap (fn [(l String)] -> (List VaultRow) (match (rowParse l) ((some r) (list r)) ((none) (list)))) lines))]
                  (if (= (listLength rows) (listLength lines)) (ok rows) (err (vaultErr "ERR_VAULT_ROW")))))))))))

fn ! vaultSave! dir: String rows: (List VaultRow) -> (Result Unit String)
  (let [(p (vaultPath dir))
        (tmp (str p ".tmp" (stringFromInt64 (procSelf))))]
    (match (dirCreate dir)
      ((err _) (err (vaultErr "ERR_VAULT_FILE")))
      ((ok _)
        (match (fileWrite tmp (stringJoin (map (fn [(r VaultRow)] -> String (str (rowLine r) "\n")) rows) ""))
          ((err _) (err (vaultErr "ERR_VAULT_FILE")))
          ((ok _)
            (let [(_c (fileChmod tmp 384))]
              (match (pathRename tmp p)
                ((err _) (err (vaultErr "ERR_VAULT_FILE")))
                ((ok _) (ok ())))))))))

fn hexByte n: Int64 -> String
  (let [(d "0123456789abcdef")]
    (str (optionOr (stringSlice d (/ n 16) (+ (/ n 16) 1)) "0") (optionOr (stringSlice d (mod n 16) (+ (mod n 16) 1)) "0")))

fn ! newRef! -> (Result String String)
  (match (fileReadRange "/dev/urandom" 0 24)
    ((err _) (err (vaultErr "ERR_VAULT_RANDOM")))
    ((ok bs) (if (= (bytesLength bs) 24)
               (ok (str "vr1" (stringJoin (map (fn [(i Int64)] -> String (hexByte (bytesGet bs i))) (range 0 24)) "")))
               (err (vaultErr "ERR_VAULT_RANDOM")))))

fn validField? s: String -> Bool
  (and (not (stringEmpty? s)) (<= (stringLength s) 256))

; (:m :do "storing under a name a client already holds revokes the old ref first, so a name has at most one live ref")
fn ! vaultPutSecretRef! dir: String clientId: String name: String value: String -> (Result String String)
  (if (not (and (validField? clientId) (and (validField? name) (not (stringEmpty? value)))))
    (err (vaultErr "ERR_VAULT_ARGS"))
    (match (vaultLoad! dir)
      ((err e) (err e))
      ((ok rows)
        (match (newRef!)
          ((err e) (err e))
          ((ok ref)
            (let [(kept (map (fn [(r VaultRow)] -> VaultRow (if (and r.live (and (= r.client clientId) (= r.name name))) (VaultRow :ref r.ref :client r.client :name r.name :live false :value "") r)) rows))]
              (match (vaultSave! dir (listAppend kept (list (VaultRow :ref ref :client clientId :name name :live true :value value))))
                ((err e) (err e))
                ((ok _) (ok ref)))))))))

fn rowFor rows: (List VaultRow) ref: String -> (Option VaultRow)
  (listFind (fn [(r VaultRow)] -> Bool (= r.ref ref)) rows)

; (:m :do "the scope check comes before the status check, so another client learns nothing about a ref except that it is not theirs")
fn ! vaultGetSecretRef! dir: String clientId: String ref: String -> (Result String String)
  (match (vaultLoad! dir)
    ((err e) (err e))
    ((ok rows)
      (match (rowFor rows ref)
        ((none) (err (vaultErr "ERR_VAULT_SCOPE")))
        ((some r)
          (cond
            ((not (= r.client clientId)) (err (vaultErr "ERR_VAULT_SCOPE")))
            ((not r.live) (err (vaultErr "ERR_VAULT_REVOKED")))
            (else (ok r.value)))))))

fn ! vaultRevoke! dir: String clientId: String ref: String -> (Result Unit String)
  (match (vaultLoad! dir)
    ((err e) (err e))
    ((ok rows)
      (match (rowFor rows ref)
        ((none) (err (vaultErr "ERR_VAULT_SCOPE")))
        ((some r)
          (if (not (= r.client clientId)) (err (vaultErr "ERR_VAULT_SCOPE"))
            (vaultSave! dir (map (fn [(x VaultRow)] -> VaultRow (if (= x.ref ref) (VaultRow :ref x.ref :client x.client :name x.name :live false :value "") x)) rows)))))))
