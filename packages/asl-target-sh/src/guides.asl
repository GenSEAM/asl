(module asl-target-sh/guides
  :x [GRow GTool Guide cardProblems cardRestates? guideOf skillDirs! renderGuide renderGuideIndex indexLink firstSentence
      symbolDefined? guideProblems hasIsoDate? measuredCost?]
  :i [(asl-syntax/asl/asn :a asn)])

(schema GRow (:f a String) (:f b String) (:f c String) (:f refs (List String)))

(schema GTool (:f name String) (:f command String) (:f purpose String))

(schema Guide
  (:f name String)
  (:f desc String)
  (:f guide String)
  (:f uses (List GRow))
  (:f rules (List String))
  (:f prefer (List GRow))
  (:f fast (List GRow))
  (:f limits (List GRow))
  (:f tools (List GTool)))

; (:m :ref PKG-USAGE-GUIDES :do "one skill.asn is one ASN form (:skill :name :desc :guide :use [(:use :text :ref [PATH#SYMBOL])] :rules [(:rule :type :text)] :prefer [(:prefer :do :over and the why key, :ref [PATH#SYMBOL])] :fast [(:fast :do :cost :ref [..])] :limit [(:limit :text :fails :ref [..])] :tools [(:tool :name :command :purpose)]); :description is read when :desc is absent")
fn fieldOf fs: (List asn/AsnField) key: String -> (Option asn/AsnValue)
  (match (listFind (fn [(f asn/AsnField)] -> Bool (= f.key key)) fs)
    ((some f) (some f.val))
    ((none) (none)))

fn textOf fs: (List asn/AsnField) key: String -> String
  (match (fieldOf fs key)
    ((some v) (optionOr (asn/asnStringValue v) ""))
    ((none) ""))

fn itemsOf fs: (List asn/AsnField) key: String -> (List asn/AsnValue)
  (match (fieldOf fs key)
    ((some (asn/asnVec items)) items)
    (_ (list)))

fn formFields v: asn/AsnValue -> (Option (List asn/AsnField))
  (match v
    ((asn/asnTagged _ fs _) (some fs))
    (_ (none)))

fn formsOf fs: (List asn/AsnField) key: String -> (List (List asn/AsnField))
  (fold (fn [(acc (List (List asn/AsnField))) (v asn/AsnValue)] -> (List (List asn/AsnField))
          (match (formFields v)
            ((some f) (listAppend acc (list f)))
            ((none) acc)))
        (list) (itemsOf fs key))

fn refsOf fs: (List asn/AsnField) -> (List String)
  (fold (fn [(acc (List String)) (v asn/AsnValue)] -> (List String)
          (match (asn/asnStringValue v)
            ((some s) (listAppend acc (list s)))
            ((none) acc)))
        (list) (itemsOf fs ":ref"))

fn rowOf fs: (List asn/AsnField) ka: String kb: String kc: String -> GRow
  (GRow :a (textOf fs ka) :b (textOf fs kb) :c (textOf fs kc) :refs (refsOf fs))

fn guideOf text: String -> (Result Guide String)
  (match (asn/asnRead text)
    ((err e) (err e))
    ((ok (asn/asnTagged tag fs _))
      (if (= tag ":skill")
        (ok (Guide
              :name (textOf fs ":name")
              :desc (if (stringEmpty? (textOf fs ":desc")) (textOf fs ":description") (textOf fs ":desc"))
              :guide (if (stringEmpty? (textOf fs ":guide")) "SKILL.md" (textOf fs ":guide"))
              :uses (map (fn [(r (List asn/AsnField))] -> GRow (rowOf r ":text" "" "")) (formsOf fs ":use"))
              :rules (map (fn [(r (List asn/AsnField))] -> String (str (textOf r ":type") ": " (textOf r ":text"))) (formsOf fs ":rules"))
              :prefer (map (fn [(r (List asn/AsnField))] -> GRow (rowOf r ":do" ":over" ":why")) (formsOf fs ":prefer"))
              :fast (map (fn [(r (List asn/AsnField))] -> GRow (rowOf r ":do" ":cost" "")) (formsOf fs ":fast"))
              :limits (map (fn [(r (List asn/AsnField))] -> GRow (rowOf r ":text" ":fails" "")) (formsOf fs ":limit"))
              :tools (map (fn [(r (List asn/AsnField))] -> GTool (GTool :name (textOf r ":name") :command (textOf r ":command") :purpose (textOf r ":purpose"))) (formsOf fs ":tools"))))
        (err (str "not a (:skill form: " tag))))
    ((ok _) (err "not a tagged form")))

fn sortedNames dir: String -> (List String)
  (match (dirList dir)
    ((ok names) (listSort names))
    ((err _) (list)))

fn isDirPath? path: String -> Bool
  (match (fileStat path)
    ((ok st) st.isDir)
    ((err _) false))

