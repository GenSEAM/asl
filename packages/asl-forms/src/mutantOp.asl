(module asl-forms/mutantOp
  :x [mutantStep! mutantRecover!]
  :i [(asl-forms/kernel :a k) (asl-forms/vfs :a v) (asl-forms/delegate :a d) (asl-forms/edit :a e)])

; (:m :ref MUTANT-OP :do "writers left the forms to apply and revert a mutant by hand (sed); (:mutant :file F :old A :new B :run CMD) applies it to the disk file, runs CMD through the bounded runner, restores the original bytes and reports the exit code and the executed asserts; a journal in the vfs dir lets the next forms call restore a mutant a crash left behind")
(schema Journal (:f pid Int64) (:f path String))

fn head id: Int64 -> String
  (str "  (:step :id " (stringFromInt64 id) " :op \"mutant\"")

fn q s: String -> String
  (str "\"" (k/escapeAsnVal s) "\"")

fn fail id: Int64 code: String message: String -> k/EditOutcome
  (k/EditOutcome :lines (list (str (head id) " :status \"rejected\" :error-code \":" code "\" :message " (q message) ")")) :errCount 1)

fn journalPath dir: String -> String
  (k/joinPath dir "mutant.journal")

fn originalPath dir: String -> String
  (k/joinPath dir "mutant.orig")

fn logPath dir: String -> String
  (k/joinPath dir "mutant.log")

fn flag kw: (Map String String) key: String -> Bool
  (let [(v (k/lstripColons (stringLower (optionOr (mapGet kw key) ""))))]
    (or (= v "true") (= v "1")))

fn parseJournal text: String -> (Option Journal)
  (let [(lines (stringSplit text "\n"))
        (pid (stringToInt64 (optionOr (listHead lines) "")))
        (path (optionOr (listGet lines 1) ""))]
    (match pid
      ((some p) (if (stringEmpty? path) (none) (some (Journal :pid p :path path))))
      ((none) (none))))

fn liveOther? pid: Int64 -> Bool
  (and (!= pid (procSelf)) (resultOr (procAlive? pid) false))

fn recoverFailed message: String -> String
  (str "(:mutantRecover :status \"failed\" :message " (q message) ")")

fn restore! dir: String j: Journal -> String
  (match (fileReadBytes (originalPath dir))
    ((err e) (recoverFailed (str "original bytes unreadable: " e)))
    ((ok bytes)
      (match (fileWrite j.path bytes)
        ((err e) (recoverFailed (str "restore of " j.path " failed: " e)))
        ((ok _) (do (pathRemove (journalPath dir)) (pathRemove (originalPath dir)) (str "(:mutantRecover :status \"restored\" :file " (q j.path) ")"))))))

fn ! mutantRecover! dir: String -> String
  (if (not (fileExists? (journalPath dir)))
    ""
    (match (fileReadString (journalPath dir))
      ((err e) (recoverFailed (str "journal unreadable: " e)))
      ((ok text)
        (match (parseJournal text)
          ((none) (recoverFailed "journal malformed; remove it by hand"))
          ((some j) (if (liveOther? j.pid) "" (restore! dir j)))))))

fn assertCounts out: String -> (Pair Int64 Int64)
  (fold (fn [(acc (Pair Int64 Int64)) (line String)] -> (Pair Int64 Int64)
          (match (stringIndexOf line " assertion(s) executed (")
            ((none) acc)
            ((some i)
              (let [(pre (optionOr (stringSlice line 0 i) ""))
                    (post (optionOr (stringSlice line (+ i 24) (stringLength line)) ""))
                    (words (stringSplit pre " "))
                    (ex (optionOr (stringToInt64 (optionOr (listGet words (- (listLength words) 1)) "")) 0))
                    (pa (optionOr (stringToInt64 (optionOr (listHead (stringSplit post " ")) "")) 0))]
                (pair (+ (pairFirst acc) ex) (+ (pairSecond acc) pa))))))
        (pair 0 0) (stringLines out))

fn sameBytes? path: String text: String -> Bool
  (match (fileReadString path) ((ok t) (= t text)) ((err _) false))

fn ! runMutated! root: String dir: String wallText: String argv: (List String) -> d/Spawned
  (let [(ctx (d/contextFromEnv! root (resultOr (realPath ".") ".")))
        (log (logPath dir))
        (_ (pathRemove log))
        (a (listAppend (list (k/joinPath ctx.binDir "asl") "run-bounded" "--wall" wallText "--log" log "--") argv))]
    (d/spawnRun a (some root) (mapEmpty) (+ (optionOr (stringToInt64 wallText) 0) 60)))

