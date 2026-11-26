(module asl-target-llvm/costLens
  :x [CostRow costOfFunction costRowsOf lensModule lensModule! score rowText rankTop costMain!]
  :i [(asl-ir/types :a ty)
      (asl-ir/link :a lk)
      (asl-checker/resolve :a r)
      (asl-target-llvm/ssaOpt :a opt)
      (asl-target-llvm/sysRoute :a rt)
      (asl-target-llvm/parRoute :a pr)
      (asl-target-llvm/arrayRoute :a ar)
      (asl-target-llvm/rc :a rc)
      (asl-target-llvm/rcDropSpec :a dsp)])

; (:m :ref PERF-STATIC-LENS :do "one row per function of the module asl1 build --rc 1 would emit, counted on the SSA after rcModule and before text emission, so the rc and reuse sites are the ones the native code runs")
schema CostRow
  name: String
  instrs: Int64
  dups: Int64
  drops: Int64
  flatDrops: Int64
  allocs: Int64
  reuse: Int64
  calls: Int64
  indirect: Int64
  loops: Int64
  boundsChecks: Int64
  quad: Int64
  inline: String

schema Frame
  node: String
  rest: (List String)

schema Walk
  seen: (Map String Bool)
  onStack: (Map String Bool)
  post: (List String)
  backs: (List (Pair String String))

; (:m :ref PERF-STATIC-LENS :do "the bare operation a callee names: before any \$ suffix a closureSpec clone adds, after the last module dot or path slash, without the @ of a runtime entry")
fn lastSegment name: String -> String
  (let [(base (optionOr (listHead (stringSplit name "$")) name))
        (s (optionOr (listLast (stringSplit (optionOr (listLast (stringSplit base "/")) base) ".")) base))]
    (if (stringStartsWith? s "@") (optionOr (stringSlice s 1 (stringLength s)) s) s))

; (:m :ref CLOSPEC :do "a closureSpec clone is named callee$csN$step, so the step function a specialised fold calls directly is the part after the second $")
fn specStep name: String -> String
  (if (stringContains? name "$cs") (stringJoin (listDrop (stringSplit name "$") 2) "$") "")

fn rcOp? callee: String -> Bool
  (stringStartsWith? callee "aslRc")

fn dup? callee: String -> Bool
  (stringStartsWith? callee "aslRcDup")

fn drop? callee: String -> Bool
  (stringStartsWith? callee "aslRcDrop")

fn reuse? callee: String -> Bool
  (stringStartsWith? callee "aslRcReset_")

; (:m :ref PERF-STATIC-LENS :do "rcModule turns a closure call that hands its arguments over into a call of aslRcCallOwnedN and its slow path; both stay indirect calls")
fn ownedCall? callee: String -> Bool
  (stringStartsWith? callee "aslRcCallOwned")

; (:m :ref PERF-STATIC-LENS :do "an indexed access site checks its index at run time: list, bytes and string reads by position and the array kernels arrayRoute routes")
fn bounded? name: String -> Bool
  (let [(s (lastSegment name))]
    (or (listContains? (list "listGet" "listGetOr" "listSet" "bytesGet" "bytesSet" "bytesSlice" "stringSlice" "stringSliceOr" "stringCharAt" "arrayGet" "arraySet" "arraySlice") s)
        (or (stringContains? name "ArrayGet") (or (stringContains? name "ArraySet") (stringContains? name "ArraySlice")))))

fn append? name: String -> Bool
  (stringStartsWith? (lastSegment name) "listAppend")

fn fold? name: String -> Bool
  (stringStartsWith? (lastSegment name) "fold")

fn instrsOf f: ty/SsaFunction -> (List ty/SsaInstr)
  (fold (fn [(acc (List ty/SsaInstr)) (b ty/SsaBlock)] -> (List ty/SsaInstr) (listAppend acc b.instrs)) (list) f.blocks)

fn countIf xs: (List ty/SsaInstr) p: (fn [ty/SsaInstr] -> Bool) -> Int64
  (fold (fn [(n Int64) (i ty/SsaInstr)] -> Int64 (if (p i) (+ n 1) n)) 0 xs)

fn calleeOf i: ty/SsaInstr -> String
  (match i.op
    ((ty/opCall c _) c)
    (_ ""))

