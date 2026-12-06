(module asl-index/tests/indexRowTest
  :x [runTests]
  :i [(asl-index/row :a row) (asl-index/store :a st) (asl-parser/ast :a ast)])

; (:m :ref IDX-ROWS :do "every claim is its own case with its own fixture and its own assert message, so a broken claim turns exactly that assert red; the store lives in a scratch dir under the worktree's .asl/cache and is removed by an in-process tree walk")
fn ! scratch name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/indexRowTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! rmTree! p: String -> Unit
  (match (fileStat p)
    ((err _) ())
    ((ok s) (let [(_ (if s.isDir (map (fn [(n String)] -> Unit (rmTree! (str p "/" n))) (resultOr (dirList p) (list))) (list)))
                  (_ (pathRemove p))]
              ())))

fn ! countRows! root: String -> Int64
  (listSum (map (fn [(d String)] -> Int64 (listLength (resultOr (dirList (str root "/rows/" d)) (list)))) (resultOr (dirList (str root "/rows")) (list))))

; (:m :do "the fixture module: a (:m) comment on f, an exported data fn g, an exported schema and enum, a hidden fn")
fn base noteText: String fBody: String fSig: String gBody: String recFields: String -> String
  (str "(module t/a :x [f g Rec Col] :i [(asl-parser/ast :a ast)])\n"
       "; (:m :ref X :do \"" noteText "\")\n"
       "fn f " fSig " -> Int64\n  " fBody "\n\n"
       "fn g -> String\n  \"" gBody "\"\n\n"
       "(schema Rec " recFields ")\n\n"
       "(enum Col (:c red []) (:c green []))\n\n"
       "fn hidden y: Int64 -> Int64\n  (f y)\n")

fn ! rowOf! src: String -> row/Row
  (row/buildRow "ix1" "blobA" "asl/packages/t/src/a.asl" src)

fn plain -> String
  (base "note" "(+ x 1)" "x: Int64" "asl/foo.asn" "(:f a Int64)")

fn ! baseRow! -> row/Row
  (rowOf! (plain))

fn chunkDigest r: row/Row name: String -> String
  (match (listFind (fn [(c row/Chunk)] -> Bool (= c.name name)) r.chunks)
    ((some c) c.digest)
    ((none) "<no chunk>"))

fn chunkNames r: row/Row -> String
  (stringJoin (map (fn [(c row/Chunk)] -> String c.name) r.chunks) " ")

fn ! ifaceBodyKept! -> Bool
  (= (baseRow!).iface (rowOf! (base "note" "(+ x 2)" "x: Int64" "asl/foo.asn" "(:f a Int64)")).iface)

fn ! ifaceBodyEditChangesChunk! -> Bool
  (!= (chunkDigest (baseRow!) "f") (chunkDigest (rowOf! (base "note" "(+ x 2)" "x: Int64" "asl/foo.asn" "(:f a Int64)")) "f"))

fn ! ifaceSigChanges! -> Bool
  (!= (baseRow!).iface (rowOf! (base "note" "(+ x 1)" "x: Int64 z: Int64" "asl/foo.asn" "(:f a Int64)")).iface)

fn ! ifaceFieldChanges! -> Bool
  (!= (baseRow!).iface (rowOf! (base "note" "(+ x 1)" "x: Int64" "asl/foo.asn" "(:f a Int64) (:f b Int64)")).iface)

fn ! ifaceDataFnBodyChanges! -> Bool
  (!= (baseRow!).iface (rowOf! (base "note" "(+ x 1)" "x: Int64" "asl/bar.asn" "(:f a Int64)")).iface)

fn ! hiddenDigestStable! -> Bool
  (= (chunkDigest (baseRow!) "hidden") (chunkDigest (rowOf! (base "note" "(+ x 2)" "x: Int64" "asl/foo.asn" "(:f a Int64)")) "hidden"))

