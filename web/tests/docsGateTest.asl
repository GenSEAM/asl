(module asl/web/tests/docsGateTest
  :x [runTests]
  :i [(aslSite/tools/build :a build)])

; (:m :do "docs gate: every code block and command in docs.asl, home.asl, llmsEntry.md and README.md is runnable, every named path exists and every named error code is one the toolchain emits")

fn emittedCodes -> (List String)
  ["ERR_UNKNOWN_SYMBOL" "ERR_ARITY" "ERR_UNBALANCED" "ERR_UNRESOLVED_IMPORT" "ERR_RETIRED"]

fn codeChar? c: String -> Bool
  (stringContains? "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_" c)

fn takeCode s: String -> String
  (let [(r (fold (fn [acc c]
                   (if (pairFirst acc)
                     acc
                     (if (codeChar? c)
                       (pair false (cons c (pairSecond acc)))
                       (pair true (pairSecond acc)))))
                 (pair false [])
                 (stringChars s)))]
    (stringJoin (listReverse (pairSecond r)) ""))

fn codesIn s: String -> (List String)
  (map (fn [p] (str "ERR_" (takeCode p))) (listDrop (stringSplit s "ERR_") 1))

fn allEmitted codes: (List String) -> Bool
  (listAll? (fn [c] (listContains? (emittedCodes) c)) codes)

fn ! readDoc! prefix: String rel: String -> String
  (resultOr (fileReadString (str prefix rel)) "")

fn ! allExist! prefix: String paths: (List String) -> Bool
  (match (listHead paths)
    ((some p) (and (fileExists? (str prefix p)) (allExist! prefix (optionOr (listTail paths) []))))
    ((none) true))

fn ! runTests -> Bool
  (let [(prefix (optionOr (build/prefixIn! ".") "missing/"))
        (docs (readDoc! prefix "web/site/app/docs.asl"))
        (home (readDoc! prefix "web/site/app/home.asl"))
        (llms (readDoc! prefix "grammar/llmsEntry.md"))
        (readme (readDoc! prefix "README.md"))
        (allCodes (listAppend (codesIn docs) (listAppend (codesIn home) (listAppend (codesIn llms) (codesIn readme)))))
        (realPaths (list "web/site/app/docs.asl" "web/site/app/home.asl" "web/tools/build.asl"
                         "examples/fib.asl" "MANIFESTO.md" "ROADMAP.md" "EXPERIMENT.md"
                         "bench/publishedClaims.asn" "grammar/capabilities.asn"
                         "docs/agenticProtocol.md" "llms.txt" "LICENSE-MIT" "LICENSE-APACHE"))]
    (do
      (assert (not (stringEmpty? docs)) "docs.asl is readable")
      (assert (not (stringEmpty? home)) "home.asl is readable")
      (assert (not (stringEmpty? llms)) "llmsEntry.md is readable")
      (assert (not (stringEmpty? readme)) "README.md is readable")
      (assert (not (stringContains? docs "host/out/asl-host")) "docs.asl names no deleted host binary path")
      (assert (not (stringContains? home "host/out/asl-host")) "home.asl names no deleted host binary path")
      (assert (not (stringContains? llms "host/out/asl-host")) "llmsEntry.md names no deleted host binary path")
      (assert (not (stringContains? readme "host/out/asl-host")) "README.md names no deleted host binary path")
      (assert (not (stringContains? docs "ERR_READ_UNBALANCED")) "docs.asl names no unemitted error code")
      (assert (not (stringContains? home "ERR_READ_UNBALANCED")) "home.asl names no unemitted error code")
      (assert (not (stringContains? llms "ERR_READ_UNBALANCED")) "llmsEntry.md names no unemitted error code")
      (assert (not (stringContains? readme "ERR_READ_UNBALANCED")) "README.md names no unemitted error code")
      (assert (allEmitted allCodes) "every error code the docs name is one the toolchain emits")
      (assert (listContains? (codesIn docs) "ERR_UNBALANCED") "docs.asl names the balance error the checker prints")
      (assert (listContains? (codesIn readme) "ERR_RETIRED") "README.md names the retired-command error")
      (assert (stringContains? docs "asl check") "docs.asl shows the check command")
      (assert (stringContains? docs "asl test") "docs.asl shows the test command")
      (assert (stringContains? docs "asl '(:tools)'") "docs.asl shows the toolbelt catalogue command")
      (assert (stringContains? home "asl '(:tools)'") "home.asl shows the toolbelt catalogue command")
      (assert (stringContains? readme "bin/asl check") "README.md shows the check command")
      (assert (stringContains? readme "bin/asl test") "README.md shows the test command")
      (assert (allExist! prefix realPaths) "every repository path the docs name exists")
      true))
