(module asl-tools/coord/tests/healTest
  :x [runTests]
  :i [(asl-tools/coord/conductor :a cd) (asl-tools/coord/heal :a hl) (asl-tools/coord/store :a st) (asl-tools/fleet/run :a fr)])

; (:m :ref LEON-SELF-HEAL :do "the heal policy alone, then a fixture conductor store whose stages are the conductorStage fakes: two units blocked on one derivedFailed signature get one doctor and one dedupe in one tick, the doctor's clearStale answer removes the stale file the merge failed on and both units merge, and a doctor that never answers ends after :attempts in one loud escalate; stores are scratch dirs under this worktree's .asl/cache")
fn ! scratch name: String -> String
  (str (resultOr (realPath ".") ".") "/.asl/cache/healTest-" (stringFromInt64 (procSelf)) "-" name)

fn ! cleanup dir: String -> Unit
  (let [(_ (fr/runOneLimited (fr/job (list "rm" "-rf" dir) "." (fr/childEnv (list))) (fr/limits 60 0)))] ())

fn ! fixtureBinary! -> String
  (let [(d (fr/runOneLimited (fr/job (list (fr/nativeCli!) "run" "asl/tools/nativeTest.asl" "prepare" "asl/tools/coord/tests/conductorStage.asl") "." (fr/childEnv (list)))
                             (fr/limits 600 64)))
        (lines (filter (fn [(l String)] -> Bool (stringStartsWith? l "/")) (map stringTrim (stringLines d.out))))]
    (if (= d.exit 0) (optionOr (listGet lines (- (listLength lines) 1)) "") ""))

fn sig -> String
  "(:derivedFailed :id \"knowCards\" :exit 1 :verdict \"exit\" :tail \"knowCards.lock held\")"

fn cfg2 -> hl/Cfg
  (hl/cfgOf "(:heal :attempts 2)")

fn ev unit: String norm: String at: Int64 -> hl/Event
  (hl/Event :kind "sameSig" :unit unit :sig norm :norm norm :at at)

fn ops effs: (List hl/Effect) -> String
  (stringJoin (map (fn [(e hl/Effect)] -> String e.op) effs) " ")

fn dx cls: String fix: String -> hl/Dx
  (hl/Dx :key "" :cls cls :fix fix :path "" :sha "" :stage "" :units (list) :todo "" :owns (list) :gate "" :why "")

