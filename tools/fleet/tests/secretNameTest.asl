(module asl-tools/fleet/tests/secretNameTest
  :x [runTests]
  :i [(asl-tools/fleet/run :a run)])

fn runTests -> Bool
  (let [(a1 (assert (run/secretName? "SSH_AUTH_SOCK") "SSH_AUTH_SOCK must be secret"))
        (a2 (assert (run/secretName? "DB_PASSWORD") "DB_PASSWORD must be secret"))
        (a3 (assert (run/secretName? "MYSQL_PASSWD") "MYSQL_PASSWD must be secret"))
        (a4 (assert (run/secretName? "OPENAI_API_KEY") "OPENAI_API_KEY must be secret"))
        (a5 (assert (run/secretName? "GH_TOKEN") "GH_TOKEN must be secret"))
        (b1 (assert (not (run/secretName? "PATH")) "PATH must not be secret"))
        (b2 (assert (not (run/secretName? "HOME")) "HOME must not be secret"))
        (b3 (assert (not (run/secretName? "ASL_ROOT")) "ASL_ROOT must not be secret"))
        (b4 (assert (not (run/secretName? "SSH_CONNECTION")) "SSH_CONNECTION must not be secret"))]
    true)
