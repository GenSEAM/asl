(module aslGateway/tests/researchHybridTest
  :x [runTests]
  :i [(asl-json/json :a j) (pyText :a pt) (research :a rs)])

fn ! runTests -> Bool
  (let [(two (rs/researchQuestionList "(\"alpha rotor torque\" \"beta valve leakage\")"))
        (one (rs/researchQuestionList "(\"only question\")"))
        (bare (rs/researchQuestionList "plain words"))
        (empty (rs/researchQuestionList ""))
        (broken (rs/researchQuestionList "(\"unterminated"))]
    (do
      (assert (= two (list "alpha rotor torque" "beta valve leakage")) "a caller-supplied list keeps its questions and their order")
      (assert (= one (list "only question")) "a one-question list is not dropped")
      (assert (and (listEmpty? bare) (listEmpty? empty) (listEmpty? broken)) "prose, empty and malformed text fall back to planner decomposition")
      true))
