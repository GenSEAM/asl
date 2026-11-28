(module asl-target-llvm/tests/mapReuseTest
  :x [runTests]
  :i [(asl-ir/link :a lk)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/tests/rcTest :a rc)])

fn fixture name: String -> String
  (str "asl/packages/asl-target-llvm/tests/fixtures/mapReuse/" name ".asl")

; (:m :ref GCR-ORACLE :do "committed golden stdout, taken from the interpreter (asl run) on 4a7a9c420, replaces the tracing build as the oracle: a snapshot kept across inserts and bumps, a map held in a list, a map captured by a closure, then changed through later sets and removes, each keeps its own contents; String keys replaced and removed; a unique map filled, bumped and emptied")
fn want -> String
  "snap 3000:3000:4498500:539422320\nm2 4000:4000:1507998000:498369380\nheld 4000:4000:1507998000:498369380\nm3 3300:3300:1807753350:157592716\nseen 3300:3300:1807753350:157592716\nm4 4000:4000:7998000:498369380 true\ns1 211 21119 22500 true\ns2 210 -1 0 false\nu 0:0:0:0\n"

fn wantAlias -> String
  "m0 600:657709521\nheld 600:657709521\nbox 600:657709521\ncl 600:657709521\nhm a 600:657709521\nhm2 a 600:657709521 b 600:118820528\nm1 600:240766699 m1b 300:768925692\nkp 300:768925692 350:150096358\nsame1 301:151075693|300:768925692 same2 false\nvs 200 777589446\no k0=80:436146324,k1=80:208948078,k2=80:862097186,k3=80:489223949,k4=80:677330554\noInner 80:208948078\no2 k0=160:454606360,k1=160:848359731,k2=160:258982375,k3=160:269903215,k4=160:755675161\no3 k0=160:454606360,k1=160:848359731,k2=0:0,k3=160:269903215,k4=160:755675161\ns0 97:975667640:x75x172x269x366x463 s1 57:541611397:x75x172x269x366x463x560x657x754x851 s2 97:827752095:x75x172x269x366x463x560x657x754x851x75x172x269\nr1 399:493099952 r2 100:910325428\nm0again 600:657709521 600:657709521\n"

fn wantArena -> String
  "r 152739374 outer 947436029 outer2 165464969\n"

fn wantUnique -> String
  "5000 5037497500\n"

fn marker -> String
  "; treapRt in place"

fn refInsert -> String
  "define tailcc %Val @prelude$2EpreludeTreeInsert$ref("

fn ! build! libs: rc/Libs dir: String name: String mode: String -> (Result (Pair String rc/Captured) String)
  (match (lk/linkEntry! (fixture name))
    ((err ds) (err (str name " links: " (rc/diagText ds))))
    ((ok m) (match (llvm/emitLlvmProgramNativeWith! m (str m.name ".main") mode)
              ((err ds) (err (str name " emits in mode " mode ": " (rc/diagText ds))))
              ((ok code)
                (let [(ll (str dir "/" name "." mode ".ll")) (exe (str dir "/" name "." mode))]
                  (match (fileWrite ll code)
                    ((err e) (err (str "cannot write " ll ": " e)))
                    ((ok _) (let [(linked (rc/sh (rc/linkCmd libs mode ll exe)))]
                              (if (!= linked.exitCode 0)
                                (err (str name " " mode " links: " linked.stderr))
                                (ok (pair code (rc/sh (rc/shellQuote exe)))))))))))))

fn ! testMode libs: rc/Libs dir: String mode: String inPlace: Bool -> Bool
  (match (build! libs dir "mapReuse" mode)
    ((err e) (do (assert false e) false))
    ((ok built)
      (let [(code (pairFirst built)) (run (pairSecond built))]
        (do (assert (= run.exitCode 0) (str mode " exits 0: " run.stderr))
            (assert (= run.stdout (want)) (str mode " prints what the persistent Map gives: every shared version keeps its contents: " run.stdout))
            (refute (stringContains? run.stderr "Sanitizer") (str mode " reads no released node and changes no shared one: " run.stderr))
            (if inPlace
              (do (assert (stringContains? code (marker)) (str mode " gives the treap writes their in-place front"))
                  (assert (stringContains? code (refInsert)) (str mode " keeps the copying insert as the reference for shared nodes")))
              (do (refute (stringContains? code (marker)) (str mode " keeps the copying treap writes"))
                  (refute (stringContains? code (refInsert)) (str mode " has no reference split"))))
            true))))