fn strSrc -> String
  (str (plain) "\nfn h -> String\n  \"line one\n; not a comment, column zero\n(not a form)\nline four\"\n\nfn after -> Int64\n  7\n")

fn ! chunkNamesListed! -> Bool
  (= (chunkNames (baseRow!)) "module f g Rec Col hidden")

fn ! metaInDigest! -> Bool
  (!= (chunkDigest (baseRow!) "f") (chunkDigest (rowOf! (base "note2" "(+ x 1)" "x: Int64" "asl/foo.asn" "(:f a Int64)")) "f"))

fn ! plainCommentNotInDigest! -> Bool
  (= (chunkDigest (baseRow!) "g") (chunkDigest (rowOf! (base "note2" "(+ x 1)" "x: Int64" "asl/foo.asn" "(:f a Int64)")) "g"))

fn ! metaNotInIface! -> Bool
  (= (baseRow!).iface (rowOf! (base "note2" "(+ x 1)" "x: Int64" "asl/foo.asn" "(:f a Int64)")).iface)

fn ! stringLineKeepsChunk! -> Bool
  (= (chunkNames (rowOf! (strSrc))) "module f g Rec Col hidden h after")

fn ! stringEditChangesOwnChunk! -> Bool
  (!= (chunkDigest (rowOf! (strSrc)) "h") (chunkDigest (rowOf! (stringReplace (strSrc) "column zero" "column zero!")) "h"))

fn ! stringEditSparesNeighbour! -> Bool
  (= (chunkDigest (rowOf! (strSrc)) "after") (chunkDigest (rowOf! (stringReplace (strSrc) "column zero" "column zero!")) "after"))

fn ! stringSourceParses! -> Bool
  (= (rowOf! (strSrc)).parse "ok")

fn fieldSrc -> String
  (str "(module t/b :x [run] :i [(asl-parser/ast :a ast) (asl-cas/cas :a cas)])\n"
       "fn ! run v: String -> Unit\n"
       "  (do (fileReadString \"tools/fleet/derived.asn\")\n"
       "      (dirList \"asl/packages\")\n"
       "      (shellOut (str \"./bin/asl test \" v) 1000)\n"
       "      (println \"not a path\")\n"
       "      (println \"plainword\")\n"
       "      (println \"http://host/x.asl\")\n"
       "      (spawn (list \"./bin/asl\" \"check\" v))\n"
       "      (spawn (list \"asl\" v \"x\"))\n"
       "      (println \"a\\\\b\")\n"
       "      ())\n")

fn ! headerModule! -> Bool
  (= (rowOf! (fieldSrc)).module "t/b")

fn ! headerImports! -> Bool
  (= (rowOf! (fieldSrc)).imports (list "asl-cas/cas" "asl-parser/ast"))

fn ! headerExports! -> Bool
  (= (rowOf! (fieldSrc)).exports (list "run"))

fn ! literalPathRead! -> Bool
  (listContains? (rowOf! (fieldSrc)).literals "tools/fleet/derived.asn")

fn ! literalDirRead! -> Bool
  (listContains? (rowOf! (fieldSrc)).literals "asl/packages")

fn ! literalSentenceNotRead! -> Bool
  (not (listContains? (rowOf! (fieldSrc)).literals "not a path"))

fn ! literalBareWordNotRead! -> Bool
  (not (listContains? (rowOf! (fieldSrc)).literals "plainword"))

fn ! literalUrlNotRead! -> Bool
  (not (listContains? (rowOf! (fieldSrc)).literals "http://host/x.asl"))

fn ! literalsAreExactlyTheReads! -> Bool
  (= (rowOf! (fieldSrc)).literals (list "./bin/asl" "asl/packages" "tools/fleet/derived.asn"))

