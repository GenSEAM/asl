(module asl-proc/tests/procListNativeTest
  :x [runTests]
  :i [(asl-proc/list :a list)])

fn contains? xs: (List Int64) v: Int64 -> Bool
  (listAny? (fn [(x Int64)] -> Bool (= x v)) xs)

fn ! runTests -> Bool
  (let [(self (procSelf))
        (pids (resultOr (list/listPids!) (list)))
        (desc (resultOr (list/descendantPids! self) (list)))
        (absent (resultOr (list/descendantPids! 999999999) (list)))]
    (do
      (assert (ok? (list/listPids!)) "listPids! is ok")
      (assert (contains? pids self) "listPids! includes this process")
      (assert (listAll? (fn [(p Int64)] -> Bool (contains? pids p)) desc) "every descendant is a listed pid")
      (assert (not (contains? desc self)) "a process is not its own descendant")
      (assert (listEmpty? absent) "a pid absent from the snapshot has no descendants")
      true))
