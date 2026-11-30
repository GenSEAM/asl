(module asl-know/layerLog
  :x [intAfter hashesOf cardsOf distinct runRow summaryRow rowOfFile! allHashes! main]
  :i [(asl-know/scan :a sc)])

fn digitsFrom s: String i: Int64 acc: Int64 -> Int64
  (if (>= i (stringLength s)) acc
    (let [(k (charCode (optionOr (stringSliceUtf8 s i (+ i 1)) "")))]
      (if (and (>= k 48) (<= k 57)) (digitsFrom s (+ i 1) (+ (* acc 10) (- k 48))) acc)))

fn intAfter line: String key: String -> (Option Int64)
  (match (stringIndexOf line (str key " "))
    ((none) (none))
    ((some at) (let [(i (+ at (+ (stringLength key) 1)))]
      (if (and (< i (stringLength line)) (let [(k (charCode (optionOr (stringSliceUtf8 line i (+ i 1)) "")))] (and (>= k 48) (<= k 57)))) (some (digitsFrom line i 0)) (none)))))

fn isHashRow line: String -> Bool
  (and (stringStartsWith? line "(:turn ") (stringContains? line " :prefixHash \""))

fn hashesOf text: String -> (List String)
  (map (fn [(l String)] -> String (optionOr (sc/fieldAfter l ":prefixHash") "")) (filter isHashRow (stringLines text)))

fn cardsOfLine line: String -> (List String)
  (match (stringIndexOf line " :attractors (")
    ((none) (list))
    ((some at)
      (let [(rest (optionOr (stringSliceUtf8 line (+ at 14) (stringLength line)) ""))]
        (match (stringIndexOf rest ")")
          ((none) (list))
          ((some e) (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit (optionOr (stringSliceUtf8 rest 0 e) "") " ")))))))

fn distinct xs: (List String) -> (List String)
  (fold (fn [(acc (List String)) (x String)] -> (List String) (if (listContains? acc x) acc (listAppend acc (list x)))) (list) xs)

fn cardsOf text: String -> (List String)
  (distinct (listFlatMap cardsOfLine (filter isHashRow (stringLines text))))

fn firstLineWith text: String head: String -> String
  (optionOr (listFind (fn [(l String)] -> Bool (stringStartsWith? l head)) (stringLines text)) "")

fn q s: String -> String
  (str "\"" s "\"")

; (:m :ref KP-BASE :do "one journal to one row: in1 and cached1 are the provider input and cached tokens of turn 1, sentBytes the turn-1 task message, sysTokEst = in1 - ceil(sentBytes/3.6) estimates the system prefix tokens (L0 plus env) because the journal never records the prefix text; stable is true when every prefixHash row of the run agrees, none when the run has no such row")
fn runRow id: String text: String -> String
  (let [(usage (firstLineWith text "(:usage :in "))
        (sent (optionOr (sc/fieldAfter (firstLineWith text "(:turn 1 :sent ") ":sent") ""))
        (in1 (optionOr (intAfter usage ":in") 0))
        (sentBytes (stringLength sent))
        (hs (hashesOf text))
        (dh (distinct hs))]
    (str "(:run :id " (q id) " :turns " (stringFromInt64 (listLength (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:usage :in ")) (stringLines text))))
         " :in1 " (stringFromInt64 in1) " :cached1 " (stringFromInt64 (optionOr (intAfter usage ":cached") 0))
         " :sentBytes " (stringFromInt64 sentBytes) " :sysTokEst " (stringFromInt64 (- in1 (/ (+ (* sentBytes 10) 35) 36)))
         " :hashes " (stringFromInt64 (listLength hs)) " :distinctHashes " (stringFromInt64 (listLength dh))
         " :stable " (cond ((listEmpty? hs) "none") ((= (listLength dh) 1) "true") (else "false"))
         " :cards (" (stringJoin (map q (cardsOf text)) " ") "))"))

fn ! rowOfFile! path: String -> String
  (match (fileReadString path)
    ((err e) (str "(:run :id " (q path) " :error " (q e) ")"))
    ((ok t) (runRow path t)))

fn ! allHashes! paths: (List String) -> (List String)
  (distinct (listFlatMap (fn [(p String)] -> (List String) (hashesOf (resultOr (fileReadString p) ""))) paths))

fn summaryRow rows: (List String) hashes: (List String) -> String
  (let [(est (listSort (filter (fn [(n Int64)] -> Bool (> n 0)) (map (fn [(r String)] -> Int64 (optionOr (intAfter r ":sysTokEst") 0)) rows))))
        (n (listLength est))]
    (str "(:layerLog :runs " (stringFromInt64 (listLength rows)) " :withSysEst " (stringFromInt64 n)
         " :sysTokEstMin " (stringFromInt64 (optionOr (listGet est 0) 0))
         " :sysTokEstP50 " (stringFromInt64 (optionOr (listGet est (/ n 2)) 0))
         " :sysTokEstMax " (stringFromInt64 (optionOr (listLast est) 0))
         " :distinctHashesAcrossRuns " (stringFromInt64 (listLength hashes))
         " :prefixStable " (cond ((listEmpty? hashes) "none") ((= (listLength hashes) 1) "true") (else "false")) ")"))

fn ! main args: (List String) -> (Result Int64 String)
  (if (listEmpty? args)
    (do (println "(:layerLog :usage \"JOURNAL... : per-run L0 estimate, prefixHash stability and turn-card ids\")") (ok 2))
    (let [(rows (map rowOfFile! args))]
      (do (fold (fn [(a Bool) (r String)] -> Bool (do (println r) a)) true rows)
          (println (summaryRow rows (allHashes! args)))
          (ok 0))))
