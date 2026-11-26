(module asl-checker/foreign
  :x [ForeignSig ForeignSpec JsSpec jsArgKinds jsReturnKinds jsAslType jsCall? jsSpecOfCall parseJsSig argKinds returnKinds kindBase kindFinaliser aslTypeOfKind parseSig cArgCount resultInner literalText libName? foreignCall? specOfTexts specOfCall specOfBody withReturnMode foreignDiags]
  :i [(types :a ty) (ast :a a) (reader :a rd)])

(schema ForeignSig
  (:f args (List String))
  (:f ret String)
  (:f check String :default ""))

(schema ForeignSpec
  (:f lib String)
  (:f symbol String)
  (:f sig ForeignSig))

fn argKinds -> (List String)
  (list "i32" "u32" "i64" "u64" "f64" "bool" "cstr" "str" "str32" "bytes" "bytes32" "handle" "close")

fn returnKinds -> (List String)
  (list "i32" "u32" "i64" "u64" "f64" "bool" "cstr" "void" "handle")

; (:m :ref FFI2 :do "handle:F and close:F name the C finaliser F of an owned Handle: a result handle:F runs F at collection, an argument handle:F or close:F accepts only handles made with F, and close:F also marks the handle closed after the call")
fn kindBase kind: String -> String
  (optionOr (listHead (stringSplit kind ":")) kind)

fn kindFinaliser kind: String -> String
  (match (stringIndexOf kind ":")
    ((some i) (optionOr (stringSlice kind (+ i 1) (stringLength kind)) ""))
    ((none) ""))

fn kindShape? kinds: (List String) kind: String -> Bool
  (let [(base (kindBase kind)) (fin (kindFinaliser kind)) (marked (stringContains? kind ":"))]
    (and (listContains? kinds base)
         (cond
           ((= base "close") (and marked (symbolName? fin)))
           ((= base "handle") (or (not marked) (symbolName? fin)))
           (else (not marked)))))

fn aslTypeOfKind kind: String -> String
  (cond
    ((or (= (kindBase kind) "handle") (= (kindBase kind) "close")) "Handle")
    ((or (= kind "i32") (or (= kind "u32") (or (= kind "i64") (= kind "u64")))) "Int64")
    ((= kind "f64") "Float64")
    ((= kind "bool") "Bool")
    ((or (= kind "cstr") (or (= kind "str") (= kind "str32"))) "String")
    ((or (= kind "bytes") (= kind "bytes32")) "Bytes")
    ((= kind "void") "Unit")
    (else ""))

fn cArgCount kind: String -> Int64
  (if (or (= kind "str") (or (= kind "str32") (or (= kind "bytes") (= kind "bytes32")))) 2 1)

fn words text: String -> (List String)
  (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit (stringReplace (stringReplace text "\t" " ") "\n" " ") " "))

; (:m :ref FFI2 :do "a result may carry one C failure convention: !neg (an i32 or i64 below zero) or !null (a NULL cstr or handle) turns into ERR_FOREIGN_ERRNO with strerror(errno)")
fn checkOf rets: (List String) -> (Result String String)
  (match (listGet rets 1)
    ((none) (ok ""))
    ((some flag)
      (let [(ret (kindBase (optionOr (listHead rets) "")))]
        (cond
          ((> (listLength rets) 2) (err "a C result takes at most one convention, !neg or !null"))
          ((= flag "!neg") (if (or (= ret "i32") (= ret "i64")) (ok "neg") (err (str "!neg needs an i32 or i64 result, not " ret))))
          ((= flag "!null") (if (or (= ret "cstr") (= ret "handle")) (ok "null") (err (str "!null needs a cstr or handle result, not " ret))))
          (else (err (str "unknown C result convention " flag "; use !neg or !null")))))))

