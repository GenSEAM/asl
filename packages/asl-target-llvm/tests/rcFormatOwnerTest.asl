(module asl-target-llvm/tests/rcFormatOwnerTest
  :x [runTests]
  :i [(asl-ir/link :a lk)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/rc :a rcm)])

; (:m :ref RC-TEXT-REWRITE-FRAGILE :do "the formatted print text has one owner: ssa emits its drop right after the write under RC, and the RC text pass never rewrites a format call, so a constant that spells one is safe and the text is dropped exactly once")
fn fixture -> String
  "asl/packages/asl-target-llvm/tests/fixtures/rcFormatLeak/printLoop.asl"

fn writeHead -> String
  "  call void @asl_rt_format_write(%Val "

fn writeLines text: String -> (List String)
  (filter (fn [(l String)] -> Bool (stringStartsWith? l (writeHead))) (stringSplit text "\n"))

fn textOf line: String -> String
  (let [(rest (optionOr (stringSlice line (stringLength (writeHead)) (stringLength line)) ""))]
    (match (stringIndexOf rest ",")
      ((none) "")
      ((some at) (optionOr (stringSlice rest 0 at) ""))))

fn dropOf text: String -> String
  (str "call tailcc i64 @aslRcDrop(%Val " text ")")

fn dropsOf text: String lines: (List String) -> Int64
  (listLength (filter (fn [(l String)] -> Bool (stringContains? l (dropOf text))) lines))

fn droppedOnceIn? body: String -> Bool
  (let [(fl (stringSplit body "\n"))]
    (listAll? (fn [(l String)] -> Bool (= (dropsOf (textOf l) fl) 1)) (writeLines body)))

fn droppedNext? lines: (List String) i: Int64 -> Bool
  (let [(t (textOf (optionOr (listGet lines i) "")))]
    (and (not (stringEmpty? t)) (stringContains? (optionOr (listGet lines (+ i 1)) "") (dropOf t))))

fn ! emitted! mode: String -> (Result String String)
  (match (lk/linkEntry! (fixture))
    ((err _) (err "fixture links"))
    ((ok m) (match (llvm/emitLlvmProgramNativeWith! m (str m.name ".main") mode)
              ((err _) (err (str "fixture emits in mode " mode)))
              ((ok code) (ok code)))))

; (:m :ref RC-TEXT-REWRITE-FRAGILE :do "the RC finish pass leaves every format write of a module as emitted; before, it rewrote them to aslRc.formatWriteOwned by a text replace")
fn ! testNoRewrite -> Bool
  (match (emitted! "0")
    ((err e) (do (assert false e) false))
    ((ok plain) (let [(before (listLength (writeLines plain)))
                      (done (rcm/rcFinishTextCounted plain false true true))]
                  (do (assert (>= before 3) (str "the plain module writes three times, got " before))
                      (assert (= (writeLines done) (writeLines plain)) (str "the RC finish keeps every format write byte for byte: " (listLength (writeLines done)) " of " before))
                      (refute (stringContains? done "formatWriteOwned") "the RC finish routes no format write to an owned wrapper")
                      true))))

; (:m :ref RC-TEXT-REWRITE-FRAGILE :do "in every RC mode each format write is followed by the drop of its text, and that text is dropped nowhere else in its function (cloned variants reuse the SSA names)")
fn ! testDroppedOnce mode: String -> Bool
  (match (emitted! mode)
    ((err e) (do (assert false e) false))
    ((ok code) (let [(ls (stringSplit code "\n"))
                     (at (filter (fn [(i Int64)] -> Bool (stringStartsWith? (optionOr (listGet ls i) "") (writeHead))) (range 0 (listLength ls))))]
                 (do (assert (>= (listLength at) 3) (str mode ": the module writes three times, got " (listLength at)))
                     (assert (listAll? (fn [(i Int64)] -> Bool (droppedNext? ls i)) at) (str mode ": every format write is followed by the drop of its text"))
                     (assert (listAll? droppedOnceIn? (stringSplit code "\ndefine ")) (str mode ": in each function every formatted text is dropped exactly once"))
                     (refute (stringContains? code "formatWriteOwned") (str mode ": no owned write wrapper drops the text a second time"))
                     true))))

; (:m :ref RC-TEXT-REWRITE-FRAGILE :do "the tracing build leaves the text to the collector: no drop follows a write")
fn ! testTracing -> Bool
  (match (emitted! "0")
    ((err e) (do (assert false e) false))
    ((ok code) (let [(ls (stringSplit code "\n"))
                     (at (filter (fn [(i Int64)] -> Bool (stringStartsWith? (optionOr (listGet ls i) "") (writeHead))) (range 0 (listLength ls))))]
                 (do (assert (>= (listLength at) 3) (str "tracing: the module writes three times, got " (listLength at)))
                     (refute (listAny? (fn [(i Int64)] -> Bool (droppedNext? ls i)) at) "tracing: no write is followed by a drop")
                     true))))

fn ! runTests -> Bool
  (do (assert (testNoRewrite) "RC finish leaves format writes alone")
      (assert (testTracing) "tracing build has no format drop")
      (assert (testDroppedOnce "1") "traced RC drops once")
      (assert (testDroppedOnce "notrace") "untraced RC drops once")
      (assert (testDroppedOnce "notraceStats") "counted untraced RC drops once")
      (assert (testDroppedOnce "asanNotrace") "ASan untraced RC drops once")
      true)
