(module aslAgent/tests/jailHostDepsTest
  :x [runTests]
  :i [(aslAgent/jail :a jl) (asl-tools/fleet/run :a fr)])

; (:m :ref JAIL-HOST-DEPS :do "a host tool under the real HOME (the python user site) is hidden by the jail's tmpfs HOME: the owner's config row :jailHostDeps names it and the plan binds it back read-only; a declared directory that is absent ends the child as an infra verdict (exit 125, ERR_JAIL_HOST_DEP), not as a red of the code under test")
fn ! tmpBase! -> String
  (match (fileStat "/private/tmp") ((ok st) (if st.isDir "/private/tmp" "/tmp")) ((err _) "/tmp"))

fn ! runTests -> Bool
  (let [base (str (tmpBase!) "/jailhostdeps-" (stringFromInt64 (monotonicNs)))
        home (str base "/home")
        site (str home "/.local/site")
        gone (str home "/.local/gone")
        made (dirCreate base)
        madeHome (dirCreate home)
        madeAsl (dirCreate (str home "/.asl"))
        madeLocal (dirCreate (str home "/.local"))
        madeSite (dirCreate site)
        wroteNone (fileWrite (str home "/.asl/config.asn") "(:config :agentLoop (:other 1))")
        none (jl/hostDepsOf! home)
        wroteCfg (fileWrite (str home "/.asl/config.asn") (str "(:config :agentLoop (:jailHostDeps \"" site ":" gone "\"))"))
        declared (jl/hostDepsOf! home)
        linux (jl/Jail :mode "os" :tool "/usr/bin/bwrap" :root "/r/unit" :writes (list "/r/unit") :reads (list) :lists (list) :realHome home :net false)
        bound (jl/withHostDeps! linux (list site))
        argv (str (stringJoin (jl/bwrapArgs bound) " ") " ")
        tmpfsAt (optionOr (stringIndexOf argv (str "--tmpfs " home)) -1)
        bindAt (optionOr (stringIndexOf argv (str "--ro-bind " site " " site)) -1)
        unbound (str (stringJoin (jl/bwrapArgs linux) " ") " ")
        missing (jl/withHostDeps! linux (list site gone))
        refusedRun (fr/runOneLimited (fr/job (jl/jailWrap! missing (list "/bin/true")) "/" (list "PATH=/usr/bin:/bin")) (fr/limits 10 4))
        lexical (jl/withHostDeps! (with linux :mode "lexical") (list gone))
        cleaned (pathRemove base)]
    (do
      (assert (and (ok? made) (and (ok? madeHome) (and (ok? madeAsl) (and (ok? madeLocal) (and (ok? madeSite) (and (ok? wroteNone) (ok? wroteCfg))))))) "the stand-in HOME and its config were built")
      (assert (listEmpty? none) "no :jailHostDeps row declares nothing")
      (assert (= declared (list site gone)) (str "the row's colon list is read in order, got " (stringJoin declared " ")))
      (assert (and (= bound.mode "os") (listContains? bound.reads site)) "an existing declared dir is added to the plan's reads")
      (assert (and (>= bindAt 0) (> bindAt tmpfsAt) (>= tmpfsAt 0)) (str "bwrap binds the dep read-only after the tmpfs over HOME: " argv))
      (assert (not (stringContains? unbound (str "--ro-bind " site " "))) "without a declaration the dep stays hidden")
      (assert (and (= missing.mode "refused") (stringStartsWith? missing.why "ERR_JAIL_HOST_DEP") (stringContains? missing.why gone)) (str "a missing declared dir refuses the plan naming it: " missing.why))
      (assert (and (= refusedRun.exit 125) (stringContains? refusedRun.out "ERR_JAIL_HOST_DEP")) (str "the refused child exits 125 (infra) with the error text, got " refusedRun.exit))
      (assert (= lexical.mode "lexical") "a lexical plan is left alone")
      (assert (= (jl/hostDepsOf! "") (list)) "no real HOME declares nothing")
      (ok? cleaned)))
