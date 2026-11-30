(module asl-forms/tests/queryMemTest
  :x [runTests]
  :i [(asl-forms/search :a s)
      (asl-forms/kernel :a k)
      (asl-proc/gitFixture :a fr)])

fn countIn hay: String needle: String -> Int64
  (- (listLength (stringSplit hay needle)) 1)

fn okUnit r: (Result Unit String) -> Bool
  (match r ((ok _) true) ((err _) false))

fn okStr r: (Result String String) -> Bool
  (match r ((ok _) true) ((err _) false))

fn ensureDir! p: String -> Bool
  (if (k/isDir! p) true (okUnit (dirCreate p)))

fn mkdirs! paths: (List String) -> Bool
  (fold (fn [(ok Bool) (p String)] -> Bool (and ok (ensureDir! p))) true paths)

fn writeFile! path: String text: String -> Bool
  (okUnit (fileWrite path text))

fn scratchRoot tag: String -> String
  (let [(base (resultOr (realPath ".") "."))]
    (k/joinPath (k/joinPath base "tmp")
                (str "queryMemTest-" tag "-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (nowNs)))))

fn ctxOf root: String -> s/KnowCtx
  (s/KnowCtx :ws (resultOr (realPath root) root) :toolRoot "" :binDir "" :vfsDir "" :toolsFile "" :home "")

fn textKw token: String -> (Map String String)
  (mapSet (mapSet (mapEmpty) "text" token) "in" "text")

fn testFallbackMemRow -> Bool
  (let [(root (scratchRoot "fallback"))
        (memDir (k/joinPath (k/joinPath (k/joinPath root ".asl") "mem") "work"))
        (row (k/joinPath memDir "row.md"))
        (token "queryMemTokenFallback42")]
    (do
      (assert (ensureDir! "tmp") "tmp dir exists")
      (assert (mkdirs! (list root (k/joinPath root ".asl") (k/joinPath (k/joinPath root ".asl") "mem") memDir)) "fallback scratch dirs created")
      (assert (writeFile! row (str token "\n")) "fallback mem row written")
      (let [(out (s/queryStep! (ctxOf root) 1 (textKw token) (list)))
            (line (optionOr (listHead out.lines) ""))]
        (do
          (assert (= out.errCount 0) "fallback query succeeds")
          (assert (stringContains? line ":memory") "fallback mem row is labeled :memory")
          (assert (stringContains? line token) "fallback mem row is found")
          (assert (= (countIn line token) 1) "fallback mem row is found once, not duplicated by the workspace walk")
          true))))

fn testGitIgnoredMemRow -> Bool
  (let [(root (scratchRoot "ignored"))
        (memDir (k/joinPath (k/joinPath (k/joinPath root ".asl") "mem") "work"))
        (row (k/joinPath memDir "row.md"))
        (token "queryMemTokenIgnored42")]
    (do
      (assert (ensureDir! "tmp") "tmp dir exists")
      (assert (okStr (fr/initContained! root)) "scratch git repo initialized")
      (assert (mkdirs! (list (k/joinPath root ".asl") (k/joinPath (k/joinPath root ".asl") "mem") memDir)) "scratch dirs created")
      (assert (writeFile! (k/joinPath root ".gitignore") ".asl/mem/work/\n") "gitignore written")
      (assert (writeFile! row (str token "\n")) "ignored mem row written")
      (let [(out (s/queryStep! (ctxOf root) 1 (textKw token) (list)))
            (line (optionOr (listHead out.lines) ""))]
        (do
          (assert (= out.errCount 0) "git query succeeds")
          (assert (stringContains? line ":memory") "ignored mem row is labeled :memory")
          (assert (stringContains? line token) "ignored mem row is found")
          (assert (stringContains? line ".asl/mem/work/row.md") "ignored mem hit carries path:line")
          true))))

fn testTrackedMemRowOnce -> Bool
  (let [(root (scratchRoot "tracked"))
        (memDir (k/joinPath (k/joinPath root ".asl") "mem"))
        (row (k/joinPath memDir "tracked.md"))
        (token "queryMemTokenTracked77")
        (verb "add")]
    (do
      (assert (ensureDir! "tmp") "tmp dir exists")
      (assert (okStr (fr/initContained! root)) "scratch git repo initialized")
      (assert (mkdirs! (list (k/joinPath root ".asl") memDir)) "scratch dirs created")
      (assert (writeFile! row (str token "\n")) "tracked mem row written")
      (assert (okStr (fr/gitWrite! root (list verb ".asl/mem/tracked.md") (none))) "tracked mem row added")
      (let [(out (s/queryStep! (ctxOf root) 1 (textKw token) (list)))
            (line (optionOr (listHead out.lines) ""))]
        (do
          (assert (= out.errCount 0) "tracked query succeeds")
          (assert (stringContains? line ":memory") "tracked mem row is labeled :memory")
          (assert (stringContains? line token) "tracked mem row is found")
          (assert (= (countIn line token) 1) "tracked mem row is found once, not duplicated by the mem walk")
          true))))

fn runTests -> Bool
  (do
    (assert (testFallbackMemRow) "fallback mem row test")
    (assert (testGitIgnoredMemRow) "git ignored mem row test")
    (assert (testTrackedMemRowOnce) "tracked mem row appears once")
    true)
