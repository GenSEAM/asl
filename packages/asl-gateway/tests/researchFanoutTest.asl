(module aslGateway/tests/researchFanoutTest
  :x [runTests]
  :i [(asl-json/json :a j) (pyText :a pt) (search :a srch) (research :a rs) (config :a cfg) (asl-tools/fleet/run :a fr)])

(schema Out (:f rep j/Json) (:f asn String) (:f wire String) (:f prompts (List String)) (:f failed String) (:f models (List String)) (:f used Int64))

(schema Caps (:f subQuestions Int64) (:f sources Int64) (:f searches Int64) (:f fetches Int64) (:f modelCalls Int64) (:f decompose String) (:f nodes Int64) (:f depth Int64))

fn topic -> String
  "Widget engines: (1) alpha rotor torque; (2) beta valve leakage; (3) gamma seal wear"

fn capsOf subQuestions: Int64 sources: Int64 searches: Int64 fetches: Int64 modelCalls: Int64 decompose: String nodes: Int64 depth: Int64 -> Caps
  (Caps :subQuestions subQuestions :sources sources :searches searches :fetches fetches :modelCalls modelCalls :decompose decompose :nodes nodes :depth depth)

fn modeText c: Caps -> String
  (str "(:researchModes :v 2)\n"
       "(:mode :id flash :pipeline plan :depth flash :engine auto :decompose none :subQuestions 1 :queriesPerSub 1 :resultsPerQuery 3 :fetchPerQuery 3 :batchSources 2 :maxSourcesPerSub 3 :saturationBatches 1 :resolveMargin 2"
       " :maxDepth 0 :maxChildren 0 :maxNodes 1 :childSharedTerms 1 :childChars 80 :counterQuery false :minFacts 2 :minSources 1 :followUpRounds 0 :followUpQueries 0 :maxSearches 2 :maxFetches 6 :maxModelCalls 5 :wallSeconds 600 :queryChars 200 :reformulations ())\n"
       "(:mode :id deep :pipeline plan :depth targeted :engine auto :decompose " c.decompose " :subQuestions " (stringFromInt64 c.subQuestions)
       " :queriesPerSub 1 :resultsPerQuery 4 :fetchPerQuery 3 :batchSources 2 :maxSourcesPerSub " (stringFromInt64 c.sources) " :saturationBatches 2 :resolveMargin 2 :counterQuery false :minFacts 2 :minSources 2"
       " :followUpRounds 3 :followUpQueries 1 :maxSearches " (stringFromInt64 c.searches) " :maxFetches " (stringFromInt64 c.fetches) " :maxModelCalls " (stringFromInt64 c.modelCalls)
       " :maxDepth " (stringFromInt64 c.depth) " :maxChildren 2 :maxNodes " (stringFromInt64 c.nodes) " :childSharedTerms 1 :childChars 80 :wallSeconds 600 :queryChars 200 :reformulations (\"explained\" \"benchmark results\"))\n")

fn page url: String text: String -> (Pair String String)
  (pair url (str "<html><head><title>page</title></head><body><p>" text "</p></body></html>"))

fn pages -> (List (Pair String String))
  (list (page "https://docs.test/a1" "The alpha rotor delivers 40 newton metres of torque at 3000 rpm.")
        (page "https://lab.test/a2" "Alpha rotor torque falls by 12 percent above 90 degrees celsius.")
        (page "https://blog.test/a3" "An overview page about rotors.")
        (page "https://docs.test/b1" "The beta valve leaks 3 millilitres per hour at 5 bar.")
        (page "https://forum.test/b2" "The beta valve does not leak at all below 5 bar.")
        (page "https://wiki.test/b3" "Beta valve leakage doubles after 10000 cycles.")
        (page "https://more.test/b4" "Beta valve leakage is explained by seat erosion.")
        (page "https://shop.test/g1" "Buy gamma seals today.")
        (page "https://ads.test/g2" "Gamma seal catalogue.")
        (page "https://rare.test/g3" "Gamma seal wear reaches 2 microns per year.")
        (page "https://parts.test/c1" "The alpha rotor bearing preload is 200 newtons. The bearing is rated for 9000 rpm.")
        (page "https://mirror.test/z1" "The zeta mirror drifts 5 arcseconds per hour.")
        (page "https://mirror.test/z1?utm=x" "The zeta mirror drifts 5 arcseconds per hour.")
        (page "https://copy.test/z1" "The zeta mirror drifts 5 arcseconds per hour.")
        (page "https://mirror.test/z2" "The zeta mirror drift halves with a carbon mount."))

fn hits urls: (List String) -> String
  (pt/jsonDumps (j/jobj (list (pair "web" (j/jobj (list (pair "results" (j/jarr (map (fn [(u String)] -> j/Json (j/jobj (list (pair "title" (j/jstr (str "Result " u))) (pair "url" (j/jstr u)) (pair "description" (j/jstr (str "snippet of " u)))))) urls)))))))) -1)

fn braveUrl query: String -> String
  (let [(r (srch/braveReq query (if (= query (topic)) 3 4) "brave-test"))] r.url)

fn counterOf part: String -> String
  (str part " limitations drawbacks failure criticisms")

