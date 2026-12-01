(module asl/web/tests/llmsTokenLockTest
  :x [runTests]
  :i [(asl-target-sh/rules :a rules) (asl-tokenizer/tokenizer :a tok) (asl-tools/fleet/run :a run)])

; (:m :ref FABLE-WEB-08 :do "the rendered llms.txt (llmsEntry.md with tools.asn substituted by rules/llmsTxt) fits 1500 o200k tokens, states status and install, and its one 15-line module passes asl check and asl test; the base entry expands {{LANGUAGE}} and {{OPS}} past the cap, so this is red on the claim, not on a missing file")
fn moduleText tpl: String -> String
  (stringJoin
    (listReverse
      (pairSecond
        (fold (fn [(acc (Pair Bool (List String))) (l String)] -> (Pair Bool (List String))
                (cond
                  ((stringStartsWith? l "```asl") (pair true (pairSecond acc)))
                  ((stringStartsWith? l "```") (pair false (pairSecond acc)))
                  ((pairFirst acc) (pair true (cons l (pairSecond acc))))
                  (else acc)))
              (pair false (list))
              (stringLines tpl))))
    "\n")

fn ! runTests -> Bool
  (let [(root (resultOr (realPath ".") "."))
        (tpl (resultOr (fileReadString (str root "/asl/grammar/llmsEntry.md")) ""))
        (tools (resultOr (fileReadString (str root "/asl/grammar/tools.asn")) ""))
        (rendered (rules/llmsTxt tpl tools))
        (mod (moduleText tpl))
        (dir (str (optionOr (envGet "TMPDIR") "/tmp") "/llmsTokenLock-" (stringFromInt64 (procSelf))))
        (mk (dirCreate dir))
        (path (str dir "/stack.asl"))
        (w (fileWrite path (str mod "\n")))
        (chk (run/runShell! (str root "/bin/asl check \"" path "\"") root (run/childEnv (list)) (run/limits 60 8)))
        (tst (run/runShell! (str root "/bin/asl test \"" path "\"") root (run/childEnv (list)) (run/limits 60 8)))
        (rm (pathRemove path))
        (rmdir (pathRemove dir))]
    (match (tok/loadTokenizer! (str root "/data/tokenizers"))
      ((err e) (do (assert false (str "o200k tokenizer loads: " e)) false))
      ((ok t)
        (let [(n (tok/countTokens! t rendered))]
          (do
            (assert (> (stringLength tpl) 0) "llmsEntry.md reads")
            (assert (stringContains? (stringLower tpl) "not released") "llms.txt states the release status")
            (assert (stringContains? tpl "install.sh") "llms.txt carries the install line")
            (assert (stringContains? tpl "https://") "llms.txt links out")
            (assert (not (stringContains? rendered "asl-host")) "no retired asl-host commands")
            (assert (<= n 1500) (str "rendered llms.txt fits 1500 o200k tokens, got " n))
            (assert (= (listLength (stringLines mod)) 15) (str "the entry shows one 15-line module, got " (listLength (stringLines mod))))
            (assert (and (ok? mk) (ok? w)) "scratch module written")
            (assert (= chk.exit 0) (str "asl check on the llms.txt module passes: " chk.out))
            (assert (= tst.exit 0) (str "asl test on the llms.txt module passes: " tst.out))
            (assert (and (ok? rm) (ok? rmdir)) "scratch removed")
            true)))))
