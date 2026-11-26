(module asl-target-llvm/tests/ctorTagConstTest
  :x [runTests]
  :i [(asl-ir/link :a lk)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/tests/rcTest :a rc)])

; (:m :ref CTOR-TAG-CONST :do "a prelude variant id is a constant the symbol table seeds: the treap walks and node constructs read no ready flag and intern nothing, a program enum keeps its interned table, and every mode prints what tracing prints, the seeded names included")
fn fixturePath -> String
  "asl/packages/asl-target-llvm/tests/fixtures/ctorTagConst/tags.asl"

fn defineOf code: String name: String -> String
  (let [(head (str "@" name "("))
        (pieces (stringSplit code "\ndefine "))]
    (optionOr (listHead (filter (fn [(p String)] -> Bool (stringContains? (optionOr (listHead (stringSplit p "\n")) "") head)) (listDrop pieces 1))) ""))

; (:m :ref CTOR-TAG-CONST :do "the names a function body drops, read off its aslRcDrop calls")
fn droppedNames body: String -> (List String)
  (map (fn [(p String)] -> String (optionOr (listHead (stringSplit p ")")) ""))
       (listDrop (stringSplit body "@aslRcDrop(%Val %") 1))

fn ! build! libs: rc/Libs dir: String mode: String -> (Result (Pair String rc/Captured) String)
  (match (lk/linkEntry! (fixturePath))
    ((err ds) (err (str "links: " (rc/diagText ds))))
    ((ok m) (match (llvm/emitLlvmProgramNativeWith! m (str m.name ".main") mode)
              ((err ds) (err (str "emits in mode " mode ": " (rc/diagText ds))))
              ((ok code)
                (let [(ll (str dir "/tags." mode ".ll")) (exe (str dir "/tags." mode))]
                  (match (fileWrite ll code)
                    ((err e) (err (str "cannot write " ll ": " e)))
                    ((ok _) (let [(linked (rc/sh (rc/linkCmd libs mode ll exe)))]
                              (if (!= linked.exitCode 0)
                                (err (str mode " links: " linked.stderr))
                                (ok (pair code (rc/sh (str (rc/shellQuote exe) " 300")))))))))))))

fn ! clean dir: String -> Bool
  (let [(names (resultOr (dirList dir) (list)))]
    (do (fold (fn [(acc Bool) (n String)] -> Bool (and (ok? (pathRemove (str dir "/" n))) acc)) true names)
        (ok? (pathRemove dir))))

fn ! checkIr code: String -> Bool
  (let [(getOr (defineOf code "prelude$2EpreludeTreeGetOr"))
        (insert (defineOf code "prelude$2EpreludeTreeInsert"))
        (depth (defineOf code "tags$2Edepth"))
        (shade (defineOf code "tags$2Eshade"))]
    (do (assert (!= getOr "") "the GetOr walk is in the program")
        (assert (!= insert "") "the Insert walk is in the program")
        (assert (!= depth "") "the Shade match is in the program")
        (assert (!= shade "") "the Shade constructs are in the program")
        (refute (stringContains? getOr "@variantIdsReady.") "GetOr reads no variant id ready flag")
        (refute (stringContains? getOr "@variantIds.") "GetOr loads no variant id")
        (refute (stringContains? getOr "@aslInternShared") "GetOr interns nothing")
        (assert (stringContains? getOr "icmp eq i32 %") "GetOr compares the node tag")
        (assert (listAll? (fn [(n String)] -> Bool (listContains? (list "t" "k" "default") n)) (droppedNames getOr)) (str "GetOr drops no node part it reads: " (stringJoin (droppedNames getOr) " ")))
        (refute (stringContains? insert "@ctorIdReady.preludeNode") "Insert builds a node with no ready flag")
        (refute (stringContains? insert "@ctorId.preludeNode") "Insert loads no node id")
        (assert (stringContains? depth "@variantIdsReady.") "a program enum keeps its interned ids")
        (assert (stringContains? shade "@ctorIdReady.") "a program ctor keeps its interned id")
        (assert (stringContains? code "define internal void @valrt.seed()") "the symbol table seeds its well-known names")
        true))

fn ! runTests -> Bool
  (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/ctorTagConstTest." (procSelf) "." (monotonicNs)))
        (made (dirCreate dir))]
    (do (assert (ok? made) "work directory created")
        (match (rc/runtimes!)
          ((err e) (assert false (str "runtimes: " e)))
          ((ok libs)
            (match (build! libs dir "0")
              ((err e) (assert false e))
              ((ok traced)
                (let [(oracle (pairSecond traced).stdout)]
                  (do (assert (= (pairSecond traced).exitCode 0) (str "tracing exits 0: " (pairSecond traced).stderr))
                      (assert (stringStartsWith? oracle "97 ") (str "tracing prints the map row: " oracle))
                      (assert (stringContains? oracle "pair") (str "tracing prints the seeded pair name: " oracle))
                      (assert (checkIr (pairFirst traced)) "tracing IR")
                      (fold (fn [(acc Bool) (mode String)] -> Bool
                              (match (build! libs dir mode)
                                ((err e) (do (assert false e) false))
                                ((ok built)
                                  (let [(run (pairSecond built))]
                                    (do (assert (= run.exitCode 0) (str mode " exits 0: " run.stderr))
                                        (assert (= run.stdout oracle) (str mode " prints what tracing prints: " run.stdout " want " oracle))
                                        (refute (stringContains? run.stderr "Sanitizer") (str mode " reads no released node: " run.stderr))
                                        (assert (checkIr (pairFirst built)) (str mode " IR"))
                                        acc)))))
                            true (list "notrace" "asanNotrace"))))))))
        (assert (clean dir) "work directory removed")
        true))