fn searches -> (List (Pair String String))
  (list (pair (braveUrl (topic)) (hits (list "https://docs.test/a1" "https://docs.test/b1" "https://shop.test/g1")))
        (pair (braveUrl "Widget engines alpha rotor torque") (hits (list "https://docs.test/a1" "https://lab.test/a2" "https://blog.test/a3")))
        (pair (braveUrl "alpha rotor torque") (hits (list "https://blog.test/a3")))
        (pair (braveUrl "Widget engines beta valve leakage") (hits (list "https://docs.test/a1" "https://docs.test/b1" "https://forum.test/b2" "https://wiki.test/b3")))
        (pair (braveUrl (counterOf "beta valve leakage")) (hits (list "https://more.test/b4")))
        (pair (braveUrl "beta valve leakage") (hits (list)))
        (pair (braveUrl "Widget engines gamma seal wear") (hits (list "https://shop.test/g1")))
        (pair (braveUrl "gamma seal wear") (hits (list)))
        (pair (braveUrl "gamma seal wear explained") (hits (list "https://ads.test/g2")))
        (pair (braveUrl "gamma seal wear benchmark results") (hits (list "https://rare.test/g3")))
        (pair (braveUrl "alpha rotor bearing preload") (hits (list "https://parts.test/c1")))
        (pair (braveUrl "alpha rotor bearing grease") (hits (list)))
        (pair (braveUrl "Zeta mirror drift") (hits (list "https://mirror.test/z1" "https://copy.test/z1" "https://mirror.test/z2")))
        (pair (braveUrl "Zeta mirror drift explained") (hits (list "https://mirror.test/z1?utm=x")))
        (pair (braveUrl "Zeta mirror drift benchmark results") (hits (list)))
        (pair (braveUrl "Dead link rot") (hits (list "https://gone.test/d1" "https://gone.test/d2")))
        (pair (braveUrl "Dead link rot explained") (hits (list "https://gone.test/d3")))
        (pair (braveUrl "Dead link rot benchmark results") (hits (list)))
        (pair "https://llm.test/v1/chat/completions" (llmBody (reportOf (listTake (cannedFacts) 2) "")))
        (pair "https://llm.test/bad/chat/completions" (llmBody "no form in this reply")))

fn fact url: String subject: String obj: String quote: String against: Bool -> (Pair String String)
  (pair url (str "(:fact :id \"fact-1\" :predicate (:relation \"states\" :subject \"" subject "\" :object \"" obj "\") :claim \"" quote "\" :evidence \"" quote "\" :source \"" url
                 "\" :sourceKind :unverifiedWeb :verificationStatus :corroborated :crawled true :isFalsifying " (if against "true" "false") ")"))

fn cannedFacts -> (List (Pair String String))
  (list (fact "https://docs.test/a1" "alpha rotor" "40 newton metres" "The alpha rotor delivers 40 newton metres of torque at 3000 rpm" false)
        (fact "https://lab.test/a2" "alpha rotor torque" "12 percent" "Alpha rotor torque falls by 12 percent above 90 degrees celsius" false)
        (fact "https://docs.test/b1" "beta valve" "3 millilitres per hour" "The beta valve leaks 3 millilitres per hour at 5 bar" false)
        (fact "https://forum.test/b2" "beta valve" "no leak below 5 bar" "The beta valve does not leak at all below 5 bar" true)
        (fact "https://wiki.test/b3" "beta valve leakage" "10000 cycles" "Beta valve leakage doubles after 10000 cycles" false)
        (fact "https://more.test/b4" "beta valve leakage" "seat erosion" "Beta valve leakage is explained by seat erosion" false)
        (fact "https://rare.test/g3" "gamma seal wear" "2 microns per year" "Gamma seal wear reaches 2 microns per year" false)
        (fact "https://parts.test/c1" "alpha rotor bearing" "200 newtons" "The alpha rotor bearing preload is 200 newtons" false)
        (fact "https://parts.test/c1" "alpha rotor bearing" "9000 rpm" "The bearing is rated for 9000 rpm" false)
        (fact "https://mirror.test/z1" "zeta mirror" "5 arcseconds per hour" "The zeta mirror drifts 5 arcseconds per hour" false)
        (fact "https://mirror.test/z1?utm=x" "zeta mirror" "5 arcseconds per hour" "The zeta mirror drifts 5 arcseconds per hour" false)
        (fact "https://copy.test/z1" "zeta mirror" "5 arcseconds per hour" "The zeta mirror drifts 5 arcseconds per hour" false)
        (fact "https://mirror.test/z2" "carbon mount" "halves the drift" "The zeta mirror drift halves with a carbon mount" false))

fn reportOf held: (List (Pair String String)) more: String -> String
  (str "(:researchReport :topic \"t\" :summary \"s\" :positiveSynthesis \"p\" :falsificationCritique \"c\"" more " :facts ("
       (pt/joinSep (map (fn [(f (Pair String String))] -> String (pairSecond f)) held) " ") ") :sources ("
       (pt/joinSep (map (fn [(f (Pair String String))] -> String (str "\"" (pairFirst f) "\"")) held) " ") "))")

; (:m :do "the reply of a fixture HTTP model route as an OpenAI-style chat completion: /v1 always answers with the two alpha rotor facts, /bad with no form")
fn llmBody content: String -> String
  (pt/jsonDumps (j/jobj (list (pair "choices" (j/jarr (list (j/jobj (list (pair "message" (j/jobj (list (pair "role" (j/jstr "assistant")) (pair "content" (j/jstr content)))))))))))) -1)

