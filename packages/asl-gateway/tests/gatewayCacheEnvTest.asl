(module aslGateway/tests/gatewayCacheEnvTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a fr)])

; (:m :ref GWCLI-CACHE-ENV :do "bin/asl-gateway run under a temp HOME without cache env must reuse the account store: a temp-HOME nativeTest cache that fills means every call recompiled the gateway (36-39 s each)")
fn ! cacheFiles dir: String -> Int64
  (listLength (resultOr (dirList (str dir "/.asl/run/nativeTest")) (list)))

; (:m :ref NOSELFHOST-GWCACHE :do "every child goes through the fleet runner with a deadline and a descendant limit (spawnSafety), so a hung gateway start fails the suite instead of holding it")
fn ! runIn dir: String argv: (List String) -> fr/Done
  (fr/runOneLimited (fr/job argv dir (fr/childEnv (list))) (fr/limits 600 200))

fn ! runTests -> Bool
  (let [(root (stringTrim (runIn "." (list "pwd")).out))
        (home (stringTrim (runIn "." (list "mktemp" "-d" "/tmp/asl-gateway-cacheenv.XXXXXX")).out))
        (first (runIn root (list "env" (str "HOME=" home) (str root "/bin/asl-gateway") "status")))
        (afterFirst (cacheFiles home))
        (second (runIn root (list "env" (str "HOME=" home) (str root "/bin/asl-gateway") "status")))
        (afterSecond (cacheFiles home))
        (_rm (runIn "/tmp" (list "/bin/rm" "-rf" home)))]
    (do
      (assert (stringStartsWith? home "/tmp/asl-gateway-cacheenv.") "the temp HOME was created under /tmp")
      (assert (= first.exit 0) "first temp-HOME status exits zero")
      (assert (= second.exit 0) "second temp-HOME status exits zero")
      (assert (= afterFirst 0) "temp-HOME nativeTest cache stays empty after the first status")
      (assert (= afterSecond 0) "second status compiles nothing under the temp HOME")
      true))
