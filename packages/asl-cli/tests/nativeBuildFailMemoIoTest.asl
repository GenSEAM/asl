(module asl-cli/nativeBuildFailMemoIoTest :x [runTests] :i [(asl/packages/asl-cli/src/nativeBuild :a nb) (asl/packages/asl-cli/src/nativeCli :a nc) (asl/packages/asl-cli/src/system :a sys) (asl-tools/fleet/run :a run)])

; (:m :ref NATIVE-FAILMEMO-IO :do "a build environment failure (the tmp slot dir vanished or was reused: ERR_IO cannot write, ld cannot open output, clang no such file) was memoized under the asl1 key and replayed to every later build as ERR_NATIVE_STALE, 2026-11-28 node2. Each scenario runs stage! twice over a fake compiler that exits 1 with a given text: an environment text leaves no .failed marker and the second call reruns the compiler (its run counter reaches 2), a source diagnostic leaves the marker and the second call replays it with a (:replay ...) row naming key, time and the clear command. Slot claims are exercised directly: two claims of one pid give two dirs and dropSlots! removes them")

fn ! sh! root: String argv: (List String) -> run/Done
  (run/runOneLimited (run/job argv root (run/childEnv (list))) (run/limits 30 8))

fn failScript counter: String msg: String -> String
  (stringJoin (list
    "#!/bin/sh"
    "if [ \"$1\" = deps ]; then exit 0; fi"
    (str "echo run >> " counter)
    (str "echo '" msg "'")
    (str "echo '" msg "' >&2")
    "exit 1"
    "") "\n")

fn markerOf entries: (List String) -> (Option String)
  (listHead (filter (fn [(n String)] -> Bool (and (stringStartsWith? n "memo-") (stringEndsWith? n ".failed"))) entries))

fn ! runCount counter: String -> Int64
  (listLength (stringLines (stringTrim (resultOr (fileReadString counter) ""))))

; (:m :do "one scenario returns the first and second error text, whether a marker exists after the first call, and the compiler run count after both")
fn ! scenario! root: String tag: String msg: String -> (Pair (Pair String String) (Pair Bool Int64))
  (let [(work (str root "/.asl/cache/nativeBuildFailMemoIoTest." tag "." (stringFromInt64 (procSelf))))
        (made (dirCreate work))
        (counter (str work "/runs"))
        (compiler (str work "/fake.sh"))
        (wrote (fileWrite compiler (failScript counter msg)))
        (chmodded (sh! root (list "/bin/chmod" "+x" compiler)))
        (b (nb/Build :root root :cache work :tmp work :lib (str root "/asl/host/out/libaslrt.a") :base "" :clangVersion ""
                     :owner "" :deadlineNs (+ (monotonicNs) 300000000000) :maxDesc 16))
        (first (nb/stage! b "memo" compiler "t" "asl/prelude/prelude.asl" (list)))
        (markerAfterFirst (some? (markerOf (resultOr (dirList work) (list)))))
        (second (nb/stage! b "memo" compiler "t" "asl/prelude/prelude.asl" (list)))
        (runs (runCount counter))
        (cleaned (pathRemove work))]
    (pair (pair (match first ((ok v) v) ((err e) e)) (match second ((ok v) v) ((err e) e))) (pair markerAfterFirst runs)))

; (:m :ref NATIVE-FAILMEMO-IO :do "the base nativeCli#tmpDead? logic, kept in the fixture: it reads everything after tmp. as the pid, which is why the top-level slot name must stay tmp.PID (tmp.PID.N parsed to 0 and was reaped while live, 2026-11-28)")
fn ! oldTmpDead? name: String -> Bool
  (and (stringStartsWith? name "tmp.") (not (nc/alive? (optionOr (stringToInt64 (optionOr (stringSlice name 4 (stringLength name)) "")) 0))))

