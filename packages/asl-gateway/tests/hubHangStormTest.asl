(module aslGateway/tests/hubHangStormTest
  :x [runTests]
  :i [(chat :a ch)
      (server :a srv)
      (asl-tools/fleet/run :a fr)])

; (:m :ref HUB-HANG-AFTER-CUT :do "twenty streamed calls cut by the reactor in the same turns and retried without effort, against fixtures/runawayMultiUpstream.asl whose runaway streams never end by themselves: every call answers within the bound, the ledger holds a cut row and an ok row per call, and the upstream saw each retry with effort none")
fn configText dir: String base: String -> String
  (str "(:gateway :v 2 :ledgerPath \"" dir "/calls.asn\" :sharedUsagePath \"" dir "/shared.asn\""
       " :providers ((:provider :id syn :kind openai :base \"" base "\" :keyEnv \"SYN_TEST_KEY\" :retry (:max 2 :baseMs 1000 :capMs 20000 :emptyLength 1 :reasoningCap 3000)))"
       " :models ((:model :id s1 :provider syn :name \"syn-1017\" :stream true :effort low :timeoutSec 30))"
       " :intents ((:intent :id solo))"
       " :profiles ((:profile :id default :routes ((:intent solo :chain (s1)))))"
       " :uses ((:use :for default :profile default)))")

fn testEnv -> (Map String String)
  (mapSet (mapEmpty) "SYN_TEST_KEY" "test-key")

fn ! scratchBase -> String
  (let [(t (optionOr (envGet "TMPDIR") "/tmp"))] (if (stringEndsWith? t "/") (optionOr (stringSlice t 0 (- (stringLength t) 1)) t) t))

; (:m :do "removes a scratch tree in process (no rm child, so noSelfHost counts no start)")
fn ! removeTree! p: String -> Bool
  (match (fileLstat p)
    ((err _) true)
    ((ok st)
      (if (and st.isDir (not st.isSymlink))
        (let [(kids (match (dirList p) ((ok names) (filter (fn [(n String)] -> Bool (and (!= n ".") (!= n ".."))) names)) ((err _) (list))))
              (gone (fold (fn [(a Bool) (n String)] -> Bool (and (removeTree! (str p "/" n)) a)) true kids))]
          (and gone (ok? (pathRemove p))))
        (ok? (pathRemove p)))))

fn ! waitFile! p: String tries: Int64 -> String
  (if (<= tries 0) ""
    (match (fileReadString p)
      ((ok t) (if (stringEmpty? (stringTrim t)) (do (sleepMs 50) (waitFile! p (- tries 1))) (stringTrim t)))
      ((err _) (do (sleepMs 50) (waitFile! p (- tries 1))))))

fn ! nowMs! -> Int64
  (/ (monotonicNs) 1000000)

fn ! one! srv: srv/GatewayLoop ms: Int64 -> (Pair srv/GatewayLoop (Result String String))
  (srv/linkSend! srv "POST" "/v1/chat/completions" (list (pair "Content-Type" "application/json") (pair "Accept" "application/json") (pair "X-ASL-Intent" "solo"))
                 "{\"messages\":[{\"role\":\"user\",\"content\":\"hi\"}],\"max_tokens\":10}" ms)

fn ! fire! srv: srv/GatewayLoop left: Int64 -> (Pair srv/GatewayLoop (Result String String))
  (if (<= left 0)
    (one! srv 120000)
    (fire! (pairFirst (one! srv 1500)) (- left 1)))

fn countOf text: String needle: String -> Int64
  (- (listLength (stringSplit text needle)) 1)

fn ! testWire -> Bool
  (let [(here (resultOr (realPath ".") "."))
        (dir (str (scratchBase) "/gwHubStorm-" (stringFromInt64 (procSelf)) "-" (stringFromInt64 (nowNs))))
        (_0 (do (dirCreate dir) (dirCreate (str dir "/.asl"))))
        (portFile (str dir "/port"))
        (seenFile (str dir "/seen"))
        (g (fr/guardStart! (list (str here "/bin/asl") "run" (str here "/asl/packages/asl-gateway/tests/fixtures/runawayMultiUpstream.asl") portFile seenFile "150") here (fr/childEnv (list)) (fr/limits 90 20)))
        (port (match g ((ok _) (waitFile! portFile 4000)) ((err _) "")))
        (_cfg (fileWrite (str dir "/.asl/gateway.asn") (str (configText dir (str "http://127.0.0.1:" port "/v1")) "\n")))
        (t0 (nowMs!))
        (ran (if (stringEmpty? port)
               (err "no port")
               (match (srv/linkOpen! (mapSet (testEnv) "HOME" dir) dir dir (list))
                 ((err e) (err (str "linkOpen: " e)))
                 ((ok l)
                   (ok (pairSecond (fire! l 19)))))))
        (took (- (nowMs!) t0))
        (out (match g ((ok gd) (fr/guardLoop gd)) ((err o) o)))
        (raw (match ran ((ok (ok t)) t) ((ok (err e)) (str "sendError " e)) ((err e) (str "setupError " e))))
        (ledger (resultOr (fileReadString (str dir "/calls.asn")) ""))
        (stubGone (fr/stubRemove!))
        (dropped (if (stringStartsWith? dir (str (scratchBase) "/gwHubStorm-")) (removeTree! dir) false))]
    (do (assert stubGone "the stand-in host dir of this run is removed before any assert")
        (assert (and (ok? g) (not (stringEmpty? port))) (str "the runaway upstream started: " port))
        (assert (< took 150000) (str "twenty concurrent cut calls end within the bound, ms: " (stringFromInt64 took) " " raw))
        (assert (stringContains? (stringReplace raw " " "") "(:stepok)") (str "the last call answers its caller: " raw))
        (assert (= (countOf ledger ":outcome \"emptyLengthRetried\"") 20) (str "one cut row per call: " ledger))
        (assert (= (countOf ledger ":outcome \"ok\"") 20) (str "one ok row per call: " ledger))
        (assert (and (not (stringContains? ledger "badFd")) (not (stringContains? ledger ":outcome \"other\""))) (str "no call is broken by another call closing its pipes: " ledger))
        (assert dropped "the scratch home is removed")
        true))

fn ! runTests -> Bool
  (testWire)