; (:m :ref MAPSET-ONE-WALK :do "a unique map's 25000 writes (10000 inserts, 10000 replaces, 5000 removes) run in place, the map record included: the mapSet and mapRemove fronts change its size and root slot, so no reset is left (MAPREUSE alone left 25000, one per record write; the copying path resets every node on the path, base fc9f98caf: resets 441834, fbip 367628)")
fn ! testUnique libs: rc/Libs dir: String -> Bool
  (match (build! libs dir "mapUnique" "asanNotrace")
    ((err e) (do (assert false e) false))
    ((ok built)
      (let [(run (pairSecond built)) (resets (rc/statOf run.stderr "resets")) (fbip (rc/statOf run.stderr "fbip"))]
        (do (assert (= run.stdout (wantUnique)) (str "asanNotrace prints the oracle for the unique map: " run.stdout))
            (refute (stringContains? run.stderr "Sanitizer") (str "the in-place writes read no released node: " run.stderr))
            (assert (<= resets 100) (str "a unique map is written in place, its record too: resets " resets ", MAPREUSE alone 25000, base 441834, in " run.stderr))
            (assert (and (>= fbip 0) (<= fbip 26000)) (str "no tree node is reset and reused for a copy: fbip " fbip ", base 367628, in " run.stderr))
            true))))

; (:m :ref GCR-ORACLE :do "a fixture whose untraced builds must print its committed golden stdout: mapAlias keeps versions of a map in a list, a schema field, a closure, a HashMap value, a pair and a map of maps while later versions change, and runs the in-place fronts; mapArena fills a map outside an arenaRun and inside it, so its fronts stay off (an in-place write there would link a heap node to an arena cell)")
fn ! testSame libs: rc/Libs dir: String name: String oracle: String head: String inPlace: Bool -> Bool
  (do (assert (stringStartsWith? oracle head) (str name " golden holds its rows: " oracle))
      (fold (fn [(acc Bool) (mode String)] -> Bool
              (match (build! libs dir name mode)
                ((err e) (do (assert false e) false))
                ((ok built)
                  (let [(code (pairFirst built)) (run (pairSecond built))]
                    (do (assert (= run.exitCode 0) (str name " " mode " exits 0: " run.stderr))
                        (assert (= run.stdout oracle) (str name " " mode " prints the golden: " run.stdout " want " oracle))
                        (refute (stringContains? run.stderr "Sanitizer") (str name " " mode " reads no released node: " run.stderr))
                        (if inPlace
                          (assert (stringContains? code (marker)) (str name " " mode " runs the in-place fronts"))
                          (refute (stringContains? code (marker)) (str name " " mode " opens an arena, so it keeps the copying treap writes")))
                        acc)))))
            true (list "notrace" "asanNotrace")))

fn ! clean dir: String -> Bool
  (let [(names (resultOr (dirList dir) (list)))]
    (do (fold (fn [(acc Bool) (n String)] -> Bool (and (ok? (pathRemove (str dir "/" n))) acc)) true names)
        (ok? (pathRemove dir))))

fn ! runTests -> Bool
  (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/mapReuseTest." (procSelf) "." (monotonicNs)))
        (made (dirCreate dir))]
    (do (assert (ok? made) "work directory created")
        (match (rc/runtimes!)
          ((err e) (assert false (str "runtimes: " e)))
          ((ok libs) (do (assert (testMode libs dir "notrace" true) "untraced RC build")
                         (assert (testMode libs dir "asanNotrace" true) "untraced RC build under ASan")
                         (assert (testUnique libs dir) "untraced RC writes a unique map in place")
                         (assert (testSame libs dir "mapAlias" (wantAlias) "m0 " true) "aliased versions keep their contents under untraced RC")
                         (assert (testSame libs dir "mapArena" (wantArena) "r " false) "a module with an arena keeps the copying treap writes"))))
        (assert (clean dir) "work directory removed")
        true))
