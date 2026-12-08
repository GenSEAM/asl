(module asl-tools/coord/tests/autoWireTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/automation :a au) (asl-tools/coord/store :a st) (asl-tools/coord/tests/fixtures/pipeFix :a pf)])

; (:m :ref AUTO-WIRE :do "gate: a registry row :on false makes the call site take no action and write no (:auto) row, :dry true writes one (:auto ... :dry true ...) row and changes nothing, :act writes the row then runs the effect, an id the registry does not list is off, status appends opsView's (:automation) block, and a registry parse error is refused loudly once per digest; a mutant that ignores the decision is red")
fn ! readOr p: String -> String
  (resultOr (fileReadString p) "")

fn autoRows dir: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:auto ")) (stringLines (readOr (cd/journalPath dir))))

fn alarms dir: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:alarm :class automationRejected ")) (stringLines (readOr (cd/journalPath dir)))))

fn regOf text: String -> au/Registry
  (au/load "automation.asn" text)

fn row id: String on: String dry: String -> String
  (str "(:auto :id " id " :on " on " :dry " dry " :thresholds (:min 1.0 :max 2.0) :method \"m\" :date \"2026-11-30\")\n")

fn ! ctxOf dir: String -> cd/Ctx
  (cd/Ctx :dir dir :holder "autoWireTest" :ttlMs 3600000 :maxWait 5 :maxSame 3 :stageSec 60 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (list "/usr/bin/true")) :pace (cd/fixedPace 4 4))

fn ! runTests -> Bool
  (let [(root (pf/scratch "autoWire" "a"))
        (_ (pf/cleanup root))
        (store (str root "/store"))
        (_ (dirCreate store))
        (_ (dirCreate (str store "/units")))
        (ctx (ctxOf store))
        (marker (str root "/effect.txt"))
        (effect (fn [] -> Unit (let [(_ (fileWrite marker "ran\n"))] ())))
        (regOff (regOf (row "backlogCap" "false" "false")))
        (offRan (cd/autoRun! ctx regOff "backlogCap" "hold" "U1" "why" (list "e") "undo" effect))
        (offRows (listLength (autoRows store)))
        (offMarker (fileExists? marker))
        (regDry (regOf (row "backlogCap" "true" "true")))
        (dryRan (cd/autoRun! ctx regDry "backlogCap" "hold" "U1" "why" (list "e") "undo" effect))
        (dryRows (autoRows store))
        (dryMarker (fileExists? marker))
        (regAct (regOf (row "backlogCap" "true" "false")))
        (actRan (cd/autoRun! ctx regAct "backlogCap" "hold" "U1" "why" (list "e") "undo" effect))
        (actRows (autoRows store))
        (actMarker (fileExists? marker))
        (absentRan (cd/autoRun! ctx regAct "rescue" "hold" "U1" "why" (list "e") "undo" effect))
        (absentRows (listLength (autoRows store)))
        (stepN (cd/autoStep! ctx regAct))
        (_ (fileWrite (str store "/automation.asn") (row "backlogCap" "false" "false")))
        (beforeTick (listLength (autoRows store)))
        (_ (cd/tick! ctx))
        (afterTick (listLength (autoRows store)))
        (_ (fileWrite (str store "/automation.asn") (row "backlogCap" "true" "false")))
        (status (cd/status! ctx))
        (_ (fileWrite (str store "/automation.asn") "(:auto :id backlogCap :on true :dry false :bogus 1 :method \"m\" :date \"d\")\n"))
        (_ (cd/tick! ctx))
        (_ (cd/tick! ctx))
        (badAlarms (alarms store))
        (badStatus (cd/status! ctx))
        (_ (fileWrite (str store "/automation.asn") (row "backlogCap" "true" "false")))
        (_ (cd/tick! ctx))
        (fixedMark (fileExists? (cd/automationRejectedPath store)))
        (_ (pf/cleanup root))]
    (do (assert (and (not offRan) (= offRows 0) (not offMarker)) "off: no auto action, no (:auto) row, no effect")
        (assert (and dryRan (= (listLength dryRows) 1) (stringContains? (optionOr (listHead dryRows) "") " :dry true") (not dryMarker)) "dry: one (:auto) row with :dry true and no state change")
        (assert (and actRan (= (listLength actRows) 2) (stringContains? (optionOr (listLast actRows) "") " :dry false") actMarker) "act: one (:auto) row with :dry false and the effect ran")
        (assert (and (not absentRan) (= absentRows 2)) "an id absent from the registry is off, never a guessed default")
        (assert (= stepN 0) "no module is wired yet, so the tick's call site takes no action")
        (assert (= beforeTick afterTick) "a tick with the registry :on false writes no (:auto) row")
        (assert (stringContains? status "(:automation :id \"backlogCap\"") "status appends opsView's (:automation) block")
        (assert (= badAlarms 1) "a registry parse error is refused loudly once per digest")
        (assert (stringContains? badStatus "(:registryError") "status shows the registry error")
        (assert (not fixedMark) "a registry that parses again removes the refusal mark")
        true))