fn namedOf i: ty/SsaInstr -> String
  (match i.op
    ((ty/opCall c _) c)
    ((ty/opBuiltin n _) n)
    ((ty/opEntry n _) n)
    (_ ""))

; (:m :ref PERF-STATIC-LENS :do "an allocation site builds a heap cell: a construct or record with fields, a non-empty list literal, a closure with captures")
fn alloc? i: ty/SsaInstr -> Bool
  (match i.op
    ((ty/opConstruct _ _ fields) (not (listEmpty? fields)))
    ((ty/opRecord _ _ _) true)
    ((ty/opList items) (not (listEmpty? items)))
    ((ty/opMakeClosure _ caps) (not (listEmpty? caps)))
    (_ false))

fn indirect? i: ty/SsaInstr -> Bool
  (match i.op
    ((ty/opCallClosure _ _) true)
    ((ty/opCall c _) (ownedCall? c))
    (_ false))

fn directCall? i: ty/SsaInstr -> Bool
  (let [(c (calleeOf i))] (and (not (stringEmpty? c)) (not (rcOp? c))))

fn appends? f: ty/SsaFunction -> Bool
  (listAny? (fn [(i ty/SsaInstr)] -> Bool (append? (namedOf i))) (instrsOf f))

fn argsOf i: ty/SsaInstr -> (List String)
  (match i.op
    ((ty/opCall _ args) args)
    ((ty/opBuiltin _ args) args)
    ((ty/opEntry _ args) args)
    (_ (list)))

; (:m :ref PERF-STATIC-LENS :do "quad counts fold calls whose step is a closure over a function that calls listAppend: each step copies the accumulator, so the fold is quadratic in its list")
fn quadOf fns: (Map String ty/SsaFunction) f: ty/SsaFunction -> Int64
  (let [(is (instrsOf f))
        (closures (fold (fn [(m (Map String String)) (i ty/SsaInstr)] -> (Map String String)
                          (match i.op ((ty/opMakeClosure c _) (mapSet m i.dest c)) (_ m)))
                        (mapEmpty) is))
        (stepAppends (fn [(v String)] -> Bool
                       (match (mapGet closures v)
                         ((none) false)
                         ((some c) (match (mapGet fns c) ((some g) (appends? g)) ((none) false))))))]
    (countIf is (fn [(i ty/SsaInstr)] -> Bool
                  (and (fold? (namedOf i))
                       (or (listAny? stepAppends (argsOf i))
                           (match (mapGet fns (specStep (namedOf i))) ((some g) (appends? g)) ((none) false)))))))

fn succsOf blocks: (Map String ty/SsaBlock) label: String -> (List String)
  (match (mapGet blocks label)
    ((none) (list))
    ((some b) (map (fn [(e ty/SsaEdge)] -> String e.target) (ty/termEdges b.term))))

; (:m :ref PERF-STATIC-LENS :do "an iterative depth-first walk: post lists nodes latest-finished first and backs the edges into a node still on the stack, so neither the call graph nor a CFG of thousands of nodes grows the native stack")
fn walkFrom succ: (fn [String] -> (List String)) stack: (List Frame) w: Walk -> Walk
  (match (listHead stack)
    ((none) w)
    ((some fr) (let [(below (listDrop stack 1))]
                 (match (listHead fr.rest)
                   ((none) (walkFrom succ below (Walk :seen w.seen :onStack (mapRemove w.onStack fr.node) :post (cons fr.node w.post) :backs w.backs)))
                   ((some s) (let [(stack2 (cons (Frame :node fr.node :rest (listDrop fr.rest 1)) below))]
                               (cond
                                 ((mapHas? w.onStack s) (walkFrom succ stack2 (Walk :seen w.seen :onStack w.onStack :post w.post :backs (cons (pair fr.node s) w.backs))))
                                 ((mapHas? w.seen s) (walkFrom succ stack2 w))
                                 (else (walkFrom succ (cons (Frame :node s :rest (succ s)) stack2) (Walk :seen (mapSet w.seen s true) :onStack (mapSet w.onStack s true) :post w.post :backs w.backs))))))))))

fn walkRoots succ: (fn [String] -> (List String)) roots: (List String) w: Walk -> Walk
  (fold (fn [(acc Walk) (n String)] -> Walk
          (if (mapHas? acc.seen n) acc
            (walkFrom succ (list (Frame :node n :rest (succ n))) (Walk :seen (mapSet acc.seen n true) :onStack (mapSet acc.onStack n true) :post acc.post :backs acc.backs))))
        w roots)

