(module aslGateway/tests/gatewayCacheEnvTest
  :x [runTests]
  :i [])

; (:m :ref GWCLI-CACHE-ENV :do "bin/asl-gateway run under a temp HOME without cache env must reuse the account store: a temp-HOME nativeTest cache that fills means every call recompiled the gateway (36-39 s each)")
fn ! cacheFiles dir: String -> Int64
  (listLength (resultOr (dirList (str dir "/.asl/run/nativeTest")) (list)))

fn ! runTests -> Bool
  (let [(root (stringTrim (processRun "pwd").stdout))
        (home (stringTrim (processRun "mktemp -d /tmp/asl-gateway-cacheenv.XXXXXX").stdout))
        (first (processRun (str "HOME=" home " " root "/bin/asl-gateway status")))
        (afterFirst (cacheFiles home))
        (second (processRun (str "HOME=" home " " root "/bin/asl-gateway status")))
        (afterSecond (cacheFiles home))
        (_rm (processRun (str "/bin/rm -rf " home)))]
    (do
      (assert (= first.exitCode 0) "first temp-HOME status exits zero")
      (assert (= second.exitCode 0) "second temp-HOME status exits zero")
      (assert (= afterFirst 0) "temp-HOME nativeTest cache stays empty after the first status")
      (assert (= afterSecond 0) "second status compiles nothing under the temp HOME")
      true))
