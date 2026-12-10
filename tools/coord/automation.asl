(module asl-tools/coord/automation
  :x [AutoRow Err Registry Act knownIds allowedKeys parse validate load decide? autoRow operatorNewer? valueText]
  :i [(asl-syntax/asl/asn :a asn)])

(schema AutoRow
  (:f id String)
  (:f on Bool)
  (:f dry Bool)
  (:f thresholds (List (Pair String String)))
  (:f method String)
  (:f date String)
  (:f keys (List String)))

(schema Err
  (:f kind String)
  (:f file String)
  (:f key String)
  (:f msg String))

(schema Registry
  (:f file String)
  (:f rows (List AutoRow))
  (:f errs (List Err)))

(schema Act
  (:f id String)
  (:f act String)
  (:f unit String)
  (:f why String)
  (:f evidence (List String))
  (:f undo String)
  (:f dry Bool)
  (:f at Int64))

fn knownIds -> (List String)
  (list "loadGovernor" "landTrigger" "infraReturn" "backlogCap" "stageLiveness" "rescue" "deployAfterLand" "advisoryReview")

fn allowedKeys -> (List String)
  (list ":id" ":on" ":dry" ":thresholds" ":method" ":date")

fn operatorKinds -> (List String)
  (list ":hold" ":release" ":holdIntent" ":operatorNote" ":operatorLand" ":operatorFix" ":operatorClose"
        ":requeue" ":remodel" ":rebrief" ":closeStage" ":priority" ":pin" ":unpin" ":stop" ":resume"
        ":spend" ":tokenCap" ":writerPause" ":providerHop" ":providerDrop" ":witness-by-operator"
        ":batchReturn" ":standIn" ":probe" ":hostHealth" ":brakesMeasure" ":spendAttrib" ":aliasSpend"
        ":tokenTrial" ":chainHeadAlarm")

fn q s: String -> String
  (let [(a (stringReplace s "\\" "\\\\"))
        (b (stringReplace a "\"" "\\\""))]
    (str "\"" (stringReplace b "\n" "\\n") "\""))

fn qList items: (List String) -> String
  (str "(" (stringJoin (map q items) " ") ")")

fn valueText v: asn/AsnValue -> String
  (match v
    ((asn/asnInt lex) lex)
    ((asn/asnFloat lex) lex)
    ((asn/asnStr lex) (optionOr (asn/asnStringValue v) lex))
    ((asn/asnSym name) name)
    ((asn/asnKw k) k)
    ((asn/asnBool b) (if b "true" "false"))
    ((asn/asnVec items) (str "(" (stringJoin (map valueText items) " ") ")"))
    ((asn/asnUnit) "")
    (_ ""))

fn textOf v: (Option asn/AsnValue) -> String
  (match v
    ((none) "")
    ((some x) (valueText x)))

fn boolOf v: (Option asn/AsnValue) -> (Option Bool)
  (match v
    ((none) (none))
    ((some x)
      (match x
        ((asn/asnBool b) (some b))
        ((asn/asnSym name) (if (= name "true") (some true) (if (= name "false") (some false) (none))))
        (_ (none)))))

fn fieldOf fields: (List asn/AsnField) key: String -> (Option asn/AsnValue)
  (match (listFind (fn [(f asn/AsnField)] -> Bool (= f.key key)) fields)
    ((some f) (some f.val))
    ((none) (none)))

fn pairOf v: asn/AsnValue -> (List (Pair String String))
  (match v
    ((asn/asnPair k val) (list (pair (valueText k) (valueText val))))
    ((asn/asnTagged tag fields children)
      (cons (pair tag (stringJoin (map valueText children) " "))
            (map (fn [(f asn/AsnField)] -> (Pair String String) (pair f.key (valueText f.val))) fields)))
    ((asn/asnRec fields)
      (map (fn [(f asn/AsnField)] -> (Pair String String) (pair f.key (valueText f.val))) fields))
    (_ (list)))

fn thresholdPairs v: (Option asn/AsnValue) -> (List (Pair String String))
  (match v
    ((none) (list))
    ((some x)
      (match x
        ((asn/asnRec fields)
          (map (fn [(f asn/AsnField)] -> (Pair String String) (pair f.key (valueText f.val))) fields))
        ((asn/asnTagged tag fields children)
          (cons (pair tag (stringJoin (map valueText children) " "))
                (map (fn [(f asn/AsnField)] -> (Pair String String) (pair f.key (valueText f.val))) fields)))
        ((asn/asnVec items) (listFlatMap pairOf items))
        (_ (list)))))

fn rowOf v: asn/AsnValue -> (Option AutoRow)
  (match v
    ((asn/asnTagged t fields _)
      (if (= t ":auto")
        (some (AutoRow
                :id (textOf (fieldOf fields ":id"))
                :on (optionOr (boolOf (fieldOf fields ":on")) false)
                :dry (optionOr (boolOf (fieldOf fields ":dry")) false)
                :thresholds (thresholdPairs (fieldOf fields ":thresholds"))
                :method (textOf (fieldOf fields ":method"))
                :date (textOf (fieldOf fields ":date"))
                :keys (map (fn [(f asn/AsnField)] -> String f.key) fields)))
        (none)))
    (_ (none)))

fn rowsOf forms: (List asn/AsnValue) acc: (List AutoRow) -> (Result (List AutoRow) String)
  (match (listHead forms)
    ((none) (ok (listReverse acc)))
    ((some v)
      (match (rowOf v)
        ((none) (err "automation.asn: a form is not an (:auto ...) row"))
        ((some r) (rowsOf (optionOr (listTail forms) (list)) (cons r acc))))))

