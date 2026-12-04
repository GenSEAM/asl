(module asl/tools/coord/tests/worktreeGuardTest
  :x [runTests]
  :i [(asl-tools/coord/worktree :a w) (asl-tools/fleet/run :a fr)])

fn ! scratch -> String
  (str (optionOr (envGet "TMPDIR") "/tmp") "/worktreeGuardTest-" (stringFromInt64 (procSelf)))

fn ! sh dir: String argv: (List String) -> fr/Done
  (fr/runOneLimited (fr/job argv dir (fr/childEnv (list))) (fr/limits 120 16))

fn ! git dir: String args: (List String) -> Bool
  (= (sh dir (listAppend (list "git" "-c" "user.name=t" "-c" "user.email=t@example.invalid" "-c" "commit.gpgsign=false") args)).exit 0)

fn ! put path: String text: String -> Bool
  (match (fileWrite path text) ((ok _) true) ((err _) false))

fn ! cfgOf root: String -> w/Cfg
  (w/Cfg :repo (str root "/repo") :base (str root "/wts") :prefix "asex-" :archive (str root "/archive") :mainRef "main" :home (str root "/home"))

fn ! fixture root: String -> Bool
  (let [(repo (str root "/repo"))]
    (and (= (sh "." (list "mkdir" "-p" repo (str root "/home"))).exit 0)
      (and (git repo (list "init" "-q" "-b" "main"))
        (and (put (str repo "/data.txt") "1\n")
          (and (git repo (list "add" "-A"))
            (git repo (list "commit" "-q" "-m" "base")))))))

; (:m :ref WT-SWEEP-LINK-GUARD :do "pathBlock! names a link target, passes an unlinked tree, refuses without home; a bounded sleep child with cwd in a tree makes removal refuse heldByProcess, and the child is killed and reaped at the end")
fn ! testGuard root: String -> Bool
  (let [(cfg (cfgOf root))
        (home (str root "/home"))
        (wt (fn [(u String)] -> String (str root "/wts/asex-" u)))]
    (do
      (assert (and (match (w/addWt! cfg "k1" "") ((ok _) true) ((err _) false)) (match (w/addWt! cfg "k2" "") ((ok _) true) ((err _) false))) "units added")
      (assert (= (sh "." (list "mkdir" "-p" (str home "/.asl/bin") (str (wt "k1") "/asl/host/out"))).exit 0) "dirs")
      (assert (put (str (wt "k1") "/asl/host/out/asl") "x") "target")
      (assert (= (sh "." (list "ln" "-s" (str (wt "k1") "/asl/host/out/asl") (str home "/.asl/bin/asl"))).exit 0) "link")
      (assert (stringContains? (w/pathBlock! home (wt "k1")) "linkTarget") "link target named")
      (assert (stringEmpty? (w/pathBlock! home (wt "k2"))) "unlinked tree passes")
      (assert (stringContains? (w/pathBlock! "" (wt "k2")) "noHome") "empty home refuses")
      (match (fr/spawnSep (list "sleep" "20") (wt "k2") (fr/childEnv (list)))
        ((err e) (do (assert false (str "spawn failed " e.stderr)) false))
        ((ok p)
          (let [(held (w/pathBlock! home (wt "k2")))
                (_k (procKill p.pid "SIGKILL"))
                (_w (procWaitPid p.pid false))
                (after (w/pathBlock! home (wt "k2")))]
            (do (assert (stringContains? held "heldByProcess") (str "held tree refused: " held))
                (assert (stringEmpty? after) (str "released tree passes: " after))
                true))))))

fn ! runTests -> Bool
  (let [(root (scratch))]
    (do (assert (fixture root) "fixture built")
        (assert (testGuard root) "guard")
        (assert (= (sh "." (list "rm" "-rf" root)).exit 0) "fixture removed")
        true))
