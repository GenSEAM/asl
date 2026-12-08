(module asl-tools/coord/loadGovernor
  :x [Vector Thresholds Ticket Sample State Decision Cfg presets presetOf cfgOf cfgOfText decide initial vectorText]
  :i [(asl-tools/coord/automation :a au)])

; (:m :ref LOAD-GOVERNOR :do "one pure controller for machine load: load15 per core with enter/leave hysteresis and min dwell, per-kind starve tickets and pipeline merges in, one target vector out, each change one (:auto :id loadGovernor) row with the previous vector as :undo; writers are gated before start, never paused mid-build")
(schema Vector
  (:f trainJobs Int64)
  (:f admitJobs Int64)
  (:f maxParallel Int64)
  (:f trainBatch Int64)
  (:f writerBuildAdmit Bool))

(schema Thresholds
  (:f enterPerCore Float64)
  (:f leavePerCore Float64)
  (:f samples Int64)
  (:f dwellMin Int64)
  (:f starveWaitS Int64))

(schema Ticket
  (:f kind String)
  (:f waitS Int64))

(schema Sample
  (:f load1 Float64)
  (:f load15 Float64)
  (:f cores Int64)
  (:f tickets (List Ticket))
  (:f pipelineMerging Int64)
  (:f nowMs Int64))

(schema State
  (:f vector Vector)
  (:f level Int64)
  (:f pressureStreak Int64)
  (:f calmSinceMs Int64)
  (:f lastChangeMs Int64))

(schema Decision
  (:f vector Vector)
  (:f changed Bool)
  (:f row String)
  (:f state State))

(schema Cfg
  (:f thresholds Thresholds)
  (:f preset Vector)
  (:f dry Bool))

fn presets -> (List (Pair String Vector))
  (list (pair "normal" (Vector :trainJobs 4 :admitJobs 2 :maxParallel 2 :trainBatch 3 :writerBuildAdmit true))
        (pair "brakesOff" (Vector :trainJobs 8 :admitJobs 4 :maxParallel 4 :trainBatch 6 :writerBuildAdmit true))
        (pair "quiet" (Vector :trainJobs 1 :admitJobs 1 :maxParallel 1 :trainBatch 1 :writerBuildAdmit false)))

fn presetOf name: String -> (Result Vector String)
  (match (listFind (fn [(p (Pair String Vector))] -> Bool (= (pairFirst p) name)) (presets))
    ((some p) (ok (pairSecond p)))
    ((none) (err (str "loadGovernor: unknown preset " name))))

fn thresholdOf row: au/AutoRow key: String -> (Option String)
  (optionMap pairSecond (listFind (fn [(p (Pair String String))] -> Bool (= (pairFirst p) key)) row.thresholds))

fn floatOf row: au/AutoRow key: String d: Float64 -> Float64
  (match (thresholdOf row key)
    ((none) d)
    ((some s) (optionOr (stringToFloat64 s) d)))

fn intOf row: au/AutoRow key: String d: Int64 -> Int64
  (match (thresholdOf row key)
    ((none) d)
    ((some s) (optionOr (stringToInt64 s) d)))

fn floatErrors row: au/AutoRow key: String -> (List String)
  (match (thresholdOf row key)
    ((none) (list))
    ((some s)
      (match (stringToFloat64 s)
        ((some _) (list))
        ((none) (list (str "loadGovernor: threshold " key " is not a number: " s))))))

fn intErrors row: au/AutoRow key: String lo: Int64 -> (List String)
  (match (thresholdOf row key)
    ((none) (list))
    ((some s)
      (match (stringToInt64 s)
        ((some v) (if (>= v lo) (list) (list (str "loadGovernor: threshold " key " is under " (stringFromInt64 lo) ": " s))))
        ((none) (list (str "loadGovernor: threshold " key " is not a whole number: " s))))))

fn orderErrors row: au/AutoRow -> (List String)
  (let [(enter (floatOf row ":load15EnterPerCore" 1.0))
        (leave (floatOf row ":load15LeavePerCore" 0.75))]
    (if (>= enter leave) (list)
      (list (str "loadGovernor: :load15EnterPerCore " (stringFromFloat64 enter) " is under :load15LeavePerCore " (stringFromFloat64 leave)))))

