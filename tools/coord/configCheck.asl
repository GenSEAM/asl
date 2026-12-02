(module asl-tools/coord/configCheck
  :x [Derived LadderCfg derivedRows failingNames tableText rowsOf main]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/fleet/model :a fm) (asl-parser/reader :a rd) (asl-tools/coord/store :a st)])

(schema Derived
  (:f name String)
  (:f valueS Int64)
  (:f floorS Int64)
  (:f ok Bool)
  (:f totalS Int64 :default 0))

(schema LadderCfg
  (:f limitS Int64)
  (:f stageSec Int64)
  (:f batch Int64)
  (:f mergeCheckSec Int64)
  (:f phaseSec Int64 :default 0)
  (:f admitWallS Int64 :default 0)
  (:f writeWallS Int64 :default 0))

fn atomTextOf f: rd/SExpr -> String
  (fm/atomText (optionOr (listHead (fm/itemsOf f)) (fm/makeEmpty)))

fn findForm forms: (List rd/SExpr) tag: String -> (Option rd/SExpr)
  (listHead (filter (fn [(f rd/SExpr)] -> Bool (= (atomTextOf f) tag)) forms))

fn intAt items: (List rd/SExpr) key: String dflt: Int64 -> Int64
  (optionOr (fm/intOf (fm/kvGet items key)) dflt)

fn trainItems items: (List rd/SExpr) -> (List rd/SExpr)
  (fm/itemsOf (optionOr (fm/kvGet items ":train") (fm/makeEmpty)))

fn parseLadder text: String -> LadderCfg
  (match (fm/parseForms text)
    ((err e) (LadderCfg :limitS 0 :stageSec (cd/stageSecDefault) :batch 1 :mergeCheckSec 1200))
    ((ok forms)
      (match (findForm forms ":ladder")
        ((none) (LadderCfg :limitS 0 :stageSec (cd/stageSecDefault) :batch 1 :mergeCheckSec 1200))
        ((some f)
          (let [(items (fm/itemsOf f))
                (ti (trainItems items))]
            (LadderCfg
              :limitS (intAt ti ":limitS" 0)
              :stageSec (intAt items ":stageSec" (cd/stageSecDefault))
              :batch (intAt items ":batch" 1)
              :mergeCheckSec (intAt items ":mergeCheckSec" 1200)
              :phaseSec (intAt items ":phaseSec" 0)
              :admitWallS (intAt items ":admitWallS" 0)
              :writeWallS (intAt items ":writeWallS" 0)))))))

fn parseTier text: String -> Int64
  (match (fm/parseForms text)
    ((err e) 0)
    ((ok forms)
      (match (findForm forms ":tier")
        ((none) 0)
        ((some f)
          (let [(items (fm/itemsOf f))
                (ti (trainItems items))]
            (intAt ti ":limitS" 0))))))

fn parseSched text: String -> LadderCfg
  (match (fm/parseForms text)
    ((err e) (LadderCfg :limitS 0 :stageSec 0 :batch 1 :mergeCheckSec 0))
    ((ok forms)
      (match (findForm forms ":sched")
        ((none) (LadderCfg :limitS 0 :stageSec 0 :batch 1 :mergeCheckSec 0))
        ((some f)
          (let [(items (fm/itemsOf f))]
            (LadderCfg
              :limitS 0 :stageSec 0 :batch 1 :mergeCheckSec 0
              :phaseSec (intAt items ":phaseSec" 0)
              :admitWallS (intAt items ":admitWallS" 0)
              :writeWallS (intAt items ":writeWallS" 0)))))))

fn rowsOf cfg: LadderCfg -> (List Derived)
  (let [(fit (cd/trainLimitFitOf cfg.stageSec cfg.limitS))
        (total (cd/checkBudgetFitOf cfg.mergeCheckSec cfg.stageSec fit))
        (per (if (> cfg.batch 0) (/ total cfg.batch) total))
        (phase (if (> cfg.phaseSec 0) cfg.phaseSec (/ cfg.stageSec 3)))
        (admit (if (> cfg.admitWallS 0) cfg.admitWallS (- cfg.stageSec total)))
        (write (if (> cfg.writeWallS 0) cfg.writeWallS (- cfg.stageSec (* 2 total))))]
    (list
      (Derived :name "mergeCheck" :valueS per :floorS 300 :ok (>= per 300) :totalS total)
      (Derived :name "trainLimitFit" :valueS fit :floorS 60 :ok (>= fit 60))
      (Derived :name "phaseDeadline" :valueS phase :floorS 60 :ok (>= phase 60))
      (Derived :name "admitWall" :valueS admit :floorS 60 :ok (>= admit 60))
      (Derived :name "writeWall" :valueS write :floorS 60 :ok (>= write 60))))

fn derivedRows ladderText: String schedText: String tierText: String -> (List Derived)
  (let [(cfg (parseLadder ladderText))
        (tierLimit (parseTier tierText))
        (sched (parseSched schedText))
        (limit (if (> tierLimit 0) tierLimit cfg.limitS))]
    (rowsOf (with cfg
              :limitS limit
              :phaseSec sched.phaseSec
              :admitWallS sched.admitWallS
              :writeWallS sched.writeWallS)))

fn failingNames rows: (List Derived) -> (List String)
  (map (fn [(d Derived)] -> String d.name) (filter (fn [(d Derived)] -> Bool (not d.ok)) rows))

fn tableText rows: (List Derived) -> String
  (stringJoin (map (fn [(d Derived)] -> String
                     (str "(:derived :name " (fm/asnQuote d.name)
                          " :valueS " (stringFromInt64 d.valueS)
                          " :floorS " (stringFromInt64 d.floorS)
                          " :ok " (if d.ok "true" "false")
                          (if (> d.totalS 0) (str " :totalS " (stringFromInt64 d.totalS)) "")
                          ")")) rows) "\n")

fn readOr path: String -> String
  (match (fileReadString path)
    ((ok s) s)
    ((err e) ""))

fn main args: (List String) -> Int64
  (let [(store (st/opt args "store" "."))
        (ladder (st/opt args "ladder" (str store "/ladder.asn")))
        (stage (st/intOpt args "stage-sec" 0))
        (mc (st/intOpt args "merge-check-sec" 0))
        (lt (readOr ladder))
        (stt (readOr (str store "/sched.asn")))
        (tt (readOr (str store "/tier.asn")))
        (cfg0 (parseLadder lt))
        (tierLimit (parseTier tt))
        (sched (parseSched stt))
        (limit (if (> tierLimit 0) tierLimit cfg0.limitS))
        (cfg (with cfg0
               :limitS limit
               :stageSec (if (> stage 0) stage cfg0.stageSec)
               :mergeCheckSec (if (> mc 0) mc cfg0.mergeCheckSec)
               :phaseSec sched.phaseSec
               :admitWallS sched.admitWallS
               :writeWallS sched.writeWallS))
        (rows (rowsOf cfg))
        (fails (failingNames rows))]
    (do (println (tableText rows))
        (if (listEmpty? fails) 0
          (do (println (str "FAIL " (stringJoin fails " ")))
              1))))