; (:m :do "a writer reached over HTTP through the stub curl, with a route timeout far above any wall of the fixture")
fn httpEntry path: String -> j/Json
  (j/jobj (list (pair "alias" (j/jstr "H")) (pair "dispatch" (j/jstr "m-http")) (pair "upstream" (j/jobj (list (pair "provider" (j/jstr "synthetic")) (pair "url" (j/jstr (str "https://llm.test/" path))))))
                (pair "params" (j/jobj (list))) (pair "timeoutSec" (j/jint 900))))

; (:m :do "what the canned writer marks as open: five candidates beside the a1 page (one to sanitise, one duplicate of a node, one off topic, one more, one beyond the children ceiling), one beside the child page")
fn cannedOpen prompt: String -> String
  (cond
    ((pt/hasSubstr prompt "\"https://docs.test/a1\"") " :openQuestions (\"Alpha rotor: bearing preload?\" \"Alpha Rotor Torque\" \"weather in paris tomorrow\" \"alpha rotor shaft alloy\" \"alpha rotor casing paint\")")
    ((pt/hasSubstr prompt "\"https://parts.test/c1\"") " :openQuestions (\"alpha rotor bearing grease\")")
    (else ""))

; (:m :do "the canned model: a writer reply holds the canned fact of every fixture page its prompt carries, an audit reply supports every fact it is shown, a planning reply splits into two sub-questions")
; (:m :ref RESEARCH-FANOUT :do "each canned model call takes time, like a real backend: m-w 1.5 s, m-g 0.2 s except 12 s for a prompt about gamma seals, any other model 0.2 s; a model name m-X.TAG carries the tag of a concurrency gauge")
fn baseModel model: j/Json -> String
  (let [(s (pt/pyStr model))] (if (> (stringLength s) 3) (pt/sliceB s 0 3) s))

fn callMs model: j/Json prompt: String -> Int64
  (cond
    ((= (baseModel model) "m-w") 1500)
    ((= (baseModel model) "m-g") (if (pt/hasSubstr prompt "gamma") 12000 200))
    (else 200))

fn gaugeDir tag: String -> String
  (str "/tmp/aslFanoutGauge." tag)

fn gaugeOf model: j/Json -> String
  (let [(s (pt/pyStr model))] (if (> (stringLength s) 4) (gaugeDir (pt/sliceB s 4 (stringLength s))) ""))

; (:m :ref RESEARCH-FANOUT :do "the concurrency gauge: a call drops a file a.PID while it runs, counts the a.* files and drops m.COUNT; the highest m.COUNT is the most calls that ran at once across every worker process")
fn ! gaugeEnter! dir: String -> Bool
  (do (fileWrite (str dir "/a." (stringFromInt64 (procSelf))) "1")
      (let [(n (match (dirList dir) ((ok names) (listLength (filter (fn [(x String)] -> Bool (stringStartsWith? x "a.")) names))) ((err _) 0)))]
        (ok? (fileWrite (str dir "/m." (stringFromInt64 n) "." (stringFromInt64 (procSelf))) "1"))))

fn ! gaugeLeave! dir: String -> Bool
  (ok? (pathRemove (str dir "/a." (stringFromInt64 (procSelf)))))

fn ! gaugeMax! tag: String -> Int64
  (match (dirList (gaugeDir tag))
    ((ok names) (fold (fn [(acc Int64) (k Int64)] -> Int64 (if (listAny? (fn [(x String)] -> Bool (stringStartsWith? x (str "m." (stringFromInt64 k) "."))) names) k acc)) 0 (range 1 17)))
    ((err _) 0))

fn ! cannedModel cli: String model: j/Json effort: j/Json prompt: String -> (Result j/Json pt/PyErr)
  (let [(g (gaugeOf model))]
    (do (if (stringEmpty? g) true (gaugeEnter! g))
        (sleepMs (callMs model prompt))
        (let [(r (cannedOk cli model effort prompt))]
          (do (if (stringEmpty? g) true (gaugeLeave! g)) r))))

fn cannedOk cli: String model: j/Json effort: j/Json prompt: String -> (Result j/Json pt/PyErr)
  (let [(reply (cond
                 ((stringStartsWith? prompt "AUDIT.")
                   (pt/joinSep (map (fn [(k Int64)] -> String (str "(:check :id \"fact-" (stringFromInt64 k) "\" :verdict :supported :why \"stated\")"))
                                    (filter (fn [(k Int64)] -> Bool (pt/hasSubstr prompt (str "(:fact :id \"fact-" (stringFromInt64 k) "\""))) (range 1 40)))
                               "\n"))
                 ((and (pt/pyEq model (j/jstr "m-bad")) (pt/hasSubstr prompt "\"https://shop.test/g1\"")) "no form in this reply")
                 ((stringStartsWith? prompt "Research planning:") "(:subQuestions \"delta pump noise\" \"epsilon belt slip\")")
                 (else
                   (reportOf (filter (fn [(f (Pair String String))] -> Bool (pt/hasSubstr prompt (str "\"" (pairFirst f) "\""))) (cannedFacts)) (cannedOpen prompt)))))]
    (ok (j/jobj (list (pair "text" (j/jstr reply))))))

fn entry alias: String model: String -> j/Json
  (j/jobj (list (pair "alias" (j/jstr alias)) (pair "dispatch" (j/jstr (str "codex/" model))) (pair "upstream" (j/jobj (list (pair "provider" (j/jstr "codex-cli"))))) (pair "params" (j/jobj (list)))))

