(module asl/packages/asl-lint/tests/loudFixTest
  :x [runTests RunTests]
  :i [(asl/packages/asl-lint/src/loud :a ld)
      (asl/packages/asl-lint/src/perf :a pl)])

; (:m :ref LOUD-FIX-1 :do "the fixed fallbacks stay loud: each fn named here has no loud hit in its real source, and the same source with its message arm made silent again is reported, so the gate is red on a revert")
fn armHit? h: pl/PerfHit name: String -> Bool
  (and (= h.fnName name) (or (= h.rule "fallbackNoPrint") (= h.rule "silentErrArm")))

fn ! hitsIn path: String name: String -> Int64
  (match (fileReadString path)
    ((err e) -1)
    ((ok text) (listLength (filter (fn [(h pl/PerfHit)] -> Bool (armHit? h name)) (ld/lintLoud text)))))

; (:m :ref PERF-REPORT-FIX :do "a fixed fn stays loud only if its failure arm prints: the same source with every eprintln or sayErr! turned into a built-and-dropped string must be reported, whatever the rule, so a lint that counts a mere mention of the error as loud goes red here")
fn ! mutatedHits path: String name: String -> Int64
  (match (fileReadString path)
    ((err e) -1)
    ((ok text)
      (listLength (filter (fn [(h pl/PerfHit)] -> Bool (armHit? h name))
                          (ld/lintLoud (stringReplace (stringReplace text "(eprintln " "(str ") "(sys/sayErr! " "(str "))))))

fn ! revertedHits path: String name: String loud: String silent: String -> Int64
  (match (fileReadString path)
    ((err e) -1)
    ((ok text)
      (listLength (filter (fn [(h pl/PerfHit)] -> Bool (armHit? h name))
                          (ld/lintLoud (stringReplace text loud silent))))))

fn ! fixedQuiet -> Bool
  (do (assert (= (hitsIn "asl/packages/asl-agent/src/leonServe.asl" "hostOs!") 0) "hostOs! names the platform failure")
      (assert (= (hitsIn "asl/packages/asl-engine/src/transport.asl" "socketErrorText!") 0) "socketErrorText! names the platform failure")
      (assert (= (hitsIn "asl/packages/asl-engine/src/cli.asl" "isDarwin!") 0) "isDarwin! names the platform failure")
      (assert (= (hitsIn "asl/packages/asl-engine/src/engine.asl" "cmdStart!") 0) "cmdStart! names the platform failure")
      (assert (= (hitsIn "asl/packages/asl-gateway/src/modelSync.asl" "machineHost!") 0) "machineHost! names the platform failure")
      (assert (= (hitsIn "asl/packages/asl-gateway/src/cliDispatch.asl" "gatewayHealthCli!") 0) "gatewayHealthCli! names the config failure")
      (assert (= (hitsIn "asl/packages/asl-gateway/src/cliDispatch.asl" "gatewayRpmStep") 0) "gatewayRpmStep names the config failure")
      true)

fn ! mutantsRed -> Bool
  (do (assert (>= (mutatedHits "asl/packages/asl-engine/src/transport.asl" "socketErrorText!") 1) "M8: socketErrorText! with a dropped error text is reported")
      (assert (>= (mutatedHits "asl/packages/asl-engine/src/cli.asl" "isDarwin!") 1) "a dropped isDarwin! error text is reported")
      (assert (>= (mutatedHits "asl/packages/asl-agent/src/leonServe.asl" "hostOs!") 1) "a dropped hostOs! error text is reported")
      (assert (>= (mutatedHits "asl/packages/asl-engine/src/engine.asl" "cmdStart!") 1) "a dropped cmdStart! error text is reported")
      (assert (>= (mutatedHits "asl/packages/asl-gateway/src/modelSync.asl" "machineHost!") 1) "a dropped machineHost! error text is reported")
      (assert (>= (mutatedHits "asl/packages/asl-gateway/src/cliDispatch.asl" "gatewayHealthCli!") 1) "a dropped gatewayHealthCli! error text is reported")
      (assert (>= (mutatedHits "asl/packages/asl-gateway/src/cliDispatch.asl" "gatewayRpmStep") 1) "a dropped gatewayRpmStep error text is reported")
      (assert (= (revertedHits "asl/packages/asl-engine/src/transport.asl" "socketErrorText!" "((err e) (do (eprintln (str \"transport: platformInfo failed, errno names assume linux: \" e)) false))" "((err e) (do (str e) false))") 1) "M8: the arm rewritten to (do (str e) false) is reported once")
      true)

fn ! revertLoud -> Bool
  (do (assert (= (revertedHits "asl/packages/asl-engine/src/cli.asl" "isDarwin!" "((err e) (do (eprintln (str \"engine: platformInfo failed, assuming Darwin: \" e)) true))" "((err _) true)") 1) "a silent isDarwin! is reported")
      (assert (= (revertedHits "asl/packages/asl-agent/src/leonServe.asl" "hostOs!" "((err e) (do (eprintln (str \"leonServe: platformInfo failed, os unknown: \" e)) \"\"))" "((err _) \"\")") 1) "a silent hostOs! is reported")
      (assert (= (revertedHits "asl/packages/asl-gateway/src/cliDispatch.asl" "gatewayRpmStep" "((err e) (do (sys/sayErr! (str \"gateway learn: config not parsed, stored rpm rows unchanged: \" e)) stored))" "((err _) stored)") 1) "a silent gatewayRpmStep is reported")
      true)

fn ! runTests -> Bool
  (do (assert (fixedQuiet) "fixed fallbacks quiet")
      (assert (revertLoud) "reverted fallbacks loud")
      (assert (mutantsRed) "dropped error texts are reported")
      true)

fn ! RunTests -> Bool
  (runTests)
