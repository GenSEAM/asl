(module asl-forms/tests/editStaleStageTest
  :x [runTests]
  :i [(asl-forms/kernel :a k) (asl-forms/vfs :a v) (asl-forms/edit :a e) (asl-proc/jobPool :a jp)])

; (:m :ref EDIT-STALE-STAGE :do "the checker stub refuses any text holding TYPEERR so a flush is rejected while its stage stays; the edit that follows must say it searched the staged text")
fn stub -> e/Checkers
  (e/Checkers :aslCheck (fn [(p String) (after String) (before (Option String))] -> e/SyntaxResult
                          (if (stringContains? after "TYPEERR")
                            (e/SyntaxResult :status "error" :message (str p ":7:3: ERR_TYPE_MISMATCH argument expected Int64") :before "" :host "")
                            (e/SyntaxResult :status "ok" :message "" :before "" :host "")))
              :foreignCheck (fn [(p String) (c String)] -> e/SyntaxResult (e/SyntaxResult :status "skipped" :message "" :before "" :host "")))

fn goodText -> String
  "(module m :x [f])\n\nfn f n: Int64 -> Int64\n  (+ n 1)\n"

fn ! joined out: k/EditOutcome -> String
  (stringJoin out.lines "\n")

fn ! kwOf file: String old: String new: String -> (Map String String)
  (mapSet (mapSet (mapSet (mapEmpty) "file" file) "old" old) "new" new)

fn ! runTests -> Bool
  (let [(made (jp/runOne (jp/job (list "mktemp" "-d") "." (jp/childEnv (list)))))
        (rawDir (stringReplace made.out "\n" ""))
        (dir (match (realPath rawDir) ((ok r) r) ((err _) rawDir)))
        (vdir (str dir "/.asl/vfs"))
        (t (str dir "/stale.asl"))
        (_ (dirCreate vdir))
        (_ (fileWrite (str dir "/manifest.asn") "(:package stale)\n"))
        (_ (fileWrite t (goodText)))
        (vs (v/vfsAt dir vdir "editStaleStageTest"))
        (_ (v/stage! vs t "(module m :x [f])\n\nfn f n: Int64 -> Int64\n  (+ n 2) ;TYPEERR\n"))
        (flushed (e/flushCheckedStep! vs (stub) (list) 1 (mapSet (mapEmpty) "file" t) (list)))
        (fl (joined flushed))
        (miss (e/editStep! vs (stub) (list) 2 (kwOf t "(+ n 1)" "(+ n 3)") (list)))
        (ml (joined miss))
        (dropped (e/discardStep! vs (list) 3 (mapSet (mapEmpty) "file" t) (list)))
        (nothing (e/flushStep! vs (list) 7 (mapSet (mapEmpty) "file" t) (list)))
        (nl (joined nothing))
        (again (e/editStep! vs (stub) (list) 4 (kwOf t "(+ n 1)" "(+ n 3)") (list)))
        (al (joined again))
        (_ (e/discardStep! vs (list) 6 (mapSet (mapEmpty) "file" t) (list)))
        (cold (e/editStep! vs (stub) (list) 5 (kwOf t "(+ n 9)" "(+ n 3)") (list)))
        (cl (joined cold))]
    (do (assert (= made.exit 0) "mktemp -d makes a workspace directory")
        (assert (= flushed.errCount 1) (str "the flush of the bad stage is rejected: " fl))
        (assert (stringContains? fl ":stageKept true") (str "the rejected flush says the stage is kept: " fl))
        (assert (= miss.errCount 1) (str "an edit of disk-only text misses the kept stage: " ml))
        (assert (and (stringContains? ml "ERR_NO_MATCH") (stringContains? ml ":searched \"staged\"") (stringContains? ml "staged text")) (str "the miss says it searched the staged text: " ml))
        (assert (= dropped.errCount 0) "discard drops the stage")
        (assert (and (= nothing.errCount 1) (stringContains? nl "No staged modification") (not (stringContains? nl ":stageKept")) (stringContains? nl "nothing is staged for this path: send (:edit)")) (str "a flush with nothing staged does not claim a kept stage: " nl))
        (assert (= again.errCount 0) (str "after the discard the same edit matches the disk text: " al))
        (assert (= cold.errCount 1) "an edit that misses the disk text is still ERR_NO_MATCH")
        (assert (and (stringContains? cl "ERR_NO_MATCH") (not (stringContains? cl ":searched"))) (str "a miss with no stage does not claim a staged search: " cl))
        (assert (= (resultOr (fileReadString t) "") (goodText)) "the disk file was never written")
        (assert (= (jp/runOne (jp/job (list "rm" "-rf" dir) "." (jp/childEnv (list)))).exit 0) "workspace removed")
        true))