fn stubScript -> String
  "#!/bin/sh\nd=$(dirname \"$0\")\ncat > \"$d/req.$$\"\nurl=$(sed -n 's/^url = \"\\(.*\\)\"$/\\1/p' \"$d/req.$$\")\ncase \"$url\" in *llm.test*) m=$(/usr/bin/perl -MTime::HiRes=time -e 'printf(\"%d\", time()*1000)'); : > \"$d/hit.$m.$PPID\";; *api.synthetic.new*) m=$(/usr/bin/perl -MTime::HiRes=time -e 'printf(\"%d\", time()*1000)'); : > \"$d/syn.$m.$PPID\";; esac\nn=$(grep -Fxn -e \"$url\" \"$d/urls\" | head -n 1 | cut -d: -f1)\nif [ -z \"$n\" ]; then echo \"stub: no route for $url\" >&2; exit 90; fi\ncat \"$d/r$n.head\" \"$d/r$n.body\"\n"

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

fn ! wireOf! dir: String -> String
  (match (dirList dir)
    ((err _) "")
    ((ok names) (pt/treeJoin (map (fn [(nm String)] -> String (match (fileReadString (str dir "/" nm)) ((ok s) s) ((err _) "")))
                                  (filter (fn [(nm String)] -> Bool (stringStartsWith? nm "req.")) names)))))

fn hub dir: String -> srch/HubState
  (srch/newHubState (let [(e0 (mapSet (mapSet (mapEmpty) "PATH" (str dir ":/usr/bin:/bin")) "BRAVE_API_KEY" "brave-test"))] (if (pt/hasSubstr dir "/syn") (mapSet e0 "SYNTHETIC_API_KEY" "syn-test") e0)) 0 0 (mapEmpty) (mapEmpty))

fn usedOf st: srch/HubState -> Int64
  (listLength st.usage)

fn modelsOf st: srch/HubState -> (List String)
  (map (fn [(c j/Json)] -> String (pt/pyStr (optionOr (pt/jget c "model") (j/jstr "")))) st.cliCalls)

fn promptsOf st: srch/HubState -> (List String)
  (map (fn [(c j/Json)] -> String (pt/pyStr (optionOr (pt/jget c "prompt") (j/jstr "")))) st.cliCalls)

fn outOf dir: String r: (Pair (Result j/Json pt/PyErr) srch/HubState) -> Out
  (match (pairFirst r)
    ((err e) (Out :rep (j/jnull) :asn "" :wire "" :prompts (list) :models (list) :used 0 :failed (str e.kind ": " e.msg)))
    ((ok rep)
      (Out :rep rep :asn (match (rs/formatResearchAsn rep false) ((ok s) s) ((err e) (str "format failed: " e.msg))) :wire "" :prompts (promptsOf (pairSecond r)) :models (modelsOf (pairSecond r)) :used (usedOf (pairSecond r)) :failed "")))

fn ! runMode! dir: String text: String id: String subject: String writers: (List j/Json) audits: (List j/Json) nowMs: Int64 -> Out
  (runClock! dir text id subject writers audits (fn [(u Int64)] -> Int64 nowMs))

; (:m :do "how many requests the stub curl has served in a run directory: the injected clock of a run that must pass its wall half way counts time in requests")
fn ! served! dir: String -> Int64
  (match (dirList dir)
    ((err _) 0)
    ((ok names) (listLength (filter (fn [(nm String)] -> Bool (stringStartsWith? nm "req.")) names))))

fn ! runClock! dir: String text: String id: String subject: String writers: (List j/Json) audits: (List j/Json) clock: (fn [Int64] -> Int64) -> Out
  (if (not (stubDir! dir))
    (Out :rep (j/jnull) :asn "" :wire "" :prompts (list) :models (list) :used 0 :failed "stub setup failed")
    (match (rs/researchModeOf text id)
      ((err e) (Out :rep (j/jnull) :asn "" :wire "" :prompts (list) :models (list) :used 0 :failed e.msg))
      ((ok mode)
        (let [(o (outOf dir (rs/executeResearchPlan! (hub dir) subject mode writers false (some audits) (fn [(m String)] -> j/Json (j/jnull)) cannedModel 0 clock)))]
          (Out :rep o.rep :asn o.asn :wire (wireOf! dir) :prompts o.prompts :models o.models :used o.used :failed o.failed)))))

fn ! runDeep! dir: String c: Caps subject: String audits: (List j/Json) nowMs: Int64 -> Out
  (runMode! dir (modeText c) "deep" subject (list (entry "W" "m-w")) audits nowMs)

fn ! runSingle! dir: String audits: (List j/Json) -> Out
  (if (not (stubDir! dir))
    (Out :rep (j/jnull) :asn "" :wire "" :prompts (list) :models (list) :used 0 :failed "stub setup failed")
    (let [(o (outOf dir (rs/executeResearchHub! (hub dir) (topic) "flash" (list (entry "W" "m-w")) (j/jstr "auto") false (some audits) (fn [(m String)] -> j/Json (j/jnull)) cannedModel)))]
      (Out :rep o.rep :asn o.asn :wire (wireOf! dir) :prompts o.prompts :models o.models :used o.used :failed o.failed)))

fn asked? o: Out query: String -> Bool
  (pt/hasSubstr o.wire (str "url = \"" (braveUrl query) "\""))

fn fetched? o: Out url: String -> Bool
  (pt/hasSubstr o.wire (str "url = \"" url "\""))

fn strs v: j/Json -> (List String)
  (match v ((j/jarr xs) (map (fn [(x j/Json)] -> String (pt/pyStr x)) xs)) (_ (list)))

