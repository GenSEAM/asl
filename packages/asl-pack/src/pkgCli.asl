(module aslPack/pkgCli
  :x [main mainIn! configIndex usageText isForeignInstallSpec? foreignMode]
  :i [(pkgStore :a st) (pkgIndex :a ix) (foreignDeps :a fd) (asl-parser/reader :a rd) (asl-tools/fleet/run :a fr)])

fn usageText -> String
  "usage: asl pkg list [--available] | info NAME | install [--update|--frozen] [npm:|pypi:|crates:]NAME[@VER]... | remove NAME | update [NAME]... | verify"

; (:m :ref PKG-CLIENT :do "the index URL lives in ~/.asl/pkg.asn as (:pkgConfig :index \"URL\"); there is no environment setting")
fn ! configIndex home: String -> String
  (let [(path (str home "/.asl/pkg.asn"))]
    (if (not (fileExists? path)) ""
      (match (fileReadString path)
        ((err _) "")
        ((ok text) (ix/strField (rd/sexprToList (rd/parseSexpr text)) ":index")))))

fn ! show! r: (Result String String) -> Int64
  (match r
    ((ok text) (do (println text) 0))
    ((err e) (do (eprintln e) 1)))

fn isForeignInstallSpec? s: String -> Bool
  (let [(t (stringLower (stringTrim s)))]
    (or (stringStartsWith? t "npm:")
        (or (stringStartsWith? t "pypi:")
            (stringStartsWith? t "crates:"))))

fn ! requests! args: (List String) -> (Result (List (Pair String String)) String)
  (ix/mapResult ix/parseRequest args)

fn ! installForeignList! projectDir: String specs: (List String) mode: String acc: (List String) -> (Result String String)
  (match (listHead specs)
    ((none) (ok (stringJoin (listReverse acc) "")))
    ((some sp)
      (let [(rest (optionOr (listTail specs) (list)))]
        (match (fd/installForeignDep! projectDir sp mode 120000)
          ((err e) (err e))
          ((ok rcpt) (installForeignList! projectDir rest mode (cons (str "(:foreignInstalled :registry \"" rcpt.registry "\" :name \"" rcpt.name "\" :version \"" rcpt.version "\" :integrity \"" rcpt.integrity "\" :status \"" rcpt.status "\")\n") acc)))))))

; (:m :ref PKG-FOREIGN-PIN :do "--update lets a bare name or range resolve and rewrite its lock row; --frozen installs only locked versions, verifies them and writes nothing; neither flag means exact versions or lock rows only")
fn foreignMode flags: (List String) -> (Result String String)
  (cond
    ((and (listContains? flags "--update") (listContains? flags "--frozen")) (err "ERR_PKG_FLAGS: --update and --frozen exclude each other"))
    ((listContains? flags "--update") (ok "update"))
    ((listContains? flags "--frozen") (ok "frozen"))
    (else (ok "install")))

fn ! installAll! ctx: st/Ctx args0: (List String) -> Int64
  (let [(flags (filter (fn [(a String)] -> Bool (or (= a "--update") (= a "--frozen"))) args0))
        (args (filter (fn [(a String)] -> Bool (not (or (= a "--update") (= a "--frozen")))) args0))]
    (if (listEmpty? args)
      (do (eprintln (usageText)) 2)
      (match (foreignMode flags)
        ((err e) (do (eprintln e) 2))
        ((ok mode)
          (let [(foreignArgs (filter isForeignInstallSpec? args))
                (nativeArgs (filter (fn [(a String)] -> Bool (not (isForeignInstallSpec? a))) args))
                (cwd (match (realPath ".") ((ok p) p) ((err _) ".")))]
            (let [(fCode (if (listEmpty? foreignArgs) 0 (show! (installForeignList! cwd foreignArgs mode (list)))))]
              (if (!= fCode 0)
                fCode
                (if (listEmpty? nativeArgs)
                  0
                  (match (requests! nativeArgs)
                    ((err e) (do (eprintln e) 2))
                    ((ok reqs) (show! (st/install! ctx reqs))))))))))))

fn ! mainIn! ctx: st/Ctx args: (List String) -> Int64
  (match (listHead args)
    ((none) (do (eprintln (usageText)) 2))
    ((some verb)
     (let [(rest (optionOr (listTail args) (list)))]
       (cond
         ((= verb "list") (show! (if (listContains? rest "--available") (st/available! ctx) (st/installed! ctx))))
         ((and (= verb "info") (= (listLength rest) 1)) (show! (st/info! ctx (optionOr (listHead rest) ""))))
         ((= verb "install") (installAll! ctx rest))
         ((and (= verb "remove") (= (listLength rest) 1)) (show! (st/remove! ctx (optionOr (listHead rest) ""))))
         ((= verb "update") (show! (st/update! ctx rest)))
         ((and (= verb "verify") (listEmpty? rest)) (show! (st/verify! ctx)))
         (else (do (eprintln (usageText)) 2))))))

fn ! main args: (List String) -> (Result Int64 String)
  (match (getHomeDir)
    ((err e) (err (str "ERR_PKG_HOME: " e)))
    ((ok home)
     (let [(aslBin (match (fr/nativeCliPath!) ((ok p) p) ((err _) "")))]
       (ok (mainIn! (st/makeCtx home (configIndex home) (st/hostTriple) aslBin) args)))))
