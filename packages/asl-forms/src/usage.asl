(module asl-forms/usage :x [recordUsage! recordUsageIn! recordUsageLimitIn! rotateDecided! usageRow errCodeOf shapeOf usageDir!] :i [(asl-forms/kernel :a k) (aslMem/simhash :a sh)])

fn q s: String -> String
  (str "\"" (k/escapeAsnVal s) "\"")

fn errCodeOf out: String code: Int64 -> String
  (if (= code 0) ""
    (let [(i (stringIndexOf out ":error-code \""))]
      (match i
        ((some n) (let [(rest (optionOr (stringSlice out (+ n 13) (stringLength out)) ""))] (optionOr (listHead (stringSplit rest "\"")) "")))
        ((none)
          (match (stringIndexOf out ":error ")
            ((some n) (let [(rest (optionOr (stringSlice out (+ n 7) (stringLength out)) ""))] (optionOr (listHead (stringSplit rest " ")) "")))
            ((none) (str "exit" (stringFromInt64 code))))))))

fn shapeOf payload: String -> String
  (let [(steps (map k/parseStep (k/extractSteps payload)))]
    (stringJoin (map (fn [(p k/ParsedStep)] -> String (str p.op ":" (stringJoin (listSort (mapKeys p.kwargs)) ","))) steps) "+"))

fn firstOp payload: String -> String
  (let [(steps (map k/parseStep (k/extractSteps payload)))]
    (match (listHead steps) ((some p) p.op) ((none) "")))

fn usageRow atMs: Int64 client: String session: String unit: String payload: String outText: String code: Int64 ms: Int64 -> String
  (str "(:use :at " (stringFromInt64 atMs) " :client " (q client) " :session " (q session) " :unit " (q unit)
       " :op " (q (firstOp payload)) " :shape " (q (shapeOf payload)) " :argsHash \"" (stringFromInt64 (sh/fnv1a64 payload)) "\""
       " :inB " (stringFromInt64 (stringLength payload)) " :outB " (stringFromInt64 (stringLength outText)) " :ms " (stringFromInt64 ms)
       " :err " (q (errCodeOf outText code)) ")")

fn ! usageDir! -> String
  (let [(home (optionOr (envGet "HOME") ""))]
    (if (stringEmpty? home) "" (str home "/.asl/run/usage")))

; (:m :do "rotation is single-winner: the caller saw a size past the limit, then takes the lock file (O_EXCL) and rechecks the size under it, so two writers that both saw a big file cannot rotate twice and the second rename cannot move the fresh file; a loser skips rotation and appends, which O_APPEND by path keeps atomic; a lock older than 60 s is a dead rotator and is cleared")
fn ! rotateDecided! path: String limit: Int64 -> Bool
  (let [(lock (str path ".rot"))
        (got (fileCreateExclusive lock (stringFromInt64 (procSelf))))]
    (match got
      ((err _)
        (do (match (fileStat lock)
              ((ok st) (if (> (- (/ (nowNs) 1000000000) st.mtime) 60) (do (pathRemove lock) ()) ()))
              ((err _) ()))
            false))
      ((ok _)
        (let [(big (> (resultOr (fileSize path) 0) limit))
              (moved (if big (pathRename path (str (optionOr (stringSlice path 0 (- (stringLength path) 4)) path) "." (stringFromInt64 (nowNs)) "." (stringFromInt64 (procSelf)) ".asn")) (ok ())))
              (unlocked (pathRemove lock))]
          (and big (ok? moved))))))

; (:m :do "a usage row is telemetry: a failed write is reported once on stderr and never changes the form call's output or exit code; the file rotates past the limit")
fn ! recordUsageLimitIn! dir: String limit: Int64 client: String session: String unit: String payload: String outText: String code: Int64 ms: Int64 -> Bool
  (if (stringEmpty? dir)
    (do (eprintln "asl: usage row not written: no HOME") false)
    (let [(path (str dir "/toolCalls.asn"))
          (mk (dirCreate dir))
          (rot (if (> (resultOr (fileSize path) 0) limit) (rotateDecided! path limit) false))
          (row (usageRow (/ (nowNs) 1000000) client session unit payload outText code ms))
          (w (match mk ((err e) (err e)) ((ok _) (fileAppend path (str row "\n")))))]
      (match w
        ((ok _) true)
        ((err e) (do (eprintln (str "asl: usage row not written: " e)) false)))))

fn ! recordUsageIn! dir: String client: String session: String unit: String payload: String outText: String code: Int64 ms: Int64 -> Bool
  (recordUsageLimitIn! dir 10485760 client session unit payload outText code ms)

fn ! recordUsage! client: String payload: String outText: String code: Int64 ms: Int64 -> Bool
  (let [(agent (optionOr (envGet "ASL_AGENT") "")) (session (optionOr (envGet "ASL_SESSION") "")) (unit (optionOr (envGet "ASL_UNIT") ""))]
    (recordUsageIn! (usageDir!) (if (not (stringEmpty? client)) client (if (stringEmpty? agent) "unknown" agent)) session unit payload outText code ms))
