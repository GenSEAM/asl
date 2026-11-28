(module asl-target-llvm/cpuProfileView
  :x [View Site defaultView viewFlag? viewOf viewEnv nextSuffix permilleOf pctText sitesOf showText]
  :i [])

; (:m :ref PROF-SAMPLE :do "the page a cpuProfile build prints at exit and asl profile show prints from the saved table are the same text: both filter by self permille, self samples and a name substring, page by top, and point at the next page; this module is the ASL side, cpuProfile emits the same rules as IR")
schema View
  top: Int64
  page: Int64
  minPermille: Int64
  minSamples: Int64
  byTotal: Bool
  fn: String

schema Site
  fn: String
  self: Int64
  total: Int64

fn defaultView -> View
  (View :top 20 :page 1 :minPermille 5 :minSamples 0 :byTotal false :fn "")

fn viewFlag? a: String -> Bool
  (listContains? (list "--top" "--page" "--min-pct" "--min-samples" "--fn" "--sort") a)

; (:m :ref PROF-SAMPLE :do "a percent is read to one decimal (0.5, 2, 12.25 -> 5, 20, 122 permille), so the filter compares integers exactly as the IR does")
fn permilleOf text: String -> (Option Int64)
  (let [(parts (stringSplit text "."))
        (whole (stringToInt64 (optionOr (listHead parts) "")))
        (frac (optionOr (listGet parts 1) "0"))
        (tenth (stringToInt64 (if (stringEmpty? frac) "0" (optionOr (stringSlice frac 0 1) "0"))))]
    (match whole
      ((none) (none))
      ((some w) (match tenth
                  ((none) (none))
                  ((some t) (if (or (< w 0) (> (listLength parts) 2)) (none) (some (+ (* w 10) t))))))))

fn positive text: String -> (Option Int64)
  (match (stringToInt64 text)
    ((some n) (if (>= n 0) (some n) (none)))
    ((none) (none)))

fn viewStep acc: (Result View String) args: (List String) -> (Result View String)
  (match acc
    ((err e) (err e))
    ((ok v)
      (if (< (listLength args) 2)
        (if (or (listEmpty? args) (not (viewFlag? (optionOr (listHead args) "")))) (ok v) (err (str "ERR_USAGE: " (optionOr (listHead args) "") " needs a value")))
        (let [(flag (optionOr (listHead args) ""))
              (value (optionOr (listGet args 1) ""))
              (rest (listDrop args 2))
              (bad (err (str "ERR_USAGE: " flag " " value " is not a valid value")))]
          (cond
            ((= flag "--top") (match (positive value) ((some n) (if (= n 0) bad (viewStep (ok (View :top n :page v.page :minPermille v.minPermille :minSamples v.minSamples :byTotal v.byTotal :fn v.fn)) rest))) ((none) bad)))
            ((= flag "--page") (match (positive value) ((some n) (if (= n 0) bad (viewStep (ok (View :top v.top :page n :minPermille v.minPermille :minSamples v.minSamples :byTotal v.byTotal :fn v.fn)) rest))) ((none) bad)))
            ((= flag "--min-pct") (match (permilleOf value) ((some n) (viewStep (ok (View :top v.top :page v.page :minPermille n :minSamples v.minSamples :byTotal v.byTotal :fn v.fn)) rest)) ((none) bad)))
            ((= flag "--min-samples") (match (positive value) ((some n) (viewStep (ok (View :top v.top :page v.page :minPermille v.minPermille :minSamples n :byTotal v.byTotal :fn v.fn)) rest)) ((none) bad)))
            ((= flag "--fn") (if (or (stringEmpty? value) (stringContains? value " ")) bad (viewStep (ok (View :top v.top :page v.page :minPermille v.minPermille :minSamples v.minSamples :byTotal v.byTotal :fn value)) rest)))
            ((= flag "--sort") (cond ((= value "self") (viewStep (ok (View :top v.top :page v.page :minPermille v.minPermille :minSamples v.minSamples :byTotal false :fn v.fn)) rest))
                                     ((= value "total") (viewStep (ok (View :top v.top :page v.page :minPermille v.minPermille :minSamples v.minSamples :byTotal true :fn v.fn)) rest))
                                     (else bad)))
            (else (viewStep (ok v) (listDrop args 1))))))))

; (:m :ref PROF-SAMPLE :do "flags come as pairs; words that are not view flags (--profile cpu, --profile-out F) are skipped")
fn viewOf args: (List String) -> (Result View String)
  (viewStep (ok (defaultView)) args)

fn pctText part: Int64 whole: Int64 -> String
  (let [(p (if (<= whole 0) 0 (/ (* part 1000) whole)))]
    (str (/ p 10) "." (mod p 10)))

