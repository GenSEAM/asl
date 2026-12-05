(module asl-utils/blank
  :x [blank? notBlank?]
  :i [])

; (:m :do "true when s is null or empty after trimming")
fn blank? s: String -> Bool
  (stringEmpty? (stringTrim s))

; (:m :do "true when s is neither null nor empty after trimming")
fn notBlank? s: String -> Bool
  (not (blank? s))
