(module aslGateway/tests/researchWallCapTest
  :x [runTests]
  :i [(asl-json/json :a j) (pyText :a pt) (search :a srch) (research :a rs) (asl-tools/fleet/run :a fr)])

; (:m :ref AUTOMATE-U03-CRAWL-NOISE :do "five sub-questions under a tight wall on a virtual clock: the clock is the cost of the requests the stub curl served (a search or a page 10 s, a slow page 25 s), so the run is deterministic and never waits")
fn topic -> String
  "Pumps: (1) apex noise; (2) bravo heat; (3) cobalt wear; (4) delta drift; (5) echo slip"

fn wallSeconds -> Int64
  200

fn modeText -> String
  (str "(:researchModes :v 2)\n"
       "(:mode :id deep :pipeline plan :depth targeted :engine auto :decompose enumerated :subQuestions 5 :queriesPerSub 1 :resultsPerQuery 4 :fetchPerQuery 3 :batchSources 2 :maxSourcesPerSub 8"
       " :saturationBatches 4 :resolveMargin 2 :counterQuery false :minFacts 2 :minSources 2 :followUpRounds 3 :followUpQueries 1 :maxSearches 60 :maxFetches 60 :maxModelCalls 60"
       " :maxDepth 0 :maxChildren 0 :maxNodes 5 :childSharedTerms 1 :childChars 80 :wallSeconds " (stringFromInt64 (wallSeconds)) " :queryChars 200 :reformulations (\"explained\" \"benchmark results\"))\n")

fn page url: String text: String -> (Pair String String)
  (pair url (str "<html><head><title>page</title></head><body><p>" text "</p></body></html>"))

; (:m :do "apex is the greedy sub-question: every query finds one slow page and only the first holds a fact, so it never covers and would follow up until the wall; the other four cover on their first two pages")
fn pages -> (List (Pair String String))
  (list (page "https://slow.test/a1" "Apex pump noise is 70 decibels at full load.")
        (page "https://slow.test/a2" "A gallery of pumps.")
        (page "https://slow.test/a3" "Pump shop opening hours.")
        (page "https://slow.test/a4" "Pump catalogue page.")
        (page "https://b1.test/p" "Bravo pump heat reaches 80 degrees.")
        (page "https://b2.test/p" "Bravo pump heat is shed by a fin array.")
        (page "https://c1.test/p" "Cobalt pump wear is 3 microns per year.")
        (page "https://c2.test/p" "Cobalt pump wear doubles with sand.")
        (page "https://d1.test/p" "Delta pump drift is 2 percent per month.")
        (page "https://d2.test/p" "Delta pump drift stops after calibration.")
        (page "https://e1.test/p" "Echo pump slip is 5 percent at idle.")
        (page "https://e2.test/p" "Echo pump slip falls with a new belt."))

fn factOf url: String -> String
  (cond
    ((= url "https://slow.test/a1") "Apex pump noise is 70 decibels at full load")
    ((= url "https://b1.test/p") "Bravo pump heat reaches 80 degrees")
    ((= url "https://b2.test/p") "Bravo pump heat is shed by a fin array")
    ((= url "https://c1.test/p") "Cobalt pump wear is 3 microns per year")
    ((= url "https://c2.test/p") "Cobalt pump wear doubles with sand")
    ((= url "https://d1.test/p") "Delta pump drift is 2 percent per month")
    ((= url "https://d2.test/p") "Delta pump drift stops after calibration")
    ((= url "https://e1.test/p") "Echo pump slip is 5 percent at idle")
    ((= url "https://e2.test/p") "Echo pump slip falls with a new belt")
    (else ""))

fn hits urls: (List String) -> String
  (pt/jsonDumps (j/jobj (list (pair "web" (j/jobj (list (pair "results" (j/jarr (map (fn [(u String)] -> j/Json (j/jobj (list (pair "title" (j/jstr (str "Result " u))) (pair "url" (j/jstr u)) (pair "description" (j/jstr (str "snippet of " u)))))) urls)))))))) -1)

fn braveUrl query: String count: Int64 -> String
  (let [(r (srch/braveReq query count "brave-test"))] r.url)

fn sub part: String first: (List String) follow: (List String) -> (List (Pair String String))
  (list (pair (braveUrl (str "Pumps " part) 4) (hits first))
        (pair (braveUrl part 4) (hits (listTake follow 1)))
        (pair (braveUrl (str part " explained") 4) (hits (listTake (listDrop follow 1) 1)))
        (pair (braveUrl (str part " benchmark results") 4) (hits (listDrop follow 2))))