fn emptyWalk -> Walk
  (Walk :seen (mapEmpty) :onStack (mapEmpty) :post (list) :backs (list))

fn predsOf edges: (List (Pair String String)) -> (Map String (List String))
  (fold (fn [(m (Map String (List String))) (e (Pair String String))] -> (Map String (List String))
          (mapSet m (pairSecond e) (cons (pairFirst e) (optionOr (mapGet m (pairSecond e)) (list)))))
        (mapEmpty) edges)

fn reachBack preds: (Map String (List String)) work: (List String) body: (Map String Bool) -> (Map String Bool)
  (match (listHead work)
    ((none) body)
    ((some n) (let [(fresh (filter (fn [(p String)] -> Bool (not (mapHas? body p))) (optionOr (mapGet preds n) (list))))]
                (reachBack preds (listAppend fresh (listDrop work 1)) (fold (fn [(b (Map String Bool)) (p String)] -> (Map String Bool) (mapSet b p true)) body fresh)))))

; (:m :ref PERF-STATIC-LENS :do "loops is the deepest nesting of natural loops in the CFG: each back edge u->h owns h and every block reaching u without passing h, loops sharing a header merge, and a block's depth is the number of loop bodies holding it; a self tail call the emitter turns into musttail stays a call and counts no loop")
fn loopDepth f: ty/SsaFunction -> Int64
  (match (listHead f.blocks)
    ((none) 0)
    ((some entry)
      (let [(blocks (fold (fn [(m (Map String ty/SsaBlock)) (b ty/SsaBlock)] -> (Map String ty/SsaBlock) (mapSet m b.label b)) (mapEmpty) f.blocks))
            (succ (fn [(l String)] -> (List String) (succsOf blocks l)))
            (w (walkRoots succ (list entry.label) (emptyWalk)))]
        (if (listEmpty? w.backs) 0
          (let [(edges (fold (fn [(acc (List (Pair String String))) (b ty/SsaBlock)] -> (List (Pair String String))
                               (listAppend acc (map (fn [(t String)] -> (Pair String String) (pair b.label t)) (succ b.label))))
                             (list) f.blocks))
                (preds (predsOf edges))
                (headers (fold (fn [(m (Map String (List String))) (e (Pair String String))] -> (Map String (List String))
                                 (mapSet m (pairSecond e) (cons (pairFirst e) (optionOr (mapGet m (pairSecond e)) (list)))))
                               (mapEmpty) w.backs))
                (bodies (map (fn [(h String)] -> (Map String Bool)
                               (let [(tails (filter (fn [(t String)] -> Bool (!= t h)) (optionOr (mapGet headers h) (list))))]
                                 (reachBack preds tails (fold (fn [(b (Map String Bool)) (t String)] -> (Map String Bool) (mapSet b t true)) (mapSet (mapEmpty) h true) tails))))
                             (mapKeys headers)))]
            (fold (fn [(best Int64) (b ty/SsaBlock)] -> Int64
                    (let [(d (countBodies bodies b.label))] (if (> d best) d best)))
                  0 f.blocks))))))

fn countBodies bodies: (List (Map String Bool)) label: String -> Int64
  (fold (fn [(n Int64) (b (Map String Bool))] -> Int64 (if (mapHas? b label) (+ n 1) n)) 0 bodies)

fn calleesOf names: (Map String ty/SsaFunction) f: ty/SsaFunction -> (List String)
  (filter (fn [(c String)] -> Bool (mapHas? names c))
          (map (fn [(i ty/SsaInstr)] -> String (match i.op ((ty/opCall c _) c) ((ty/opMakeClosure c _) c) (_ ""))) (instrsOf f)))

