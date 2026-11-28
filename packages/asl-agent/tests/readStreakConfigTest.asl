(module aslAgent/tests/readStreakConfigTest
  :x [runTests]
  :i [(aslAgent/context :a ctx) (aslAgent/loop :a lp)])

; (:m :ref READSTREAK-TUNE :do "the :agentLoop readStreakNudge/readStreakEscalate rows default to 6/12, a configured value moves the readStreak stop of loopBoundary, and a value outside the schema range 1..200 falls back to the default")

fn cfgText nudge: String escalate: String -> String
  (str "(:aslConfig :agentLoop (:readStreakNudge " nudge " :readStreakEscalate " escalate "))")

fn boundaryAt limit: Int64 -> String
  (lp/loopBoundary true 12 limit "" false 1.0 10.0 0 0.0 0.5 2 20 0 8 0 0)

fn ! runTests -> Bool
  (let [(root (resultOr (realPath ".") "."))
        (work (str root "/.asl/cache/readStreakConfigTest." (stringFromInt64 (procSelf))))
        (_ (dirCreate work))
        (cfg (str work "/.asl.config.asn"))
        (_ (fileWrite cfg (cfgText "3" "20")))
        (configuredNudge (ctx/readStreakNudgeFor! work))
        (configuredEscalate (ctx/readStreakEscalateFor! work))
        (_ (fileWrite cfg (cfgText "0" "500")))
        (badNudge (ctx/readStreakNudgeFor! work))
        (badEscalate (ctx/readStreakEscalateFor! work))
        (_ (fileWrite cfg (cfgText "1" "200")))
        (edgeNudge (ctx/readStreakNudgeFor! work))
        (edgeEscalate (ctx/readStreakEscalateFor! work))
        (_ (pathRemove cfg))
        (absentNudge (ctx/readStreakNudgeFor! work))
        (absentEscalate (ctx/readStreakEscalateFor! work))
        (gone (pathRemove work))]
    (do
      (assert (= (ctx/readStreakNudgeFor! "/nonexistent-readStreakConfig") 6) "no config file keeps the nudge default 6")
      (assert (= (ctx/readStreakEscalateFor! "/nonexistent-readStreakConfig") 12) "no config file keeps the escalate default 12")
      (assert (= (ctx/readStreakNudgeIn (cfgText "3" "20")) (some 3)) "readStreakNudgeIn reads the :agentLoop row")
      (assert (= (ctx/readStreakEscalateIn (cfgText "3" "20")) (some 20)) "readStreakEscalateIn reads the :agentLoop row")
      (assert (= configuredNudge 3) "a configured nudge value is read from the run root's config")
      (assert (= configuredEscalate 20) "a configured escalate value is read from the run root's config")
      (assert (= (boundaryAt 12) "readStreak") "at the default 12 the stop fires on the 12th read turn")
      (assert (= (boundaryAt configuredEscalate) "continue") "a configured readStreakEscalate 20 moves the stop past turn 12")
      (assert (stringContains? (ctx/readStreakNudgeLine 3 true configuredNudge configuredEscalate) "the run stops at 20") "the nudge names the configured stop turn")
      (assert (= badNudge 6) "readStreakNudge 0 is out of range and falls back to the default 6")
      (assert (= badEscalate 12) "readStreakEscalate 500 is out of range and falls back to the default 12")
      (assert (= (ctx/readStreakEscalateIn (cfgText "6" "201")) (none)) "201 is past the schema hi 200 and reads as absent")
      (assert (= edgeNudge 1) "the range end 1 is accepted for the nudge")
      (assert (= edgeEscalate 200) "the range end 200 is accepted for the escalate")
      (assert (= absentNudge 6) "a root without the config file keeps the nudge default")
      (assert (= absentEscalate 12) "a root without the config file keeps the escalate default")
      (assert (ok? gone) "the work directory is removed")
      true))
