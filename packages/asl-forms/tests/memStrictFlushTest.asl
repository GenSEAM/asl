(module asl-forms/tests/memStrictFlushTest
  :x [runTests]
  :i [(asl-forms/kernel :a k) (asl-forms/vfs :a v) (asl-forms/edit :a e)])

fn stub -> e/Checkers
  (e/Checkers :aslCheck (fn [(p String) (after String) (before (Option String))] -> e/SyntaxResult (e/SyntaxResult :status "ok" :message "" :before "" :host ""))
              :foreignCheck (fn [(p String) (c String)] -> e/SyntaxResult (e/SyntaxResult :status "skipped" :message "" :before "" :host "")))

fn ! flushOf! vs: v/Vfs target: String -> k/EditOutcome
  (e/flushCheckedStep! vs (stub) (list) 1 (mapSet (mapEmpty) "file" target) (list))

fn ! onDisk target: String -> String
  (resultOr (fileReadString target) "<absent>")

fn ! runTests -> Bool
  (let [(dir (str (resultOr (realPath "/tmp") "/tmp") "/memStrictFlushTest" (stringFromInt64 (procSelf)) "_" (stringFromInt64 (nowNs))))
        (memDir (str dir "/.asl/mem"))
        (vdir (str dir "/.asl/vfs"))
        (mk (and (ok? (dirCreate memDir)) (ok? (dirCreate vdir))))
        (legacy "(:u :id L1 :do \"x\" :f a.b.c)\n")
        (path (str memDir "/w.asn"))
        (wr (fileWrite path legacy))
        (vs (v/vfsAt dir vdir "memStrictFlushTest"))
        (stBad (v/stage! vs path (str legacy "(:u :id N1 :do \"y\" :f x.y.z)\n")))
        (outBad (flushOf! vs path))
        (linesBad (stringJoin outBad.lines "\n"))
        (diskBad (onDisk path))
        (stOk (v/stage! vs path (str legacy "(:u :id N2 :do \"y\" :f \"x.y.z\")\n")))
        (outOk (flushOf! vs path))
        (diskOk (onDisk path))
        (txt (str dir "/note.txt"))
        (stTxt (v/stage! vs txt "(:u :id N3 :f a.b.c)\n"))
        (outTxt (flushOf! vs txt))]
    (do
      (assert (and mk (ok? wr) (ok? stBad) (ok? stOk) (ok? stTxt)) "fixture directories, ledger and staged texts exist")
      (assert (and (= outBad.errCount 1) (stringContains? linesBad "ERR_CHECK") (stringContains? linesBad ":strictRow \"N1\"") (stringContains? linesBad "x.y.z") (stringContains? linesBad "quote it as"))
              (str "flush of a ledger with a new non-strict row is refused naming row, token and fix: " linesBad))
      (assert (= diskBad legacy) "the refused flush wrote nothing")
      (assert (and (= outOk.errCount 0) (stringContains? diskOk "N2") (stringContains? diskOk "L1"))
              "a strict new row flushes although a legacy non-strict row (unchanged) is already on disk")
      (assert (and (= outTxt.errCount 0) (stringContains? (onDisk txt) "a.b.c")) "a non-ledger file is not strict-checked")
      true))
