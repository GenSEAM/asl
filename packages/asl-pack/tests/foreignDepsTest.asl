(module aslPack/foreignDepsTest
  :x [runTests]
  :i [(aslPack/foreignDeps :a fd)
      (aslPack/pkgCli :a cli)])

; (:m :ref ASL-PACK-FOREIGN :do "offline gate for foreign packages: spec parsing, exact-version and plan refusals (unpinned, frozen without lock, frozen mismatch), PATH tool search naming what it searched, lock row round trip, and integrity extraction from bun.lock, package-lock.json, Cargo.lock and dist-info samples; no test starts a child or touches the network")

fn row name: String ver: String -> fd/ForeignLockRow
  (fd/ForeignLockRow :registry "npm" :name name :version ver :integrity "sha512-AAA" :integrityKind "bun.lock" :tool "bun")

fn errOf r: (Result String String) -> String
  (match r ((err e) e) ((ok _) ""))

fn ! tempDir! -> String
  (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/asl_fd_test_" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs))))]
    (do (assert (ok? (dirCreate dir)) "test temp dir created")
        dir))

fn runParse -> Bool
  (let [(rCf (fd/parseForeignSpec "npm:cloudflare@4.0.0"))
        (rScoped (fd/parseForeignSpec "npm:@paddle/paddle-node-sdk@1.2.3"))
        (rPy (fd/parseForeignSpec "pypi:requests@2.32.3"))
        (rCr (fd/parseForeignSpec "crates:serde"))
        (rBadReg (fd/parseForeignSpec "ruby:rails"))
        (rUnsafe (fd/parseForeignSpec "npm:bad;rm -rf /"))
        (rQuote (fd/parseForeignSpec "npm:a\"b@1.0.0"))]
    (do
      (assert (match rCf ((ok d) (and (= d.registry "npm") (and (= d.name "cloudflare") (= d.version "4.0.0")))) ((err _) false)) "parses npm:cloudflare@4.0.0")
      (assert (match rScoped ((ok d) (and (= d.name "@paddle/paddle-node-sdk") (= d.version "1.2.3"))) ((err _) false)) "parses scoped npm package with version")
      (assert (match rPy ((ok d) (and (= d.registry "pypi") (= d.version "2.32.3"))) ((err _) false)) "parses pypi spec")
      (assert (match rCr ((ok d) (and (= d.registry "crates") (= d.version "latest"))) ((err _) false)) "a bare crate name means latest")
      (assert (match rBadReg ((err e) (stringContains? e "ERR_FOREIGN_REGISTRY:")) ((ok _) false)) "rejects unknown registry")
      (assert (match rUnsafe ((err e) (stringContains? e "ERR_FOREIGN_SPEC:")) ((ok _) false)) "rejects unsafe characters in a package name")
      (assert (match rQuote ((err e) (stringContains? e "ERR_FOREIGN_SPEC:")) ((ok _) false)) "rejects a quote that would break the lock row")
      (assert (= (fd/foreignStoreDir "/proj" "npm") "/proj/.asl/foreign/npm") "computes isolated foreign store dir")
      true))

