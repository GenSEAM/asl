(module asl-tools/mesh/tmpSweep
  :x [sweepDeadDirs!]
  :i [])

fn shq s: String -> String
  (str "'" (stringReplace s "'" "'\\''") "'")

fn digitsOnly? s: String -> Bool
  (and (not (stringEmpty? s))
       (listAll? (fn [c] (and (>= (charCode c) 48) (<= (charCode c) 57))) (stringChars s)))

fn pidAlive? p: Int64 -> Bool
  (ok? (fileStat (str "/proc/" (stringFromInt64 p))))

fn ownedBySelf? p: String -> Bool
  (match (procSpawnv (list "/bin/sh" "-c" (str "test -d " (shq p) " && test -O " (shq p))) (none) (none))
    ((err _) false)
    ((ok sp)
      (do
        (fdClose sp.stdin)
        (fdClose sp.stdout)
        (fdClose sp.stderr)
        (match (procWaitPid sp.pid false)
          ((ok code) (= (optionOr code -1) 0))
          ((err _) false)))))

fn pidSuffix name: String prefix: String -> Int64
  (let [plen (stringLength prefix)
        n (stringLength name)]
    (if (and (> n plen) (stringStartsWith? name prefix))
      (let [rest (optionOr (stringSlice name plen n) "")]
        (if (digitsOnly? rest) (optionOr (stringToInt64 rest) -1) -1))
      -1))

fn ! sweepDeadDirs! root: String prefix: String -> Int64
  (let [entries (resultOr (dirList root) (list))
        selfPid (procSelf)
        stale? (fn [name]
                 (let [p (pidSuffix name prefix)
                       full (str root "/" name)]
                   (and (> p 0)
                        (not (= p selfPid))
                        (not (pidAlive? p))
                        (ownedBySelf? full)
                        (ok? (pathRemove full)))))]
    (fold (fn [n name] (+ n (if (stale? name) 1 0))) 0 entries))