; (:m :ref PROF-SAMPLE :do "the flags that differ from the defaults, so the footer's next command keeps the reader's filters")
fn nextSuffix v: View -> String
  (str (if (= v.top 20) "" (str " --top " v.top))
       (if (= v.minPermille 5) "" (str " --min-pct " (/ v.minPermille 10) "." (mod v.minPermille 10)))
       (if (= v.minSamples 0) "" (str " --min-samples " v.minSamples))
       (if v.byTotal " --sort total" "")
       (if (stringEmpty? v.fn) "" (str " --fn " v.fn)))

; (:m :ref PROF-SAMPLE :do "the child env of a profiled run: top, page, min permille, min samples and sort as one line the IR reads with sscanf, the name filter and the next-page suffix apart")
fn viewEnv v: View -> (List String)
  (listAppend (list (str "ASL_CPU_PROFILE_VIEW=" v.top " " v.page " " v.minPermille " " v.minSamples " " (if v.byTotal 1 0)))
              (listAppend (if (stringEmpty? v.fn) (list) (list (str "ASL_CPU_PROFILE_FN=" v.fn)))
                          (list (str "ASL_CPU_PROFILE_NEXT=" (nextSuffix v)))))

fn field row: String key: String -> String
  (let [(tokens (filter (fn [(t String)] -> Bool (not (stringEmpty? t))) (stringSplit row " ")))]
    (match (listIndexOf tokens key)
      ((some i) (stringReplace (stringReplace (optionOr (listGet tokens (+ i 1)) "") ")" "") "\"" ""))
      ((none) "")))

fn intField row: String key: String -> Int64
  (optionOr (stringToInt64 (field row key)) 0)

fn sitesOf text: String -> (List Site)
  (map (fn [(r String)] -> Site (Site :fn (field r ":fn") :self (intField r ":self") :total (intField r ":total")))
       (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:cpuSite ")) (stringSplit text "\n")))

fn siteSelf s: Site -> Int64
  s.self

fn rowText rank: Int64 s: Site samples: Int64 -> String
  (str "(:cpuSite :rank " rank " :fn \"" s.fn "\" :self " s.self " :total " s.total " :selfPct " (pctText s.self samples) " :totalPct " (pctText s.total samples) ")")

fn passes? v: View s: Site samples: Int64 -> Bool
  (and (>= (* s.self 1000) (* v.minPermille samples))
       (and (>= s.self v.minSamples)
            (or (stringEmpty? v.fn) (stringContains? s.fn v.fn))))

fn ranked sites: (List Site) byTotal: Bool -> (List (Pair Int64 Site))
  (let [(ordered (if byTotal (listSortBy (fn [(s Site)] -> Int64 (- 0 (+ (* s.total 4294967296) s.self))) sites) sites))]
    (map (fn [(i Int64)] -> (Pair Int64 Site) (pair (+ i 1) (optionOr (listGet ordered i) (Site :fn "?" :self 0 :total 0)))) (range 0 (listLength ordered))))

; (:m :ref PROF-SAMPLE :do "text is a saved table (header, then rows by self); the result is the header, the rows of the asked page among those passing the filters, and the footer, each line ending in a newline as on stderr")
fn showText text: String path: String v: View -> String
  (let [(head (optionOr (listHead (filter (fn [(l String)] -> Bool (stringStartsWith? l "(:cpuProfile ")) (stringSplit text "\n"))) "(:cpuProfile :samples 0)"))
        (samples (intField head ":samples"))
        (sites (sitesOf text))
        (all (ranked sites v.byTotal))
        (passing (filter (fn [(p (Pair Int64 Site))] -> Bool (passes? v (pairSecond p) samples)) all))
        (hidden (filter (fn [(p (Pair Int64 Site))] -> Bool (not (passes? v (pairSecond p) samples))) all))
        (shown (listTake (listDrop passing (* (- v.page 1) v.top)) v.top))
        (count (listLength passing))
        (pages (if (= count 0) 1 (/ (+ count (- v.top 1)) v.top)))
        (hiddenSelf (fold (fn [(acc Int64) (p (Pair Int64 Site))] -> Int64 (+ acc (siteSelf (pairSecond p)))) 0 hidden))
        (next (if (and (not (stringEmpty? path)) (< v.page pages)) (str "asl profile show " path " --page " (+ v.page 1) (nextSuffix v)) ""))]
    (str (stringJoin (listAppend (cons head (map (fn [(p (Pair Int64 Site))] -> String (rowText (pairFirst p) (pairSecond p) samples)) shown))
                                 (list (str "(:cpuProfile :shown " (listLength shown) " :total " (listLength all) " :page " v.page " :pages " pages
                                            " :hidden " (listLength hidden) " :hiddenPct " (pctText hiddenSelf samples) " :next \"" next "\")")))
                     "\n")
         "\n"))