fn ! report id: Int64 rel: String sp: d/Spawned dir: String -> k/EditOutcome
  (let [(out (resultOr (fileReadString (logPath dir)) ""))
        (counts (assertCounts out))
        (tail (if (> (stringLength out) 400) (optionOr (stringSlice out (- (stringLength out) 400) (stringLength out)) "") out))]
    (if (stringEmpty? sp.failure)
      (k/EditOutcome :lines (list (str (head id) " :status \"ok\" :file " (q rel) " :exitCode " (stringFromInt64 sp.code) " :executed " (stringFromInt64 (pairFirst counts)) " :passed " (stringFromInt64 (pairSecond counts)) " :reverted true :bounded " (q (d/pyStrip sp.out)) " :tail " (q tail) ")")) :errCount 0)
      (fail id "ERR_EXEC_FAILED" (str sp.failure "; the file is reverted"))))

fn ! applied! root: String dir: String id: Int64 path: String rel: String orig: Bytes text: String mutated: String wallText: String argv: (List String) -> k/EditOutcome
  (let [(w1 (fileWrite (originalPath dir) orig))
        (w2 (if (ok? w1) (fileWrite (journalPath dir) (str (stringFromInt64 (procSelf)) "\n" path "\n")) w1))
        (w3 (if (ok? w2) (fileWrite path mutated) w2))]
    (if (not (ok? w3))
      (do (fileWrite path orig) (pathRemove (journalPath dir)) (pathRemove (originalPath dir)) (fail id "ERR_MUTANT_APPLY" "the mutant could not be written; the file is as it was"))
      (let [(sp (runMutated! root dir wallText argv))
            (back (fileWrite path orig))]
        (if (and (ok? back) (sameBytes? path text))
          (do (pathRemove (journalPath dir)) (pathRemove (originalPath dir)) (report id rel sp dir))
          (fail id "ERR_MUTANT_REVERT" (str "the file " rel " did not return to its original bytes; the journal is kept and the next forms call restores it"))))))

fn ! mutantOn! root: String dir: String id: Int64 kw: (Map String String) path: String old: String new: String argv: (List String) wallText: String -> k/EditOutcome
  (let [(rel (k/relToRoot root path))
        (all (flag kw "all"))]
    (match (fileReadBytes path)
      ((err e) (fail id "ERR_READ_FAILED" e))
      ((ok orig)
        (match (fileReadString path)
          ((err e) (fail id "ERR_READ_FAILED" e))
          ((ok text)
            (let [(n (- (listLength (stringSplit text old)) 1))]
              (cond
                ((= n 0) (fail id "ERR_NO_MATCH" (str ":old is not in " rel "; nothing was run")))
                ((and (> n 1) (not all)) (fail id "ERR_AMBIGUOUS" (str ":old matches " (stringFromInt64 n) " times in " rel "; widen it or pass :all true")))
                (else (applied! root dir id path rel orig text (stringReplace text old new) wallText argv)))))))))

fn ! mutantIn! root: String dir: String id: Int64 kw: (Map String String) -> k/EditOutcome
  (let [(raw (k/kwOr kw "file" ""))
        (cmd (k/kwOr kw "run" ""))
        (wallText (k/kwOr kw "wall" "600"))
        (oldF (e/textArg! root kw "oldFile" "old" ""))
        (newF (e/textArg! root kw "newFile" "new" ""))
        (res (if (stringEmpty? raw) (pair "" "") (k/resolveEditTarget! root raw)))
        (argv (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit cmd " ")))
        (_ (mutantRecover! dir))]
    (cond
      ((stringEmpty? raw) (fail id "ERR_MISSING_ARG" "mutant needs :file"))
      ((not (stringEmpty? (pairSecond oldF))) (fail id "ERR_TEXT_FILE" (pairSecond oldF)))
      ((not (stringEmpty? (pairSecond newF))) (fail id "ERR_TEXT_FILE" (pairSecond newF)))
      ((stringEmpty? (pairFirst oldF)) (fail id "ERR_MISSING_ARG" "mutant needs :old or :oldFile"))
      ((listEmpty? argv) (fail id "ERR_MISSING_ARG" "mutant needs :run \"cmd arg ...\" (words split on spaces, no shell)"))
      ((<= (optionOr (stringToInt64 wallText) 0) 0) (fail id "ERR_BAD_ARG" ":wall is whole seconds above zero"))
      ((not (stringEmpty? (pairSecond res))) (fail id "ERR_BOUNDARY_VIOLATION" (pairSecond res)))
      ((not (k/isFile! (pairFirst res))) (fail id "ERR_FILE_NOT_FOUND" (str "File not found: " raw)))
      ((fileExists? (journalPath dir)) (fail id "ERR_MUTANT_BUSY" "another mutant of this workspace is running; wait for it or let the next call restore it"))
      (else (mutantOn! root dir id kw (pairFirst res) (pairFirst oldF) (pairFirst newF) argv wallText))))

fn ! mutantStep! root: String id: Int64 kw: (Map String String) -> k/EditOutcome
  (match (v/vfsContext! root)
    ((err e) (fail id "ERR_MUTANT_STORE" e))
    ((ok vs) (mutantIn! root vs.dir id kw)))