fn ! testPolicy -> Bool
  (let [(c (cfg2))
        (r1 (hl/decide c (list) (ev "A" "sig one" 1)))
        (k1 (optionOr (listHead (pairFirst r1)) (hl/Case :key "" :kind "" :sig "" :units (list) :attempts 0 :st "" :fix "" :tried "")))
        (r2 (hl/decide c (pairFirst r1) (ev "B" "sig one" 2)))
        (r3 (hl/decide c (pairFirst r2) (ev "B" "sig one" 3)))
        (r4 (hl/decide c (pairFirst r2) (ev "A" "sig two" 4)))
        (k2 (optionOr (hl/caseOf (pairFirst r2) k1.key) k1))
        (h (hl/onDx k2 (dx "state" "requeue")))
        (bad (hl/onDx k2 (dx "state" "rmRf")))
        (code (hl/onDx k2 (with (dx "code" "") :todo "fix knowCards" :owns (list "asl/a.asl"))))
        (back (hl/decide c (hl/putCase (pairFirst r2) (pairFirst h)) (ev "A" "sig one" 5)))
        (k3 (optionOr (hl/caseOf (pairFirst back) k1.key) k1))
        (h2 (hl/onDx k3 (dx "state" "requeue")))
        (cap (hl/decide c (hl/putCase (pairFirst back) (pairFirst h2)) (ev "A" "sig one" 6)))
        (lost1 (hl/onLost c k1 "ended"))
        (lost2 (hl/onLost c (pairFirst lost1) "ended"))
        (nm (hl/Case :key (hl/keyOf "noMerge" "noMerge") :kind "noMerge" :sig "" :units (list) :attempts 1 :st "healed" :fix "requeue" :tried "" :at 1000))
        (nmSoon (hl/decide c (list nm) (hl/Event :kind "noMerge" :unit "" :sig "x" :norm "noMerge" :at 2000)))
        (nmLate (hl/decide c (list nm) (hl/Event :kind "noMerge" :unit "" :sig "x" :norm "noMerge" :at (+ 1000 (* 121 60000)))))
        (rt (hl/casesOf (hl/casesText (pairFirst r2))))]
    (do (assert (and (hl/cfgOf "(:heal)").on (not (hl/cfgOf "").on)) "a (:heal) row turns the loop on, no row keeps it off")
        (assert (and (not (listEmpty? (hl/cfgErrors "(:heal :bogus 1)"))) (not (hl/cfgOf "(:heal :attempts 99)").on)) "an unknown key or an out-of-range value is rejected and leaves it off")
        (assert (= (ops (pairSecond r1)) "doctor") (str "a new signature opens a case with one doctor: " (ops (pairSecond r1))))
        (assert (and (= (ops (pairSecond r2)) "dedupe") (= k2.units (list "A" "B"))) (str "a second unit with the same signature is deduped into the case: " (ops (pairSecond r2))))
        (assert (listEmpty? (pairSecond r3)) "the same unit again starts nothing")
        (assert (= (ops (pairSecond r4)) "doctor") "another signature is its own case")
        (assert (and (= (pairFirst h).st "healed") (= (ops (pairSecond h)) "requeue healed")) (str "a requeue answer requeues and heals: " (ops (pairSecond h))))
        (assert (= (ops (pairSecond (hl/onDx k2 (with (dx "state" "reseedHostOut") :path "/s")))) "reseedHostOut resume healed") "reseedHostOut runs, then resumes the units")
        (assert (= (ops (pairSecond (hl/onDx k2 (dx "state" "reseedHostOut")))) "escalate") "reseedHostOut without a path is refused")
        (assert (and (= (pairFirst bad).st "escalated") (= (ops (pairSecond bad)) "escalate")) "a fix outside the enum escalates at once")
        (assert (and (= (pairFirst code).st "code") (and (= (ops (pairSecond code)) "fileCode") (= (pairFirst code).fix (hl/fixIdOf k1.key)))) "a code answer files one HEAL- unit")
        (assert (and (= (ops (pairSecond back)) "doctor") (= k3.attempts 2)) (str "a signature back after a heal is attempt 2: " (stringFromInt64 k3.attempts)))
        (assert (= (ops (pairSecond cap)) "escalate") (str "back after the last attempt escalates: " (ops (pairSecond cap))))
        (assert (stringContains? (optionOr (listHead (map (fn [(e hl/Effect)] -> String e.arg2) (pairSecond cap))) "") "attempt 2 state requeue") "the escalation carries what was tried")
        (assert (and (= (ops (pairSecond lost1)) "doctor") (= (ops (pairSecond lost2)) "escalate")) "a doctor without an answer retries once, then escalates")
        (assert (and (listEmpty? (pairSecond nmSoon)) (= (ops (pairSecond nmLate)) "doctor")) "a healed noMerge waits one window before its next attempt")
        (assert (match rt ((ok ks) (= (hl/casesText ks) (hl/casesText (pairFirst r2)))) ((err _) false)) "heal.asn rows round-trip")
        (assert (not (ok? (hl/casesOf "(:case :key"))) "an unreadable heal.asn is an error, not an empty list")
        (assert (stringEmpty? (hl/staleWhy "/s/cache/x.lock" "ab" "ab" (list "/s"))) "a file under a root with its sha is removable")
        (assert (and (not (stringEmpty? (hl/staleWhy "/etc/passwd" "ab" "ab" (list "/s")))) (not (stringEmpty? (hl/staleWhy "/s/../etc/x" "ab" "ab" (list "/s"))))) "outside the roots or through .. is refused")
        (assert (not (stringEmpty? (hl/staleWhy "/s/x" "ab" "cd" (list "/s")))) "changed content is refused")
        (assert (= (cd/dxRowIn "(:receipt :result \"done (:dx :key \\\"K\\\" :class state :fix requeue) ok\")") "(:dx :key \"K\" :class state :fix requeue)") "an escaped answer in Leon's receipt is found")
        true))

fn ! ctxFor dir: String bin: String extra: (fn [String String] -> (List String)) -> cd/Ctx
  (cd/Ctx :dir dir :holder "healTest" :ttlMs 600000 :maxWait 400 :maxSame 3 :stageSec 120 :maxDesc 50
          :launch (fn [(stage String) (u st/Task) (c cd/CUnit)] -> (List String) (listAppend (list bin "stage" stage u.id "--store" dir) (extra stage u.id)))
          :pace (cd/fixedPace 4 4))

fn task id: String owns: String -> st/Task
  (st/Task :id id :owns (list owns) :reads (list) :gate (str (fr/stubHostPath) " test green3.asl") :channel "leon" :model "fake" :base "main" :after (list) :st "queued" :epoch 0 :receipt "")

fn ! stOf dir: String id: String -> String
  (match (listFind (fn [(c cd/CUnit)] -> Bool (= c.id id)) (cd/readCUnits! dir)) ((some c) c.st) ((none) "absent"))