fn searches -> (List (Pair String String))
  (listAppend (list (pair (braveUrl (topic) 3) (hits (list))) (pair (braveUrl (topic) 4) (hits (list))))
    (listAppend (sub "apex noise" (list "https://slow.test/a1") (list "https://slow.test/a2" "https://slow.test/a3" "https://slow.test/a4"))
      (listAppend (sub "bravo heat" (list "https://b1.test/p" "https://b2.test/p") (list))
        (listAppend (sub "cobalt wear" (list "https://c1.test/p" "https://c2.test/p") (list))
          (listAppend (sub "delta drift" (list "https://d1.test/p" "https://d2.test/p") (list))
                      (sub "echo slip" (list "https://e1.test/p" "https://e2.test/p") (list)))))))

fn stubScript -> String
  "#!/bin/sh\nd=$(dirname \"$0\")\ncat > \"$d/req.$$\"\nurl=$(sed -n 's/^url = \"\\(.*\\)\"$/\\1/p' \"$d/req.$$\")\nn=$(grep -Fxn -e \"$url\" \"$d/urls\" | head -n 1 | cut -d: -f1)\nif [ -z \"$n\" ]; then echo \"stub: no route for $url\" >&2; exit 90; fi\ncat \"$d/r$n.head\" \"$d/r$n.body\"\n"

; (:m :do "the stub curl gets its exec bit through the fleet runner, bounded at 5 s: no bare child start (rule spawnSafety)")
fn ! chmodX! path: String -> Bool
  (ok? (fr/shellOut (str "/bin/chmod 755 " path) 5000))

fn ! stubDir! dir: String -> Bool
  (let [(routes (listAppend (map (fn [(s (Pair String String))] -> (Pair String (Pair String String)) (pair (pairFirst s) (pair "application/json" (pairSecond s)))) (searches))
                            (map (fn [(p (Pair String String))] -> (Pair String (Pair String String)) (pair (pairFirst p) (pair "text/html; charset=utf-8" (pairSecond p)))) (pages))))]
    (and (ok? (dirCreate dir))
         (ok? (fileWrite (str dir "/curl") (stubScript)))
         (chmodX! (str dir "/curl"))
         (ok? (fileWrite (str dir "/urls") (pt/treeJoin (map (fn [(r (Pair String (Pair String String)))] -> String (str (pairFirst r) "\n")) routes))))
         (listAll? (fn [(p (Pair Int64 (Pair String (Pair String String))))] -> Bool
                     (let [(base (str dir "/r" (stringFromInt64 (+ (pairFirst p) 1))))]
                       (and (ok? (fileWrite (str base ".head") (str "HTTP/1.1 200 OK\r\nContent-Type: " (pairFirst (pairSecond (pairSecond p))) "\r\n\r\n")))
                            (ok? (fileWrite (str base ".body") (pairSecond (pairSecond (pairSecond p))))))))
                   (enumerate routes))))

fn hub dir: String -> srch/HubState
  (srch/newHubState (mapSet (mapSet (mapEmpty) "PATH" (str dir ":/usr/bin:/bin")) "BRAVE_API_KEY" "brave-test") 0 0 (mapEmpty) (mapEmpty))

fn reqUrl text: String -> String
  (match (listHead (filter (fn [(l String)] -> Bool (stringStartsWith? l "url = \"")) (stringSplit text "\n")))
    ((none) "")
    ((some l) (pt/sliceB l 7 (- (stringLength l) 1))))

fn costMs url: String -> Int64
  (if (pt/hasSubstr url "slow.test") 25000 10000)

; (:m :do "the virtual clock: the summed cost of every request the stub has served so far in this run directory")
fn ! spentMs! dir: String -> Int64
  (match (dirList dir)
    ((err _) 0)
    ((ok names) (listSum (map (fn [(nm String)] -> Int64 (costMs (reqUrl (match (fileReadString (str dir "/" nm)) ((ok s) s) ((err _) "")))))
                              (filter (fn [(nm String)] -> Bool (stringStartsWith? nm "req.")) names)))))

fn factForm url: String -> String
  (let [(q (factOf url))]
    (str "(:fact :id \"fact-1\" :predicate (:relation \"states\" :subject \"pump\" :object \"value\") :claim \"" q "\" :evidence \"" q "\" :source \"" url
         "\" :sourceKind :unverifiedWeb :verificationStatus :corroborated :crawled true :isFalsifying false)"))

