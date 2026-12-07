(module asl-checker/match
  :x [twoVariantSource missingVariantSource completeVariantSource reportsMissing?]
  :i [])

fn twoVariantSource name: String arms: String -> String
  (stringJoin
    (list (str "(module " name)
          "  :x [main]"
          "  :i [])"
          ""
          "(enum Flag (:c alpha [] \"a\") (:c beta [] \"b\"))"
          ""
          "fn code f: Flag -> Int64"
          (str "  (match f " arms ")")
          ""
          "fn ! main -> (Result Int64 String)"
          "  (do (println (str (code (alpha)))) (ok 0))")
    "\n")

fn missingVariantSource name: String -> String
  (twoVariantSource name "(alpha 1)")

fn completeVariantSource name: String -> String
  (twoVariantSource name "(alpha 1) (beta 0)")

fn reportsMissing? out: String variant: String -> Bool
  (stringContains? out (str "misses variant(s): " variant))
