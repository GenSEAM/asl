(module asl-target-llvm/tests/routeScaleTest
  :x [chainModule main runTests]
  :i [(asl-ir/types :a ty)
      (asl-target-llvm :a nat)
      (asl-target-llvm/libc :a libc)
      (asl-target-llvm/sysRoute :a route)
      (asl-tools/nativeTest :a nt)
      (asl-tools/fleet/run :a fr)])

; (:m :ref EMIT-SUPERLINEAR :do "vtbot bookScreen lowered one 7-arm match into a function of 205657 blocks, and its per-module emit spent 370 of 378 s in routeFor, where ffiRoute flattened a function's instructions by appending block after block (O(blocks x instrs)); this is that shape scaled down, one function of n chained blocks, measured by bytes allocated at n and 2n so the gate counts work, not time")

fn thisFile -> String
  "asl/packages/asl-target-llvm/tests/routeScaleTest.asl"

fn chainBlock n: Int64 i: Int64 -> ty/SsaBlock
  (ty/ssaBlock (str "b" i) (list)
    (list (ty/ssaInstr (str "%c" i) (ty/tyI64) (ty/opConst (ty/constInt i))))
    (if (= i (- n 1)) (ty/termReturn (str "%c" i)) (ty/termJump (ty/ssaEdge (str "b" (+ i 1)) (list)))))

fn chainFunction n: Int64 -> ty/SsaFunction
  (ty/ssaFunction "q/chain.f" (list) (list) (ty/tyI64)
    (cons (ty/ssaBlock "entry" (list) (list) (ty/termJump (ty/ssaEdge "b0" (list))))
          (map (fn [(i Int64)] -> ty/SsaBlock (chainBlock n i)) (range 0 n))))

fn chainModule n: Int64 -> ty/SsaModule
  (ty/ssaModule "q/chain" (list) (list) (list) (list) (list) (list (chainFunction n)))

fn facts -> (Option libc/TripleFacts)
  (match (route/hostFactsOf "Darwin arm64")
    ((ok o) o)
    ((err _) (none)))

fn routedBlocks n: Int64 -> Int64
  (match (facts)
    ((none) -1)
    ((some f) (match (nat/routeFor f (chainModule n))
                ((err _) -2)
                ((ok r) (fold (fn [(acc Int64) (g ty/SsaFunction)] -> Int64 (+ acc (listLength g.blocks))) 0 r.result.functions)))))

fn ! main args: (List String) -> (Result Int64 String)
  (let [(n (optionOr (stringToInt64 (optionOr (listGet args 0) "")) -1))]
    (if (< n 0)
      (err "usage: routeScaleTest N")
      (do (println (str "(routeScale :n " n " :blocks " (routedBlocks n) ")")) (ok 0))))

fn ! statsLine text: String -> String
  (optionOr (listHead (filter (fn [(line String)] -> Bool (stringStartsWith? line "(:gcStats ")) (stringSplit text "\n"))) "")

fn ! bytesAllocated line: String -> Int64
  (let [(tokens (filter (fn [(t String)] -> Bool (not (stringEmpty? t))) (stringSplit line " ")))]
    (match (listIndexOf tokens ":bytesAllocated")
      ((some i) (optionOr (stringToInt64 (stringReplace (optionOr (listGet tokens (+ i 1)) "") ")" "")) -1))
      ((none) -1)))

fn ! routeBytes n: Int64 -> Int64
  (let [(built (nt/prepareRun (thisFile) (nt/fingerprint)))]
    (match built.binary
      ((none) (do (assert false (str "routeScaleTest builds natively: " built.reason)) -1))
      ((some bin)
       (let [(done (fr/runOneLimited (fr/job (list bin (stringFromInt64 n)) "." (fr/childEnv (list "ASL_GC_STATS=1"))) (fr/limits 300 4)))]
         (do (assert (and (= done.exit 0) (stringContains? done.out (str "(routeScale :n " n " :blocks " (+ n 1) ")")))
                     (str n " run exits 0 and routes all " (+ n 1) " blocks (" done.verdict "): " done.out))
             (bytesAllocated (statsLine done.out)))))))

fn ! testRouteShape -> Bool
  (do (assert (= (routedBlocks 5) 6) "routeFor keeps the entry and the 5 chained blocks")
      true)

fn ! testRouteIsLinear -> Bool
  (let [(small (routeBytes 4000))
        (large (routeBytes 8000))]
    (do (println (str "routeScale bytes n=4000 " small " n=8000 " large))
        (assert (> small 0) "the 4000-block route is measured")
        (assert (<= (* large 10) (* small 23))
                (str "routeFor of one function with n chained blocks scales linearly: 2x n allocates " large " bytes vs " small " bytes, above 2.3x"))
        true))

fn ! runTests -> Bool
  (do (assert (testRouteShape) "testRouteShape")
      (assert (testRouteIsLinear) "testRouteIsLinear")
      true)
