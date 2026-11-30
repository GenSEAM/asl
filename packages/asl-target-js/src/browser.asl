(module asl-target-js/browser
  :x [browserBundle! browserDiags bundleImports inlineScriptHtml]
  :i [(asl-ir/types :a ty) (asl-ir/link :a lk) (asl-target-js/emit :a em) (asl-target-js/foreign :a fj)])

; (:m :ref JS-BROWSER-BUNDLE :do "browser mode: one self-contained ES module holding the program and the whole inline runtime; a JS import, a host-only builtin or any import statement left in the text is refused at build with ERR_BROWSER_HOST_ONLY or ERR_BROWSER_IMPORT naming it, so nothing relative or node-only reaches the page")
fn hostOnly name: String locus: String -> ty/IrDiag
  (ty/makeIrDiag "ERR_BROWSER_HOST_ONLY" (str ":builtin " (str "\"" name "\"") " is host-only and has no browser form") locus)

fn absentName message: String -> String
  (optionOr (listHead (stringSplit message " is absent on target js")) message)

; (:m :ref JS-BROWSER-BUNDLE :do "rewrites the emitter's absent-capability diagnostics into the named browser error, keeping every other diagnostic as it is")
fn browserDiags ds: (List ty/IrDiag) -> (List ty/IrDiag)
  (map (fn [(d ty/IrDiag)] -> ty/IrDiag
         (if (= d.code "ERR_CAPABILITY_ABSENT") (hostOnly (absentName d.message) d.locus) d))
       ds)

fn importLine? line: String -> Bool
  (let [(t (stringTrim line))]
    (or (stringStartsWith? t "import ")
        (or (stringStartsWith? t "import{")
            (or (stringStartsWith? t "import(")
                (and (stringStartsWith? t "export ") (stringContains? t " from "))))))

; (:m :ref JS-BROWSER-BUNDLE :do "the import statements of an ES module text, one per line; a self-contained bundle has none")
fn bundleImports text: String -> (List String)
  (filter importLine? (stringLines text))

fn ! browserBundle! entry: String -> (Result String (List ty/IrDiag))
  (match (lk/linkEntry! entry)
    ((err ds) (err ds))
    ((ok m)
      (match (fj/stubsOf m)
        ((err es) (err (map (fn [(e String)] -> ty/IrDiag (ty/makeIrDiag "ERR_FOREIGN_SIG" e m.name)) es)))
        ((ok stubs)
          (if (not (listEmpty? stubs))
            (err (map (fn [(s fj/JsStub)] -> ty/IrDiag (hostOnly (str "foreign js " s.module) m.name)) stubs))
            (match (em/emitJsModule m)
              ((err ds) (err (browserDiags ds)))
              ((ok js)
                (let [(left (bundleImports js))]
                  (if (listEmpty? left)
                    (ok js)
                    (err (map (fn [(l String)] -> ty/IrDiag (ty/makeIrDiag "ERR_BROWSER_IMPORT" (str "the bundle keeps an import: " l) m.name)) left)))))))))))

; (:m :ref JS-BROWSER-BUNDLE :do "wraps a bundle as one inline module script in a static page; a closing script tag inside the text is escaped so it cannot end the element early")
fn inlineScriptHtml bundle: String -> String
  (str "<script type=\"module\">\n" (stringReplace bundle "</script" "<\\/script") "</script>\n")