fn sourcesOf o: Out -> (List String)
  (listSort (strs (optionOr (pt/jget o.rep "sources") (j/jnull))))

fn rowOf o: Out sid: String -> j/Json
  (match (optionOr (pt/jget o.rep "coverage") (j/jnull))
    ((j/jarr xs) (optionOr (listHead (filter (fn [(r j/Json)] -> Bool (pt/pyEq (optionOr (pt/jget r "id") (j/jnull)) (j/jstr sid))) xs)) (j/jnull)))
    (_ (j/jnull)))

; (:m :do "a coverage row as state/stop/facts/sourcesTaken, so an assert names all four")
fn row o: Out sid: String -> String
  (let [(r (rowOf o sid)) (g (fn [(k String)] -> String (pt/pyStr (optionOr (pt/jget r k) (j/jstr "")))))]
    (str (g "state") "/" (g "stop") "/" (g "facts") "/" (g "sourcesTaken")))

fn parentOf o: Out sid: String -> String
  (pt/pyStr (optionOr (pt/jget (rowOf o sid) "parent") (j/jstr "")))

fn planStr o: Out k: String -> String
  (pt/pyStr (optionOr (pt/jget (optionOr (pt/jget o.rep "plan") (j/jnull)) k) (j/jstr "")))

fn statusOf o: Out -> String
  (pt/pyStr (optionOr (pt/jget o.rep "status") (j/jnull)))

fn rowState o: Out sid: String -> String
  (pt/pyStr (optionOr (pt/jget (rowOf o sid) "state") (j/jnull)))

fn stopped o: Out -> String
  (planStr o "stoppedBy")

fn facts o: Out -> (List j/Json)
  (match (optionOr (pt/jget o.rep "facts") (j/jnull)) ((j/jarr xs) xs) (_ (list)))

fn auditOf f: j/Json -> String
  (pt/pyStr (optionOr (pt/jget f "audit") (j/jstr "")))

fn withMode full: String conc: String wall: String -> String
  (pt/replaceAll (pt/replaceAll full ":wallSeconds 600" (str ":wallSeconds " wall)) ":maxDepth 1" (str ":concurrency " conc " :maxDepth 1"))

; (:m :ref RESEARCH-FANOUT :do "a route entry carrying the :concurrency the gateway limits give it, as researchGatewayRoutes! sets it")
fn capped alias: String model: String cap: Int64 -> j/Json
  (pt/jset (entry alias model) "concurrency" (j/jint cap))

; (:m :do "a run on the real clock: the wall counts from the moment the run starts; every model call of the run reports to the concurrency gauge of its tag")
fn ! runReal! dir: String text: String writer: String auditor: String wcap: Int64 acap: Int64 tag: String -> Out
  (let [(t0 (/ (nowNs) 1000000))
        (g (dirCreate (gaugeDir tag)))]
    (runClock! dir text "deep" (topic) (list (capped "W" (str writer "." tag) wcap)) (list (capped "A" (str auditor "." tag) acap)) (fn [(u Int64)] -> Int64 (- (/ (nowNs) 1000000) t0))))

fn spentOf o: Out k: String -> Int64
  (match (optionOr (pt/jget (optionOr (pt/jget (optionOr (pt/jget o.rep "plan") (j/jnull)) "spent") (j/jnull)) k) (j/jnull)) ((j/jint v) v) (_ -1))

fn distinctSubsOf o: Out url: String -> Int64
  (listLength (distinctStrs (filter (fn [(s String)] -> Bool (not (stringEmpty? s))) (map (fn [(f j/Json)] -> String (pt/pyStr (optionOr (pt/jget f "sub") (j/jstr "")))) (filter (fn [(f j/Json)] -> Bool (pt/pyEq (optionOr (pt/jget f "sourceUrl") (j/jnull)) (j/jstr url))) (facts o))))))

fn distinctStrs xs: (List String) -> (List String)
  (fold (fn [(acc (List String)) (x String)] -> (List String) (if (listContains? acc x) acc (listAppend acc (list x)))) (list) xs)

; (:m :ref RESEARCH-FANOUT :do "a gateway text whose only limit on the writer model is :concurrency 2, and one with no limit at all")
fn gatewayText limits: String -> String
  (str "(:gateway :v 2 " limits " :intents ((:intent :id audit) (:intent :id research)) :providers ((:provider :id fp :kind openai :base \"http://127.0.0.1:1\" :keyEnv FP_KEY) (:provider :id synthetic :kind openai :base \"http://127.0.0.1:2\" :keyEnv SYN_KEY)) :models ((:model :id mw :provider fp :name \"nw\") (:model :id ma :provider fp :name \"na\")) :profiles ((:profile :id default :routes ((:intent research :chain (mw)) (:intent audit :chain (ma))))) :uses ((:use :for default :profile default)))")

; (:m :ref RESCUE-RESEARCH-FANOUT :do "a gateway text whose default profile routes search to model ms of provider fp, beside a synthetic provider with its own minute limit")
fn searchRouteText limits: String -> String
  (str "(:gateway :v 2 " limits " :intents ((:intent :id audit) (:intent :id research) (:intent :id search)) :providers ((:provider :id fp :kind openai :base \"http://127.0.0.1:1\" :keyEnv FP_KEY) (:provider :id synthetic :kind openai :base \"http://127.0.0.1:2\" :keyEnv SYN_KEY)) :models ((:model :id mw :provider fp :name \"nw\") (:model :id ma :provider fp :name \"na\") (:model :id ms :provider fp :name \"ns\")) :profiles ((:profile :id default :routes ((:intent research :chain (mw)) (:intent audit :chain (ma)) (:intent search :chain (ms))))) :uses ((:use :for default :profile default)))")