; (:m :ref PERF-STATIC-LENS :do "a function is recursive when it sits on a cycle of direct calls and closure creations: Kosaraju over the call graph, components of more than one function or a function calling itself")
fn recursiveSet fns: (List ty/SsaFunction) byName: (Map String ty/SsaFunction) -> (Map String Bool)
  (let [(out (fold (fn [(m (Map String (List String))) (f ty/SsaFunction)] -> (Map String (List String)) (mapSet m f.name (calleesOf byName f))) (mapEmpty) fns))
        (inv (predsOf (fold (fn [(acc (List (Pair String String))) (f ty/SsaFunction)] -> (List (Pair String String))
                              (listAppend acc (map (fn [(c String)] -> (Pair String String) (pair f.name c)) (optionOr (mapGet out f.name) (list)))))
                            (list) fns)))
        (order (walkRoots (fn [(n String)] -> (List String) (optionOr (mapGet out n) (list))) (map (fn [(f ty/SsaFunction)] -> String f.name) fns) (emptyWalk)))
        (selfish (fold (fn [(m (Map String Bool)) (f ty/SsaFunction)] -> (Map String Bool) (if (listContains? (optionOr (mapGet out f.name) (list)) f.name) (mapSet m f.name true) m)) (mapEmpty) fns))]
    (pairFirst (fold (fn [(acc (Pair (Map String Bool) (Map String Bool))) (n String)] -> (Pair (Map String Bool) (Map String Bool))
                       (if (mapHas? (pairSecond acc) n) acc
                         (let [(w (walkRoots (fn [(x String)] -> (List String) (filter (fn [(p String)] -> Bool (not (mapHas? (pairSecond acc) p))) (optionOr (mapGet inv x) (list))))
                                             (list n) (Walk :seen (pairSecond acc) :onStack (mapEmpty) :post (list) :backs (list))))
                               (comp w.post)
                               (cyc (if (> (listLength comp) 1) (fold (fn [(m (Map String Bool)) (x String)] -> (Map String Bool) (mapSet m x true)) (pairFirst acc) comp) (pairFirst acc)))]
                           (pair cyc w.seen))))
                     (pair selfish (mapEmpty)) order.post)))

; (:m :ref PERF-STATIC-LENS :do "no ASL inliner exists yet; the verdict names the first reason a function would not inline: on a call cycle, calling a closure, or above the adopted size of 32 SSA instructions")
fn inlineSize -> Int64
  32

fn inlineVerdict rec: Bool indirect: Int64 instrs: Int64 -> String
  (cond
    (rec "(:no :why rec)")
    ((> indirect 0) "(:no :why hof)")
    ((> instrs (inlineSize)) "(:no :why size)")
    (else "(:yes)"))

fn costOfFunction fns: (Map String ty/SsaFunction) recs: (Map String Bool) f: ty/SsaFunction -> CostRow
  (let [(is (instrsOf f))
        (callees (map calleeOf is))
        (n (listLength is))
        (ind (countIf is indirect?))]
    (CostRow :name f.name
             :instrs n
             :dups (listLength (filter dup? callees))
             :drops (listLength (filter drop? callees))
             :flatDrops (listLength (filter dsp/flatDrop? callees))
             :allocs (countIf is alloc?)
             :reuse (listLength (filter reuse? callees))
             :calls (countIf is (fn [(i ty/SsaInstr)] -> Bool (and (directCall? i) (not (indirect? i)))))
             :indirect ind
             :loops (loopDepth f)
             :boundsChecks (countIf is (fn [(i ty/SsaInstr)] -> Bool (bounded? (namedOf i))))
             :quad (quadOf fns f)
             :inline (inlineVerdict (mapHas? recs f.name) ind n)))

fn costRowsOf m: ty/SsaModule -> (List CostRow)
  (let [(byName (fold (fn [(acc (Map String ty/SsaFunction)) (f ty/SsaFunction)] -> (Map String ty/SsaFunction) (mapSet acc f.name f)) (mapEmpty) m.functions))
        (recs (recursiveSet m.functions byName))]
    (map (fn [(f ty/SsaFunction)] -> CostRow (costOfFunction byName recs f)) m.functions))

fn thenRoute routed: (Result rt/Routed (List ty/IrDiag)) next: (fn [ty/SsaModule] -> (Result rt/Routed (List ty/IrDiag))) -> (Result rt/Routed (List ty/IrDiag))
  (match routed
    ((err ds) (err ds))
    ((ok r) (match (next r.result)
              ((err ds) (err ds))
              ((ok s) (ok (rt/Routed :result s.result :internal (listAppend r.internal s.internal)))))))

