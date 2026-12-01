(module asl-forms/tests/readRootsTest :x [runTests] :i [(asl-forms/kernel :a k) (asl-forms/ops :a ops) (asl-forms/gate :a g)])

; (:m :ref EDIT-TEXT-FILE :do "a workspace whose .asl/readRoots.asn names a sibling directory reads from it through :read, :oldFile and :contentFile while every write there stays refused; a sibling the row does not name is refused with a message that names the row")
fn scratchDir! tag: String -> String
  (let [(made (str (optionOr (envGet "TMPDIR") "/tmp/") tag "_" (stringFromInt64 (mod (nowNs) 1000000000))))]
    (do (resultOr (dirCreate made) ()) (resultOr (realPath made) made)))

fn line! root: String form: String -> String
  (stringJoin (ops/runStep! root 1 form).lines "\n")

fn testReadRoots! -> Bool
  (let [(base (scratchDir! "aslReadRoots"))
        (ws (k/joinPath base "ws"))
        (scratch (k/joinPath base "scratch"))
        (other (k/joinPath base "other"))
        (seeded (and (ok? (dirCreate ws)) (ok? (dirCreate (k/joinPath ws ".asl"))) (ok? (dirCreate (k/joinPath ws ".asl/vfs")))
                     (ok? (dirCreate scratch)) (ok? (dirCreate other))
                     (ok? (fileWrite (k/joinPath ws ".asl/readRoots.asn") (str "(:readRoots \"" scratch "\")\n")))
                     (ok? (fileWrite (k/joinPath scratch "note.txt") "scratch body\n"))
                     (ok? (fileWrite (k/joinPath scratch "old.txt") "needle \"q\" (x)"))
                     (ok? (fileWrite (k/joinPath other "no.txt") "other body\n"))
                     (ok? (fileWrite (k/joinPath ws "f.txt") "a needle \"q\" (x) b\n"))))
        (rd (line! ws (str "(:read :file \"" (k/joinPath scratch "note.txt") "\")")))
        (rdOther (line! ws (str "(:read :file \"" (k/joinPath other "no.txt") "\")")))
        (ed (line! ws (str "(:edit :file \"f.txt\" :oldFile \"" (k/joinPath scratch "old.txt") "\" :new \"Z\")")))
        (wr (line! ws (str "(:write :file \"" (k/joinPath scratch "out.txt") "\" :content \"x\")")))
        (cf (line! ws (str "(:write :file \"g.txt\" :contentFile \"" (k/joinPath scratch "note.txt") "\")")))
        (cfOther (line! ws (str "(:write :file \"h.txt\" :contentFile \"" (k/joinPath other "no.txt") "\")")))
        (clean (g/runArgv! (list "rm" "-rf" base) (none) (none) 5000 0))]
    (do
      (assert seeded "fixture written")
      (assert (stringContains? rd "scratch body") "a file under a named read-only root reads")
      (assert (stringContains? rdOther "ERR_BOUNDARY_VIOLATION") "a sibling the row does not name is refused")
      (assert (stringContains? rdOther "readRoots.asn") "the refusal names the config row")
      (assert (and (stringContains? ed ":status \"ok\"") (not (stringContains? ed "error-code"))) ":oldFile from a read-only root edits")
      (assert (stringContains? wr "ERR_BOUNDARY_VIOLATION") "a write into a read-only root is refused")
      (assert (not (fileExists? (k/joinPath scratch "out.txt"))) "the refused write left no file")
      (assert (and (stringContains? cf ":status \"ok\"") (not (stringContains? cf "error-code"))) ":contentFile from a read-only root writes inside the workspace")
      (assert (stringContains? cfOther "ERR_TEXT_FILE") ":contentFile outside every root is refused")
      (assert (= clean.code 0) "scratch removed")
      true))

fn runTests -> Bool
  (testReadRoots!)