fn isFilePath? path: String -> Bool
  (match (fileStat path)
    ((ok st) st.isFile)
    ((err _) false))

; (:m :ref PKG-USAGE-GUIDES :do "every skill.asn under asl/packages/PKG/skills/NAME as a sorted list of workspace-relative directories; asl/skills/asl-toolbelt is generated from tools.asn and is not listed")
fn skillDirsUnder! root: String base: String -> (List String)
  (fold (fn [(acc (List String)) (n String)] -> (List String)
          (let [(d (str base "/skills/" n))]
            (if (isFilePath? (str root "/" d "/skill.asn")) (listAppend acc (list d)) acc)))
        (list) (sortedNames (str root "/" base "/skills")))

fn skillDirs! root: String -> (List String)
  (let [(pkgs (map (fn [(n String)] -> String (str "asl/packages/" n)) (sortedNames (str root "/asl/packages"))))]
    (fold (fn [(acc (List String)) (b String)] -> (List String) (listAppend acc (skillDirsUnder! root b)))
          (list) pkgs))

fn yamlQuote s: String -> String
  (str "\"" (stringReplace (stringReplace s "\\" "\\\\") "\"" "\\\"") "\"")

fn refTail refs: (List String) -> String
  (if (listEmpty? refs) "" (str " (" (stringJoin (map (fn [(r String)] -> String (str "`" r "`")) refs) ", ") ")"))

fn section title: String lines: (List String) -> (List String)
  (if (listEmpty? lines) (list) (listAppend (list "" (str "## " title) "") lines))

fn preferLine r: GRow -> String
  (str "- " r.a (if (stringEmpty? r.b) "" (str " Instead of: " r.b)) (if (stringEmpty? r.c) "" (str " Why: " r.c)) (refTail r.refs))

fn fastLine r: GRow -> String
  (str "- " r.a " Cost: " r.b (refTail r.refs))

fn limitLine r: GRow -> String
  (str "- " r.a " Fails with: " r.b (refTail r.refs))

fn toolLine t: GTool -> String
  (str "- " t.name ": `" t.command "` - " t.purpose)

; (:m :ref PKG-USAGE-GUIDES :do "SKILL.md is a pure function of skill.asn and its rows: frontmatter, # name, then the sections Use, Prefer, Fast, Limits and Tools, an empty section left out, so the same inputs give the same bytes")
fn renderGuide g: Guide -> String
  (let [(head (list "---" (str "name: " g.name) (str "description: " (yamlQuote g.desc)) "---" "" (str "# " g.name) "" "## Use" "" g.desc))
        (rules (if (listEmpty? g.rules) (list) (cons "" (map (fn [(r String)] -> String (str "- " r)) g.rules))))
        (use (if (listEmpty? g.uses) (list) (cons "" (map (fn [(r GRow)] -> String (str "- " r.a (refTail r.refs))) g.uses))))
        (parts (listAppend (listAppend (listAppend head rules) use)
                 (listAppend (listAppend (section "Prefer" (map preferLine g.prefer)) (section "Fast" (map fastLine g.fast)))
                             (listAppend (section "Limits" (map limitLine g.limits)) (section "Tools" (map toolLine g.tools))))))]
    (str (stringJoin parts "\n") "\n"))

fn firstSentence s: String -> String
  (match (stringIndexOf s ". ")
    ((some i) (optionOr (stringSlice s 0 (+ i 1)) s))
    ((none) s))

; (:m :ref PKG-USAGE-GUIDES :do "the link from asl/grammar/packageGuides.md to a guide: the skill directory without its leading asl/, then the guide file name")
fn indexLink dir: String guide: String -> String
  (str "../" (if (stringStartsWith? dir "asl/") (optionOr (stringSlice dir 4 (stringLength dir)) dir) dir) "/" guide)

fn renderGuideIndex rows: (List (Pair String Guide)) -> String
  (str (stringJoin
         (listAppend
           (list "# Package usage guides" ""
                 "Generated by asl-target-sh/rules from every skill.asn; each guide lists what works best, what is fast, and the limits, with the code a claim points at. `./scripts/install.sh --check-rules` fails when this file or a guide drifts."
                 "")
           (map (fn [(p (Pair String Guide))] -> String
                  (let [(g (pairSecond p))]
                    (str "- [" g.name "](" (indexLink (pairFirst p) g.guide) ") - " (firstSentence g.desc))))
                rows))
         "\n")
       "\n")

fn firstWord s: String -> String
  (optionOr (listHead (filter (fn [(w String)] -> Bool (not (stringEmpty? w))) (stringSplit (stringReplace s "\n" " ") " "))) "")

