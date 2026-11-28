(module asl-compiler/tests/closureMemoTest
  :x [runTests]
  :i [(asl-compiler/checkCache :a cc) (asl-tools/fleet/run :a fr)])

fn oldNs -> Int64
  1700000000000000000

fn depSrc n: String -> String
  (str "(module dep :x [value] :i [])\n\nfn value -> Int64\n  " n "\n")

fn mainSrc -> String
  "(module main :x [answer] :i [(dep :a d)])\n\nfn answer -> Int64\n  (+ (d/value) 1)\n"

fn badSrc -> String
  "(module bad :x [f] :i [(dep :a d)])\n\nfn f -> Int64\n  (undefinedThing (d/value))\n"

fn otherSrc name: String -> String
  (str "(module " name " :x [] :i [])\n\nfn nothing -> Int64\n  0\n")

fn ! age! path: String -> Bool
  (ok? (fileUtime path (oldNs)))

fn ! put! path: String text: String -> Bool
  (and (ok? (fileWrite path text)) (age! path))

fn ! pathsOf m: cc/ClosureMemo -> String
  (match m.paths ((none) "none") ((some l) (stringJoin l ",")))

fn ! truth! work: String real: String -> String
  (pathsOf (cc/closureMemoCore! (str work "/emptyMemo" (stringFromInt64 (nowNs))) "tool1" real))

fn ! digestTruth! work: String real: String -> String
  (let [(m (cc/closureMemoCore! (str work "/emptyMemo" (stringFromInt64 (nowNs))) "tool1" real))] m.digest)

fn ! step! work: String memo: String real: String want: String label: String -> Bool
  (let [(m (cc/closureMemoCore! memo "tool1" real))
        (truth (truth! work real))]
    (do (assert (= m.state want) (str label ": memo state " m.state ", want " want))
        (assert (= (pathsOf m) truth) (str label ": memo paths equal the uncached closure"))
        (assert (= m.digest (digestTruth! work real)) (str label ": memo digest equals the uncached one"))
        true))

fn ! testMemo work: String -> Bool
  (let [(tree (str work "/tree"))
        (memo (str work "/memo"))
        (entry (str tree "/main.asl"))
        (dep (str tree "/dep.asl"))
        (other (str tree "/other.asl"))
        (made (dirCreate tree))
        (w1 (put! (str tree "/.asl.config.asn") "(:aslConfig :workspace \"mf\")\n"))
        (w2 (put! entry (mainSrc)))
        (w3 (put! dep (depSrc "41")))
        (w4 (put! other (otherSrc "other")))
        (w5 (put! (str tree "/bad.asl") (badSrc)))]
    (do (assert (and (ok? made) (and w1 (and w2 (and w3 (and w4 w5))))) "fixture tree written with old mtimes")
        (assert (step! work memo entry "miss" "first run") "first run misses and stores")
        (assert (step! work memo entry "hit" "second run") "second unchanged run hits")
        (assert (= (cc/closureMemoCore! memo "tool2" entry).state "miss") "a changed toolchain id misses")
        (assert (= (cc/closureMemoCore! memo "tool1" entry).state "hit") "and the first id still hits")
        (assert (step! work memo (str tree "/bad.asl") "miss" "bad first") "type-error entry: first run misses")
        (assert (step! work memo (str tree "/bad.asl") "hit" "bad second") "type-error entry: hit gives the same closure as miss")
        (assert (put! dep (depSrc "42")) "imported module edited, same size, mtime put back")
        (assert (step! work memo entry "miss" "dep edit") "an imported module edit with equal size and mtime misses")
        (assert (step! work memo entry "hit" "after dep edit") "the recomputed closure is stored and hits again")
        (assert (put! (str tree "/dep2.asl") (depSrc "7")) "duplicate module file added")
        (assert (step! work memo entry "miss" "duplicate") "a new file declaring an imported module name misses")
        (assert (ok? (pathRemove (str tree "/dep2.asl"))) "duplicate removed")
        (assert (step! work memo entry "miss" "duplicate removed") "removing the duplicate is a tree change: misses")
        (assert (step! work memo entry "hit" "duplicate removed stored") "and then hits")
        (assert (ok? (fileWrite other (otherSrc "oth"))) "non-closure header renamed, size and mtime changed")
        (assert (step! work memo entry "miss" "header rename") "a header rename outside the closure misses")
        (assert (age! other) "renamed file aged")
        (assert (step! work memo entry "miss" "header rename aged") "the aged rename is stored by a miss")
        (assert (step! work memo entry "hit" "header rename stored") "then hits")
        (assert (ok? (pathRemove other)) "non-closure file deleted")
        (assert (step! work memo entry "miss" "delete") "a deleted file outside the closure misses")
        (assert (step! work memo entry "hit" "delete stored") "then hits")
        (assert (put! (str tree "/.asl.config.asn") "(:aslConfig :workspace \"mg\")\n") "config edited, same size, mtime put back")
        (assert (step! work memo entry "miss" "config") "a changed config file misses")
        (assert (ok? (fileWrite dep (depSrc "43"))) "dep rewritten just now")
        (assert (step! work memo entry "miss" "racy first") "a fresh mtime misses")
        (assert (step! work memo entry "miss" "racy second") "and is not stored while its mtime is racy")
        true))