fn dataSrc helperValue: String deepValue: String unrelatedValue: String -> String
  (str "(module t/d :x [h] :i [])\nfn h -> Int64\n  (helper)\n\nfn helper -> Int64\n  (+ (deep) " helperValue ")\n\nfn deep -> Int64\n  " deepValue "\n\nfn unrelated -> Int64\n  " unrelatedValue "\n")

fn ! dataRow! helperValue: String deepValue: String unrelatedValue: String -> row/Row
  (row/buildRow "ix1" "blobD" "asl/packages/t/src/d.asl" (dataSrc helperValue deepValue unrelatedValue))

; (:m :ref IDX-ROWS :do "an exported zero-argument fn whose body only calls a private helper is still a value contract: the helper's chunk is part of the interface, directly and through further private fns, and a private fn the body never reaches is not")
fn ! dataHelperChangesIface! -> Bool
  (!= (dataRow! "1" "41" "7").iface (dataRow! "2" "41" "7").iface)

fn ! dataDeepHelperChangesIface! -> Bool
  (!= (dataRow! "1" "41" "7").iface (dataRow! "1" "42" "7").iface)

fn ! dataUnrelatedPrivateKeepsIface! -> Bool
  (= (dataRow! "1" "41" "7").iface (dataRow! "1" "41" "8").iface)

fn ! ifaceTextMatchesRowWithoutData! -> Bool
  (let [(src (str "(module t/n :x [f Rec] :i [])\nfn f x: Int64 -> Int64\n  (+ x 1)\n\n(schema Rec (:f a Int64))\n"))]
    (match (ast/parse src)
      ((err _) false)
      ((ok forms) (= (bytesSha256 (stringToBytes (row/ifaceText forms (mapEmpty)))) (row/buildRow "ix1" "b" "x/n.asl" src).iface))))

fn readsSrc -> String
  (str "(module t/r :x [run] :i [])\n"
       "fn ! run -> Unit\n"
       "  (do (println (list \".asl/mem/x.asn\" \".github/workflows/ci.yml\" \"httpServer.asl\" \"http/route.asn\"))\n"
       "      (println (list \"VERSION\" \"Makefile\" \"lib.rs\" \"Cargo.lock\"))\n"
       "      (println (list \".asl\" \"%s/%s\" \"a b/c\" \"x://y/z.asl\"))\n"
       "      ())\n")

fn ! readsHas! path: String -> Bool
  (listContains? (rowOf! (readsSrc)).literals path)

fn ! literalDotDirRead! -> Bool
  (readsHas! ".asl/mem/x.asn")

fn ! literalDotGithubRead! -> Bool
  (readsHas! ".github/workflows/ci.yml")

fn ! literalHttpNamePrefixRead! -> Bool
  (readsHas! "httpServer.asl")

fn ! literalHttpDirRead! -> Bool
  (readsHas! "http/route.asn")

fn ! literalExtensionlessVersionRead! -> Bool
  (readsHas! "VERSION")

fn ! literalExtensionlessMakefileRead! -> Bool
  (readsHas! "Makefile")

fn ! literalUnlistedExtensionRead! -> Bool
  (readsHas! "lib.rs")

fn ! literalLockExtensionRead! -> Bool
  (readsHas! "Cargo.lock")

fn ! literalBareSuffixNotRead! -> Bool
  (not (readsHas! ".asl"))

fn ! literalSchemeNotRead! -> Bool
  (not (readsHas! "x://y/z.asl"))

fn ! scansFlagged! -> Bool
  (= (rowOf! (fieldSrc)).scans true)

fn ! spawnCheckVerb! -> Bool
  (listContains? (rowOf! (fieldSrc)).spawns "check")

fn ! spawnTestVerb! -> Bool
  (listContains? (rowOf! (fieldSrc)).spawns "test")

fn ! spawnDynamicVerb! -> Bool
  (listContains? (rowOf! (fieldSrc)).spawns ":dynamic")

fn ! plainNoScans! -> Bool
  (= (baseRow!).scans false)

