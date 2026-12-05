(module asl-utils/envFlag
  :x [envBoolParse envChoiceParse envBool!]
  :i [])

fn truthy s: String -> (Option Bool)
  (if (or (= s "1") (or (= s "true") (or (= s "yes") (or (= s "on") (= s "y")))))
    (some true)
    (if (or (= s "0") (or (= s "false") (or (= s "no") (or (= s "off") (= s "n")))))
      (some false)
      (none)))

fn envBoolParse name: String raw: (Option String) fallback: Bool -> (Result Bool String)
  (match raw
    ((none) (ok fallback))
    ((some s)
      (let [(t (stringLower (stringTrim s)))]
        (match (truthy t)
          ((some b) (ok b))
          ((none) (err (str name ": not a boolean: " s)))))))

fn envChoiceParse name: String raw: (Option String) allowed: (List String) fallback: String -> (Result String String)
  (match raw
    ((none) (ok fallback))
    ((some s)
      (let [(want (stringLower (stringTrim s)))]
        (match (listFind (fn [(c String)] -> Bool (= (stringLower c) want)) allowed)
          ((some c) (ok c))
          ((none) (err (str name ": not one of " (stringJoin allowed "|") ": " s)))))))

fn envBool! name: String fallback: Bool -> (Result Bool String)
  (envBoolParse name (envGet name) fallback)
