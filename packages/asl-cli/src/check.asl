(module asl-cli/check :x [runCheckCommand! formatCheckHelp checkSourceWithFix] :i [(asl-parser/ast :a ast) (asl-checker/check :a checker) (asl-checker/types :a ty) (asl-parser/balance :a bal)])

fn formatCheckHelp -> Str
  (str "Usage: asl check [options] <files...>\n\n" "Options:\n" "  --format=auto|indent|paren   Override source format detection\n" "  --data                       Activate unquoted data mode\n" "  --fix                        Not implemented: fails with ERR_NOT_IMPLEMENTED (no repair source yet)\n\n" "[Teleology] Principle: GroundTruthOverReport (ADR D94)\n" "  \"Diagnostics are the checker's own findings, reported as found; nothing is repaired or rewritten.\"\n")

fn formatCheckDiag d: ty/Diagnostic -> Str
  (str d.path ":" (stringFromInt64 d.line) ":" (stringFromInt64 d.col) ": " d.code " " d.message)

fn formatCheckDiags diags: (List ty/Diagnostic) -> Str
  (stringJoin (map (fn [(d ty/Diagnostic)] -> Str (formatCheckDiag d)) diags) "\n")

(schema OpenPos (:f line Int64) (:f col Int64) (:f byte Int64))

(schema ScanState (:f line Int64) (:f col Int64) (:f inStr Bool) (:f esc Bool) (:f inComment Bool) (:f stack (List OpenPos)) (:f errKind Str) (:f errLine Int64) (:f errCol Int64) (:f errByte Int64))

(schema CountState (:f open Int64) (:f close Int64) (:f inStr Bool) (:f esc Bool) (:f inComment Bool))

fn isOpenByte c: Int64 -> Bool
  (or (= c 40) (or (= c 91) (= c 123)))

fn isCloseByte c: Int64 -> Bool
  (or (= c 41) (or (= c 93) (= c 125)))

fn closerOfByte c: Int64 -> Int64
  (cond ((= c 40) 41) ((= c 91) 93) (else 125))

fn scanStep st: ScanState c: Int64 -> ScanState
  (if (not (stringEmpty? st.errKind))
    st
    (if st.inComment
      (if (= c 10) (with st :inComment false :line (+ st.line 1) :col 1) (with st :col (+ st.col 1)))
      (if st.inStr
        (if st.esc
          (with st :esc false :col (+ st.col 1))
          (if (= c 92)
            (with st :esc true :col (+ st.col 1))
            (if (= c 34)
              (with st :inStr false :col (+ st.col 1))
              (with st :col (+ st.col 1)))))
        (cond
          ((= c 10) (with st :line (+ st.line 1) :col 1))
          ((= c 34) (with st :inStr true :col (+ st.col 1)))
          ((= c 59) (with st :inComment true :col (+ st.col 1)))
          ((isOpenByte c) (with st :stack (cons (OpenPos :line st.line :col st.col :byte c) st.stack) :col (+ st.col 1)))
          ((isCloseByte c)
            (match (listHead st.stack)
              ((none) (with st :errKind "stray" :errLine st.line :errCol st.col :errByte c))
              ((some top)
                (if (= (closerOfByte top.byte) c)
                  (with st :stack (optionOr (listTail st.stack) (list)) :col (+ st.col 1))
                  (with st :errKind "mismatch" :errLine st.line :errCol st.col :errByte c)))))
          (else (with st :col (+ st.col 1)))))))

fn scanAll st: ScanState b: Bytes i: Int64 n: Int64 -> ScanState
  (if (>= i n) st (scanAll (scanStep st (bytesGet b i)) b (+ i 1) n))

fn scanSource src: Str -> ScanState
  (let [(b (stringToBytes src))
        (n (bytesLength b))
        (st0 (ScanState :line 1 :col 1 :inStr false :esc false :inComment false :stack (list) :errKind "" :errLine 0 :errCol 0 :errByte 0))
        (st1 (scanAll st0 b 0 n))]
    (if (and (stringEmpty? st1.errKind) (not (listEmpty? st1.stack)))
      (let [(outer (optionOr (listHead st1.stack) (OpenPos :line st1.line :col st1.col :byte 0)))]
        (with st1 :errKind "unclosed" :errLine outer.line :errCol outer.col))
      st1))

fn itemLineOf lines: (List Str) li: Int64 -> Int64
  (if (< li 0)
    -1
    (let [(ln (optionOr (listGet lines li) ""))
          (b (stringToBytes ln))
          (c (if (> (bytesLength b) 0) (bytesGet b 0) 32))]
      (if (or (= c 32) (or (= c 9) (or (= c 59) (or (= c 34) (or (= c 13) (isCloseByte c))))))
        (itemLineOf lines (- li 1))
        li)))

fn itemWords ln: Str -> (List Str)
  (filter (fn [(w Str)] -> Bool (not (or (stringEmpty? w) (= w "!"))))
    (stringSplit (stringReplace (stringReplace (stringReplace ln "(" " ") "[" " ") "\t" " ") " "))

fn countStep st: CountState c: Int64 -> CountState
  (if st.inComment
    (if (= c 10) (with st :inComment false) st)
    (if st.inStr
      (if st.esc
        (with st :esc false)
        (if (= c 92)
          (with st :esc true)
          (if (= c 34) (with st :inStr false) st)))
      (cond
        ((= c 34) (with st :inStr true))
        ((= c 59) (with st :inComment true))
        ((isOpenByte c) (with st :open (+ st.open 1)))
        ((isCloseByte c) (with st :close (+ st.close 1)))
        (else st))))