fn ! plainNoSpawns! -> Bool
  (= (baseRow!).spawns (list))

fn ! badParseReported! -> Bool
  (stringStartsWith? (row/buildRow "ix1" "blobBad" "x/y.asl" "(module t/c :x [f]\nfn f -> Int64\n  (+ 1").parse "err ")

fn ! badIfaceIsBlob! -> Bool
  (= (row/buildRow "ix1" "blobBad" "x/y.asl" "(module t/c :x [f]\nfn f -> Int64\n  (+ 1").iface "blobBad")

fn ! badOneChunk! -> Bool
  (= (listLength (row/buildRow "ix1" "blobBad" "x/y.asl" "(module t/c :x [f]\nfn f -> Int64\n  (+ 1").chunks) 1)

fn ! asnParses! -> Bool
  (let [(asn (row/buildRow "ix1" "blobAsn" "x/y.asn" "(:a 1)\n"))]
    (and (= asn.parse "ok") (= asn.kind "asn")))

fn ! textRoundTrips! -> Bool
  (let [(t (row/rowText (baseRow!)))]
    (match (row/rowParse t) ((ok r) (= (row/rowText r) t)) ((err _) false)))

fn ! textChangeIsErr! -> Bool
  (let [(t (row/rowText (baseRow!)))]
    (match (row/rowParse (stringReplace t "asl/packages/t/src/a.asl" "asl/packages/t/src/b.asl")) ((err e) (stringContains? e "sum mismatch")) ((ok _) false)))

fn ! textTruncatedIsErr! -> Bool
  (let [(t (row/rowText (baseRow!)))]
    (match (row/rowParse (stringReplace t "\n(:sum" "(:sum")) ((err _) true) ((ok _) false)))

fn ! textEmptyIsErr! -> Bool
  (match (row/rowParse "") ((err _) true) ((ok _) false))

fn ! storeFirstBuilds! -> Bool
  (let [(root (scratch "first"))
        (_ (rmTree! root))
        (r (st/rowFor! (st/storeAt root "idxA") "0123abcd" "wtOne/asl/a.asl" (plain)))
        (_ (rmTree! root))]
    (match r ((ok g) (and (not g.reused) (= g.row.module "t/a"))) ((err _) false)))

fn ! storeReusedAcrossRoots! -> Bool
  (let [(root (scratch "reuse"))
        (_ (rmTree! root))
        (_ (st/rowFor! (st/storeAt root "idxA") "0123abcd" "wtOne/asl/a.asl" (plain)))
        (second (st/rowFor! (st/storeAt root "idxA") "0123abcd" "wtTwo/other/path/a.asl" "(module junk"))
        (n (countRows! root))
        (_ (rmTree! root))]
    (and (= n 1)
         (match second ((ok g) (and g.reused (= g.row.module "t/a") (= g.row.path "wtOne/asl/a.asl"))) ((err _) false))))

fn ! storeOtherIndexerNotReused! -> Bool
  (let [(root (scratch "other"))
        (_ (rmTree! root))
        (_ (st/rowFor! (st/storeAt root "idxA") "0123abcd" "wtOne/asl/a.asl" (plain)))
        (other (st/rowFor! (st/storeAt root "idxB") "0123abcd" "wtOne/asl/a.asl" (plain)))
        (n (countRows! root))
        (_ (rmTree! root))]
    (and (= n 2)
         (match other ((ok g) (not g.reused)) ((err _) false))))

fn ! storeOtherIndexerGetMisses! -> Bool
  (let [(root (scratch "miss"))
        (_ (rmTree! root))
        (_ (st/rowFor! (st/storeAt root "idxA") "0123abcd" "wtOne/asl/a.asl" (plain)))
        (got (st/rowGet! (st/storeAt root "idxB") "0123abcd" "asl"))
        (_ (rmTree! root))]
    (match got ((ok o) (none? o)) ((err _) false)))