; (:m :do "the :concurrency the research and audit entries of a gateway text carry: writer then auditor, -1 when the text does not parse or has no route")
fn ! capsOfGateway! text: String -> (Pair Int64 Int64)
  (match (cfg/gatewayConfigParse! text "default" ".asl/mem/calibration/index.asn")
    ((err _) (pair -1 -1))
    ((ok table)
      (match (rs/researchGatewayRoutes! table none "")
        ((err _) (pair -1 -1))
        ((ok routes)
          (let [(cap (fn [(es (List j/Json))] -> Int64 (match (listHead es) ((some e) (match (optionOr (pt/jget e "concurrency") (j/jnull)) ((j/jint v) v) (_ -1))) ((none) -1))))]
            (pair (cap (pairFirst (pairSecond routes))) (cap (pairSecond (pairSecond routes)))))))))

; (:m :ref RESEARCH-FANOUT :do "a run whose writer is an HTTP route with an :rpm limit, reached through the stub curl, which stamps every request to the model host with its millisecond; three workers, the audit on the canned model")
fn ! runHttp! dir: String text: String rpm: Float64 tag: String -> Out
  (let [(t0 (/ (nowNs) 1000000))
        (g (dirCreate (gaugeDir tag)))
        (writer (pt/jset (pt/jset (httpEntry "v1") "rpm" (j/jfloat rpm)) "concurrency" (j/jint 3)))]
    (runClock! dir text "deep" (topic) (list writer) (list (capped "A" (str "m-h." tag) 3)) (fn [(u Int64)] -> Int64 (- (/ (nowNs) 1000000) t0))))

; (:m :do "the millisecond stamps of the model-host requests a run made, from the hit.MS.PID files the stub curl drops")
fn ! hitPairs! dir: String prefix: String -> (List (Pair Int64 String))
  (match (dirList dir)
    ((err _) (list))
    ((ok names) (map (fn [(nm String)] -> (Pair Int64 String) (pair (optionOr (stringToInt64 (pt/sliceB nm 4 17)) 0) (pt/sliceB nm 18 (stringLength nm)))) (filter (fn [(nm String)] -> Bool (stringStartsWith? nm prefix)) names))))

; (:m :ref RESEARCH-FANOUT :do "requests of one worker that came closer than gapMs: a worker keeps its rpm/3 share, so two of its accepted requests are a third of the route interval apart or more")
fn closePairs pairs: (List (Pair Int64 String)) gapMs: Int64 -> Int64
  (listLength (filter (fn [(x (Pair (Pair Int64 String) (Pair Int64 String)))] -> Bool
                        (and (= (pairSecond (pairFirst x)) (pairSecond (pairSecond x))) (and (< (pairFirst (pairFirst x)) (pairFirst (pairSecond x))) (< (- (pairFirst (pairSecond x)) (pairFirst (pairFirst x))) gapMs))))
                      (listFlatMap (fn [(a (Pair Int64 String))] -> (List (Pair (Pair Int64 String) (Pair Int64 String))) (map (fn [(b (Pair Int64 String))] -> (Pair (Pair Int64 String) (Pair Int64 String)) (pair a b)) pairs)) pairs)))

fn ! hitsOf! dir: String -> (List Int64)
  (match (dirList dir)
    ((err _) (list))
    ((ok names) (map (fn [(nm String)] -> Int64 (optionOr (stringToInt64 (pt/sliceB nm 4 17)) 0)) (filter (fn [(nm String)] -> Bool (stringStartsWith? nm "hit.")) names))))

; (:m :ref RESEARCH-FANOUT :do "a run whose entries carry :searchRpm, with a Synthetic search key in the env (the dir name says so); the stub curl stamps every request to the Synthetic search host and answers none, so the hub falls back to brave")
fn ! runSyn! dir: String text: String rpm: Int64 tag: String -> Out
  (let [(t0 (/ (nowNs) 1000000))
        (g (dirCreate (gaugeDir tag)))]
    (runClock! dir text "deep" (topic) (list (pt/jset (capped "W" (str "m-h." tag) 3) "searchRpm" (j/jint rpm))) (list (capped "A" (str "m-h." tag) 3)) (fn [(u Int64)] -> Int64 (- (/ (nowNs) 1000000) t0))))

fn ! searchPaceOfGateway! text: String -> (Pair String Int64)
  (match (cfg/gatewayConfigParse! text "default" ".asl/mem/calibration/index.asn")
    ((err _) (pair "parse" -1))
    ((ok table)
      (match (rs/researchGatewayRoutes! table none "")
        ((err _) (pair "routes" -1))
        ((ok routes) (match (listHead (pairFirst (pairSecond routes))) ((some e) (pair (pt/pyStr (optionOr (pt/jget e "searchProvider") (j/jstr "?"))) (match (optionOr (pt/jget e "searchRpm") (j/jnull)) ((j/jint v) v) (_ -1)))) ((none) (pair "none" -1)))))))