fn parse text: String -> (Result (List AutoRow) String)
  (match (asn/asnReadForms text)
    ((err e) (err e))
    ((ok forms) (rowsOf forms (list))))

fn thresholdOf r: AutoRow key: String -> (Option String)
  (optionMap pairSecond (listFind (fn [(p (Pair String String))] -> Bool (= (pairFirst p) key)) r.thresholds))

fn maxKeyOf k: String -> String
  (str ":max" (optionOr (stringSlice k 4 (stringLength k)) ""))

fn minGtMax? r: AutoRow p: (Pair String String) -> Bool
  (let [(k (pairFirst p))]
    (if (stringStartsWith? k ":min")
      (match (thresholdOf r (maxKeyOf k))
        ((none) false)
        ((some mv)
          (match (stringToFloat64 (pairSecond p))
            ((none) false)
            ((some mn)
              (match (stringToFloat64 mv)
                ((none) false)
                ((some mx) (> mn mx)))))))
      false))

fn unknownIdErrs file: String known: (List String) r: AutoRow -> (List Err)
  (if (listContains? known r.id) (list)
    (list (Err :kind "unknownId" :file file :key r.id :msg (str "unknown automation id " r.id))))

fn unknownKeyErrs file: String r: AutoRow -> (List Err)
  (map (fn [(k String)] -> Err
         (Err :kind "unknownKey" :file file :key k :msg (str "unknown key " k " in automation " r.id)))
       (filter (fn [(k String)] -> Bool (not (listContains? (allowedKeys) k))) r.keys))

fn requiredErrs file: String r: AutoRow -> (List Err)
  (listAppend
    (listAppend
      (if (listContains? r.keys ":on") (list)
        (list (Err :kind "missingOn" :file file :key ":on" :msg (str "automation " r.id " has no :on"))))
      (if (listContains? r.keys ":dry") (list)
        (list (Err :kind "missingDry" :file file :key ":dry" :msg (str "automation " r.id " has no :dry")))))
    (listAppend
      (if (stringEmpty? r.method)
        (list (Err :kind "missingMethod" :file file :key ":method" :msg (str "automation " r.id " has no :method")))
        (list))
      (if (stringEmpty? r.date)
        (list (Err :kind "missingDate" :file file :key ":date" :msg (str "automation " r.id " has no :date")))
        (list))))

fn minMaxErrs file: String r: AutoRow -> (List Err)
  (map (fn [(p (Pair String String))] -> Err
         (Err :kind "minGtMax" :file file :key (pairFirst p)
              :msg (str "threshold " (pairFirst p) " " (pairSecond p) " exceeds " (maxKeyOf (pairFirst p)) " " (optionOr (thresholdOf r (maxKeyOf (pairFirst p))) ""))))
       (filter (fn [(p (Pair String String))] -> Bool (minGtMax? r p)) r.thresholds))

fn rowErrs file: String known: (List String) r: AutoRow -> (List Err)
  (listAppend
    (listAppend (unknownIdErrs file known r) (unknownKeyErrs file r))
    (listAppend (requiredErrs file r) (minMaxErrs file r)))

fn validate file: String known: (List String) rows: (List AutoRow) -> (List Err)
  (listFlatMap (fn [(r AutoRow)] -> (List Err) (rowErrs file known r)) rows)

fn load file: String text: String -> Registry
  (match (parse text)
    ((err e) (Registry :file file :rows (list) :errs (list (Err :kind "parse" :file file :key "" :msg e))))
    ((ok rows) (Registry :file file :rows rows :errs (validate file (knownIds) rows))))

fn decide? row: AutoRow -> String
  (cond
    ((not row.on) "off")
    (row.dry "dry")
    (else "act"))

fn autoRow a: Act -> String
  (str "(:auto :id " (q a.id) " :act " (q a.act) " :unit " (q a.unit) " :why " (q a.why)
       " :evidence " (qList a.evidence) " :undo " (q a.undo) " :dry " (if a.dry "true" "false")
       " :at " (stringFromInt64 a.at) ")")

fn headOf line: String -> String
  (let [(t (stringTrim line))]
    (if (stringStartsWith? t "(")
      (optionOr (listHead (stringSplit (optionOr (stringSlice t 1 (stringLength t)) "") " ")) "")
      ""))

fn unitOf line: String -> String
  (match (stringIndexOf line " :unit ")
    ((none) "")
    ((some i)
      (let [(rest (optionOr (stringSlice line (+ i 7) (stringLength line)) ""))
            (bare (if (stringStartsWith? rest "\"") (optionOr (stringSlice rest 1 (stringLength rest)) "") rest))
            (cut (fn [(s String) (m String)] -> String (optionOr (listHead (stringSplit s m)) "")))]
        (cut (cut (cut bare "\"") " ") ")"))))

fn atOf line: String -> Int64
  (match (stringIndexOf line " :at ")
    ((none) -1)
    ((some i)
      (let [(rest (optionOr (stringSlice line (+ i 5) (stringLength line)) ""))
            (tok (optionOr (listHead (stringSplit rest " ")) ""))
            (clean (optionOr (listHead (stringSplit tok ")")) ""))]
        (optionOr (stringToInt64 (stringTrim clean)) -1))))

fn operatorRowOn? line: String unit: String -> Bool
  (and (listContains? (operatorKinds) (headOf line)) (= (unitOf line) unit))

fn operatorNewer? rows: (List String) unit: String autoAt: Int64 -> Bool
  (match (listLast (filter (fn [(l String)] -> Bool (operatorRowOn? l unit)) rows))
    ((none) false)
    ((some l) (> (atOf l) autoAt)))
