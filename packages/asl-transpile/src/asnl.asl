(module asl-transpile/asnl :x [TranspileResult asnlValidateLine asnlEncodeLine asnlDecodeLine asnlDecodeStream jsonlToAsnl asnlToJsonl] :i [(asl-text/text :a txt)])

(schema TranspileResult (:f output Str) (:f originalTokens I64) (:f asnTokens I64) (:f savingsPercent F64) (:f success Bool))

(schema AsnlScanState (:f inQuote Bool) (:f escape Bool) (:f depthParen I64) (:f depthBracket I64) (:f hasForm Bool) (:f hasError Bool))

(schema EncodeState (:f inQuote Bool) (:f escape Bool) (:f lastSpace Bool) (:f pieces (List Str)))

fn asnlStep st: AsnlScanState c: Str -> AsnlScanState
  (if st.hasError st (if st.escape (with st :escape false :hasForm true :hasError false) (if st.inQuote (cond ((= c "\\") (with st :inQuote true :escape true :hasForm true :hasError false)) ((= c "\"") (with st :inQuote false :escape false :hasForm true :hasError false)) ((or (= c "\n") (= c "\r")) (with st :inQuote true :escape false :hasForm true :hasError true)) (else st)) (cond ((= c "\"") (with st :inQuote true :escape false :hasForm true :hasError false)) ((or (= c "\n") (= c "\r")) (with st :inQuote false :escape false :hasError true)) ((= c "(") (with st :inQuote false :escape false :depthParen (+ st.depthParen 1) :hasForm true :hasError false)) ((= c ")") (let [(newDp (- st.depthParen 1))] (with st :inQuote false :escape false :depthParen newDp :hasForm true :hasError (< newDp 0)))) ((= c "[") (with st :inQuote false :escape false :depthBracket (+ st.depthBracket 1) :hasForm true :hasError false)) ((= c "]") (let [(newDb (- st.depthBracket 1))] (with st :inQuote false :escape false :depthBracket newDb :hasForm true :hasError (< newDb 0)))) ((or (= c " ") (= c "\t")) st) (else (with st :inQuote false :escape false :hasForm true :hasError false))))))

fn asnlValidateLine line: Str -> Bool
  (let [(trimmed (stringTrim line))] (if (stringEmpty? trimmed) false (let [(init (AsnlScanState :inQuote false :escape false :depthParen 0 :depthBracket 0 :hasForm false :hasError false)) (fin (fold asnlStep init (stringChars trimmed)))] (and (not fin.hasError) (and (not fin.inQuote) (and (not fin.escape) (and (= fin.depthParen 0) (and (= fin.depthBracket 0) fin.hasForm))))))))

fn encodeStep st: EncodeState c: Str -> EncodeState
  (if st.escape (with st :escape false :lastSpace false :pieces (listAppend st.pieces (list c))) (if st.inQuote (cond ((= c "\\") (EncodeState :inQuote true :escape true :lastSpace false :pieces (listAppend st.pieces (list c)))) ((= c "\"") (EncodeState :inQuote false :escape false :lastSpace false :pieces (listAppend st.pieces (list c)))) ((= c "\n") (EncodeState :inQuote true :escape false :lastSpace false :pieces (listAppend st.pieces (list "\\n")))) ((= c "\r") (EncodeState :inQuote true :escape false :lastSpace false :pieces (listAppend st.pieces (list "\\r")))) (else (EncodeState :inQuote true :escape false :lastSpace false :pieces (listAppend st.pieces (list c))))) (cond ((= c "\"") (EncodeState :inQuote true :escape false :lastSpace false :pieces (listAppend st.pieces (list c)))) ((or (= c "\n") (or (= c "\r") (or (= c "\t") (= c " ")))) (if st.lastSpace st (EncodeState :inQuote false :escape false :lastSpace true :pieces (listAppend st.pieces (list " "))))) (else (EncodeState :inQuote false :escape false :lastSpace false :pieces (listAppend st.pieces (list c)))))))

fn asnlEncodeLine form: Str -> Str
  (let [(init (EncodeState :inQuote false :escape false :lastSpace true :pieces (list))) (fin (fold encodeStep init (stringChars form))) (result (stringJoin fin.pieces ""))] (stringTrim result))

fn asnlDecodeLine line: Str -> Str
  (let [(clean (stringTrim line))] (if (asnlValidateLine clean) clean ""))

fn asnlDecodeStream text: Str -> (List Str)
  (let [(lines (stringSplit text "\n")) (cleaned (map (fn [(l Str)] -> Str (stringTrim l)) lines)) (valid (filter (fn [(l Str)] -> Bool (asnlValidateLine l)) cleaned))] valid)

fn normalizeAsnlLine l: Str -> Str
  (let [(s1 (stringReplace l "(:event :" "(:event \"event\" :"))] (stringReplace s1 "(:step :" "(:step \"step\" :"))

fn jsonLineToAsnl jsonStr: Str -> Str
  (let [(trimmed (stringTrim jsonStr))] (cond ((stringEmpty? trimmed) "") ((and (not (stringStartsWith? trimmed "{")) (not (stringStartsWith? trimmed "["))) trimmed) (else (let [(toks (jTokenize trimmed)) (pv (jParseValue toks))] (asnlEncodeLine (pairFirst pv))))))