; (:m :ref PKG-USAGE-GUIDES :do "a name is defined in a file when a line starts fn NAME, fn ! NAME, (schema NAME or (enum NAME; in a data or text file it is defined when the name occurs in the text")
fn symbolDefined? path: String text: String sym: String -> Bool
  (if (stringEndsWith? path ".asl")
    (listAny? (fn [(l String)] -> Bool
           (cond
             ((stringStartsWith? l "fn ! ") (= (firstWord (optionOr (stringSlice l 5 (stringLength l)) "")) sym))
             ((stringStartsWith? l "fn ") (= (firstWord (optionOr (stringSlice l 3 (stringLength l)) "")) sym))
             ((stringStartsWith? l "(schema ") (= (firstWord (optionOr (stringSlice l 8 (stringLength l)) "")) sym))
             ((stringStartsWith? l "(enum ") (= (firstWord (optionOr (stringSlice l 6 (stringLength l)) "")) sym))
             (else false)))
         (stringSplit text "\n"))
    (stringContains? text sym))

fn anyIndex? i: Int64 n: Int64 pred: (fn [Int64] -> Bool) -> Bool
  (if (>= i n) false (if (pred i) true (anyIndex? (+ i 1) n pred)))

fn allIndex? i: Int64 n: Int64 pred: (fn [Int64] -> Bool) -> Bool
  (if (>= i n) true (if (pred i) (allIndex? (+ i 1) n pred) false))

fn digitAt? s: String i: Int64 -> Bool
  (let [(c (optionOr (stringSlice s i (+ i 1)) ""))]
    (and (not (stringEmpty? c)) (stringContains? "0123456789" c)))

fn dashAt? s: String i: Int64 -> Bool
  (= (optionOr (stringSlice s i (+ i 1)) "") "-")

fn isoAt? s: String i: Int64 -> Bool
  (allIndex? 0 10 (fn [(k Int64)] -> Bool
         (if (or (= k 4) (= k 7)) (dashAt? s (+ i k)) (digitAt? s (+ i k)))))

fn hasIsoDate? s: String -> Bool
  (anyIndex? 0 (stringLength s) (fn [(i Int64)] -> Bool (isoAt? s i)))

fn hasDigit? s: String -> Bool
  (anyIndex? 0 (stringLength s) (fn [(i Int64)] -> Bool (digitAt? s i)))

; (:m :ref PKG-USAGE-GUIDES :do "a speed claim is either the word unmeasured or carries a number and an ISO date; a method is part of the sentence and is read by a person")
fn dateIndex s: String i: Int64 -> Int64
  (cond
    ((>= i (stringLength s)) -1)
    ((isoAt? s i) i)
    (else (dateIndex s (+ i 1))))

fn withoutDate s: String -> String
  (let [(i (dateIndex s 0))]
    (if (< i 0) s (str (optionOr (stringSlice s 0 i) "") " " (optionOr (stringSlice s (+ i 10) (stringLength s)) ""))))

fn measuredCost? s: String -> Bool
  (or (= (stringTrim s) "unmeasured") (and (hasIsoDate? s) (hasDigit? (withoutDate s))))

fn refProblem lookup: (fn [String] -> (Option String)) what: String ref: String -> (List String)
  (let [(hash (stringIndexOf ref "#"))
        (path (match hash ((some i) (optionOr (stringSlice ref 0 i) ref)) ((none) ref)))
        (sym (match hash ((some i) (optionOr (stringSlice ref (+ i 1) (stringLength ref)) "")) ((none) "")))]
    (match (lookup path)
      ((none) (list (str what ": ref " ref " names a file that does not exist")))
      ((some text)
        (if (or (stringEmpty? sym) (symbolDefined? path text sym))
          (list)
          (list (str what ": ref " ref " names a symbol that is not defined in " path))))))

fn refProblems lookup: (fn [String] -> (Option String)) what: String refs: (List String) -> (List String)
  (if (listEmpty? refs)
    (list (str what ": no :ref, a claim must point at code, a test or a measured row"))
    (fold (fn [(acc (List String)) (r String)] -> (List String) (listAppend acc (refProblem lookup what r))) (list) refs))

fn commandPaths cmd: String -> (List String)
  (filter (fn [(w String)] -> Bool (and (stringEndsWith? w ".asl") (not (stringStartsWith? w "-")))) (stringSplit cmd " "))

; (:m :ref PKG-USAGE-GUIDES :do "problems of one guide as text lines, empty when sound: a prefer row needs its do and why keys, a fast row its do key and a cost key that is unmeasured or a number with an ISO date, a limit row its text and fails keys, every row at least one :ref whose file exists and whose symbol is defined in it, and every .asl path in a tool command exists; lookup reads a workspace-relative path")
fn preferProblems lookup: (fn [String] -> (Option String)) rows: (List GRow) -> (List String)
  (fold (fn [(acc (List String)) (r GRow)] -> (List String)
          (listAppend acc (listAppend
                            (if (or (stringEmpty? r.a) (stringEmpty? r.c)) (list (str "prefer " r.a ": do and why are required")) (list))
                            (refProblems lookup (str "prefer " r.a) r.refs))))
        (list) rows)