fn ! runTests -> Bool
  (let [(root (resultOr (realPath ".") "."))
        (io (scenario! root "io" "ERR_IO cannot write /x/tmp.4/asl1.ll"))
        (ld (scenario! root "ld" "ld: cannot open output file /x/tmp.4/asl1.bin: No such file or directory"))
        (clang (scenario! root "clang" "clang: error: no such file or directory: '/x/tmp.4/asl1.ll.part0.ll'"))
        (ld2 (scenario! root "ld2" "ld: open() failed, errno=2 for /x/tmp.4/cli.bin"))
        (real (scenario! root "real" "ERR_TYPE_MISMATCH operand of + expected Int64, found String"))
        (slotRoot (str root "/.asl/cache/nativeBuildFailMemoIoTest.slots." (stringFromInt64 (procSelf))))
        (madeSlots (dirCreate slotRoot))
        (s1 (nb/claimSlot! slotRoot))
        (s2 (nb/claimSlot! slotRoot))
        (d1 (match s1 ((ok v) v) ((err e) e)))
        (d2 (match s2 ((ok v) v) ((err e) e)))
        (bothExist (and (sys/isFile? (str d1 "/claim")) (sys/isFile? (str d2 "/claim"))))
        (dropped (nb/dropSlots! slotRoot))
        (goneAfter (not (or (fileExists? d1) (fileExists? d2))))
        (cleanedSlots (pathRemove slotRoot))]
    (do
      (assert (nb/envFailure? "ERR_IO cannot write /x/tmp.4/asl1.ll") "ERR_IO is an environment failure")
      (assert (nb/transientFailure? "ld: cannot open output file /x/tmp.4/asl1.bin") "ld cannot open output is transient")
      (refute (nb/transientFailure? "clang -c of /tmp/x.ll.part0.ll exited 1: undefined symbol _foo") "an undefined symbol stays a real diagnostic")
      (assert (stringStartsWith? d1 (str slotRoot "/tmp." (stringFromInt64 (procSelf)) "/")) (str "a slot lives inside the top-level tmp.PID dir: " d1))
      (refute (oldTmpDead? (sys/baseName (sys/parentOf d1))) "an older sweeper (base tmpDead? logic) does not read this live slot as dead")
      (assert (stringContains? (pairFirst (pairFirst ld2)) "open() failed") "ld2 first call reports the compiler text")
      (refute (pairFirst (pairSecond ld2)) "an ld open() failed errno=2 failure leaves no .failed marker")
      (assert (= (pairSecond (pairSecond ld2)) 2) "the next build after an ld open() failed failure retries")
      (assert (stringContains? (pairFirst (pairFirst io)) "ERR_IO") (str "io first call reports the compiler text: " (pairFirst (pairFirst io))))
      (refute (pairFirst (pairSecond io)) "an ERR_IO failure leaves no .failed marker")
      (assert (= (pairSecond (pairSecond io)) 2) (str "the next build after an ERR_IO failure retries the compiler, runs=" (stringFromInt64 (pairSecond (pairSecond io)))))
      (refute (pairFirst (pairSecond ld)) "an ld cannot-open-output failure leaves no .failed marker")
      (assert (= (pairSecond (pairSecond ld)) 2) "the next build after an ld output failure retries")
      (refute (pairFirst (pairSecond clang)) "a clang no-such-file failure leaves no .failed marker")
      (assert (= (pairSecond (pairSecond clang)) 2) "the next build after a clang missing-file failure retries")
      (assert (pairFirst (pairSecond real)) "a real compile diagnostic is memoized")
      (assert (= (pairSecond (pairSecond real)) 1) "the memoized diagnostic is replayed without rerunning the compiler")
      (assert (stringStartsWith? (pairSecond (pairFirst real)) "(:replay ") (str "the replay row says replay: " (pairSecond (pairFirst real))))
      (assert (stringContains? (pairSecond (pairFirst real)) " :key ") "the replay row names the key")
      (assert (stringContains? (pairSecond (pairFirst real)) " :writtenUnix ") "the replay row names the original time")
      (assert (stringContains? (pairSecond (pairFirst real)) ":clear \"rm ") "the replay row names how to clear it")
      (assert (stringContains? (pairSecond (pairFirst real)) "ERR_TYPE_MISMATCH") "the replay row carries the original diagnostic")
      (assert (and (ok? s1) (ok? s2)) "two slot claims both succeed")
      (assert (!= d1 d2) (str "two slot claims of one pid get different dirs: " d1 " " d2))
      (assert bothExist "both claimed slots hold a claim file")
      (assert (= dropped 2) "dropSlots! removes the slots of this pid")
      (assert goneAfter "the dropped slot dirs are gone")
      (assert (ok? madeSlots) "slot work dir made")
      (assert (ok? cleanedSlots) "slot work dir removed")
      true))
