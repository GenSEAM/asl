(module aslPack/foreignDeps
  :x [ForeignDep ForeignLockRow ForeignInstallReceipt
      validRegistry? parseForeignSpec foreignStoreDir exactVersion?
      planVersion toolNames resolveToolIn
      npmInstallArgv pypiInstallArgv cratesInstallArgv installArgvFor
      emitLockRow parseLockRows upsertLockRow bunLockIntegrity npmLockIntegrity cratesLockLookup distInfoVersion
      installForeignDepIn! installForeignDep!]
  :i [(asl-foreign/js :a jsrt)
      (asl-json/json :a js)
      (asl-tools/fleet/run :a fr)])

; (:m :ref ASL-PACK-FOREIGN :do "Foreign package manager for asl-pack: npm (bun, else npm), pypi (python3 pip) and crates (cargo) installed into <project>/.asl/foreign/<registry>. Tools are found by searching PATH (the resolver of asl-foreign/js), every child runs through the bounded fleet runner, and foreign.lock.asn pins each package to the RESOLVED exact version plus the integrity the tool itself recorded; a bare name or a range installs only from an existing lock row or under mode update, mode frozen never writes the lock.")

(schema ForeignDep
  (:f registry String)
  (:f name String)
  (:f version String))

(schema ForeignLockRow
  (:f registry String)
  (:f name String)
  (:f version String)
  (:f integrity String)
  (:f integrityKind String)
  (:f tool String))

(schema ForeignInstallReceipt
  (:f registry String)
  (:f name String)
  (:f version String)
  (:f integrity String)
  (:f storeDir String)
  (:f toolUsed String)
  (:f status String))

fn validRegistry? r: String -> Bool
  (or (= r "npm") (or (= r "pypi") (= r "crates")))

fn safePkgToken? s: String -> Bool
  (and (not (stringEmpty? s))
       (and (not (stringContains? s " "))
            (and (not (stringContains? s ";"))
                 (and (not (stringContains? s ".."))
                      (and (not (stringContains? s "\""))
                           (and (not (stringContains? s "\n"))
                                (not (stringContains? s "\r"))))))))

; (:m :ref ASL-PACK-FOREIGN :do "splits name[@version] preserving scoped npm names like @paddle/paddle-node-sdk@1.0.0")
fn splitNameVersion raw: String -> (Pair String String)
  (let [(t (stringTrim raw))]
    (if (stringStartsWith? t "@")
      (let [(afterAt (optionOr (stringSlice t 1 (stringLength t)) ""))]
        (match (stringIndexOf afterAt "@")
          ((none) (pair t "latest"))
          ((some idx)
            (pair (optionOr (stringSlice t 0 (+ idx 1)) t)
                  (let [(v (stringTrim (optionOr (stringSlice afterAt (+ idx 1) (stringLength afterAt)) "")))]
                    (if (stringEmpty? v) "latest" v))))))
      (match (stringIndexOf t "@")
        ((none) (pair t "latest"))
        ((some idx)
          (pair (optionOr (stringSlice t 0 idx) t)
                (let [(v (stringTrim (optionOr (stringSlice t (+ idx 1) (stringLength t)) "")))]
                  (if (stringEmpty? v) "latest" v)))))))

; (:m :ref ASL-PACK-FOREIGN :do "parses registry:name[@version], e.g. npm:cloudflare@4.0.0, npm:@paddle/paddle-node-sdk, pypi:requests@2.32.3, crates:serde@1.0.215")
fn parseForeignSpec spec: String -> (Result ForeignDep String)
  (let [(t (stringTrim spec))]
    (match (stringIndexOf t ":")
      ((none) (err (str "ERR_FOREIGN_SPEC: expected registry:package[@version], got " t)))
      ((some idx)
        (let [(reg (stringLower (stringTrim (optionOr (stringSlice t 0 idx) ""))))
              (rest (stringTrim (optionOr (stringSlice t (+ idx 1) (stringLength t)) "")))
              (nv (splitNameVersion rest))
              (nm (pairFirst nv))
              (ver (pairSecond nv))]
          (cond
            ((not (validRegistry? reg)) (err (str "ERR_FOREIGN_REGISTRY: unsupported registry " reg " (expected npm, pypi, crates)")))
            ((not (safePkgToken? nm)) (err (str "ERR_FOREIGN_SPEC: unsafe package name " nm)))
            ((not (safePkgToken? ver)) (err (str "ERR_FOREIGN_SPEC: unsafe version " ver)))
            (else (ok (ForeignDep :registry reg :name nm :version ver))))))))

