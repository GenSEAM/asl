(module asl-net/tests/childStreamTest
  :x [runTests RunTests testChildStreamLinesAndRestart]
  :i [(asl-net/childStream :a cs)])

fn countKind events: (List cs/ChildEvent) kind: String -> Int64
  (listLength (filter (fn [(e cs/ChildEvent)] -> Bool (= e.kind kind)) events))

fn lineCount events: (List cs/ChildEvent) -> Int64
  (+ (countKind events "asn") (countKind events "json"))

fn fixtureText -> String
  (stringJoin
    (list "(module child"
          "  :x [main]"
          "  :i [])"
          ""
          "fn ! emit i: Int64 n: Int64 -> Unit"
          "  (if (>= i n) () (do (println (stringFromInt64 i)) (emit (+ i 1) n)))"
          ""
          "fn ! main -> Unit"
          "  (emit 0 5)"
          "")
    "\n")

fn ! pollUntil! cs0: cs/ChildStream deadlineNs: Int64 acc: (List cs/ChildEvent) -> (Pair cs/ChildStream (List cs/ChildEvent))
  (if (or (>= (monotonicNs) deadlineNs) (>= (countKind acc "restart") 1))
    (pair cs0 acc)
    (match (cs/childStreamPoll! cs0 200)
      ((err _) (pair cs0 acc))
      ((ok p) (pollUntil! (pairFirst p) deadlineNs (listAppend acc (pairSecond p))))))

fn ! testChildStreamLinesAndRestart -> Bool
  (let [(root (resultOr (realPath ".") "."))
        (dir (str root "/.asl/cache/childStream/" (stringFromInt64 (procSelf))))
        (fixture (str dir "/child.asl"))
        (n 5)
        (made (and (ok? (dirCreate dir)) (ok? (fileWrite fixture (fixtureText)))))
        (cli (str root "/bin/asl"))
        (env (cons (str "ASL_ROOT=" root) (envList)))
        (cs0 (cs/makeChildStream (list cli "run" "child.asl" "." "main") dir env 1 10))
        (started (cs/childStreamStart! cs0))]
    (match started
      ((err e) (do (assert false (str "child stream start failed: " e)) false))
      ((ok cs1)
        (let [(deadline (+ (monotonicNs) 120000000000))
              (res (pollUntil! cs1 deadline (list)))
              (cs2 (pairFirst res))
              (events (pairSecond res))
              (lines (lineCount events))
              (restarts (countKind events "restart"))
              (exits (countKind events "exit"))
              (stopped (cs/childStreamStop! cs2))]
          (do
            (assert made "the ASL fixture child was written")
            (assert (= lines n) (str "the reactor saw N line events: " (stringFromInt64 lines)))
            (assert (= restarts 1) (str "the reactor saw exactly one restart: " (stringFromInt64 restarts)))
            (assert (>= exits 1) "the first child's exit was seen")
            (assert (not (cs/childStreamRunning? stopped)) "the stream is stopped")
            true)))))

fn ! runTests -> Bool
  (do
    (assert (testChildStreamLinesAndRestart) "testChildStreamLinesAndRestart passed")
    true)

fn ! RunTests -> Bool
  (runTests)