fn countAll st: CountState b: Bytes i: Int64 n: Int64 -> CountState
  (if (>= i n) st (countAll (countStep st (bytesGet b i)) b (+ i 1) n))

fn countDelims text: Str -> (Pair Int64 Int64)
  (let [(b (stringToBytes text))
        (n (bytesLength b))
        (st0 (CountState :open 0 :close 0 :inStr false :esc false :inComment false))
        (st1 (countAll st0 b 0 n))]
    (pair st1.open st1.close))

fn unbalancedMessage filePath: Str src: Str -> Str
  (let [(st (scanSource src))
        (lines (stringSplit src "\n"))
        (errLine (if (> st.errLine 0) st.errLine 1))
        (itemIdx (itemLineOf lines (- errLine 1)))
        (itemLn (optionOr (listGet lines itemIdx) ""))
        (ws (itemWords itemLn))
        (kind (optionOr (listGet ws 0) "item"))
        (name (optionOr (listGet ws 1) ""))
        (startLine (if (< itemIdx 0) 0 (+ itemIdx 1)))
        (endIdx (if (= st.errKind "unclosed") (- (listLength lines) 1) (- errLine 1)))
        (endLine (+ endIdx 1))
        (itemText (if (< itemIdx 0) "" (stringJoin (optionOr (listSlice lines itemIdx (+ endIdx 1)) (list)) "\n")))
        (cnt (countDelims itemText))
        (expected (pairFirst cnt))
        (found (pairSecond cnt))]
    (str filePath ": ERR_UNBALANCED in " kind " " name " (lines " (stringFromInt64 startLine) "-" (stringFromInt64 endLine) "): expected " (stringFromInt64 expected) " closer(s) at item end, found " (stringFromInt64 found) "; run (:fix :file \"" filePath "\" :by :indent)"))

fn checkSourceWithFix filePath: Str src: Str isFix: Bool -> (Result Str Str)
  (let [(b (bal/checkDelimiterBalanceIn true src))]
    (if (not b.balanced)
      (err (unbalancedMessage filePath src))
      (match (ast/parse src)
        ((err pe) (err (str filePath ":" (stringFromInt64 pe.line) ":" (stringFromInt64 pe.col) ": [parse-error] " pe.msg)))
        ((ok astForms)
         (let [(diags (checker/checkModule astForms (mapEmpty) filePath))]
           (if (not (listEmpty? diags))
             (err (formatCheckDiags diags))
             (ok (str "✓ " filePath ": Semantic check passed cleanly."))))))))

fn filterNonFlagsStep args: (List Str) acc: (List Str) -> (List Str)
  (match (listHead args) ((none) acc) ((some a) (let [(rest (optionOr (listTail args) (list)))] (if (stringStartsWith? a "-") (filterNonFlagsStep rest acc) (filterNonFlagsStep rest (listAppend acc (list a)))))))

fn filterNonFlags args: (List Str) -> (List Str)
  (filterNonFlagsStep args (list))

fn containsFlag args: (List Str) targetFlag: Str -> Bool
  (match (listHead args) ((none) false) ((some a) (if (= a targetFlag) true (containsFlag (optionOr (listTail args) (list)) targetFlag))))

fn checkData filePath: Str src: Str -> (Result Str Str)
  (let [(b (bal/checkDelimiterBalanceIn false src))]
    (if b.balanced
      (ok (str "ok " filePath ": ASN, delimiters balanced"))
      (err (str filePath ": ERR_UNBALANCED " (stringFromInt64 b.openParens) " unclosed '(', " (stringFromInt64 b.openBrackets) " unclosed '['"))))

fn shq s: Str -> Str
  (str "'" (stringReplace s "'" "'\\''") "'")

fn ! hostCheck! filePath: Str src: Str -> (Result Str Str)
  (let [(b (bal/checkDelimiterBalanceIn true src))]
    (if (not b.balanced)
      (err (unbalancedMessage filePath src))
      (let [(r (processRun (str (shq (optionOr (envGet "ASL_HOST") "asl-host")) " check " (shq filePath) " 2>&1")))]
        (if (= r.exitCode 0) (ok (stringTrim r.stdout)) (err (stringTrim r.stdout))))))

fn checkFilesStep! files: (List Str) isFix: Bool acc: (List Str) -> (Result Str Str)
  (match (listHead files) ((none) (ok (stringJoin acc "\n"))) ((some f) (let [(readRes (fileReadString f))] (match readRes ((err _) (err (str "Failed to read file: " f))) ((ok src) (let [(checkRes (cond ((stringEndsWith? f ".asn") (checkData f src)) ((stringEmpty? (optionOr (envGet "ASL_HOST") "")) (checkSourceWithFix f src isFix)) (else (hostCheck! f src))))] (match checkRes ((err e) (err e)) ((ok out) (checkFilesStep! (optionOr (listTail files) (list)) isFix (listAppend acc (list out)))))))))))

fn runCheckCommand! args: (List Str) -> (Result Str Str)
  (cond ((listEmpty? args) (err "Usage: asl check [options] <files...>")) ((or (containsFlag args "--help") (containsFlag args "-h")) (ok (formatCheckHelp))) (else (let [(isFix (containsFlag args "--fix")) (files (filterNonFlags args))] (cond ((listEmpty? files) (err "Usage: asl check [options] <files...>")) (isFix (err "ERR_NOT_IMPLEMENTED: check --fix has no repair source")) (else (checkFilesStep! files isFix (list)))))))
