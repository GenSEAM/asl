(module asl-tools/mesh/tests/tmpSweepTest
  :x [runTests]
  :i [(asl-tools/mesh/tmpSweep :a ts)])

fn findDeadPid n: Int64 -> Int64
  (if (ok? (fileStat (str "/proc/" (stringFromInt64 n))))
    (findDeadPid (+ n 1))
    n)

fn ! runTests -> Bool
  (let [root (str "/tmp/tmpSweepTest-" (stringFromInt64 (procSelf)))
        _gone (pathRemove root)
        made (dirCreate root)
        deadPid (findDeadPid 2147483000)
        ownPid (procSelf)
        deadPath (str root "/cmdTest-" (stringFromInt64 deadPid))
        ownPath (str root "/cmdTest-" (stringFromInt64 ownPid))
        otherPath (str root "/keepme-" (stringFromInt64 deadPid))
        madeDead (dirCreate deadPath)
        madeOwn (dirCreate ownPath)
        madeOther (dirCreate otherPath)
        removed (ts/sweepDeadDirs! root "cmdTest-")]
    (do
      (assert (ok? made) "scratch root created")
      (assert (ok? madeDead) "dead-pid cmdTest dir planted")
      (assert (ok? madeOwn) "own-pid cmdTest dir planted")
      (assert (ok? madeOther) "other-name dir planted")
      (assert (not (fileExists? deadPath)) "start sweep removes planted dead-pid cmdTest dir")
      (assert (fileExists? ownPath) "start sweep keeps cmdTest dir named after own live pid")
      (assert (fileExists? otherPath) "start sweep leaves other-name dir untouched")
      (assert (= removed 1) "sweep reports exactly one removal")
      (pathRemove ownPath)
      (pathRemove otherPath)
      (pathRemove root)
      true))
