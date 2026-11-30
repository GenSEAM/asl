(module ws/auditMemScopeTest
  :x [runTests]
  :i [(asl-gates/auditGates :a ag) (asl-tools/fleet/run :a fr)])

fn gitArgs args: (List String) -> (List String)
  (listAppend (list "-c" "init.defaultBranch=work" "-c" "commit.gpgsign=false" "-c" "core.autocrlf=false"
                    "-c" "user.name=ams" "-c" "user.email=ams@localhost")
              args)

fn runGit! root: String args: (List String) -> Bool
  (let [(d (fr/runOneLimited (fr/job (cons "git" (gitArgs args)) root (fr/childEnv (list))) (fr/limits 120 8)))]
    (= d.exit 0))

fn failed? cs: (List ag/Check) -> Bool
  (not (listEmpty? (filter (fn [(c ag/Check)] -> Bool (= c.status ":failed")) cs)))

; (:m :do "tracking .asl/mem widened the invariant scope: a tracked memory ASN with an unclosed form must stay red under syntax, while quoted emoji in memory notes are not a c2Emoji finding; the same emoji in a source file stays red")
fn ! runTests -> Bool
  (let [(tmp (str (optionOr (envGet "TMPDIR") "/tmp") "/auditMemScope." (stringFromInt64 (nowNs))))
        (root (str tmp "/r"))
        (made (and (ok? (dirCreate (str root "/.asl/mem/work"))) (ok? (dirCreate (str root "/src")))
                   (ok? (fileWrite (str root "/.asl/mem/work/open.asn") "(:note :id a\n  :x \"b\"\n"))
                   (ok? (fileWrite (str root "/.asl/mem/work/emoji.asn") (str "(:note :id e :text \"" "\u{1F600}" "\")\n")))
                   (runGit! root (list "init" "-q"))
                   (runGit! root (list "add" "."))))
        (syn (ag/syntaxCheck! root "syntax"))
        (emo (ag/emojiCheck! root))
        (emoSrc (and (ok? (fileWrite (str root "/src/a.asl") (str "; " "\u{1F600}" "\n")))
                     (runGit! root (list "add" "src/a.asl"))))
        (emo2 (ag/emojiCheck! root))
        (cleaned (pathRemove tmp))]
    (do
      (assert made "fixture repo with tracked memory notes is built")
      (assert (failed? syn) "an unclosed form in a tracked .asl/mem asn makes syntax red")
      (assert (not (failed? emo)) "an emoji in a tracked .asl/mem asn is not a c2Emoji finding")
      (assert emoSrc "source fixture with emoji is tracked")
      (assert (failed? emo2) "an emoji in a tracked source file still makes c2Emoji red")
      (assert (ok? cleaned) "fixture removed")
      true))
