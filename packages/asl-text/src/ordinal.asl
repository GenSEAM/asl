(module asl-text/ordinal :x [ordinal] :i [])

fn ordinalSuffix n: Int64 -> String
  (let [(s (stringFromInt64 n))
        (digits (if (stringStartsWith? s "-")
                    (optionOr (stringSlice s 1 (stringLength s)) "")
                    s))
        (len (stringLength digits))
        (last2str (if (> len 1)
                      (optionOr (stringSlice digits (- len 2) len) digits)
                      digits))
        (last2 (optionOr (stringToInt64 last2str) 0))
        (last1 (mod last2 10))]
    (if (and (> last2 10) (< last2 14))
        "th"
        (if (= last1 1) "st"
            (if (= last1 2) "nd"
                (if (= last1 3) "rd" "th")))))

fn ordinal n: Int64 -> String
  (stringConcat (stringFromInt64 n) (ordinalSuffix n))