fn ! readOr path: String -> String
  (resultOr (fileReadString path) "")

fn ! rowsWith path: String head: String -> Int64
  (listLength (filter (fn [(l String)] -> Bool (stringStartsWith? l head)) (stringLines (readOr path))))

fn ! casesIn dir: String -> (List hl/Case)
  (resultOr (hl/casesOf (readOr (hl/casesPath dir))) (list))

fn ! sh c: String -> String
  (resultOr (fr/shellOut c 60000) "")

; (:m :ref LEON-SELF-HEAL :do "the first recipe as the fixture case: the repo holds asl/host/out, the train scratch is a worktree of it without the artefacts, and the fake merge fails with knowCards derivedFailed while the scratch lacks libaslrt.a")
fn hostSig -> String
  "(:derivedFailed :id \"knowCards\" :exit 1 :verdict \"exit\" :tail \"ERR_NATIVE_UNSUPPORTED clang: error: no such file or directory: asl/host/out/libaslrt.a\")"

fn ! testHeal bin: String -> Bool
  (let [(dir (scratch "heal"))
        (_ (cleanup dir))
        (repo (str dir "/repo"))
        (scr (str dir "/scratch"))
        (made (sh (str "mkdir -p " repo "/asl/host/out && cd " repo " && git init -q -b main && printf a > a.txt && git add a.txt && git -c user.email=t@example.invalid -c user.name=t commit -qm c0 && printf rt > asl/host/out/libaslrt.a && printf nb > asl/host/out/aslNativeBuild && git worktree add -q --detach " scr " && echo madeOk")))
        (_ (fileWrite (cd/repoPath dir) repo))
        (lib (str scr "/asl/host/out/libaslrt.a"))
        (extra (fn [(stage String) (id String)] -> (List String)
                 (cond ((= stage "merge") (list "--failunless" lib "--failsig" (hostSig)))
                       ((= stage "doctor") (list "--sleep" "30000"))
                       (else (list)))))
        (ctx (ctxFor dir bin extra))
        (put (and (ok? (st/put! dir (task "A" "p/a"))) (ok? (st/put! dir (task "B" "p/b")))))
        (_ (cd/drain! ctx 600))
        (offA (stOf dir "A"))
        (offB (stOf dir "B"))
        (offCases (fileExists? (hl/casesPath dir)))
        ; (:m :do "the heal row on: one tick opens one case for the shared signature")
        (_ (fileWrite (str dir "/ladder.asn") "(:heal :attempts 2 :doctorS 120)\n"))
        (problems (cd/ladderProblems dir))
        (_ (cd/tick! ctx))
        (ks (casesIn dir))
        (k (optionOr (listHead ks) (hl/Case :key "none" :kind "" :sig "" :units (list) :attempts 0 :st "" :fix "" :tried "")))
        (brief (readOr (hl/briefPath dir k.key)))
        (doctorRun (cd/runRow dir k.key "doctor"))
        (doctors1 (rowsWith (hl/logPath dir) "(:doctor "))
        (dedupes (rowsWith (hl/logPath dir) "(:dedupe "))
        (_ (cd/tick! ctx))
        (doctors2 (rowsWith (hl/logPath dir) "(:doctor "))
        ; (:m :do "a path outside the store's worktrees is refused before anything is copied")
        (refused (cd/healReseed! ctx (str dir "/nowhere")))
        ; (:m :do "the doctor answers reseedHostOut naming the scratch")
        (_ (fileWrite (hl/dxPath dir k.key) (str "(:dx :key " (st/q k.key) " :class state :fix reseedHostOut :path " (st/q scr) " :why \"scratch lost asl/host/out\")\n")))
        (_ (cd/tick! ctx))
        (healedK (optionOr (hl/caseOf (casesIn dir) k.key) k))
        (seeded (fileExists? lib))
        (healedRows (rowsWith (hl/logPath dir) "(:healed "))
        (midA (stOf dir "A"))
        (_ (cd/drain! ctx 600))
        (endA (stOf dir "A"))
        (endB (stOf dir "B"))
        (writesA (rowsWith (str dir "/starts.log") "A write"))
        ; (:m :do "clearStale's content key, on a real file of the store")
        (lock (str dir "/cache.lock"))
        (_ (fileWrite lock "pid 4242\n"))
        (sha (match (fileReadBytes lock) ((ok b) (bytesSha256 b)) ((err _) "")))
        (staleOk (cd/staleCheck! dir lock sha))
        (staleBad (cd/staleCheck! dir lock "0000"))
        (_ (cleanup dir))]
    (do (assert (and put (stringContains? made "madeOk")) "fixture: repo, scratch worktree and two units")
        (assert (and (= offA "blocked") (and (= offB "blocked") (not offCases))) (str "without the heal row both units stay blocked on the signature: " offA " " offB))
        (assert (listEmpty? problems) (str "the heal row is a valid ladder row: " (stringJoin problems "; ")))
        (assert (and (= (listLength ks) 1) (= k.units (list "A" "B"))) (str "one tick opens one case for both units: " (stringFromInt64 (listLength ks)) " " (stringJoin k.units ",")))
        (assert (and (= doctors1 1) (= dedupes 1)) (str "one doctor and one dedupe: " (stringFromInt64 doctors1) " " (stringFromInt64 dedupes)))
        (assert (some? doctorRun) "the doctor runs as a stage child with a run row")
        (assert (and (stringContains? brief "libaslrt.a") (and (stringContains? brief (cd/journalPath dir)) (stringContains? brief ":fix reseedHostOut"))) (str "the brief carries the signature, the paths and the allowed fixes: " brief))
        (assert (= doctors2 1) "the next tick starts no second doctor")
        (assert (stringContains? refused "is not a worktree of") (str "reseedHostOut refuses a path that is no worktree of the repo: " refused))
        (assert (and (= healedK.st "healed") (and seeded (= healedRows 1))) (str "the reseedHostOut answer restores libaslrt.a and heals the case: " healedK.st))
        (assert (= midA "merging") (str "a merge-blocked unit resumes at merging, not at write: " midA))
        (assert (and (= endA "merged") (= endB "merged")) (str "both units merge after the fix: " endA " " endB))
        (assert (= writesA 1) (str "the fix cost no second write: " (stringFromInt64 writesA)))
        (assert (and (stringEmpty? staleOk) (stringContains? staleBad "content changed")) (str "clearStale removes only content it was shown: " staleOk " / " staleBad))
        true))