fn ! storeCorruptNamesBlob! -> Bool
  (let [(root (scratch "corrupt"))
        (_ (rmTree! root))
        (a (st/storeAt root "idxA"))
        (_ (st/rowFor! a "0123abcd" "wtOne/asl/a.asl" (plain)))
        (_ (fileWrite (st/rowPath a "0123abcd" "asl") "(:row :v 1 :blob \"0123abcd\""))
        (broken (st/rowGet! a "0123abcd" "asl"))
        (_ (rmTree! root))]
    (match broken ((err e) (stringContains? e "0123abcd")) ((ok _) false)))

fn ! storeKindIsPartOfKey! -> Bool
  (let [(root (scratch "kind"))
        (_ (rmTree! root))
        (a (st/storeAt root "idxA"))
        (_ (st/rowFor! a "0123abcd" "pkg/.gitkeep" ""))
        (second (st/rowFor! a "0123abcd" "pkg/src/empty.asl" ""))
        (n (countRows! root))
        (_ (rmTree! root))]
    (and (= n 2)
         (match second ((ok g) (and (not g.reused) (= g.row.kind "asl"))) ((err _) false))))

fn ! copiedTo! root: String blob: String kind: String indexer: String -> (Result (Option row/Row) String)
  (let [(a (st/storeAt root "idxA"))
        (_ (st/rowFor! a "0123abcd" "wtOne/asl/a.asl" (plain)))
        (text (resultOr (fileReadString (st/rowPath a "0123abcd" "asl")) ""))
        (dest (st/storeAt root indexer))
        (_ (dirCreate (str root "/rows/" (optionOr (stringSlice blob 0 2) blob))))
        (_ (fileWrite (st/rowPath dest blob kind) text))]
    (st/rowGet! dest blob kind))

fn ! storeWrongBlobIsErr! -> Bool
  (let [(root (scratch "wrongBlob"))
        (_ (rmTree! root))
        (got (copiedTo! root "4567ef01" "asl" "idxA"))
        (_ (rmTree! root))]
    (match got ((err e) (stringContains? e "4567ef01")) ((ok _) false)))

fn ! storeWrongIndexerIsErr! -> Bool
  (let [(root (scratch "wrongIndexer"))
        (_ (rmTree! root))
        (got (copiedTo! root "0123abcd" "asl" "idxB"))
        (_ (rmTree! root))]
    (match got ((err e) (stringContains? e "idxB")) ((ok _) false)))

fn ! storeWrongKindIsErr! -> Bool
  (let [(root (scratch "wrongKind"))
        (_ (rmTree! root))
        (got (copiedTo! root "0123abcd" "other" "idxA"))
        (_ (rmTree! root))]
    (match got ((err e) (and (stringContains? e "0123abcd") (stringContains? e "other"))) ((ok _) false)))

fn ! storeStatErrorIsNotMiss! -> Bool
  (let [(root (scratch "statErr"))
        (_ (rmTree! root))
        (_ (dirCreate (str root "/rows")))
        (_ (fileWrite (str root "/rows/01") "a file where the row dir should be"))
        (got (st/rowGet! (st/storeAt root "idxA") "0123abcd" "asl"))
        (_ (rmTree! root))]
    (match got ((err e) (stringContains? e "0123abcd")) ((ok _) false)))

fn ! storeUnsafeKeyRefused! -> Bool
  (match (st/rowGet! (st/storeAt (scratch "unsafe") "idxA") "../x" "asl") ((err e) (stringContains? e "not a safe key")) ((ok _) false))

fn ! indexerIdOrderFree! -> Bool
  (= (st/indexerId "dblob" (list "b2" "b1")) (st/indexerId "dblob" (list "b1" "b2")))

fn ! indexerIdTracksDerived! -> Bool
  (!= (st/indexerId "dblob" (list "b1" "b2")) (st/indexerId "dblob2" (list "b1" "b2")))

