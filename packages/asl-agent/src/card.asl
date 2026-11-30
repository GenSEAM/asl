(module aslAgent/card
  :x [Backend AgentCard buildCard formatCardAsn main]
  :i [(aslAgent/main :a m) (aslAgent/core :a c) (aslAgent/exec :a ex) (aslAgent/providers :a pv)])

(schema Backend
  (:f name String))

(schema AgentCard
  (:f name String)
  (:f acceptedKeys (List String))
  (:f allowlist (List String))
  (:f deliverables (List String))
  (:f backends (List Backend))
  (:f receiptFields (List String))
  (:f escalateForm String))

fn extractLocalOps text: String n: Int64 i: Int64 acc: (List String) -> (List String)
  (if (>= i n)
    (listReverse acc)
    (let [marker "(:effect :op \""]
      (match (stringIndexOf (c/sliceOf text i n) marker)
        ((none) (listReverse acc))
        ((some subPos)
          (let [pos (+ i subPos)
                startOp (+ pos (stringLength marker))]
            (match (stringIndexOf (c/sliceOf text startOp n) "\"")
              ((none) (listReverse acc))
              ((some subEnd)
                (let [endOp (+ startOp subEnd)
                      op (c/sliceOf text startOp endOp)
                      limitEnd (min n (+ endOp 40))
                      restSnippet (c/sliceOf text endOp limitEnd)
                      isLocal (stringContains? restSnippet ":class :local")
                      newAcc (if (and isLocal (!= op "step")) (cons op acc) acc)]
                  (extractLocalOps text n (+ endOp 1) newAcc)))))))))

fn ! getAllowlist rootDir: String -> (Result (List String) String)
  (let [path (str rootDir "/asl/packages/asl-agent/src/effects.asn")]
    (match (fileReadString path)
      ((err e) (err e))
      ((ok text) (ok (extractLocalOps text (stringLength text) 0 (list))))))

fn backendData! rootDir: String -> (Result (List Backend) String)
  (ok (map (fn [name] (Backend :name name))
    (listAppend (m/supportedBackends) (pv/testBackendPrefixes))))

fn shapeFor name: String shapes: (List (Pair String String)) -> String
  (match (listHead shapes)
    ((none) "(:escalate :reason s)")
    ((some entry) (if (= (pairFirst entry) name) (pairSecond entry) (shapeFor name (optionOr (listTail shapes) (list))))))

fn deliverableData! rootDir: String -> (Result (Pair (List String) String) String)
  (ok (pair (ex/deliverables) (shapeFor "escalate" (ex/opShapes))))

fn ! buildCard rootDir: String -> (Result AgentCard String)
  (match (getAllowlist rootDir)
    ((err e) (err e))
    ((ok allowlist)
      (match (deliverableData! rootDir)
        ((err e) (err e))
        ((ok loopFacts)
          (match (backendData! rootDir)
            ((err e) (err e))
            ((ok backends)
              (match (m/receiptFieldNames rootDir)
                ((err e) (err e))
                ((ok receiptFields)
                  (ok (AgentCard
                    :name "Leon"
                    :acceptedKeys (m/acceptedKeys)
                    :allowlist allowlist
                    :deliverables (pairFirst loopFacts)
                    :backends backends
                    :receiptFields receiptFields
                    :escalateForm (pairSecond loopFacts)))))))))))

fn formatCardAsn card: AgentCard -> String
  (let [lines (list
          "(:agentCard"
          (str "  :agent \"" card.name "\"")
          (str "  :acceptedKeys (" (stringJoin (map (fn [k] (str "\"" k "\"")) card.acceptedKeys) " ") ")")
          (str "  :allowlist (" (stringJoin (map (fn [op] (str "\"" op "\"")) card.allowlist) " ") ")")
          (str "  :deliverables (" (stringJoin (map (fn [d] (str ":" d)) card.deliverables) " ") ")")
          "  :backends ("
          (stringJoin (map (fn [b]
                            (str "    (:backend \"" b.name "\")"))
                          card.backends) "\n")
          "  )"
          (str "  :receiptFields (" (stringJoin (map (fn [f] (str "\"" f "\"")) card.receiptFields) " ") ")")
          (str "  :escalateForm \"" (stringReplace (stringReplace card.escalateForm "\\" "\\\\") "\"" "\\\"") "\"")
          ")")]
    (stringJoin lines "\n"))

fn ! main argv: (List String) -> (Result Int64 String)
  (let [root (if (and (not (listEmpty? argv)) (not (stringStartsWith? (c/firstOf argv) "-")))
               (c/firstOf argv)
               ".")
        cardResult (buildCard root)]
    (match cardResult
      ((err e) (err e))
      ((ok card)
        (do
          (println (formatCardAsn card))
          (ok 0)))))