fn ! testCap bin: String -> Bool
  (let [(dir (scratch "cap"))
        (_ (cleanup dir))
        (_ (dirCreate dir))
        (stale (str dir "/never.lock"))
        (_ (fileWrite stale "x\n"))
        (extra (fn [(stage String) (id String)] -> (List String)
                 (cond ((= stage "merge") (list "--failwhile" stale "--failsig" "train red: other/xTest.asl"))
                       ((= stage "doctor") (list "--die" "1"))
                       (else (list)))))
        (ctx (ctxFor dir bin extra))
        (_ (st/put! dir (task "C" "p/c")))
        (_ (cd/drain! ctx 600))
        (off (stOf dir "C"))
        (_ (fileWrite (str dir "/ladder.asn") "(:heal :attempts 2)\n"))
        (_ (cd/tick! ctx))
        (_ (sleepMs 1500))
        (_ (cd/tick! ctx))
        (_ (sleepMs 1500))
        (_ (cd/tick! ctx))
        (_ (sleepMs 1500))
        (_ (cd/tick! ctx))
        (k (optionOr (listHead (casesIn dir)) (hl/Case :key "none" :kind "" :sig "" :units (list) :attempts 0 :st "" :fix "" :tried "")))
        (esc (filter (fn [(l String)] -> Bool (stringContains? l (str ":heal " (st/q k.key)))) (stringLines (readOr (cd/escalationsPath dir)))))
        (doctors (rowsWith (hl/logPath dir) "(:doctor "))
        (_ (cleanup dir))]
    (do (assert (= off "blocked") (str "fixture: C blocked: " off))
        (assert (and (= k.st "escalated") (= k.attempts 2)) (str "two lost doctors end the case escalated: " k.st " " (stringFromInt64 k.attempts)))
        (assert (= doctors 2) (str "exactly attempts doctors ran: " (stringFromInt64 doctors)))
        (assert (= (listLength esc) 1) (str "one escalate row: " (stringJoin esc " | ")))
        (assert (stringContains? (optionOr (listHead esc) "") "attempt 1 doctor ended without an answer; attempt 2 doctor ended without an answer") (str "it says what was tried: " (optionOr (listHead esc) "")))
        (assert (= (stOf dir "C") "absent") "fixture: the store is cleaned")
        true))

fn ! runTests -> Bool
  (let [(bin (fixtureBinary!))
        (stub (fr/stubHost!))]
    (do (assert (not (stringEmpty? stub)) "the stand-in host is written")
        (assert (not (stringEmpty? bin)) "the fixture stage binary is prepared")
        (assert (testPolicy) "the heal policy")
        (assert (testHeal bin) "one doctor per signature heals the store")
        (assert (testCap bin) "lost doctors end in one escalate")
        (assert (and (fr/stubRemove!) (listEmpty? (fr/stubDirsOwnedBy (procSelf)))) "the stand-in host dir of this run is removed")
        true))