fn runPlan -> Bool
  (let [(dLatest (fd/ForeignDep :registry "npm" :name "zod" :version "latest"))
        (dRange (fd/ForeignDep :registry "npm" :name "zod" :version "^3.0.0"))
        (dExact (fd/ForeignDep :registry "npm" :name "zod" :version "3.23.8"))
        (dOther (fd/ForeignDep :registry "npm" :name "zod" :version "3.22.0"))
        (lock (some (row "zod" "3.23.8")))]
    (do
      (assert (fd/exactVersion? "npm" "3.23.8") "3.23.8 is exact")
      (assert (fd/exactVersion? "npm" "1.0.0-beta.2") "a prerelease is exact")
      (assert (not (fd/exactVersion? "npm" "latest")) "latest is not exact")
      (assert (not (fd/exactVersion? "npm" "^3.0.0")) "a caret range is not exact")
      (assert (not (fd/exactVersion? "npm" "3.x")) "a wildcard is not exact")
      (assert (not (fd/exactVersion? "npm" "3.x.1")) "a wildcard minor is not exact")
      (assert (not (fd/exactVersion? "npm" "1.2")) "two parts are not an exact npm version")
      (assert (not (fd/exactVersion? "crates" "1")) "a crate major alone is a range")
      (assert (fd/exactVersion? "pypi" "2.32") "pypi 2.32 is exact")
      (assert (match (fd/planVersion dLatest (none) "install") ((err e) (stringContains? e "ERR_FOREIGN_UNPINNED:")) ((ok _) false)) "latest without a lock row is refused")
      (assert (match (fd/planVersion dRange (none) "install") ((err e) (stringContains? e "ERR_FOREIGN_UNPINNED:")) ((ok _) false)) "a range without a lock row is refused")
      (assert (match (fd/planVersion dLatest (none) "update") ((ok v) (= v "latest")) ((err _) false)) "update lets latest resolve")
      (assert (match (fd/planVersion dLatest lock "install") ((ok v) (= v "3.23.8")) ((err _) false)) "latest installs the locked resolved version")
      (assert (match (fd/planVersion dExact (none) "install") ((ok v) (= v "3.23.8")) ((err _) false)) "an exact spec installs as given")
      (assert (match (fd/planVersion dLatest (none) "frozen") ((err e) (stringContains? e "ERR_FOREIGN_FROZEN:")) ((ok _) false)) "frozen without a lock row is refused")
      (assert (match (fd/planVersion dOther lock "frozen") ((err e) (stringContains? e "ERR_FOREIGN_FROZEN:")) ((ok _) false)) "frozen refuses a spec that names another exact version")
      (assert (match (fd/planVersion dRange lock "frozen") ((ok v) (= v "3.23.8")) ((err _) false)) "frozen installs the locked version for a range")
      true))

fn ! runTools! -> Bool
  (let [(root (tempDir!))
        (binDir (str root "/bin"))
        (emptyDir (str root "/empty"))]
    (do
      (assert (ok? (dirCreate binDir)) "bin dir created")
      (assert (ok? (dirCreate emptyDir)) "empty dir created")
      (assert (ok? (fileWrite (str binDir "/npm") "")) "fake npm written")
      (assert (ok? (fileWrite (str binDir "/cargo") "")) "fake cargo written")
      (let [(noTool (fd/resolveToolIn "npm" emptyDir))
            (npmOnly (fd/resolveToolIn "npm" (str emptyDir ":" binDir)))
            (cargo (fd/resolveToolIn "crates" binDir))
            (noPy (fd/resolveToolIn "pypi" (str emptyDir ":" binDir)))
            (bunFirst (do (fileWrite (str binDir "/bun") "") (fd/resolveToolIn "npm" binDir)))
            (unpinned (fd/installForeignDepIn! root "npm:zod" "install" 1000 emptyDir))
            (noBinary (fd/installForeignDepIn! root "npm:zod@3.23.8" "install" 1000 emptyDir))
            (badMode (fd/installForeignDepIn! root "npm:zod@3.23.8" "yolo" 1000 emptyDir))]
        (do
          (assert (match noTool ((err e) (and (stringContains? e "ERR_FOREIGN_TOOL:") (and (stringContains? e "bun or npm") (and (stringContains? e "searched:") (stringContains? e emptyDir))))) ((ok _) false)) "a missing npm tool names what was searched")
          (assert (match npmOnly ((ok p) (and (= (pairSecond p) "npm") (= (pairFirst p) (str binDir "/npm")))) ((err _) false)) "npm falls back to npm found on PATH")
          (assert (match cargo ((ok p) (= (pairSecond p) "cargo")) ((err _) false)) "cargo is found on PATH")
          (assert (match noPy ((err e) (stringContains? e "python3 not found on PATH")) ((ok _) false)) "a missing python3 is an error naming it")
          (assert (match bunFirst ((ok p) (= (pairSecond p) "bun")) ((err _) false)) "bun anywhere on PATH wins over npm")
          (assert (match unpinned ((err e) (stringContains? e "ERR_FOREIGN_UNPINNED:")) ((ok _) false)) "install of a bare name is refused before any tool is looked up")
          (assert (match noBinary ((err e) (stringContains? e "ERR_FOREIGN_TOOL:")) ((ok _) false)) "install with no tool errs before touching the store")
          (assert (match badMode ((err e) (stringContains? e "ERR_FOREIGN_ARG:")) ((ok _) false)) "an unknown mode is refused")
          (assert (not (fileExists? (str root "/.asl/foreign"))) "a refused install creates no store")
          (assert (ok? (pathRemove root)) "test temp dir removed")
          true))))