fn parseSig text: String -> (Result ForeignSig String)
  (let [(sides (stringSplit text "->"))]
    (if (!= (listLength sides) 2)
      (err (str "the signature \"" text "\" needs exactly one ->, as in \"f64 -> f64\""))
      (let [(args (words (optionOr (listGet sides 0) "")))
            (rets (words (optionOr (listGet sides 1) "")))
            (ret (optionOr (listHead rets) ""))
            (badArgs (filter (fn [(k String)] -> Bool (not (kindShape? (argKinds) k))) args))
            (closes (filter (fn [(k String)] -> Bool (= (kindBase k) "close")) args))]
        (cond
          ((not (listEmpty? badArgs)) (err (str "unknown C argument type " (optionOr (listHead badArgs) "") "; use one of " (stringJoin (argKinds) " ") " (handle may name its finaliser as handle:F, close must: close:F)")))
          ((> (listLength closes) 1) (err "a C call closes at most one handle"))
          ((listEmpty? rets) (err (str "the signature \"" text "\" needs one C result type after ->")))
          ((not (kindShape? (returnKinds) ret)) (err (str "unknown C result type " ret "; use one of " (stringJoin (returnKinds) " ") " (handle may name its finaliser as handle:F)")))
          (else (match (checkOf rets)
                  ((err e) (err e))
                  ((ok check) (ok (ForeignSig :args args :ret ret :check check)))))))))

fn normalType text: String -> String
  (stringReplace (stringReplace (stringJoin (words text) " ") "( " "(") " )" ")")

fn resultInner text: String -> (Option String)
  (let [(t (normalType text))]
    (if (and (stringStartsWith? t "(Result ") (stringEndsWith? t " String)"))
      (let [(inner (optionOr (stringSlice t 8 (- (stringLength t) 8)) ""))]
        (if (or (stringEmpty? inner) (stringContains? inner " ")) (none) (some inner)))
      (none)))

fn literalText e: rd/SExpr -> (Option String)
  (match e
    ((rd/sexprAtom v)
      (let [(n (stringLength v))]
        (if (and (>= n 2) (and (stringStartsWith? v "\"") (stringEndsWith? v "\"")))
          (let [(inner (optionOr (stringSlice v 1 (- n 1)) ""))]
            (if (or (stringContains? inner "\\") (stringContains? inner "\"")) (none) (some inner)))
          (none))))
    (_ (none)))

fn foreignCall? e: rd/SExpr -> Bool
  (match e
    ((rd/sexprList items) (and (match (listHead items) ((some h) (= (rd/sexprHead h) "foreign")) ((none) false))
                               (match (listGet items 1) ((some first) (some? (literalText first))) ((none) false))))
    (_ false))

fn libName? s: String -> Bool
  (and (not (stringEmpty? s))
       (and (not (stringStartsWith? s "-"))
            (listAll? (fn [(c String)] -> Bool (or (stringContains? "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.+-" c))) (stringChars s))))

fn symbolName? s: String -> Bool
  (and (not (stringEmpty? s))
       (and (not (stringContains? "0123456789" (optionOr (listHead (stringChars s)) "0")))
            (listAll? (fn [(c String)] -> Bool (stringContains? "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_" c)) (stringChars s))))

fn specOfCall e: rd/SExpr -> (Result ForeignSpec String)
  (let [(args (optionOr (listTail (rd/sexprToList e)) (list)))
        (texts (map literalText args))]
    (if (or (!= (listLength args) 3) (listAny? (fn [(t (Option String))] -> Bool (none? t)) texts))
      (err "foreign takes three string literals without escapes: library, C symbol, signature")
      (specOfTexts (optionOr (optionOr (listGet texts 0) (none)) "")
                   (optionOr (optionOr (listGet texts 1) (none)) "")
                   (optionOr (optionOr (listGet texts 2) (none)) ""))))

fn specOfTexts lib: String symbol: String sigText: String -> (Result ForeignSpec String)
  (cond
    ((not (libName? lib)) (err (str "library \"" lib "\" is not a library name ([A-Za-z0-9_.+-], not starting with -)")))
    ((not (symbolName? symbol)) (err (str "symbol \"" symbol "\" is not a C identifier")))
    (else (match (parseSig sigText)
            ((err e) (err e))
            ((ok sig) (ok (ForeignSpec :lib lib :symbol symbol :sig sig))))))

fn specOfBody d: a/DefunNode -> (Option (Result ForeignSpec String))
  (match (listHead d.body)
    ((some only) (if (and (= (listLength d.body) 1) (foreignCall? only)) (some (specOfCall only)) (none)))
    ((none) (none)))

fn withReturnMode d: a/DefunNode -> a/DefunNode
  (match (listHead d.body)
    ((some only) (if (and (= (listLength d.body) 1) (and (foreignCall? only) (= (listLength (rd/sexprToList only)) 4)))
                   (with d :body (list (rd/makeList (listAppend (rd/sexprToList only) (list (rd/makeAtom (if (some? (resultInner d.retType)) "\"result\"" "\"value\"")))))))
                   d))
    ((none) d))

