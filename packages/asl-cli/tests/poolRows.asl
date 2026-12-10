(module asl-cli/tests/poolRows
  :x [poolRow? withoutPoolRows]
  :i [])

; (:m :do "the job pool prints (:jobWait ...), (:reclaim ...) and (:buildCap :wait ...) rows to the stderr of whichever run waits for a slot, so they follow machine load and not the path under test; a parity comparison drops them and nothing else")
fn poolRow? line: String -> Bool
  (or (stringStartsWith? line "(:jobWait ")
      (or (stringStartsWith? line "(:reclaim :pool ")
          (stringStartsWith? line "(:buildCap :wait ")))

fn withoutPoolRows text: String -> String
  (stringJoin (filter (fn [(l String)] -> Bool (not (poolRow? l))) (stringLines text)) "\n")
