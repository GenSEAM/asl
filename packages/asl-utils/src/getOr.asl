(module asl-utils/getOr
  :x [listGetOr listHeadOr listLastOr]
  :i [])

; (:m :do "listGetOr returns the element at index i, or a default when the index is out of range or negative")
fn listGetOr xs: (List T) i: Int64 d: T -> T
  (optionOr (listGet xs i) d)

; (:m :do "listHeadOr returns the first element of a list, or a default when the list is empty")
fn listHeadOr xs: (List T) d: T -> T
  (optionOr (listHead xs) d)

; (:m :do "listLastOr returns the last element of a list, or a default when the list is empty")
fn listLastOr xs: (List T) d: T -> T
  (optionOr (listLast xs) d)
