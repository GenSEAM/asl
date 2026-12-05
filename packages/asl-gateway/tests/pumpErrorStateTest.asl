(module aslGateway/tests/pumpErrorStateTest
  :x [runTests]
  :i [(upstream :a u)])

; (:m :ref HUB-HANG-AFTER-CUT :do "a pump that fails after an earlier step closed its pipe end reports the state with that end closed, so the abort that follows cannot close the number a second time and take it from another concurrent call: no child is started, three listener fds stand in for the pipe ends, the stdout one closed beforehand so its read fails after the stdin close succeeded")
fn ! runTests -> Bool
  (match (tcpListen 0)
    ((err e) (do (assert false (str "fd 1: " e)) false))
    ((ok fdIn)
      (match (tcpListen 0)
        ((err e) (do (assert false (str "fd 2: " e)) false))
        ((ok fdOut)
          (match (tcpListen 0)
            ((err e) (do (assert false (str "fd 3: " e)) false))
            ((ok fdErr)
              (let [(st (u/PipeState :pending "" :inOpen true :outOpen true :errOpen true :out (list) :errText (list)))
                    (_c (fdClose fdOut))
                    (r (u/pumpReadyFds! fdIn fdOut fdErr st (list (pair fdIn 4) (pair fdOut 1))))
                    (after (pairFirst r))
                    (_e (fdClose fdErr))]
                (do (assert (some? (pairSecond r)) "the read of the closed stdout is reported as an error")
                    (assert (not after.inOpen) "stdin, closed by this same pump, is reported closed in the state the abort will use")
                    (assert after.errOpen "stderr was never touched and stays open for the abort")
                    true))))))))
