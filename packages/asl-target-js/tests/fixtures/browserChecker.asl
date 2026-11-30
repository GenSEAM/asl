(module asl-target-js/tests/fixtures/browserChecker :x [emailOk? passwordScore describe])

(schema Verdict (:f ok Bool) (:f score Int64) (:f note String))

fn emailOk? e: String -> Bool
  (and (stringContains? e "@") (and (stringContains? e ".") (> (stringLength e) 5)))

fn passwordScore p: String -> Int64
  (+ (if (> (stringLength p) 7) 2 0) (+ (if (stringContains? p "!") 1 0) (if (stringContains? p "7") 1 0)))

fn describe e: String p: String -> String
  (let [(v (Verdict :ok (emailOk? e) :score (passwordScore p) :note (str e "/" p)))]
    (str v))