fn ! indexerIdTracksClosure! -> Bool
  (!= (st/indexerId "dblob" (list "b1" "b2")) (st/indexerId "dblob" (list "b1" "b3")))

; (:m :ref IDX-ROWS :do "every case is computed before any assert, so one broken claim cannot hide another and each assert message names its own claim")
fn runTests -> Bool
  (let [(r1 (ifaceBodyKept!)) (r2 (ifaceBodyEditChangesChunk!)) (r3 (ifaceSigChanges!)) (r4 (ifaceFieldChanges!))
        (r5 (ifaceDataFnBodyChanges!)) (r6 (hiddenDigestStable!))
        (c1 (chunkNamesListed!)) (c2 (metaInDigest!)) (c3 (plainCommentNotInDigest!)) (c4 (metaNotInIface!))
        (c5 (stringLineKeepsChunk!)) (c6 (stringEditChangesOwnChunk!)) (c7 (stringEditSparesNeighbour!)) (c8 (stringSourceParses!))
        (f1 (headerModule!)) (f2 (headerImports!)) (f3 (headerExports!))
        (f4 (literalPathRead!)) (f5 (literalDirRead!)) (f6 (literalSentenceNotRead!)) (f7 (literalBareWordNotRead!))
        (f8 (literalUrlNotRead!)) (f9 (literalsAreExactlyTheReads!))
        (s1 (scansFlagged!)) (s2 (spawnCheckVerb!)) (s3 (spawnTestVerb!)) (s4 (spawnDynamicVerb!))
        (s5 (plainNoScans!)) (s6 (plainNoSpawns!))
        (b1 (badParseReported!)) (b2 (badIfaceIsBlob!)) (b3 (badOneChunk!)) (b4 (asnParses!))
        (t1 (textRoundTrips!)) (t2 (textChangeIsErr!)) (t3 (textTruncatedIsErr!)) (t4 (textEmptyIsErr!))
        (k1 (storeFirstBuilds!)) (k2 (storeReusedAcrossRoots!)) (k3 (storeOtherIndexerNotReused!)) (k4 (storeOtherIndexerGetMisses!))
        (k5 (storeCorruptNamesBlob!)) (k6 (storeUnsafeKeyRefused!))
        (k7 (indexerIdOrderFree!)) (k8 (indexerIdTracksDerived!)) (k9 (indexerIdTracksClosure!))
        (d1 (dataHelperChangesIface!)) (d2 (dataDeepHelperChangesIface!)) (d3 (dataUnrelatedPrivateKeepsIface!)) (d4 (ifaceTextMatchesRowWithoutData!))
        (g1 (literalDotDirRead!)) (g2 (literalDotGithubRead!)) (g3 (literalHttpNamePrefixRead!)) (g4 (literalHttpDirRead!))
        (g5 (literalExtensionlessVersionRead!)) (g6 (literalExtensionlessMakefileRead!)) (g7 (literalUnlistedExtensionRead!)) (g8 (literalLockExtensionRead!))
        (g9 (literalBareSuffixNotRead!)) (g10 (literalSchemeNotRead!))
        (m1 (storeKindIsPartOfKey!)) (m2 (storeWrongBlobIsErr!)) (m3 (storeWrongIndexerIsErr!)) (m4 (storeWrongKindIsErr!)) (m5 (storeStatErrorIsNotMiss!))]
    (do (assert r1 "iface: a body edit of a non-data exported fn leaves the interface digest unchanged")
        (assert r2 "iface: that body edit does change the fn's own chunk digest")
        (assert r3 "iface: a signature change changes the interface digest")
        (assert r4 "iface: a schema field change changes the interface digest")
        (assert r5 "iface: a body change of an exported zero-argument data fn changes the interface digest")
        (assert r6 "iface: an untouched hidden fn keeps its chunk digest")
        (assert c1 "chunks: one per top-level form, named")
        (assert c2 "chunks: a (:m) comment is in its fn's chunk digest")
        (assert c3 "chunks: a (:m) comment edit leaves the next fn's chunk digest alone")
        (assert c4 "chunks: a (:m) comment edit leaves the interface digest alone")
        (assert c5 "chunks: a ; line at column 0 inside a string literal does not split the chunk")
        (assert c6 "chunks: an edit inside that string changes only its own chunk digest")
        (assert c7 "chunks: the fn after the string keeps its chunk digest")
        (assert c8 "chunks: the string fixture parses ok")
        (assert f1 "header: module name")
        (assert f2 "header: imports sorted")
        (assert f3 "header: exports")
        (assert f4 "literals: a file path read is a literal")
        (assert f5 "literals: a directory path read is a literal")
        (assert f6 "literals: a sentence string is not a literal read")
        (assert f7 "literals: a bare word string without slash or extension is not a literal read")
        (assert f8 "literals: a url is not a literal read")
        (assert f9 "literals: exactly the argv head, the directory and the file, sorted, three in all")
        (assert s1 "scans: a directory listing sets scans")
        (assert s2 "spawns: the verb after asl in an argv list")
        (assert s3 "spawns: the verb in a command string")
        (assert s4 "spawns: a computed verb reads :dynamic")
        (assert s5 "scans: a module without a listing has none")
        (assert s6 "spawns: a module without a spawn has none")
        (assert b1 "fail closed: an unparsable file reports err in parse")
        (assert b2 "fail closed: its interface digest is the blob id")
        (assert b3 "fail closed: it is one whole-file chunk")
        (assert b4 "asn: an ASN file parses with kind asn")
        (assert t1 "row text: round trips")
        (assert t2 "row text: a changed row is a sum mismatch err")
        (assert t3 "row text: a truncated row is an err")
        (assert t4 "row text: empty is an err")
        (assert k1 "store: the first lookup builds the row and is not reused")
        (assert k2 "store: the same blob from a second worktree path yields one row file and reused true")
        (assert k3 "store: a row written under indexer A is not returned under indexer B")
        (assert k4 "store: a get under indexer B finds no row written under indexer A")
        (assert k5 "store: a corrupt row is an err naming the blob")
        (assert k6 "store: an unsafe blob key is refused")
        (assert k7 "indexer id: independent of closure blob order")
        (assert k8 "indexer id: changes with the derived.asn blob")
        (assert k9 "indexer id: changes with the closure blobs")
        (assert d1 "iface: a change of the private helper a data fn calls changes the interface digest")
        (assert d2 "iface: a change of a private fn two calls away changes the interface digest")
        (assert d3 "iface: a private fn the data fn never reaches leaves the interface digest unchanged")
        (assert d4 "iface: the shared canonical text with no data values hashes to the row interface for a module without data fns")
        (assert g1 "literals: a .asl/ dot-directory path is a read")
        (assert g2 "literals: a .github/ path is a read")
        (assert g3 "literals: a file named with an http prefix is a read")
        (assert g4 "literals: a path under a directory named http is a read")
        (assert g5 "literals: an extensionless VERSION is a read")
        (assert g6 "literals: an extensionless Makefile is a read")
        (assert g7 "literals: a file with an unlisted extension (lib.rs) is a read")
        (assert g8 "literals: Cargo.lock is a read")
        (assert g9 "literals: a bare .asl suffix is not a read")
        (assert g10 "literals: a scheme url is not a read")
        (assert m1 "store: the same empty blob at a .gitkeep and at an .asl is two rows, the second of kind asl")
        (assert m2 "store: a row file copied to another blob's path is an err naming that blob")
        (assert m3 "store: a row file copied under another indexer's path is an err naming that indexer")
        (assert m4 "store: a row file copied under another kind's path is an err naming blob and kind")
        (assert m5 "store: a stat error that is not a missing file is an err naming the blob, not a miss")
        true))