fn fastProblems lookup: (fn [String] -> (Option String)) rows: (List GRow) -> (List String)
  (fold (fn [(acc (List String)) (r GRow)] -> (List String)
          (listAppend acc (listAppend
                            (if (or (stringEmpty? r.a) (not (measuredCost? r.b))) (list (str "fast " r.a ": cost must be unmeasured or a number with an ISO date")) (list))
                            (refProblems lookup (str "fast " r.a) r.refs))))
        (list) rows)

fn limitProblems lookup: (fn [String] -> (Option String)) rows: (List GRow) -> (List String)
  (fold (fn [(acc (List String)) (r GRow)] -> (List String)
          (listAppend acc (listAppend
                            (if (or (stringEmpty? r.a) (stringEmpty? r.b)) (list (str "limit " r.a ": text and fails are required")) (list))
                            (refProblems lookup (str "limit " r.a) r.refs))))
        (list) rows)

fn toolProblems lookup: (fn [String] -> (Option String)) tools: (List GTool) -> (List String)
  (fold (fn [(acc (List String)) (t GTool)] -> (List String)
          (listAppend acc (filter (fn [(m String)] -> Bool (not (stringEmpty? m)))
                            (map (fn [(p String)] -> String
                                   (match (lookup p) ((some _) "") ((none) (str "tool " t.name ": path " p " does not exist"))))
                                 (commandPaths t.command)))))
        (list) tools)

fn useProblems lookup: (fn [String] -> (Option String)) rows: (List GRow) -> (List String)
  (fold (fn [(acc (List String)) (r GRow)] -> (List String)
          (listAppend acc (listAppend
                            (if (stringEmpty? r.a) (list "use: a row has no text") (list))
                            (refProblems lookup (str "use " r.a) r.refs))))
        (list) rows)

fn guideProblems lookup: (fn [String] -> (Option String)) g: Guide -> (List String)
  (listAppend
    (listAppend (if (stringEmpty? g.name) (list "skill has no name") (list)) (listAppend (if (stringEmpty? g.desc) (list "skill has no desc") (list)) (useProblems lookup g.uses)))
    (listAppend (listAppend (preferProblems lookup g.prefer) (fastProblems lookup g.fast))
                (listAppend (limitProblems lookup g.limits) (toolProblems lookup g.tools))))

fn punctChar? c: String -> Bool
  (stringContains? ",.;:()[]`\"'*|-" c)

fn stripPunct s: String -> String
  (let [(n (stringLength s))]
    (cond
      ((= n 0) s)
      ((punctChar? (optionOr (stringSlice s 0 1) "")) (stripPunct (optionOr (stringSlice s 1 n) "")))
      ((punctChar? (optionOr (stringSlice s (- n 1) n) "")) (stripPunct (optionOr (stringSlice s 0 (- n 1)) "")))
      (else s)))

; (:m :ref PKG-USAGE-GUIDES :do "a sentence restates the code card when it holds a whole signature string of the card, or when fewer than four of its words are not exported names: a name list says nothing the card does not")
fn cardRestates? text: String names: (List String) sigs: (List String) -> Bool
  (or (listAny? (fn [(s String)] -> Bool (and (> (stringLength s) 12) (stringContains? text s))) sigs)
      (< (listLength (filter (fn [(w String)] -> Bool (let [(b (stripPunct w))] (and (not (stringEmpty? b)) (not (listContains? names b)))))
                             (stringSplit (stringReplace text "\n" " ") " ")))
         4))

fn cardRowProblem label: String text: String names: (List String) sigs: (List String) -> (List String)
  (if (cardRestates? text names sigs)
    (list (str label " " text ": restates a code card fact, say how to call it or what limits it"))
    (list))

; (:m :ref PKG-USAGE-GUIDES :do "problems of the rows whose text only restates what the knowledge card derives from code: use, prefer, fast and limit rows")
fn cardProblems g: Guide names: (List String) sigs: (List String) -> (List String)
  (fold (fn [(acc (List String)) (p (Pair String String))] -> (List String)
          (listAppend acc (cardRowProblem (pairFirst p) (pairSecond p) names sigs)))
        (list)
        (listAppend (listAppend (map (fn [(r GRow)] -> (Pair String String) (pair "use" r.a)) g.uses)
                                (map (fn [(r GRow)] -> (Pair String String) (pair "prefer" r.a)) g.prefer))
                    (listAppend (map (fn [(r GRow)] -> (Pair String String) (pair "fast" r.a)) g.fast)
                                (map (fn [(r GRow)] -> (Pair String String) (pair "limit" r.a)) g.limits))))
