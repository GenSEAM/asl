(module asl-target-py/tests/hostToolsPyTest
  :x [runTests]
  :i [(asl-target-py/main :a py) (asl-ir/types :a ty)])

fn lockPath -> String
  "asl/packages/asl-target-py/tests/hostTools.lock.asn"

fn fixture name: String -> String
  (str "asl/packages/asl-target-js/tests/fixtures/" name ".asl")

fn ! runTests -> Bool
  (let [(lock (resultOr (fileReadString (lockPath)) ""))
        (absent (py/compileEntry! (fixture "needsFile")))]
    (do
      (assert (not (stringEmpty? lock)) "host tools lock exists")
      (assert (stringContains? lock ":checkedOn") "lock records the check date")
      (assert (stringContains? lock ":hostTools") "lock lists the host tools")
      (assert (match absent ((ok _) false) ((err ds) (listAny? (fn [(d ty/IrDiag)] -> Bool (= d.code "ERR_CAPABILITY_ABSENT")) ds))) "a host-tool program does not compile to python")
      true))
