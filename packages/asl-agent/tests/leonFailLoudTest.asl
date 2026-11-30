(module aslAgent/tests/leonFailLoudTest
  :x [runTests]
  :i [(aslAgent/core :a c) (aslAgent/gitOps :a go) (aslAgent/journal :a jr) (aslAgent/runLoop :a rl) (aslAgent/loopState :a s)
      (aslHarness/tests/agentLoopRecorderKit :a rk) (aslAgent/tests/gitInitKit :a gk)])

; (:m :ref LEON-FAILLOUD :do "a git status failure is an err, an ok run with it ends on an unavailable verdict, a signal row always has a name, and the session journal lists its prompt sections with byte sizes")
fn sumBytes xs: (List (Pair String Int64)) -> Int64
  (fold (fn [acc pr] (+ acc (pairSecond pr))) 0 xs)

fn ! runTests -> Bool
  (let [plain (str "/tmp/leonFailLoudNoGit-" (stringFromInt64 (procSelf)))
        madeP (dirCreate plain)
        wroteP (fileWrite (str plain "/a.txt") "x\n")
        failed (go/changedOwnedFiles! (list "a.txt") plain none)
        gitRoot (rk/freshRecorderRoot! "failLoudGit")
        wroteG (fileWrite (str gitRoot "/subject.txt") "one\n")
        inited (gk/initGitRepo! gitRoot "t" "t@example.invalid")
        changedW (fileWrite (str gitRoot "/subject.txt") "two\n")
        changed (go/changedOwnedFiles! (list "subject.txt") gitRoot none)
        unavailable (rl/gitFailVerdict "ok" (some "git status exited 128: not a git repository") none)
        keptFail (rl/gitFailVerdict "failed" (some "boom") none)
        clean (rl/gitFailVerdict "ok" none none)
        prompt "(:layer :id evidence (:a b))\n(:layer :id values (:c d))\n(:batch :example\n  (:x y))\n(:base \"abc\")"
        secs (jr/promptSections prompt)
        row (jr/promptRow prompt)
        run (rk/runRecordedAgentLoopWithReplies! gitRoot "failLoudRun" (list "(:step :op \"edit\" :file \"subject.txt\" :old \"two\" :new \"three\")" "(:done)") (list "subject.txt") "edit subject" 3 8000)
        _clean (ok? (pathRemove plain))
        _clean2 (ok? (pathRemove gitRoot))]
    (do
      (assert (ok? madeP) "the non-git scratch directory exists")
      (assert (match failed ((err e) (and (stringContains? e "git status exited") (stringContains? e "128"))) ((ok _) false)) "git status in a directory that is no repository is an err naming the exit, not an empty list")
      (assert (match changed ((ok l) (= l (list "subject.txt"))) ((err _) false)) "control: in a repository the changed owned file is listed")
      (assert (match unavailable ((some v) (and (= v.verdict "unavailable") (stringContains? (c/firstOf v.reasons) "git status exited 128"))) ((none) false)) "an ok run with a git failure ends on an unavailable verdict naming the git error")
      (assert (none? keptFail) "a run that is not ok keeps its own status when git fails")
      (assert (none? clean) "control: no git failure leaves the verdict to the spec check")
      (assert (stringContains? (rl/signalRow 4 "" "why") ":signal :unnamedSignal :reason \"why\"") "an empty signal name is the named defect, never a bare (:signal :)")
      (assert (stringContains? (rl/signalRow 4 "noChange" "why") "(:turn 4 :signal :noChange :reason \"why\")") "control: a named signal keeps its name")
      (assert (= (listLength secs) 4) "evidence, values, batch and base are four sections")
      (assert (= (sumBytes secs) (+ (stringLength prompt) 1)) "section sizes cover every line with its newline")
      (assert (= (optionOr (listHead (filter (fn [pr] (= (pairFirst pr) "batch")) secs)) (pair "" 0)) (pair "batch" 27)) "an indented continuation line belongs to the section above")
      (assert (stringContains? row "(:prompt :bytes 96 :sections ((:section :id \"evidence\" :bytes 29)") "the prompt row names the total and the first section")
      (assert (stringContains? run.journal "(:prompt :bytes ") "a live session journals its prompt row")
      (assert (and (stringContains? run.journal "(:section :id \"evidence\" :bytes ") (stringContains? run.journal "(:section :id \"values\" :bytes ")) "the journaled sections include the evidence and values layers")
      true))