fn countForeign e: rd/SExpr -> Int64
  (match e
    ((rd/sexprAtom _) 0)
    ((rd/sexprList items) (+ (if (foreignCall? e) 1 0) (fold (fn [(n Int64) (x rd/SExpr)] -> Int64 (+ n (countForeign x))) 0 items)))
    ((rd/sexprVect items) (fold (fn [(n Int64) (x rd/SExpr)] -> Int64 (+ n (bindingForeign x))) 0 items)))

fn bindingForeign e: rd/SExpr -> Int64
  (match e
    ((rd/sexprList items) (fold (fn [(n Int64) (x rd/SExpr)] -> Int64 (+ n (countForeign x))) 0 (optionOr (listTail items) (list))))
    (_ (countForeign e)))

fn bodyForeign body: (List rd/SExpr) -> Int64
  (fold (fn [(n Int64) (x rd/SExpr)] -> Int64 (+ n (countForeign x))) 0 body)

fn diagAt code: String message: String path: String pos: (List a/PosForm) -> ty/Diagnostic
  (match (listHead pos)
    ((some p) (ty/Diagnostic :code code :message message :msg message :line p.line :col p.col :path path))
    ((none) (ty/Diagnostic :code code :message message :msg message :line 1 :col 1 :path path)))

fn paramDiags d: a/DefunNode sig: ForeignSig -> (List String)
  (if (!= (listLength d.params) (listLength sig.args))
    (list (str d.name " has " (stringFromInt64 (listLength d.params)) " parameter(s) but its C signature has " (stringFromInt64 (listLength sig.args))))
    (fold (fn [(acc (List String)) (i Int64)] -> (List String)
            (let [(p (optionOr (listGet d.params i) (a/Param :name "" :type "")))
                  (kind (optionOr (listGet sig.args i) ""))
                  (want (aslTypeOfKind kind))]
              (if (= (normalType p.type) want)
                acc
                (listAppend acc (list (str "parameter " p.name " of " d.name " is " (normalType p.type) " but C type " kind " crosses as " want))))))
          (list) (range 0 (listLength d.params))))

fn returnDiags d: a/DefunNode sig: ForeignSig -> (List String)
  (let [(declared (normalType d.retType))
        (base (optionOr (resultInner declared) declared))
        (want (aslTypeOfKind sig.ret))]
    (if (= base want)
      (list)
      (list (str d.name " returns " declared " but C result " sig.ret " crosses as " want " or (Result " want " String)"))))

fn defunDiags d: a/DefunNode path: String -> (List ty/Diagnostic)
  (let [(n (bodyForeign d.body))]
    (if (= n 0)
      (list)
      (match (jsBody d) ((some only) (jsDefunDiags d only path)) ((none)
      (match (specOfBody d)
        ((none) (list (diagAt "ERR_FOREIGN_PLACE" (str "foreign must be the whole body of a top-level fn; " d.name " uses it inside other code") path d.bodyPos)))
        ((some parsed) (match parsed
          ((err e) (list (diagAt "ERR_FOREIGN_SIG" (str d.name ": " e) path d.bodyPos)))
          ((ok spec)
          (let [(effect (if d.effect (list) (list (diagAt "ERR_FOREIGN_EFFECT" (str d.name " calls C symbol " spec.symbol " and must be marked ! (fn ! " d.name " ...)") path d.bodyPos))))
                (generic (if (listEmpty? d.typeVars) (list) (list (diagAt "ERR_FOREIGN_SIG" (str d.name ": a foreign fn takes no type variables") path d.bodyPos))))
                (shapes (map (fn [(m String)] -> ty/Diagnostic (diagAt "ERR_FOREIGN_SIG" m path d.bodyPos)) (listAppend (paramDiags d spec.sig) (returnDiags d spec.sig))))]
            (listAppend effect (listAppend generic shapes)))))))))))

fn definesForeign? forms: (List a/TopForm) -> Bool
  (listAny? (fn [(t a/TopForm)] -> Bool (match t ((a/topDefun d) (= d.name "foreign")) (_ false))) forms)