fn runLockText -> Bool
  (let [(r0 (row "zod" "3.23.8"))
        (r1 (row "openai" "5.0.1"))
        (text (stringJoin (map fd/emitLockRow (list r0 r1)) ""))
        (parsed (fd/parseLockRows text))
        (bumped (fd/upsertLockRow parsed (row "zod" "3.24.0")))
        (bun "{\n  \"packages\": {\n    \"zod\": [\"zod@3.23.8\", \"\", {}, \"sha512-ZOD==\"],\n    \"zodx\": [\"zodx@1.0.0\", \"\", {}, \"sha512-OTHER==\"],\n  }\n}\n")
        (npmLock "{\"packages\":{\"node_modules/zod\":{\"version\":\"3.23.8\",\"integrity\":\"sha512-NPM==\"}}}")
        (cargo "version = 3\n\n[[package]]\nname = \"serde\"\nversion = \"1.0.215\"\nsource = \"registry+https://github.com/rust-lang/crates.io-index\"\nchecksum = \"abc123\"\n\n[[package]]\nname = \"asl-foreign-crates\"\nversion = \"0.0.0\"\n")]
    (do
      (assert (= (listLength parsed) 2) "two lock rows parse back")
      (assert (= (listGet parsed 0) (some r0)) "a lock row round trips through its text")
      (assert (not (stringContains? text "/Users/")) "a lock row holds the tool name, no path")
      (assert (= (listLength bumped) 2) "upsert replaces the row of the same name")
      (assert (match (listFind (fn [(x fd/ForeignLockRow)] -> Bool (= x.name "zod")) bumped) ((some x) (= x.version "3.24.0")) (_ false)) "upsert carries the new version")
      (assert (= (fd/bunLockIntegrity bun "zod" "3.23.8") "sha512-ZOD==") "bun.lock integrity is read from the exact name@version line")
      (assert (= (fd/bunLockIntegrity bun "zod" "9.9.9") "") "an absent version has no integrity")
      (assert (= (fd/npmLockIntegrity npmLock "zod") "sha512-NPM==") "package-lock.json integrity is read")
      (assert (match (fd/cratesLockLookup cargo "serde") ((some p) (and (= (pairFirst p) "1.0.215") (= (pairSecond p) "abc123"))) ((none) false)) "Cargo.lock version and checksum are read")
      (assert (match (fd/cratesLockLookup cargo "asl-foreign-crates") ((some p) (= (pairSecond p) "")) ((none) false)) "a path crate has no checksum")
      (assert (match (fd/cratesLockLookup cargo "missing") ((none) true) ((some _) false)) "an absent crate is none")
      (assert (= (fd/distInfoVersion (list "requests-2.32.3.dist-info" "requests" "urllib3-2.2.0.dist-info") "requests") "2.32.3") "dist-info gives the installed wheel version")
      (assert (= (fd/distInfoVersion (list "my_pkg-1.0.dist-info") "My-Pkg") "1.0") "dist-info matching normalises the name")
      (assert (cli/isForeignInstallSpec? "npm:zod@3.23.8") "pkg install routes npm: specs to foreign")
      (assert (match (cli/foreignMode (list "--update" "--frozen")) ((err e) (stringContains? e "ERR_PKG_FLAGS:")) ((ok _) false)) "--update and --frozen together are refused")
      (assert (match (cli/foreignMode (list "--frozen")) ((ok m) (= m "frozen")) ((err _) false)) "--frozen selects frozen mode")
      true))

fn ! runTests -> Bool
  (do
    (runParse)
    (runPlan)
    (runTools!)
    (runLockText)
    true)
