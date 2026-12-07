; (:m :ref LEON-READSTREAK-PIN :do "repeated query ops pin to the kept turn and count toward rereadCount, rereadCap refuses further reads/queries with ERR_REREAD_CAP before streak 12 and resets on edit, checkpointForm carries the last red gate when readIntent is empty, and ERR_NATIVE_STALE fails the stage loudly on turn 1 without burning reads")
(module aslAgent/tests/readStreakPinTest
  :x [runTests]
  :i [(aslAgent/core :a c) (aslAgent/context :a ctx) (aslAgent/readPolicy :a rdp) (aslAgent/main :a m) (asl-json/json :a j)
      (aslHarness/tests/agentLoopRecorderKit :a rk) (aslAgent/tests/gitInitKit :a gk)])

fn queryReceipt -> String
  "(:receipt :id \"q1\" :op \"gitLog\" :status :ok :out \"commit 1111111111111111111111111111111111111111 Author: test <t@example.invalid> Date: 2026-12-06 subject: long enough gitLog output to exceed 160 chars for queryFragment\")"

fn keptTurn turn: Int64 got: String -> j/Json
  (j/jobj (list (pair "turn" (j/jint turn)) (pair "sent" (j/jstr "Task: check")) (pair "got" (j/jstr got))
    (pair "rendered" (j/jstr (c/escapeAsn got))) (pair "ops" (j/jstr "gitLog")) (pair "files" (j/jstr "")) (pair "gates" (j/jstr "")) (pair "wrote" (j/jstr "0"))))

fn ! runWithReplies! tag: String cfg: String replies: (List String) -> (Pair String String)
  (let [root (rk/freshRecorderRoot! tag)
        _s (fileWrite (str root "/subject.txt") "alpha one\nbeta two\ngamma three\ndelta four\nepsilon five\nzeta six\n")
        _c (fileWrite (str root "/.asl.config.asn") cfg)
        _g (gk/initGitRepoWith! root "lrp" "lrp@example.invalid" (list "subject.txt"))
        fixtureDir (str root "/tests/fixtures/agentLoop/mvp")
        _d (dirCreate fixtureDir)
        _f (fileWrite (str fixtureDir "/lrp" tag ".asn") (rk/scriptFixtureTextFromReplies! (str "lrp" tag) replies))
        form (str "(:agent :task \"fix subject\" :backend \"script/lrp" tag "\" :root \"" (c/escapeAsn root)
               "\" :mode \"scout\" :owns (\"subject.txt\") :budget 40 :contextTokens 8000)")
        repoRoot (resultOr (realPath ".") ".")
        rootDir (match (envGet "ASL_ROOT_DIR") ((some r) (if (stringEmpty? r) repoRoot r)) ((none) repoRoot))
        res (m/mainWithRoots (list form) repoRoot rootDir)
        journalDir (str root "/.asl/run/agentLoop")
        journalName (optionOr (listHead (filter (fn [n] (stringEndsWith? n ".journal")) (resultOr (dirList journalDir) (list)))) "")
        journal (resultOr (fileReadString (str journalDir "/" journalName)) "")
        _rm (pathRemove root)]
    (pair journal res.stdout))

fn ! runWithToolRoot! tag: String replies: (List String) -> (Pair String String)
  (let [root (rk/freshRecorderRoot! tag)
        toolRoot (str root "-toolroot")
        _tb (dirCreate (str toolRoot "/bin"))
        _tg (dirCreate (str toolRoot "/asl"))
        _tln (processRun (str "ln -s " (resultOr (realPath "asl/grammar") "asl/grammar") " " toolRoot "/asl/grammar"))
        _tpln (processRun (str "ln -s " (resultOr (realPath "asl/packages") "asl/packages") " " toolRoot "/asl/packages"))
        _asl (fileWrite (str toolRoot "/bin/asl") "#!/bin/sh\necho '(:asl :status :failed :error ERR_NATIVE_STALE :message \"stale\")'\nexit 2\n")
        _chmod (processRun (str "chmod +x " toolRoot "/bin/asl"))
        _s (fileWrite (str root "/subject.txt") "alpha one\nbeta two\n")
        _c (fileWrite (str root "/.asl.config.asn") "(:aslConfig :agentLoop (:specCheck false :baseline false :readStreakEscalate 12))")
        _g (gk/initGitRepoWith! root "lrp" "lrp@example.invalid" (list "subject.txt"))
        fixtureDir (str root "/tests/fixtures/agentLoop/mvp")
        _d (dirCreate fixtureDir)
        _f (fileWrite (str fixtureDir "/lrp" tag ".asn") (rk/scriptFixtureTextFromReplies! (str "lrp" tag) replies))
        form (str "(:agent :task \"fix subject\" :backend \"script/lrp" tag "\" :root \"" (c/escapeAsn root)
               "\" :toolRoot \"" (c/escapeAsn toolRoot) "\" :mode \"scout\" :owns (\"subject.txt\") :budget 40 :contextTokens 8000)")
        repoRoot (resultOr (realPath ".") ".")
        rootDir (match (envGet "ASL_ROOT_DIR") ((some r) (if (stringEmpty? r) repoRoot r)) ((none) repoRoot))
        res (m/mainWithRoots (list form) repoRoot rootDir)
        journalDir (str root "/.asl/run/agentLoop")
        journalName (optionOr (listHead (filter (fn [n] (stringEndsWith? n ".journal")) (resultOr (dirList journalDir) (list)))) "")
        journal (resultOr (fileReadString (str journalDir "/" journalName)) "")
        _rm (pathRemove root)
        _rm2 (pathRemove toolRoot)]
    (pair journal res.stdout))

