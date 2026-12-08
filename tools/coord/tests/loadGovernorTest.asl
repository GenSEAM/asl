(module asl-tools/coord/tests/loadGovernorTest
  :x [runTests]
  :i [(asl-tools/coord/loadGovernor :a lg)])

fn normal -> lg/Vector
  (lg/Vector :trainJobs 4 :admitJobs 2 :maxParallel 2 :trainBatch 3 :writerBuildAdmit true)

fn cfg -> lg/Cfg
  (lg/Cfg :thresholds (lg/Thresholds :enterPerCore 1.0 :leavePerCore 0.75 :samples 6 :dwellMin 30 :starveWaitS 600)
          :preset (normal) :dry false)

fn mkSample load15: Float64 cores: Int64 tickets: (List lg/Ticket) pipeline: Int64 nowMs: Int64 -> lg/Sample
  (lg/Sample :load1 load15 :load15 load15 :cores cores :tickets tickets :pipelineMerging pipeline :nowMs nowMs)

fn run cfg: lg/Cfg samples: (List lg/Sample) state: lg/State -> (Result lg/State String)
  (match (listHead samples)
    ((none) (ok state))
    ((some x)
      (match (lg/decide cfg x state)
        ((err e) (err e))
        ((ok d) (run cfg (optionOr (listTail samples) (list)) d.state)))))

fn pressureSamples n: Int64 base: Int64 -> (List lg/Sample)
  (map (fn [(i Int64)] -> lg/Sample (mkSample 9.0 8 (list) 0 (+ base (* i 60000)))) (range 0 n))

fn calmSamples n: Int64 base: Int64 -> (List lg/Sample)
  (map (fn [(i Int64)] -> lg/Sample (mkSample 5.0 8 (list) 0 (+ base (* i 60000)))) (range 0 n))

fn testStepDown -> Bool
  (let [(s0 (lg/initial (normal)))
        (r (run (cfg) (pressureSamples 6 0) s0))]
    (match r
      ((err e) (do (assert false (str "decide errored: " e)) false))
      ((ok s1)
        (do (assert (= s1.vector.trainJobs 3) (str "6 pressure samples step train jobs down one: " (stringFromInt64 s1.vector.trainJobs)))
            (assert (= s1.level 1) (str "level 1: " (stringFromInt64 s1.level)))
            true))))

fn testRestore -> Bool
  (let [(s0 (lg/initial (normal)))
        (r1 (run (cfg) (pressureSamples 6 0) s0))]
    (match r1
      ((err e) (do (assert false (str "decide errored: " e)) false))
      ((ok s1)
        (let [(r2 (run (cfg) (calmSamples 31 360000) s1))]
          (match r2
            ((err e) (do (assert false (str "decide errored: " e)) false))
            ((ok s2)
              (do (assert (= s2.vector.trainJobs 4) (str "calm for dwell restores train jobs: " (stringFromInt64 s2.vector.trainJobs)))
                  (assert (= s2.level 0) (str "level 0: " (stringFromInt64 s2.level)))
                  true)))))))

fn testStarve -> Bool
  (let [(s0 (lg/initial (normal)))
        (r1 (lg/decide (cfg) (mkSample 2.0 8 (list (lg/Ticket :kind "admit" :waitS 700)) 0 0) s0))]
    (match r1
      ((err e) (do (assert false (str "decide errored: " e)) false))
      ((ok d1)
        (do (assert (= d1.vector.maxParallel 0) (str "a starved admit ticket zeroes maxParallel: " (stringFromInt64 d1.vector.maxParallel)))
            (assert d1.changed "the starve is a change")
            (assert (stringContains? d1.row ":id \"loadGovernor\"") (str "the row names the governor: " d1.row))
            (let [(r2 (lg/decide (cfg) (mkSample 2.0 8 (list) 0 60000) d1.state))]
              (match r2
                ((err e) (do (assert false (str "decide errored: " e)) false))
                ((ok d2)
                  (do (assert (= d2.vector.maxParallel 2) (str "no ticket restores maxParallel: " (stringFromInt64 d2.vector.maxParallel)))
                      true))))))))

fn testOscillate -> Bool
  (let [(s0 (lg/initial (normal)))
        (samples (map (fn [(i Int64)] -> lg/Sample (mkSample (if (= (mod i 2) 0) 7.2 6.4) 8 (list) 0 (* i 60000))) (range 0 20)))
        (r (run (cfg) samples s0))]
    (match r
      ((err e) (do (assert false (str "decide errored: " e)) false))
      ((ok s1)
        (do (assert (= s1.vector.trainJobs 4) (str "oscillation inside the band changes nothing: " (stringFromInt64 s1.vector.trainJobs)))
            (assert (= s1.level 0) (str "level stays 0: " (stringFromInt64 s1.level)))
            true))))

fn testBoundaryOscillate -> Bool
  (let [(s0 (lg/initial (normal)))
        (samples (map (fn [(i Int64)] -> lg/Sample (mkSample (if (= (mod i 2) 0) 8.0 6.0) 8 (list) 0 (* i 60000))) (range 0 20)))
        (r (run (cfg) samples s0))]
    (match r
      ((err e) (do (assert false (str "decide errored: " e)) false))
      ((ok s1)
        (do (assert (= s1.vector.trainJobs 4) (str "oscillation across the thresholds changes nothing: " (stringFromInt64 s1.vector.trainJobs)))
            (assert (= s1.level 0) (str "level stays 0: " (stringFromInt64 s1.level)))
            true))))