fn thresholdErrors row: au/AutoRow -> (List String)
  (listAppend
    (listAppend
      (listAppend (floatErrors row ":load15EnterPerCore") (floatErrors row ":load15LeavePerCore"))
      (listAppend (intErrors row ":samples" 1) (intErrors row ":dwellMin" 0)))
    (listAppend (intErrors row ":starveWaitS" 0) (orderErrors row)))

fn thresholdsOf row: au/AutoRow -> Thresholds
  (Thresholds
    :enterPerCore (floatOf row ":load15EnterPerCore" 1.0)
    :leavePerCore (floatOf row ":load15LeavePerCore" 0.75)
    :samples (intOf row ":samples" 6)
    :dwellMin (intOf row ":dwellMin" 30)
    :starveWaitS (intOf row ":starveWaitS" 600))

fn cfgOf row: au/AutoRow presetName: String -> (Result Cfg String)
  (let [(errs (thresholdErrors row))]
    (if (not (listEmpty? errs)) (err (stringJoin errs "; "))
      (match (presetOf presetName)
        ((err e) (err e))
        ((ok preset) (ok (Cfg :thresholds (thresholdsOf row) :preset preset :dry row.dry))))))

fn rowOf reg: au/Registry -> (Option au/AutoRow)
  (listFind (fn [(r au/AutoRow)] -> Bool (= r.id "loadGovernor")) reg.rows)

fn cfgOfText text: String presetName: String -> (Result Cfg String)
  (let [(reg (au/load "automation.asn" text))]
    (if (not (listEmpty? reg.errs))
      (err (stringJoin (map (fn [(e au/Err)] -> String (str e.kind " " e.key ": " e.msg)) reg.errs) "; "))
      (match (rowOf reg)
        ((none) (err "loadGovernor: the registry has no loadGovernor row"))
        ((some row) (cfgOf row presetName)))))

fn vectorAt preset: Vector level: Int64 -> Vector
  (Vector
    :trainJobs (max 1 (- preset.trainJobs level))
    :admitJobs (max 1 (- preset.admitJobs level))
    :maxParallel (max 0 (- preset.maxParallel level))
    :trainBatch (max 1 (- preset.trainBatch level))
    :writerBuildAdmit (and preset.writerBuildAdmit (< level 2)))

fn vectorEq a: Vector b: Vector -> Bool
  (and (and (and (= a.trainJobs b.trainJobs) (= a.admitJobs b.admitJobs))
            (and (= a.maxParallel b.maxParallel) (= a.trainBatch b.trainBatch)))
       (= a.writerBuildAdmit b.writerBuildAdmit))

fn starved? sample: Sample kind: String th: Thresholds -> Bool
  (listAny? (fn [(t Ticket)] -> Bool (and (= t.kind kind) (>= t.waitS th.starveWaitS))) sample.tickets)

fn oldestWait sample: Sample kind: String -> Int64
  (optionOr (optionMap (fn [(t Ticket)] -> Int64 t.waitS)
                       (listFind (fn [(t Ticket)] -> Bool (= t.kind kind)) sample.tickets)) 0)

fn ticketsText tickets: (List Ticket) -> String
  (stringJoin (map (fn [(t Ticket)] -> String (str t.kind ":" (stringFromInt64 t.waitS))) tickets) ",")

fn vectorText v: Vector -> String
  (str "(:vector :trainJobs " (stringFromInt64 v.trainJobs)
       " :admitJobs " (stringFromInt64 v.admitJobs)
       " :maxParallel " (stringFromInt64 v.maxParallel)
       " :trainBatch " (stringFromInt64 v.trainBatch)
       " :writerBuildAdmit " (if v.writerBuildAdmit "true" "false") ")")