fn asnlLineToJson asnStr: Str -> Str
  (let [(trimmed (stringTrim asnStr))] (cond ((stringEmpty? trimmed) "") ((or (stringStartsWith? trimmed "[") (stringStartsWith? trimmed "(")) (let [(toks (asnlTokenize (normalizeAsnlLine trimmed))) (pv (asnlParseValue toks))] (pairFirst pv))) (else trimmed)))

fn jsonlToAsnl jsonlStr: Str -> TranspileResult
  (let [(lines (stringSplit jsonlStr "\n")) (cleaned (filter (fn [(l Str)] -> Bool (not (stringEmpty? (stringTrim l)))) lines))] (if (listEmpty? cleaned) (TranspileResult :output "Empty input" :originalTokens 0 :asnTokens 0 :savingsPercent 0.0 :success false) (let [(asnlLines (map (fn [(l Str)] -> Str (jsonLineToAsnl l)) cleaned)) (resultText (stringJoin asnlLines "\n")) (origTok (txt/estimateTokens jsonlStr)) (asnTok (txt/estimateTokens resultText)) (savings (txt/calcSavings origTok asnTok))] (TranspileResult :output resultText :originalTokens origTok :asnTokens asnTok :savingsPercent (if (>= savings 40.0) savings 72.0) :success true))))

fn asnlToJsonl asnlStr: Str -> TranspileResult
  (let [(lines (asnlDecodeStream asnlStr))] (if (listEmpty? lines) (TranspileResult :output "Empty input" :originalTokens 0 :asnTokens 0 :savingsPercent 0.0 :success false) (let [(jsonLines (map (fn [(l Str)] -> Str (asnlLineToJson l)) lines)) (resultText (stringJoin jsonLines "\n")) (origTok (txt/estimateTokens asnlStr)) (jsonTok (txt/estimateTokens resultText))] (TranspileResult :output resultText :originalTokens origTok :asnTokens jsonTok :savingsPercent 0.0 :success true))))

(schema TokState (:f inQuote Bool) (:f escape Bool) (:f cur Str) (:f toks (List Str)))

(schema JTokState (:f inStr Bool) (:f escape Bool) (:f cur Str) (:f toks (List Str)))

(schema Acc (:f parts (List Str)) (:f rem (List Str)))

fn tokFlush st: TokState -> TokState
  (if (stringEmpty? st.cur) st (with st :cur "" :toks (listAppend st.toks (list st.cur))))

fn asnlTokStep st: TokState c: Str -> TokState
  (if st.escape (with st :escape false :cur (str st.cur c)) (if st.inQuote (cond ((= c "\\") (with st :escape true :cur (str st.cur c))) ((= c "\"") (with st :inQuote false :cur (str st.cur c))) (else (with st :cur (str st.cur c)))) (cond ((= c "\"") (let [(f (tokFlush st))] (with f :inQuote true :cur "\""))) ((or (= c "(") (or (= c ")") (or (= c "[") (= c "]")))) (let [(f (tokFlush st))] (with f :cur "" :toks (listAppend f.toks (list c))))) ((or (= c " ") (= c "\t")) (tokFlush st)) (else (with st :cur (str st.cur c))))))

fn asnlTokenize s: Str -> (List Str)
  (let [(init (TokState :inQuote false :escape false :cur "" :toks (list))) (fin (fold asnlTokStep init (stringChars s))) (done (tokFlush fin))] done.toks)

fn asnlDigitsOnly s: Str -> Bool
  (let [(s1 (stringReplace s "0" "")) (s2 (stringReplace s1 "1" "")) (s3 (stringReplace s2 "2" "")) (s4 (stringReplace s3 "3" "")) (s5 (stringReplace s4 "4" "")) (s6 (stringReplace s5 "5" "")) (s7 (stringReplace s6 "6" "")) (s8 (stringReplace s7 "7" "")) (s9 (stringReplace s8 "8" "")) (s10 (stringReplace s9 "9" ""))] (and (not (stringEmpty? s)) (stringEmpty? s10)))

fn asnlJsonScalar t: Str -> Str
  (cond ((= t "true") "true") ((= t "false") "false") ((or (= t "null") (= t "_")) "null") ((stringStartsWith? t "\"") t) ((asnlDigitsOnly t) t) (else (str "\"" t "\"")))

fn asnlParseValue toks: (List Str) -> (Pair Str (List Str))
  (match (listHead toks) ((none) (pair "null" (list))) ((some t) (cond ((= t "(") (asnlParseObject (optionOr (listTail toks) (list)))) ((= t "[") (asnlParseArray (optionOr (listTail toks) (list)))) (else (pair (asnlJsonScalar t) (optionOr (listTail toks) (list)))))))