fn foreignStoreDir projectDir: String registry: String -> String
  (let [(base (if (stringEmpty? (stringTrim projectDir)) "." (stringTrim projectDir)))]
    (str base "/.asl/foreign/" registry))

fn versionChar? c: String -> Bool
  (stringContains? "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ.+-!_" c)

fn digitsOnly? s: String -> Bool
  (and (not (stringEmpty? s))
       (all? (fn [(c String)] -> Bool (stringContains? "0123456789" c)) (stringChars s)))

; (:m :ref ASL-PACK-FOREIGN :do "an exact version names one release: npm and crates need major.minor.patch with numeric leading parts and no range operator, wildcard or tag; pypi needs a digit-led version; latest and every range are not exact")
fn exactVersion? registry: String v: String -> Bool
  (and (not (stringEmpty? v))
       (and (all? (fn [(c String)] -> Bool (versionChar? c)) (stringChars v))
            (if (= registry "pypi")
              (digitsOnly? (optionOr (stringSlice v 0 1) ""))
              (let [(parts (stringSplit v "."))]
                (and (>= (listLength parts) 3)
                     (and (digitsOnly? (optionOr (listGet parts 0) ""))
                          (digitsOnly? (optionOr (listGet parts 1) ""))))))))

; (:m :ref ASL-PACK-FOREIGN :do "decides which version a run installs: an exact spec is installed as given; a bare name or range installs the locked resolved version when a lock row exists, else only under mode update; mode frozen needs a lock row, installs its version and refuses a spec that names another exact version")
fn planVersion dep: ForeignDep lock: (Option ForeignLockRow) mode: String -> (Result String String)
  (let [(exact (exactVersion? dep.registry dep.version))]
    (cond
      ((= mode "frozen")
        (match lock
          ((none) (err (str "ERR_FOREIGN_FROZEN: no lock row for " dep.registry ":" dep.name "; run asl pkg install --update")))
          ((some row)
            (if (and exact (!= dep.version row.version))
              (err (str "ERR_FOREIGN_FROZEN: " dep.name " is locked at " row.version ", not " dep.version))
              (ok row.version)))))
      (exact (ok dep.version))
      (else
        (match lock
          ((some row) (ok row.version))
          ((none)
            (if (= mode "update")
              (ok dep.version)
              (err (str "ERR_FOREIGN_UNPINNED: " dep.registry ":" dep.name "@" dep.version " has no exact version and no lock row; name an exact version or pass --update"))))))))

fn toolNames registry: String -> (List String)
  (cond
    ((= registry "npm") (list "bun" "npm"))
    ((= registry "pypi") (list "python3"))
    ((= registry "crates") (list "cargo"))
    (else (list)))

; (:m :ref ASL-PACK-FOREIGN :do "first tool of the registry found on the PATH directories in pathText, in toolNames order; the pair is (path, name); a miss names what was searched")
fn resolveToolIn registry: String pathText: String -> (Result (Pair String String) String)
  (let [(dirs (jsrt/pathDirs pathText))
        (names (toolNames registry))]
    (if (listEmpty? names)
      (err (str "ERR_FOREIGN_REGISTRY: unsupported registry " registry))
      (match (listFind (fn [(p (Pair String String))] -> Bool (not (stringEmpty? (pairFirst p))))
                       (map (fn [(n String)] -> (Pair String String) (pair (optionOr (jsrt/findNamed n dirs) "") n)) names))
        ((some hit) (ok hit))
        ((none) (err (str "ERR_FOREIGN_TOOL: " (jsrt/notFoundOnPath (stringJoin names " or ") dirs)))))))

fn npmPkgArg name: String v: String -> String
  (if (= v "latest") name (str name "@" v))

fn npmInstallArgv bin: String useBun: Bool name: String v: String -> (List String)
  (if useBun
    (list bin "add" "--exact" (npmPkgArg name v))
    (list bin "install" "--no-audit" "--no-fund" "--save-exact" (npmPkgArg name v)))

fn pypiInstallArgv bin: String storeDir: String name: String v: String -> (List String)
  (list bin "-m" "pip" "install" "--disable-pip-version-check" "--target" storeDir (if (= v "latest") name (str name "==" v)))

fn cratesInstallArgv bin: String name: String v: String -> (List String)
  (if (= v "latest")
    (list bin "add" name)
    (list bin "add" (str name "@=" v)))

fn installArgvFor registry: String name: String v: String storeDir: String toolBin: String toolName: String -> (List String)
  (cond
    ((= registry "npm") (npmInstallArgv toolBin (= toolName "bun") name v))
    ((= registry "pypi") (pypiInstallArgv toolBin storeDir name v))
    (else (cratesInstallArgv toolBin name v)))