; (:m :ref PERF-STATIC-LENS :do "the module main/emitLlvmProgramNativeFor! hands to ssa/emitLlvmProgram in an RC mode: nativePrelude, the sys, par and array routes for the host, hoistConstants, rcModule over the linked functions")
fn ! lensModule! m: ty/SsaModule target: String -> (Result ty/SsaModule (List ty/IrDiag))
  (let [(user (fold (fn [(acc (Map String Bool)) (f ty/SsaFunction)] -> (Map String Bool) (mapSet acc f.name true)) (mapEmpty) m.functions))]
    (match (thenRoute (thenRoute (rt/routeTargetLinked! (opt/nativePrelude m) target)
                                 (fn [(x ty/SsaModule)] -> (Result rt/Routed (List ty/IrDiag)) (pr/routeTargetLinked! x target)))
                      (fn [(x ty/SsaModule)] -> (Result rt/Routed (List ty/IrDiag)) (ar/routeLinked x)))
      ((err ds) (err ds))
      ((ok r) (ok (dsp/dropSpec (rc/rcModule (opt/hoistConstants r.result) user))))))

fn ! lensModule m: ty/SsaModule -> (Result ty/SsaModule (List ty/IrDiag))
  (lensModule! m "")

; (:m :ref PERF-STATIC-LENS :do "score weighs what a call of the function costs: instructions, 3 per rc op, 10 per fresh allocation and 2 per reused one, 2 per direct call and bounds check, 5 per closure call, 50 per quadratic fold, all times one plus the loop depth")
fn score c: CostRow -> Int64
  (* (+ (+ (+ c.instrs (* 3 (+ c.dups c.drops))) (+ (* 10 (- c.allocs c.reuse)) (* 2 c.reuse)))
        (+ (+ (* 2 c.calls) (* 5 c.indirect)) (+ (* 2 c.boundsChecks) (* 50 c.quad))))
     (+ 1 c.loops))

fn rowText c: CostRow tree: String tc: String tail: String -> String
  (str "(:cost :fn \"" c.name "\" :instrs " c.instrs " :dups " c.dups " :drops " c.drops (if (> c.flatDrops 0) (str " :flatDrops " c.flatDrops) "") " :allocs " c.allocs " :reuse " c.reuse
       " :calls " c.calls " :indirect " c.indirect " :loops " c.loops " :boundsChecks " c.boundsChecks " :quad " c.quad
       " :inline " c.inline " :tree " tree " :tc " tc tail ")")

fn rankTop rows: (List CostRow) n: Int64 -> (List CostRow)
  (listTake (listSortBy (fn [(c CostRow)] -> Int64 (- 0 (score c))) rows) n)

fn ! closureKey! path: String -> String
  (match (resultToOption (realPath path))
    ((none) "none")
    ((some real) (let [(cl (r/loadModuleClosure! real false))
                       (lines (fold (fn [(acc (List String)) (p String)] -> (List String)
                                      (match (fileReadBytes p) ((ok b) (cons (str (lastSegment p) "=" (bytesSha256 b)) acc)) ((err _) (cons (str p "=unread") acc))))
                                    (list) (cons real cl.paths)))]
                   (optionOr (stringSlice (bytesSha256 (stringToBytes (stringJoin (listSort lines) "\n"))) 0 16) "none"))))

fn lensSource -> String
  "asl/packages/asl-target-llvm/src/costLens.asl"

; (:m :ref PERF-STATIC-LENS :do "tree keys the entry's source closure and tc the lens's own closure (the lowering, routes and rc it counts through), each the first 16 hex of a sha256 over sorted name=sha256 lines; tc is none outside a tree holding the lens source")
fn ! costMain! entry: String top: Int64 -> (Result Int64 String)
  (match (lk/linkEntry! entry)
    ((err ds) (do (map (fn [(d ty/IrDiag)] -> Unit (eprintln (str d.locus ": [" d.code "] " d.message))) ds) (ok 1)))
    ((ok m) (match (lensModule m)
              ((err ds) (do (map (fn [(d ty/IrDiag)] -> Unit (eprintln (str d.locus ": [" d.code "] " d.message))) ds) (ok 1)))
              ((ok after) (let [(rows (costRowsOf after))
                                (tree (closureKey! entry))
                                (tc (if (fileExists? (lensSource)) (closureKey! (lensSource)) "none"))
                                (shown (if (> top 0) (rankTop rows top) rows))]
                            (do (map (fn [(c CostRow)] -> Unit (println (rowText c tree tc (if (> top 0) (str " :score " (score c)) "")))) shown)
                                (ok 0)))))))
