(module asl-tools/tests/declaredWallParamsTest
  :x [runTests]
  :i [(asl-tools/nativeTest :a nt)])

; (:m :ref SUITEWALL-DECL-PARSE :do "declaredWallS reads only a parameterless fn suiteWallS -> Int64 with exactly one integer body form; a parameter, a String return type, or a two-form body is no declaration")
fn ! runTests -> Bool
  (do (assert (= (nt/declaredWallS "(module m :x [runTests] :i [])\n\nfn suiteWallS n: Int64 -> Int64\n  2400\n\nfn runTests -> Bool\n  true\n") (none)) "a suiteWallS with a parameter is no declaration")
      (assert (= (nt/declaredWallS "(module m :x [runTests] :i [])\n\nfn suiteWallS -> String\n  \"2400\"\n\nfn runTests -> Bool\n  true\n") (none)) "a suiteWallS returning String is no declaration")
      (assert (= (nt/declaredWallS "(module m :x [runTests] :i [])\n\nfn suiteWallS -> Int64\n  2400\n  2400\n\nfn runTests -> Bool\n  true\n") (none)) "a suiteWallS with two body forms is no declaration")
      true)