; (:m :ref ASL-PACK-FOREIGN :do "one lock row per line; the tool is its name, never a path, so a tracked lock holds no home directory")
fn emitLockRow r: ForeignLockRow -> String
  (str "(:foreignDep :v 2"
       " :registry \"" r.registry "\""
       " :name \"" r.name "\""
       " :version \"" r.version "\""
       " :integrity \"" r.integrity "\""
       " :integrityKind \"" r.integrityKind "\""
       " :tool \"" r.tool "\")\n")

fn quotedField line: String key: String -> String
  (match (stringIndexOf line (str " :" key " \""))
    ((none) "")
    ((some i)
      (let [(rest (optionOr (stringSlice line (+ i (stringLength key) 4) (stringLength line)) ""))]
        (match (stringIndexOf rest "\"")
          ((none) "")
          ((some j) (optionOr (stringSlice rest 0 j) ""))))))

fn parseLockRows text: String -> (List ForeignLockRow)
  (map (fn [(l String)] -> ForeignLockRow
         (ForeignLockRow :registry (quotedField l "registry") :name (quotedField l "name") :version (quotedField l "version")
                         :integrity (quotedField l "integrity") :integrityKind (quotedField l "integrityKind") :tool (quotedField l "tool")))
       (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:foreignDep ")) (stringLines text)))

fn upsertLockRow rows: (List ForeignLockRow) row: ForeignLockRow -> (List ForeignLockRow)
  (listAppend (filter (fn [(r ForeignLockRow)] -> Bool (not (= r.name row.name))) rows) (list row))

; (:m :ref ASL-PACK-FOREIGN :do "integrity as bun wrote it: the sha512- token on the bun.lock line of name@version")
fn bunLockIntegrity text: String name: String ver: String -> String
  (match (listFind (fn [(l String)] -> Bool (stringContains? l (str "\"" name "@" ver "\""))) (stringLines text))
    ((none) "")
    ((some line)
      (match (stringIndexOf line "\"sha")
        ((none) "")
        ((some i)
          (let [(rest (optionOr (stringSlice line (+ i 1) (stringLength line)) ""))]
            (match (stringIndexOf rest "\"")
              ((none) "")
              ((some j) (optionOr (stringSlice rest 0 j) ""))))))))

; (:m :ref ASL-PACK-FOREIGN :do "integrity as npm wrote it: packages.node_modules/NAME.integrity of package-lock.json")
fn npmLockIntegrity text: String name: String -> String
  (match (js/jsonParse text)
    ((err _) "")
    ((ok j)
      (match (js/jsonGet j "packages")
        ((some pk)
          (match (js/jsonGet pk (str "node_modules/" name))
            ((some ent) (match (js/jsonGet ent "integrity") ((some (js/jstr s)) s) (_ "")))
            ((none) "")))
        ((none) ""))))

fn lineValue lines: (List String) key: String -> String
  (match (listFind (fn [(l String)] -> Bool (stringStartsWith? l (str key " = \""))) lines)
    ((none) "")
    ((some l)
      (let [(rest (optionOr (stringSlice l (+ (stringLength key) 4) (stringLength l)) ""))]
        (match (stringIndexOf rest "\"")
          ((none) "")
          ((some j) (optionOr (stringSlice rest 0 j) ""))))))

; (:m :ref ASL-PACK-FOREIGN :do "version and checksum of a crate as cargo wrote them in Cargo.lock; none when the crate is absent")
fn cratesLockLookup text: String name: String -> (Option (Pair String String))
  (match (listFind (fn [(b String)] -> Bool (stringContains? b (str "\nname = \"" name "\"\n"))) (stringSplit text "[[package]]"))
    ((none) (none))
    ((some block)
      (let [(ls (stringLines block))]
        (some (pair (lineValue ls "version") (lineValue ls "checksum"))))))

fn pypiNorm name: String -> String
  (stringReplace (stringReplace (stringLower name) "-" "_") "." "_")

; (:m :ref ASL-PACK-FOREIGN :do "version of an installed wheel from its NAME-VERSION.dist-info directory")
fn distInfoVersion names: (List String) name: String -> String
  (let [(prefix (str (pypiNorm name) "-"))]
    (match (listFind (fn [(n String)] -> Bool (and (stringStartsWith? (stringLower n) prefix) (stringEndsWith? n ".dist-info"))) names)
      ((none) "")
      ((some n)
        (optionOr (stringSlice n (stringLength prefix) (- (stringLength n) 10)) ""))))

; (:m :ref ASL-PACK-FOREIGN :do "runs one install child through the bounded fleet runner (timeout, descendant limit, tree kill); output is capped before it reaches an error")
fn ! runTool! argv: (List String) cwd: String timeoutMs: Int64 -> (Result String String)
  (let [(d (fr/runOneLimited (fr/job argv cwd (list)) (fr/limits (+ 1 (/ timeoutMs 1000)) 64)))]
    (if (= d.exit 0)
      (ok d.out)
      (err (str "ERR_FOREIGN_INSTALL: " d.verdict " exit=" (stringFromInt64 d.exit) " " (jsrt/capErrText d.out)))))

fn ! ensureStore! registry: String storeDir: String -> (Result Unit String)
  (cond
    ((= registry "npm")
      (if (fileExists? (str storeDir "/package.json"))
        (ok ())
        (match (fileWrite (str storeDir "/package.json") "{\"name\":\"asl-foreign-npm\",\"private\":true,\"type\":\"module\"}\n")
          ((err e) (err (str "ERR_FOREIGN_IO: " e)))
          ((ok _) (ok ())))))
    ((= registry "crates")
      (if (fileExists? (str storeDir "/Cargo.toml"))
        (ok ())
        (match (dirCreate (str storeDir "/src"))
          ((err e) (err (str "ERR_FOREIGN_IO: " e)))
          ((ok _)
            (match (fileWrite (str storeDir "/src/lib.rs") "")
              ((err e) (err (str "ERR_FOREIGN_IO: " e)))
              ((ok _)
                (match (fileWrite (str storeDir "/Cargo.toml") "[package]\nname = \"asl-foreign-crates\"\nversion = \"0.0.0\"\nedition = \"2021\"\n")
                  ((err e) (err (str "ERR_FOREIGN_IO: " e)))
                  ((ok _) (ok ())))))))))
    (else (ok ())))

fn ! readText! path: String -> (Result String String)
  (match (fileReadString path)
    ((err e) (err (str "ERR_FOREIGN_IO: " e)))
    ((ok t) (ok t)))

fn ! readLockRows! storeDir: String -> (Result (List ForeignLockRow) String)
  (let [(p (str storeDir "/foreign.lock.asn"))]
    (if (fileExists? p)
      (match (readText! p) ((err e) (err e)) ((ok t) (ok (parseLockRows t))))
      (ok (list))))

fn ! packageVersion! storeDir: String name: String -> (Result String String)
  (match (readText! (str storeDir "/node_modules/" name "/package.json"))
    ((err e) (err e))
    ((ok t)
      (match (js/jsonParse t)
        ((err e) (err (str "ERR_FOREIGN_IO: package.json of " name ": " e)))
        ((ok j) (match (js/jsonGet j "version") ((some (js/jstr s)) (ok s)) (_ (err (str "ERR_FOREIGN_IO: package.json of " name " has no version"))))))))

; (:m :ref ASL-PACK-FOREIGN :do "what the tool itself recorded after the install: the resolved version and its integrity (npm: bun.lock or package-lock.json sha512; crates: Cargo.lock checksum; pypi: sha256 of the wheel RECORD file, as pip keeps no registry hash for --target) with its kind")
fn ! resolvedOf! registry: String storeDir: String name: String toolName: String -> (Result (Pair String (Pair String String)) String)
  (cond
    ((= registry "npm")
      (match (packageVersion! storeDir name)
        ((err e) (err e))
        ((ok ver)
          (if (= toolName "bun")
            (match (readText! (str storeDir "/bun.lock"))
              ((err e) (err e))
              ((ok t) (ok (pair ver (pair (bunLockIntegrity t name ver) "bun.lock")))))
            (match (readText! (str storeDir "/package-lock.json"))
              ((err e) (err e))
              ((ok t) (ok (pair ver (pair (npmLockIntegrity t name) "package-lock.json")))))))))
    ((= registry "crates")
      (match (readText! (str storeDir "/Cargo.lock"))
        ((err e) (err e))
        ((ok t)
          (match (cratesLockLookup t name)
            ((none) (err (str "ERR_FOREIGN_INTEGRITY: " name " is not in Cargo.lock")))
            ((some vc) (ok (pair (pairFirst vc) (pair (pairSecond vc) "Cargo.lock"))))))))
    (else
      (match (dirList storeDir)
        ((err e) (err (str "ERR_FOREIGN_IO: " e)))
        ((ok names)
          (let [(ver (distInfoVersion names name))
                (di (str storeDir "/" (pypiNorm name) "-" ver ".dist-info/RECORD"))]
            (if (stringEmpty? ver)
              (err (str "ERR_FOREIGN_INTEGRITY: no dist-info for " name " in " storeDir))
              (match (fileReadBytes di)
                ((err e) (err (str "ERR_FOREIGN_IO: " e)))
                ((ok b) (ok (pair ver (pair (bytesSha256 b) "record-sha256")))))))))))

; (:m :ref ASL-PACK-FOREIGN :do "installs one registry:name[@version] under mode install, update or frozen, searching tools on pathText; the resolved version and integrity are verified against the plan and, under frozen, against the lock row, then the row is written (never under frozen); an empty integrity is an error")
fn ! installForeignDepIn! projectDir: String spec: String mode: String timeoutMs: Int64 pathText: String -> (Result ForeignInstallReceipt String)
  (cond
    ((<= timeoutMs 0) (err "ERR_FOREIGN_ARG: timeoutMs must be positive"))
    ((not (or (= mode "install") (or (= mode "update") (= mode "frozen")))) (err (str "ERR_FOREIGN_ARG: mode must be install, update or frozen, got " mode)))
    (else
      (match (parseForeignSpec spec)
        ((err e) (err e))
        ((ok dep)
          (let [(storeDir (foreignStoreDir projectDir dep.registry))]
            (match (readLockRows! storeDir)
              ((err e) (err e))
              ((ok rows)
                (let [(lockRow (listFind (fn [(r ForeignLockRow)] -> Bool (= r.name dep.name)) rows))]
                  (match (planVersion dep lockRow mode)
                    ((err e) (err e))
                    ((ok want)
                      (match (resolveToolIn dep.registry pathText)
                        ((err e) (err e))
                        ((ok tool)
                          (match (dirCreate storeDir)
                            ((err e) (err (str "ERR_FOREIGN_IO: " e)))
                            ((ok _)
                              (match (ensureStore! dep.registry storeDir)
                                ((err e) (err e))
                                ((ok _)
                                  (match (runTool! (installArgvFor dep.registry dep.name want storeDir (pairFirst tool) (pairSecond tool)) storeDir timeoutMs)
                                    ((err e) (err e))
                                    ((ok _)
                                      (match (if (= dep.registry "crates") (runTool! (list (pairFirst tool) "fetch") storeDir timeoutMs) (ok ""))
                                        ((err e) (err e))
                                        ((ok _)
                                          (match (resolvedOf! dep.registry storeDir dep.name (pairSecond tool))
                                            ((err e) (err e))
                                            ((ok res)
                                              (finishInstall! dep storeDir rows lockRow want mode (pairSecond tool) (pairFirst res) (pairFirst (pairSecond res)) (pairSecond (pairSecond res)))))))))))))))))))))))))

fn ! finishInstall! dep: ForeignDep storeDir: String rows: (List ForeignLockRow) lockRow: (Option ForeignLockRow) want: String mode: String toolName: String got: String integrity: String kind: String -> (Result ForeignInstallReceipt String)
  (cond
    ((stringEmpty? integrity) (err (str "ERR_FOREIGN_INTEGRITY: the tool recorded no integrity for " dep.name "@" got)))
    ((and (exactVersion? dep.registry want) (!= got want)) (err (str "ERR_FOREIGN_PIN: asked for " dep.name "@" want " but the tool resolved " got)))
    ((and (= mode "frozen") (not (lockMatches? lockRow got integrity))) (err (str "ERR_FOREIGN_FROZEN: " dep.name "@" got " does not match its lock row")))
    (else
      (let [(rcpt (ForeignInstallReceipt :registry dep.registry :name dep.name :version got :integrity integrity :storeDir storeDir :toolUsed toolName :status (if (= mode "frozen") "verified" "installed")))]
        (if (= mode "frozen")
          (ok rcpt)
          (let [(next (upsertLockRow rows (ForeignLockRow :registry dep.registry :name dep.name :version got :integrity integrity :integrityKind kind :tool toolName)))]
            (match (fileWrite (str storeDir "/foreign.lock.asn") (stringJoin (map emitLockRow next) ""))
              ((err e) (err (str "ERR_FOREIGN_IO: " e)))
              ((ok _) (ok rcpt))))))))

fn lockMatches? lock: (Option ForeignLockRow) got: String integrity: String -> Bool
  (match lock
    ((none) false)
    ((some r) (and (= r.version got) (= r.integrity integrity))))

fn ! installForeignDep! projectDir: String spec: String mode: String timeoutMs: Int64 -> (Result ForeignInstallReceipt String)
  (installForeignDepIn! projectDir spec mode timeoutMs (optionOr (envGet "PATH") ""))