fn testHysteresis -> Bool
  (let [(s0 (lg/initial (normal)))
        (r1 (run (cfg) (pressureSamples 1 0) s0))
        (r5 (run (cfg) (pressureSamples 5 0) s0))]
    (match r1
      ((err e) (do (assert false (str "decide errored: " e)) false))
      ((ok s1)
        (match r5
          ((err e) (do (assert false (str "decide errored: " e)) false))
          ((ok s5)
            (do (assert (= s1.vector.trainJobs 4) "one pressure sample does not step down")
                (assert (= s5.vector.trainJobs 4) "five pressure samples do not step down")
                true))))))

fn testDwell -> Bool
  (let [(s0 (lg/initial (normal)))
        (r1 (run (cfg) (pressureSamples 6 0) s0))]
    (match r1
      ((err e) (do (assert false (str "decide errored: " e)) false))
      ((ok s1)
        (let [(r2 (run (cfg) (calmSamples 29 360000) s1))]
          (match r2
            ((err e) (do (assert false (str "decide errored: " e)) false))
            ((ok s2)
              (do (assert (= s2.vector.trainJobs 3) "calm for less than dwell does not restore")
                  true)))))))

fn testPipelineGuard -> Bool
  (let [(s0 (lg/initial (normal)))
        (r1 (run (cfg) (pressureSamples 6 0) s0))]
    (match r1
      ((err e) (do (assert false (str "decide errored: " e)) false))
      ((ok s1)
        (let [(busy (map (fn [(i Int64)] -> lg/Sample (mkSample 5.0 8 (list) 1 (+ 360000 (* i 60000)))) (range 0 31)))
              (r2 (run (cfg) busy s1))]
          (match r2
            ((err e) (do (assert false (str "decide errored: " e)) false))
            ((ok s2)
              (do (assert (= s2.vector.trainJobs 3) "pipeline rows merging block restore")
                  true)))))))

fn testRegistry -> Bool
  (let [(text "(:auto :id loadGovernor :on true :dry true :thresholds (:load15EnterPerCore 1.0 :load15LeavePerCore 0.75 :samples 6 :dwellMin 30 :starveWaitS 600) :method \"m\" :date \"d\")")]
    (match (lg/cfgOfText text "normal")
      ((err e) (do (assert false (str "cfgOfText errored: " e)) false))
      ((ok c)
        (do (assert (= c.thresholds.samples 6) "samples read from the registry row")
            (assert (= c.thresholds.starveWaitS 600) "starveWaitS read from the registry row")
            (assert c.dry "dry read from the registry row")
            (assert (= c.preset.trainJobs 4) "normal preset resolves")
            true))))

fn testBadPreset -> Bool
  (let [(text "(:auto :id loadGovernor :on true :dry false :thresholds (:samples 6) :method \"m\" :date \"d\")")]
    (do (assert (not (ok? (lg/cfgOfText text "bogus"))) "an unknown preset is an err")
        true))

fn testBadThreshold -> Bool
  (let [(text "(:auto :id loadGovernor :on true :dry false :thresholds (:samples abc) :method \"m\" :date \"d\")")]
    (do (assert (not (ok? (lg/cfgOfText text "normal"))) "a malformed threshold is an err")
        true))

fn presetJobs name: String -> Int64
  (match (lg/presetOf name)
    ((ok v) v.trainJobs)
    ((err _) -1))

fn testPresets -> Bool
  (do (assert (= (presetJobs "normal") 4) "normal preset train jobs 4")
      (assert (= (presetJobs "brakesOff") 8) "brakesOff preset train jobs 8")
      (assert (= (presetJobs "quiet") 1) "quiet preset train jobs 1")
      (assert (not (ok? (lg/presetOf "bogus"))) "an unknown preset is an err")
      true)

fn testVectorText -> Bool
  (do (assert (= (lg/vectorText (normal)) "(:vector :trainJobs 4 :admitJobs 2 :maxParallel 2 :trainBatch 3 :writerBuildAdmit true)") "the vector renders as one ASN row")
      true)

fn testRow -> Bool
  (let [(s0 (lg/initial (normal)))
        (r1 (run (cfg) (pressureSamples 5 0) s0))]
    (match r1
      ((err e) (do (assert false (str "decide errored: " e)) false))
      ((ok s5)
        (match (lg/decide (cfg) (mkSample 9.0 8 (list) 0 300000) s5)
          ((err e) (do (assert false (str "decide errored: " e)) false))
          ((ok d)
            (do (assert d.changed "the sixth sample changes the vector")
                (assert (stringContains? d.row ":id \"loadGovernor\"") "the row names the governor")
                (assert (stringContains? d.row ":undo \"(:vector :trainJobs 4") "the row carries the previous vector as :undo")
                (assert (stringContains? d.row ":dry false") "the row carries the dry flag")
                true))))))

fn ! runTests -> Bool
  (do (assert (testStepDown) "6 pressure samples step train jobs down one")
      (assert (testRestore) "calm for dwell restores")
      (assert (testStarve) "a starved admit ticket zeroes maxParallel and clears")
      (assert (testOscillate) "oscillation inside the band changes nothing")
      (assert (testBoundaryOscillate) "oscillation across the thresholds changes nothing")
      (assert (testHysteresis) "one and five pressure samples do not step down")
      (assert (testDwell) "calm for less than dwell does not restore")
      (assert (testPipelineGuard) "pipeline rows merging block restore")
      (assert (testRegistry) "thresholds and dry read from the registry row")
      (assert (testBadPreset) "an unknown preset is an err")
      (assert (testBadThreshold) "a malformed threshold is an err")
      (assert (testPresets) "the named presets carry their values")
      (assert (testVectorText) "the vector renders as one ASN row")
      (assert (testRow) "the change row names the governor, the previous vector and the dry flag")
      true)
