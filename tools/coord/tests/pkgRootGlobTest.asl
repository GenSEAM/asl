(module asl-tools/coord/tests/pkgRootGlobTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd)])

; (:m :ref COND-OWNS-DOC :do "a glob package segment names no package: pkgRootOf answers empty, so docOwns adds no glob doc.asn path to owns, while a real package path still answers its root")
fn ! testGlob -> Bool
  (do (assert (stringEmpty? (cd/pkgRootOf "asl/packages/*/src/a.asl")) "a glob package segment answers no root")
      (assert (stringEmpty? (cd/pkgRootOf "asl/packages/*/doc.asn")) "a glob package segment answers no root for a doc path")
      (assert (stringEmpty? (cd/pkgRootOf "asl/packages/*")) "a bare glob package answers no root")
      (assert (= (cd/pkgRootOf "asl/packages/asl-text/src/a.asl") "asl/packages/asl-text") "a real package still answers its root")
      (assert (= (cd/pkgRootOf "asl/packages/asl-text/") "asl/packages/asl-text") "a whole-package path answers its root")
      (assert (stringEmpty? (cd/pkgRootOf "asl/packages/")) "the packages dir itself answers no root")
      (assert (stringEmpty? (cd/pkgRootOf "asl/tools/x/src/a.asl")) "a path outside asl/packages answers no root")
      (assert (not (listContains? (cd/docOwns (list "asl/packages/*/src/a.asl")) "asl/packages/*/doc.asn")) "a glob package path adds no glob doc.asn to owns")
      (assert (listContains? (cd/docOwns (list "asl/packages/asl-text/src/a.asl")) "asl/packages/asl-text/doc.asn") "a real package path still adds its doc.asn")
      true)

fn ! runTests -> Bool
  (do (assert (testGlob) "pkgRootOf and glob package segments")
      true)