fn foreignDiags forms: (List a/TopForm) path: String -> (List ty/Diagnostic)
  (if (definesForeign? forms)
    (list)
    (fold (fn [(acc (List ty/Diagnostic)) (t a/TopForm)] -> (List ty/Diagnostic)
            (match t
              ((a/topDefun d) (listAppend acc (defunDiags d path)))
              ((a/topExpr p) (if (> (countForeign p.expr) 0)
                               (listAppend acc (list (diagAt "ERR_FOREIGN_PLACE" "foreign must be the whole body of a top-level fn, not a top-level expression" path (list p))))
                               acc))
              (_ acc)))
          (list) forms))

; (:m :ref VS-JS-EXTERN :do "a JS import is the same family as the C form with one more literal: (foreign \"js\" module export sig), module an npm name, a node: builtin or a path relative to the project; only asl-target-js lowers it, every other target refuses it")
(schema JsSpec
  (:f module String)
  (:f export String)
  (:f args (List String))
  (:f ret String))

fn jsArgKinds -> (List String)
  (list "json" "str" "int" "f64" "bool" "handle" "fn" "afn")

fn jsReturnKinds -> (List String)
  (list "json" "str" "int" "f64" "bool" "handle" "unit")

fn jsAslType kind: String -> String
  (cond
    ((= kind "json") "Json")
    ((= kind "str") "String")
    ((= kind "int") "Int64")
    ((= kind "f64") "Float64")
    ((= kind "bool") "Bool")
    ((= kind "handle") "Handle")
    ((jsCallbackKind? kind) "(fn [Json] -> Unit)")
    ((= kind "unit") "Unit")
    (else ""))

fn jsCall? e: rd/SExpr -> Bool
  (let [(items (rd/sexprToList e))]
    (and (match (listHead items) ((some h) (= (rd/sexprHead h) "foreign")) ((none) false))
         (= (literalText (optionOr (listGet items 1) (rd/makeAtom ""))) (some "js"))))

fn jsIdentifier? s: String -> Bool
  (and (not (stringEmpty? s))
       (and (not (stringContains? "0123456789" (optionOr (listHead (stringChars s)) "0")))
            (listAll? (fn [(c String)] -> Bool (stringContains? "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_$" c)) (stringChars s))))

fn parseJsSig text: String -> (Result (Pair (List String) String) String)
  (let [(sides (stringSplit text "->"))]
    (if (!= (listLength sides) 2)
      (err (str "the JS signature \"" text "\" needs exactly one ->, as in \"json fn -> json\""))
      (let [(args (words (optionOr (listGet sides 0) "")))
            (rets (words (optionOr (listGet sides 1) "")))
            (badArgs (filter (fn [(k String)] -> Bool (not (jsArgKind? k))) args))
            (fields (filter (fn [(k String)] -> Bool (and (jsCallbackKind? k) (stringContains? k ":"))) args))]
        (cond
          ((not (listEmpty? badArgs)) (err (str "unknown JS argument kind " (optionOr (listHead badArgs) "") "; use one of " (stringJoin (jsArgKinds) " ") " fn:Field afn:Field")))
          ((and (not (listEmpty? fields)) (not (= (listHead args) (some "json")))) (err "a fn:Field or afn:Field callback rides in the first argument, which must be json"))
          ((!= (listLength rets) 1) (err (str "the JS signature \"" text "\" needs exactly one result kind after ->")))
          ((not (listContains? (jsReturnKinds) (optionOr (listHead rets) ""))) (err (str "unknown JS result kind " (optionOr (listHead rets) "") "; use one of " (stringJoin (jsReturnKinds) " "))))
          (else (ok (pair args (optionOr (listHead rets) ""))))))))

fn jsSpecOfCall e: rd/SExpr -> (Result JsSpec String)
  (let [(lits (map literalText (optionOr (listTail (rd/sexprToList e)) (list))))
        (texts (map (fn [(x (Option String))] -> String (optionOr x "")) lits))
        (modName (optionOr (listGet texts 1) ""))
        (exportName (optionOr (listGet texts 2) ""))]
    (cond
      ((or (!= (listLength lits) 4) (listAny? none? lits)) (err "a JS import takes four string literals without escapes: \"js\", module, export, signature, as in (foreign \"js\" \"fx\" \"run\" \"json -> json\")"))
      ((or (stringEmpty? modName) (stringContains? modName " ")) (err (str "JS module \"" modName "\" is not a module specifier")))
      ((not (jsIdentifier? exportName)) (err (str "JS export \"" exportName "\" is not a JS identifier")))
      (else (match (parseJsSig (optionOr (listGet texts 3) ""))
              ((err m) (err m))
              ((ok sig) (ok (JsSpec :module modName :export exportName :args (pairFirst sig) :ret (pairSecond sig))))))))