; (:m :do "the canned writer: a fact for every fact-bearing fixture page its prompt carries; model calls cost no virtual time")
fn ! cannedModel cli: String model: j/Json effort: j/Json prompt: String -> (Result j/Json pt/PyErr)
  (let [(held (filter (fn [(u String)] -> Bool (and (not (stringEmpty? (factOf u))) (pt/hasSubstr prompt (str "\"" u "\"")))) (map pairFirst (pages))))]
    (ok (j/jobj (list (pair "text" (j/jstr (str "(:researchReport :topic \"t\" :summary \"s\" :positiveSynthesis \"p\" :falsificationCritique \"c\" :facts ("
                                                (pt/joinSep (map factForm held) " ") ") :sources (" (pt/joinSep (map (fn [(u String)] -> String (str "\"" u "\"")) held) " ") "))")))))))

fn entry -> j/Json
  (j/jobj (list (pair "alias" (j/jstr "W")) (pair "dispatch" (j/jstr "codex/m-w")) (pair "upstream" (j/jobj (list (pair "provider" (j/jstr "codex-cli"))))) (pair "params" (j/jobj (list)))))

fn ! runCapped! dir: String -> (Result j/Json String)
  (if (not (stubDir! dir))
    (err "stub setup failed")
    (match (rs/researchModeOf (modeText) "deep")
      ((err e) (err e.msg))
      ((ok mode)
        (match (pairFirst (rs/executeResearchPlan! (hub dir) (topic) mode (list (entry)) false (some (list)) (fn [(m String)] -> j/Json (j/jnull)) cannedModel 0 (fn [(u Int64)] -> Int64 (spentMs! dir))))
          ((err e) (err (str e.kind ": " e.msg)))
          ((ok rep) (ok rep))))))

fn rowOf rep: j/Json sid: String -> j/Json
  (match (optionOr (pt/jget rep "coverage") (j/jnull))
    ((j/jarr xs) (optionOr (listHead (filter (fn [(r j/Json)] -> Bool (pt/pyEq (optionOr (pt/jget r "id") (j/jnull)) (j/jstr sid))) xs)) (j/jnull)))
    (_ (j/jnull)))

fn factsOf rep: j/Json sid: String -> Int64
  (match (optionOr (pt/jget (rowOf rep sid) "facts") (j/jnull)) ((j/jint n) n) (_ -1))

fn ! runTests -> Bool
  (let [(base (str "/tmp/aslResearchWallCap." (stringFromInt64 (procSelf))))
        (cleanStart (pathRemove base))
        (made (dirCreate base))
        (dir (str base "/run"))
        (res (runCapped! dir))
        (rep (match res ((ok r) r) ((err _) (j/jnull))))
        (failed (match res ((ok _) "") ((err e) e)))
        (counts (map (fn [(sid String)] -> Int64 (factsOf rep sid)) (list "s1" "s2" "s3" "s4" "s5")))
        (spent (spentMs! dir))
        (share (rs/subDeadline (j/jobj (list (pair "wallSeconds" (j/jint 200)))) 0 0 (fn [(u Int64)] -> Int64 0) 5))
        (whole (rs/subDeadline (j/jobj (list (pair "wallSeconds" (j/jint 200)))) 0 0 (fn [(u Int64)] -> Int64 0) 1))
        (cleaned (pathRemove base))]
    (do
      (assert (stringEmpty? failed) (str "the capped run completes: " failed))
      (assert (= (listLength (filter (fn [(n Int64)] -> Bool (> n 0)) counts)) 5) (str "each of the five sub-questions under the 200 s wall gets facts, the greedy first one cannot starve the last: " (pt/joinSep (map stringFromInt64 counts) " ")))
      (assert (= (pt/pyStr (optionOr (pt/jget (optionOr (pt/jget rep "plan") (j/jnull)) "stoppedBy") (j/jstr ""))) "none") "a sub-question that reached its share stops itself; the run is not reported as stopped")
      (assert (<= spent (* 1000 (wallSeconds))) (str "the requests of the run fit inside :wallSeconds: " (stringFromInt64 spent) " ms"))
      (assert (= share 40000) (str "at the start five rounds share 200 s: the first may start work until 40 s: " (stringFromInt64 share)))
      (assert (= whole 0) "the last round has no share, it keeps the whole wall left")
      true))