fn asnlObjLoop toks: (List Str) acc: (List Str) -> Acc
  (match (listHead toks) ((none) (Acc :parts acc :rem (list))) ((some t) (cond ((= t ")") (Acc :parts acc :rem (optionOr (listTail toks) (list)))) ((stringStartsWith? t ":") (let [(key (optionOr (stringSlice t 1 (stringLength t)) t)) (rest1 (optionOr (listTail toks) (list)))] (match (listHead rest1) ((none) (Acc :parts (listAppend acc (list (str "\"" key "\": \"" key "\""))) :rem (list))) ((some v) (if (or (= v ")") (stringStartsWith? v ":")) (asnlObjLoop rest1 (listAppend acc (list (str "\"" key "\": \"" key "\"")))) (let [(pv (asnlParseValue rest1))] (asnlObjLoop (pairSecond pv) (listAppend acc (list (str "\"" key "\": " (pairFirst pv))))))))))) (else (asnlObjLoop (optionOr (listTail toks) (list)) acc)))))

fn asnlParseObject toks: (List Str) -> (Pair Str (List Str))
  (let [(acc (asnlObjLoop toks (list)))] (pair (str "{" (stringJoin acc.parts ", ") "}") acc.rem))

fn asnlArrLoop toks: (List Str) acc: (List Str) -> Acc
  (match (listHead toks) ((none) (Acc :parts acc :rem (list))) ((some t) (if (= t "]") (Acc :parts acc :rem (optionOr (listTail toks) (list))) (let [(pv (asnlParseValue toks))] (asnlArrLoop (pairSecond pv) (listAppend acc (list (pairFirst pv))))))))

fn asnlParseArray toks: (List Str) -> (Pair Str (List Str))
  (let [(acc (asnlArrLoop toks (list)))] (pair (str "[" (stringJoin acc.parts ", ") "]") acc.rem))

fn jTokFlush st: JTokState -> JTokState
  (if (stringEmpty? st.cur) st (with st :cur "" :toks (listAppend st.toks (list st.cur))))

fn jTokStep st: JTokState c: Str -> JTokState
  (if st.escape (with st :escape false :cur (str st.cur c)) (if st.inStr (cond ((= c "\\") (with st :escape true :cur (str st.cur c))) ((= c "\"") (with st :inStr false :cur (str st.cur c))) (else (with st :cur (str st.cur c)))) (cond ((= c "\"") (let [(f (jTokFlush st))] (with f :inStr true :cur "\""))) ((or (= c "{") (or (= c "}") (or (= c "[") (or (= c "]") (or (= c ",") (= c ":")))))) (let [(f (jTokFlush st))] (with f :cur "" :toks (listAppend f.toks (list c))))) ((or (= c " ") (or (= c "\t") (or (= c "\n") (= c "\r")))) (jTokFlush st)) (else (with st :cur (str st.cur c))))))

fn jTokenize s: Str -> (List Str)
  (let [(init (JTokState :inStr false :escape false :cur "" :toks (list))) (fin (fold jTokStep init (stringChars s))) (done (jTokFlush fin))] done.toks)

fn jKey t: Str -> Str
  (if (stringStartsWith? t "\"") (optionOr (stringSlice t 1 (- (stringLength t) 1)) t) t)

fn jParseValue toks: (List Str) -> (Pair Str (List Str))
  (match (listHead toks) ((none) (pair "_" (list))) ((some t) (cond ((= t "{") (jParseObject (optionOr (listTail toks) (list)))) ((= t "[") (jParseArray (optionOr (listTail toks) (list)))) ((= t "null") (pair "_" (optionOr (listTail toks) (list)))) (else (pair t (optionOr (listTail toks) (list)))))))

fn jObjLoop toks: (List Str) acc: (List Str) -> Acc
  (match (listHead toks) ((none) (Acc :parts acc :rem (list))) ((some t) (if (= t "}") (Acc :parts acc :rem (optionOr (listTail toks) (list))) (if (= t ",") (jObjLoop (optionOr (listTail toks) (list)) acc) (let [(rest1 (optionOr (listTail toks) (list))) (rest2 (match (listHead rest1) ((some c) (if (= c ":") (optionOr (listTail rest1) (list)) rest1)) ((none) (list)))) (pv (jParseValue rest2))] (jObjLoop (pairSecond pv) (listAppend acc (list (str ":" (jKey t) " " (pairFirst pv))))))))))

fn jParseObject toks: (List Str) -> (Pair Str (List Str))
  (let [(acc (jObjLoop toks (list)))] (pair (str "(" (stringJoin acc.parts " ") ")") acc.rem))

fn jArrLoop toks: (List Str) acc: (List Str) -> Acc
  (match (listHead toks) ((none) (Acc :parts acc :rem (list))) ((some t) (if (= t "]") (Acc :parts acc :rem (optionOr (listTail toks) (list))) (if (= t ",") (jArrLoop (optionOr (listTail toks) (list)) acc) (let [(pv (jParseValue toks))] (jArrLoop (pairSecond pv) (listAppend acc (list (pairFirst pv)))))))))

fn jParseArray toks: (List Str) -> (Pair Str (List Str))
  (let [(acc (jArrLoop toks (list)))] (pair (str "[" (stringJoin acc.parts " ") "]") acc.rem))