; (:m :ref VS-JS-EXTERN :do "j/Json and Json are the same type for the shape check: every module qualifier is dropped before comparing")
fn unqualified text: String -> String
  (let [(r (fold (fn [(acc (Pair String String)) (c String)] -> (Pair String String)
                   (cond ((= c "/") (pair (pairFirst acc) ""))
                         ((stringContains? "()[] " c) (pair (str (pairFirst acc) (pairSecond acc) c) ""))
                         (else (pair (pairFirst acc) (str (pairSecond acc) c)))))
                 (pair "" "") (stringChars text)))]
    (str (pairFirst r) (pairSecond r)))

fn sameJsType? declared: String want: String -> Bool
  (= (unqualified (normalType declared)) want)

fn jsShapeDiags d: a/DefunNode spec: JsSpec -> (List String)
  (let [(count (if (!= (listLength d.params) (listLength spec.args))
                 (list (str d.name " has " (stringFromInt64 (listLength d.params)) " parameter(s) but its JS signature has " (stringFromInt64 (listLength spec.args))))
                 (list)))
        (params (if (listEmpty? count)
                  (fold (fn [(acc (List String)) (i Int64)] -> (List String)
                          (let [(p (optionOr (listGet d.params i) (a/Param :name "" :type "")))
                                (want (jsAslType (optionOr (listGet spec.args i) "")))]
                            (if (sameJsType? p.type want) acc
                              (listAppend acc (list (str "parameter " p.name " of " d.name " is " (normalType p.type) " but JS kind " (optionOr (listGet spec.args i) "") " crosses as " want))))))
                        (list) (range 0 (listLength d.params)))
                  (list)))
        (want (jsAslType spec.ret))
        (inner (resultInner d.retType))
        (ret (match inner
               ((some t) (if (sameJsType? t want) (list) (list (str d.name " returns " (normalType d.retType) " but JS result " spec.ret " crosses as (Result " want " String)"))))
               ((none) (list (str d.name " returns " (normalType d.retType) "; a JS call returns (Result " want " String), a thrown error is its err")))))]
    (listAppend count (listAppend params ret)))

fn jsDefunDiags d: a/DefunNode only: rd/SExpr path: String -> (List ty/Diagnostic)
  (match (jsSpecOfCall only)
    ((err e) (list (diagAt "ERR_FOREIGN_SIG" (str d.name ": " e) path d.bodyPos)))
    ((ok spec)
      (let [(effect (if d.effect (list) (list (diagAt "ERR_FOREIGN_EFFECT" (str d.name " calls JS export " spec.export " and must be marked ! (fn ! " d.name " ...)") path d.bodyPos))))
            (generic (if (listEmpty? d.typeVars) (list) (list (diagAt "ERR_FOREIGN_SIG" (str d.name ": a foreign fn takes no type variables") path d.bodyPos))))]
        (listAppend effect (listAppend generic (map (fn [(m String)] -> ty/Diagnostic (diagAt "ERR_FOREIGN_SIG" m path d.bodyPos)) (jsShapeDiags d spec)))))))

fn jsBody d: a/DefunNode -> (Option rd/SExpr)
  (match (listHead d.body)
    ((some only) (if (and (= (listLength d.body) 1) (jsCall? only)) (some only) (none)))
    ((none) (none)))

; (:m :ref VS-JS-EXTERN :do "fn:Field is a callback the JS API takes inside its options object (Remotion renderMedia onProgress): the ASL fn keeps it as its own parameter and the call sets it as that field of the first, json, argument")
fn jsArgKind? k: String -> Bool
  (or (listContains? (jsArgKinds) k) (and (jsCallbackKind? k) (stringContains? k ":")))

; (:m :ref NODE-GLUE :do "fn is a callback JS calls and does not wait for, so it must stay synchronous; afn is one whose returned Promise the JS side awaits, so it may reach a JS import; either may name the options field it rides in as fn:Field or afn:Field")
fn jsCallbackKind? k: String -> Bool
  (let [(parts (stringSplit k ":"))
        (base (optionOr (listHead parts) ""))]
    (and (or (= base "fn") (= base "afn"))
         (or (= (listLength parts) 1) (and (= (listLength parts) 2) (jsIdentifier? (optionOr (listGet parts 1) ""))))))
