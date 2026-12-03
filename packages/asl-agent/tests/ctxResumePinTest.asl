(module aslAgent/tests/ctxResumePinTest
  :x [runTests]
  :i [(aslAgent/main :a m) (aslAgent/runLoop :a rl) (aslAgent/loopState :a s)
      (aslAgent/context :a x) (aslAgent/providers :a pv) (asl-json/json :a j)])

; (:m :ref CTX-RESUME-PIN :do "a session header's :contextTokens 120000 is a run pin, not a config: a queued or finished session resolves the current 160000 for its next run, an active run keeps 120000 so a deploy cannot grow the budget mid-run, and an explicit :contextTokens still wins")
fn gatewayText -> String
  (str "(:model :id synDs41Flash :provider synthetic :name \"hf:deepseek-ai/DeepSeek-V4.1-Flash-1017\" :contextBudget 160000 :maxTokens 65536)\n")

fn pinState turn: Int64 result: (Option String) -> m/ResumeState
  (m/ResumeState :session "pin" :journal "pin.asn" :task "t" :modeHint none :intent none
    :owns (list) :gates (list) :base "" :contextTokens (some 120000) :note "" :result result
    :history (list) :turn turn :reply "" :plan none)

fn runArgs contextTokens: (Option Int64) -> m/RunArgs
  (m/RunArgs :task "" :modeHint none :owns (list) :gates (list) :backend "agy" :model "" :timeout 600 :timeoutSet false
    :queueTimeout 1200 :budget 3000 :inputTokenBudget 0 :gateTimeout 300 :gateParallelism 3 :wallBudget none
    :intent none :base "" :toolRoot "" :remote "" :contextTokens contextTokens :plan false :commit false :net false
    :inheritedBase "" :attractor "" :nativeTools "" :prefix "" :resume none :pool none :parentPid none :route none
    :unit "" :unitTask "")

fn effective ra: m/RunArgs resolved: Int64 -> Int64
  (optionOr ra.contextTokens resolved)

fn fakeTurn prompt: String system: String -> pv/Turn
  (pv/Turn :provider (pv/scriptProvider "ctxResumePinTest" (list) 0)
    :reply (ok none) :meta (pv/TurnMeta :timing none :usage none :served none :finish none :truncated false))

fn fakeAdvice prompt: String system: String -> (Result (Option String) String)
  (ok none)

fn fakeGrade role: String system: String text: String -> (Result (Option String) String)
  (ok none)

fn makeEnv contextTokens: (Option Int64) explicit: Bool -> s/LoopEnv
  (s/LoopEnv :provider fakeTurn :task "ctx resume pin" :modeHint (some "implement") :owns (list) :gates (list)
    :rootDir "." :budget 4 :inputTokenBudget 0 :journalPath "ctx-resume-pin.asn" :maxRetries 0
    :sessionId (some "ctxResumePin") :base (some "") :contextTokens contextTokens :explicitContext explicit
    :model (some "gemini-3.8-flash") :gateTimeout (some 10) :wallBudget none :resume none
    :intent (some "patch") :plan false :specCheck false :commit false
    :next fakeTurn :advise fakeAdvice :review fakeAdvice :grade fakeGrade
    :newId (fn [] -> String "ctxResumePin") :now (fn [] -> Float64 1.0) :sleep (fn [(ms Int64)] -> Bool true))

fn ! scratch -> String
  (str (optionOr (envGet "TMPDIR") "/tmp") "/ctxResumePinTest-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (nowNs)) ".asn")

fn ! runTests -> Bool
  (let [(path (scratch))
        (wrote (fileWrite path (gatewayText)))
        (resolved (x/contextTokensAt! (some "synDs41Flash") (j/jnull) false path))
        (_ (pathRemove path))
        (queued (m/resumed (runArgs none) (pinState 0 none)))
        (active (m/resumed (runArgs none) (pinState 5 none)))
        (done (m/resumed (runArgs none) (pinState 5 (some "ok"))))
        (named (m/resumed (runArgs (some 50000)) (pinState 5 none)))
        (implicitState (rl/stateFor (makeEnv (some 120000) false)))
        (explicitState (rl/stateFor (makeEnv (some 120000) true)))]
    (do
      (assert (ok? wrote) "the 160k gateway fixture is written")
      (assert (= resolved 160000) (str "the current config resolves synDs41Flash to 160000, got " (stringFromInt64 resolved)))
      (assert (none? queued.contextTokens) "a never-started header's 120000 pin is dropped for a new run")
      (assert (= (effective queued resolved) 160000) (str "the queued unit gets the current 160000, got " (stringFromInt64 (effective queued resolved))))
      (assert (= active.contextTokens (some 120000)) "an active run keeps its 120000 pin")
      (assert (= (effective active resolved) 120000) "an active run's budget stays stable mid-run")
      (assert (none? done.contextTokens) "a finished session's pin is dropped for its next run")
      (assert (= (effective done resolved) 160000) "the next run of a finished session gets the current 160000")
      (assert (= named.contextTokens (some 50000)) "an explicit contextTokens still wins")
      (assert (not implicitState.explicitContext) "a computed budget is not explicit, so the served model's budget can replace it")
      (assert explicitState.explicitContext "a caller-named budget stays explicit for the whole run")
      true))