fn ! runTests -> Bool
  (do
    (let [qr (queryReceipt)
          kept (list (keptTurn 1 qr) (keptTurn 3 qr))
          res (ctx/rereadMarked qr kept)
          marked (pairFirst res)
          cnt (pairSecond res)]
      (assert (stringContains? marked ":content (:same :as turn3)") (str "queryMarkLine pins to newest kept turn3: " marked))
      (assert (= cnt 1) (str "rereadMarked counts repeated query as 1: " (stringFromInt64 cnt)))
      (assert (= (ctx/rereadCount marked) 1) "rereadCount counts (:same :as turnN) as 1"))

    (let [readStep "(:step :op \"read\" :file \"subject.txt\" :start 1 :end 4)"
          editStep "(:step :op \"edit\" :file \"subject.txt\" :old \"alpha one\" :new \"alpha edited\")"
          replies (list readStep readStep readStep readStep readStep readStep readStep readStep editStep readStep "(:done)")
          run (runWithReplies! "cap" "(:aslConfig :agentLoop (:specCheck false :baseline false :readStreakEscalate 12 :readStreakNudge 2))" replies)
          journal (pairFirst run)
          out (pairSecond run)]
      (assert (stringContains? journal ":signal :rereadCap") (str "journal records :signal :rereadCap: " journal))
      (assert (stringContains? journal "ERR_REREAD_CAP") (str "journal records ERR_REREAD_CAP before streak 12: " journal))
      (assert (stringContains? out ":status :ok") (str "edit succeeds while capped and run finishes done: " out)))

    (let [jNoIntent "(:op :turn 1 :name \"read\" :status ok :file \"a.asl\")\n(:gate :cmd \"./bin/asl test foo.asl\" :exit 1)\n"
          cpNoIntent (rdp/checkpointForm jNoIntent)
          jWithIntent "(:op :turn 1 :name \"read\" :status ok :file \"a.asl\")\n(:turn 1 :signal :readIntent :text \"fix foo\")\n(:gate :cmd \"./bin/asl test foo.asl\" :exit 1)\n"
          cpWithIntent (rdp/checkpointForm jWithIntent)]
      (assert (and (stringContains? cpNoIntent "\"a.asl\"") (stringContains? cpNoIntent "(:gate :cmd")) (str "checkpointForm falls back to red gate: " cpNoIntent))
      (assert (and (stringContains? cpWithIntent "\"fix foo\"") (not (stringContains? cpWithIntent "(:gate :cmd"))) (str "checkpointForm keeps readIntent when present: " cpWithIntent)))

    (let [readStep "(:step :op \"read\" :file \"subject.txt\" :start 1 :end 4)"
          replies (list readStep readStep readStep readStep readStep readStep readStep)
          run (runWithToolRoot! "stale" replies)
          journal (pairFirst run)
          out (pairSecond run)]
      (assert (stringContains? out ":status :failed") (str "ERR_NATIVE_STALE fails stage: " out "\nJOURNAL:\n" journal))
      (assert (stringContains? out ":stop nativeStale") (str "ERR_NATIVE_STALE sets :stop nativeStale: " out))
      (assert (stringContains? journal ":signal :nativeStale") (str "journal records :signal :nativeStale: " journal))
      (assert (not (stringContains? journal ":turn 2 :op")) (str "ERR_NATIVE_STALE stops on turn 1 without burning reads: " journal)))

    (let [echoStep "(:step :op \"edit\" :file \"subject.txt\" :error \"ERR_NATIVE_STALE\" :old \"x\" :new \"y\")"
          run (runWithReplies! "echo" "(:aslConfig :agentLoop (:specCheck false :baseline false :readStreakEscalate 12))" (list echoStep "(:done)"))
          out (pairSecond run)]
      (assert (not (stringContains? out ":stop nativeStale")) (str "echoed ERR_NATIVE_STALE does not trigger nativeStaleStop: " out)))

    true)