fn ! testSession work: String -> Bool
  (let [(tree (str work "/treeS"))
        (memo (str work "/memoS"))
        (entry (str tree "/main.asl"))
        (dep (str tree "/dep.asl"))
        (made (dirCreate tree))
        (w1 (put! (str tree "/.asl.config.asn") "(:aslConfig :workspace \"ms\")\n"))
        (w2 (put! entry (mainSrc)))
        (w3 (put! dep (depSrc "41")))
        (a (cc/closureMemoWith! memo "tool1" entry))
        (b (cc/closureMemoWith! memo "tool1" entry))
        (w4 (put! dep (depSrc "42")))
        (c (cc/closureMemoWith! memo "tool1" entry))
        (d (cc/closureMemoWith! memo "tool1" entry))]
    (do (assert (and (ok? made) (and w1 (and w2 (and w3 w4)))) "session fixture written")
        (assert (= a.state "miss") "the first call of a run computes")
        (assert (and (= b.state "hit") (and (= b.digest a.digest) (= (pathsOf b) (pathsOf a)))) "the second call of the same run reuses it with the same digest")
        (assert (= c.state "miss") "an edit inside the session window is seen: the session re-hashes the closure")
        (assert (not (= c.digest a.digest)) "and its digest differs")
        (assert (and (= d.state "hit") (= d.digest c.digest)) "and the unchanged recomputed closure then hits again")
        true))

fn ! testDotDir work: String -> Bool
  (let [(tree (str work "/treeD"))
        (memo (str work "/memoD"))
        (hid (str tree "/.hid"))
        (entry (str hid "/main.asl"))
        (made (dirCreate hid))
        (w1 (put! (str tree "/.asl.config.asn") "(:aslConfig :workspace \"md\")\n"))
        (w2 (put! (str tree "/dep.asl") (depSrc "41")))
        (w3 (put! entry (mainSrc)))
        (a (cc/closureMemoCore! memo "tool1" entry))
        (b (cc/closureMemoCore! memo "tool1" entry))]
    (do (assert (and (ok? made) (and w1 (and w2 w3))) "dot-dir fixture written")
        (assert (some? a.paths) "the entry under a dot dir still has a closure")
        (assert (and (= a.state "miss") (= b.state "miss")) "a closure under a dot dir the index never walks is never memoized")
        true))

fn ! runTests -> Bool
  (let [(made (fr/shellOut "d=$(mktemp -d) && cd \"$d\" && pwd -P" 10000))
        (work (stringTrim (resultOr made "")))]
    (do (assert (and (ok? made) (not (stringEmpty? work))) "mktemp -d makes a work directory")
        (assert (testMemo work) "testMemo")
        (assert (testSession work) "testSession")
        (assert (testDotDir work) "testDotDir")
        (assert (ok? (fr/shellOut (str "rm -rf '" work "'") 10000)) "work directory removed")
        true))