fn ! runTests -> Bool
  (let [(base (str "/tmp/aslResearchFanout." (stringFromInt64 (procSelf))))
        (cleanStart (pathRemove base))
        (made (dirCreate base))
        (id (stringFromInt64 (procSelf)))
        (full (modeText (capsOf 3 6 20 20 40 "model" 8 1)))
        (limited (capsOfGateway! (gatewayText ":limits ((:limit :scope model :provider fp :model mw :concurrency 2) (:limit :scope model :provider fp :model ma :concurrency 3))")))
        (unlimited (capsOfGateway! (gatewayText "")))
        (ref (runReal! (str base "/ref") (withMode full "1" "600") "m-w" "m-a" 1 1 (str id "ref")))
        (par (runReal! (str base "/par") (withMode full "3" "20") "m-w" "m-a" 3 3 (str id "par")))
        (two (runReal! (str base "/two") (withMode full "3" "20") "m-w" "m-a" (pairFirst limited) (pairSecond limited) (str id "two")))
        (blind (runReal! (str base "/blind") (withMode full "3" "20") "m-w" "m-a" (pairFirst unlimited) (pairSecond unlimited) (str id "blind")))
        (tight (runReal! (str base "/tight") (withMode (modeText (capsOf 3 6 3 6 6 "model" 8 1)) "3" "20") "m-w" "m-a" 3 3 (str id "tight")))
        (slow (runReal! (str base "/slow") (withMode full "3" "6") "m-g" "m-h" 3 3 (str id "slow")))
        (limit 120.0)
        (synRun (runSyn! (str base "/syn") (withMode full "3" "30") 120 (str id "syn")))
        (synPairs (hitPairs! (str base "/syn") "syn."))
        (synText (gatewayText ":limits ((:limit :scope account :provider synthetic :window minute :calls 120) (:limit :scope model :provider fp :model mw :window minute :calls 30))"))
        (searchText (searchRouteText ":limits ((:limit :scope account :provider synthetic :window minute :calls 120) (:limit :scope account :provider fp :window minute :calls 45) (:limit :scope model :provider fp :model mw :window minute :calls 30))"))
        (rated (runHttp! (str base "/rated") (withMode full "3" "20") limit (str id "rated")))
        (hits (hitsOf! (str base "/rated")))
        (closeHits (closePairs (hitPairs! (str base "/rated") "hit.") 1350))
        (hitMin (fold (fn [(a Int64) (h Int64)] -> Int64 (min a h)) 99999999999999 hits))
        (hitMax (fold (fn [(a Int64) (h Int64)] -> Int64 (max a h)) 0 hits))
        (env (mapEmpty))
        (acctEntry (j/jobj (list (pair "upstream" (j/jobj (list (pair "provider" (j/jstr "synthetic"))))) (pair "accountRpm" (j/jint 180)))))
        (acct1 (rs/acctPace! (srch/newHubState (mapEmpty) 1000 0 (mapEmpty) (mapEmpty)) (optionOr (listHead (rs/scaleRpm (list acctEntry) 3)) (j/jnull))))
        (acct2 (rs/paceAcquire! acct1 (rs/acctKey "synthetic") (/ 60.0 60.0)))
        (b (srch/newHubState env 1000 0 (mapEmpty) (mapSet (mapEmpty) "p" 1)))
        (ha (srch/hubNote (srch/hubWithBreaker b (mapSet (mapEmpty) "x" 9000) (mapSet (mapEmpty) "p" 3)) (j/jstr "p") (j/jstr "A") "ok" (j/jnull)))
        (hx (srch/hubNote (srch/hubNote (srch/hubWithBreaker b (mapSet (mapSet (mapEmpty) "x" 7000) "y" 8000) (mapSet (mapEmpty) "p" 2)) (j/jstr "p") (j/jstr "A") "ok" (j/jnull)) (j/jstr "p") (j/jstr "A") "ok" (j/jnull)))
        (merged (rs/mergeHub b ha hx))
        (sumOf (fn [(o Out)] -> String (str (row o "s1") " " (row o "s2") " " (row o "s3"))))
        (allAudited (fn [(o Out)] -> Bool (listAll? (fn [(f j/Json)] -> Bool (= (auditOf f) "supported")) (facts o))))
        (maxRef (gaugeMax! (str id "ref"))) (maxPar (gaugeMax! (str id "par"))) (maxTwo (gaugeMax! (str id "two"))) (maxBlind (gaugeMax! (str id "blind")))
        (gauges (map (fn [(t String)] -> Bool (ok? (pathRemove (gaugeDir (str id t))))) (list "ref" "par" "two" "blind" "tight" "slow" "rated" "syn")))
        (cleaned (pathRemove base))]
    (do
      (if (stringEmpty? par.failed) () (eprintln (str "par run failed: " par.failed)))
      (if (stringEmpty? tight.failed) () (eprintln (str "tight run failed: " tight.failed)))
      (assert (and (= limited (pair 2 3)) (= unlimited (pair 0 0))) "gateway fixture: a :concurrency 2 limit on the writer model reaches its route entry, entries without a limit row carry 0")
      (assert (and (stringEmpty? ref.failed) (= (planStr ref "stoppedBy") "none") (= (row ref "s2") "covered/sufficient/4/4") (> (listLength (facts ref)) 0) (allAudited ref) (= maxRef 1)) "control: a serial run covers its sub-questions and never has two model calls at once")
      (assert (and (stringEmpty? par.failed) (= (planStr par "stoppedBy") "none") (= (row par "s1") (row ref "s1")) (not (= (rowState par "s2") "budget")) (not (= (rowState par "s3") "budget"))) "concurrency 3 with a gateway limit of 3: every sub-question finishes, the first with the serial run's coverage row")
      (assert (and (> maxPar 1) (<= maxPar 3) (= maxPar 3)) "the fixture backend sees three model calls at once, never more")
      (assert (and (stringEmpty? two.failed) (= maxTwo 2)) "the mode asks for 3 but the gateway limit of the writer model is 2: never more than 2 calls at once, and 2 are reached")
      (assert (and (stringEmpty? blind.failed) (= maxBlind 1) (> (listLength (facts blind)) 0)) "a route entry whose limit is unknown counts as 1: the run is serial")
      (assert (and (> (listLength (facts par)) 0) (<= (listLength (facts par)) (listLength (facts ref))) (allAudited par) (= (statusOf par) "verified")) "the parallel run holds facts, each audited, and not more than the serial run (what a wave drops as already taken is not refilled)")
      (assert (listAll? (fn [(u String)] -> Bool (<= (distinctSubsOf par u) 1)) (sourcesOf par)) "no source is cited by two sub-questions of a wave: the later one drops what the earlier one took")
      (assert (and (> par.used 0) (= par.used (listLength par.prompts)) (= (spentOf par "modelCalls") (listLength par.prompts))) "the workers' usage rows and call log come back into the run state, and the plan's model-call count equals the calls made")
      (assert (and (stringEmpty? tight.failed) (<= (spentOf tight "searches") 3) (<= (spentOf tight "fetches") 6) (<= (spentOf tight "modelCalls") 6) (> (spentOf tight "searches") 0))
              "three workers share a budget of 3 searches, 6 fetches and 6 model calls: together they spend no more than the budget")
      (assert (and (stringEmpty? slow.failed) (= (planStr slow "stoppedBy") "wall") (> (listLength (facts slow)) 0) (allAudited slow) (= (rowState slow "s1") "covered") (not (= (rowState slow "s2") "budget")))
              "a wall stop in the middle of a slow sub-question returns the audited facts of the finished ones, none left unaudited")
      (assert (not (= (rowState slow "s3") "covered")) "the slow sub-question stays open and is reported so")
      (assert (and (stringEmpty? rated.failed) (>= (listLength hits) 3) (<= (* (listLength hits) 1000) (+ 4000 (* 2 (- hitMax hitMin)))) (= closeHits 0))
              "an :rpm 120 writer route reached by three workers: no worker sends two requests less than 1.35 s apart (its share is a third of the rate, one request per 1.5 s), and all together stay within one burst per worker plus 2 a second")
      (assert (and (stringEmpty? synRun.failed) (>= (listLength synPairs) 3) (= (closePairs synPairs 1350) 0))
              "Synthetic search at 120 a minute over three workers: no worker sends two searches less than 1.35 s apart (its share is 40 a minute), so together they stay within the limit")
      (assert (= (searchPaceOfGateway! searchText) (pair "fp" 45)) "search is paced by the provider the profile routes search to (fp, 45 a minute), not by a provider named in research, though synthetic has its own row of 120")
      (assert (and (= (searchPaceOfGateway! synText) (pair "" 0)) (= (searchPaceOfGateway! (gatewayText "")) (pair "" 0))) "a profile without a search route leaves search unpaced, even when a synthetic limit row exists")
      (assert (and (= (rs/acctKey "synthetic") "acct:synthetic") (listEmpty? acct1.sleeps) (= acct2.sleeps (list 1000))) "models and search of one provider draw from one account bucket: a worker\x27s model call (180 a minute shared by 3 workers = 60) takes the token, and the search that follows waits a second for the next")
      (assert (and (= (mapGet merged.breakerUntil "x") (some 9000)) (= (mapGet merged.breakerUntil "y") (some 8000)) (rs/breakerOpen merged) (not (rs/breakerOpen b)))
              "a breaker that opened in a worker survives the wave merge, the longer of two kept, and an open breaker is seen")
      (assert (and (= (mapGet merged.count503 "p") (some 4)) (= (listLength merged.usage) 3)) "503 counters add each worker's increments (1 + 2 + 1 = 4) and each worker's usage rows are appended once (3)")
      (assert (let [(e (j/jobj (list (pair "rpm" (j/jfloat 360.0)))))]
                (and (pt/pyEq (optionOr (pt/jget (optionOr (listHead (rs/scaleRpm (list e) 3)) (j/jnull)) "rpm") (j/jnull)) (j/jfloat 120.0)) (pt/pyEq (optionOr (listHead (rs/scaleRpm (list (j/jobj (list))) 3)) (j/jnull)) (j/jobj (list)))))
              "a worker of 3 keeps a third of an entry's rpm, an entry without one is left as it is")
      (assert (let [(s0 (rs/ddgStagger b 0 3)) (s1 (rs/ddgStagger b 1 3)) (s2 (rs/ddgStagger b 2 3))]
                (and (= (rs/ddgSpreadMs s0 3) 0) (= (rs/ddgSpreadMs s1 3) 1000) (= (rs/ddgSpreadMs s2 3) 2000) (= (rs/ddgSpreadMs (rs/ddgStagger b 3 3) 3) 3000)))
              "DDG: worker i of 3 first waits i seconds, then 3 seconds between its own requests, so the wave stays at one request a second")
      (assert (and (ok? cleaned) (listAll? (fn [(b Bool)] -> Bool b) gauges)) "stub and gauge directories removed")
      true))