fn whyText cfg: Cfg sample: Sample state: State level: Int64 admitStarved: Bool writerStarved: Bool perCore: Float64 -> String
  (cond
    ((> level state.level) (str "load15 " (stringFromFloat64 perCore) " per core over " (stringFromFloat64 cfg.thresholds.enterPerCore) " for " (stringFromInt64 cfg.thresholds.samples) " samples"))
    ((< level state.level) (str "load15 " (stringFromFloat64 perCore) " per core under " (stringFromFloat64 cfg.thresholds.leavePerCore) " for " (stringFromInt64 cfg.thresholds.dwellMin) " min"))
    (admitStarved (str "admit ticket starved " (stringFromInt64 (oldestWait sample "admit")) "s over " (stringFromInt64 cfg.thresholds.starveWaitS) "s"))
    (writerStarved (str "writer ticket starved " (stringFromInt64 (oldestWait sample "writer")) "s over " (stringFromInt64 cfg.thresholds.starveWaitS) "s"))
    (else "vector restored"))

fn changeRow cfg: Cfg sample: Sample state: State level: Int64 admitStarved: Bool writerStarved: Bool perCore: Float64 -> String
  (let [(act (if (> level state.level) "step"
               (if (< level state.level) "restore"
                 (if (or admitStarved writerStarved) "starve" "unstarve"))))
        (why (whyText cfg sample state level admitStarved writerStarved perCore))
        (evidence (list (str "load1 " (stringFromFloat64 sample.load1))
                        (str "load15 " (stringFromFloat64 sample.load15))
                        (str "cores " (stringFromInt64 sample.cores))
                        (str "perCore " (stringFromFloat64 perCore))
                        (str "pipelineMerging " (stringFromInt64 sample.pipelineMerging))
                        (str "tickets " (ticketsText sample.tickets))))]
    (au/autoRow (au/Act :id "loadGovernor" :act act :unit "machine" :why why :evidence evidence
                        :undo (vectorText state.vector) :dry cfg.dry :at sample.nowMs)))

fn initial preset: Vector -> State
  (State :vector preset :level 0 :pressureStreak 0 :calmSinceMs -1 :lastChangeMs -1)

fn decide cfg: Cfg sample: Sample state: State -> (Result Decision String)
  (if (<= sample.cores 0)
    (err (str "loadGovernor: cores must be 1 or more, got " (stringFromInt64 sample.cores)))
    (let [(th cfg.thresholds)
          (perCore (/ sample.load15 (int64ToFloat64 sample.cores)))
          (pressure (>= perCore th.enterPerCore))
          (calm (<= perCore th.leavePerCore))
          (dwellMs (* th.dwellMin 60000))
          (streak (if pressure (min th.samples (+ state.pressureStreak 1)) 0))
          (calmSince (if calm (if (< state.calmSinceMs 0) sample.nowMs state.calmSinceMs) -1))
          (maxLevel (max 0 (- cfg.preset.trainJobs 1)))
          (stepDown (and pressure (and (>= streak th.samples) (< state.level maxLevel))))
          (stepUp (and calm (and (>= calmSince 0) (and (>= (- sample.nowMs calmSince) dwellMs) (and (> state.level 0) (<= sample.pipelineMerging 0))))))
          (newLevel (if stepDown (+ state.level 1) (if stepUp (- state.level 1) state.level)))
          (baseVec (vectorAt cfg.preset newLevel))
          (admitStarved (starved? sample "admit" th))
          (writerStarved (starved? sample "writer" th))
          (vec (with (with baseVec :maxParallel (if admitStarved 0 baseVec.maxParallel))
                     :writerBuildAdmit (and baseVec.writerBuildAdmit (not writerStarved))))
          (changed (not (vectorEq vec state.vector)))
          (lastChange (if changed sample.nowMs state.lastChangeMs))
          (newState (State :vector vec :level newLevel :pressureStreak (if stepDown 0 streak) :calmSinceMs calmSince :lastChangeMs lastChange))
          (keptState (if cfg.dry state newState))
          (row (if changed (changeRow cfg sample state newLevel admitStarved writerStarved perCore) ""))]
      (ok (Decision :vector vec :changed changed :row row :state keptState))))
