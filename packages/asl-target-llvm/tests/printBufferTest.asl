(module asl-target-llvm/tests/printBufferTest
  :x [runTests]
  :i [(asl-ir/link :a lk)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/tests/rcTest :a rc)])

fn fixture -> String
  "asl/packages/asl-target-llvm/tests/fixtures/printBuffer/printBuffer.asl"

fn counterSource -> String
  "asl/packages/asl-target-llvm/tests/fixtures/printBuffer/writeCount.c"

fn lockPath -> String
  "asl/packages/asl-target-llvm/tests/fixtures/printBuffer/printBuffer.lock.asn"

fn darwin? -> Bool
  (stringContains? (resultOr (fileReadString "/System/Library/CoreServices/SystemVersion.plist") "") "macOS")

fn ! build! libs: rc/Libs dir: String -> (Result String String)
  (match (lk/linkEntry! (fixture))
    ((err ds) (err (str "fixture links: " (rc/diagText ds))))
    ((ok m) (match (llvm/emitLlvmProgramNativeWith! m (str m.name ".main") "notrace")
              ((err ds) (err (str "fixture emits: " (rc/diagText ds))))
              ((ok code)
                (let [(ll (str dir "/printBuffer.ll")) (exe (str dir "/printBuffer"))]
                  (match (fileWrite ll code)
                    ((err e) (err (str "cannot write " ll ": " e)))
                    ((ok _) (let [(linked (rc/sh (rc/linkCmd libs "notrace" ll exe)))]
                              (if (!= linked.exitCode 0) (err (str "fixture links: " linked.stderr)) (ok exe))))))))))

fn ! counter! dir: String -> (Result String String)
  (let [(lib (str dir "/writeCount.so"))
        (flags (if (darwin?) "-dynamiclib" "-shared -fPIC"))
        (built (rc/sh (str "cc " flags " -o " (rc/shellQuote lib) " " (counterSource) (if (darwin?) "" " -ldl"))))]
    (if (= built.exitCode 0) (ok lib) (err (str "write counter builds: " built.stderr))))

; (:m :ref PRINT-BUFFERED :do "rc/sh sets ASL_RC_STATS for the RC suites; the fixture drops it so its stderr carries only what the program wrote, and the preload variable is set by env itself, since macOS strips DYLD_ variables when it starts a system binary such as env or script")
fn preload lib: String -> String
  (str "env -u ASL_RC_STATS " (if (darwin?) "DYLD_INSERT_LIBRARIES=" "LD_PRELOAD=") (rc/shellQuote lib))

fn indexOf text: String part: String -> Int64
  (optionOr (stringIndexOf text part) -1)

; (:m :ref PRINT-BUFFERED :do "stdout and stderr on one pipe: every eprintln comes out after the stdout text printed before it, and the unterminated last print still reaches the pipe at exit")
fn ! testOrder exe: String -> Bool
  (let [(run (rc/sh (str exe " mix 2>&1")))]
    (do (assert (= run.exitCode 0) (str "mix exits 0: " run.stderr))
        (assert (= run.stdout "out1\nerr1\nout2 end\nerr2\ntail") (str "stdout and stderr keep the order of the calls: " run.stdout))
        true))

; (:m :ref PRINT-BUFFERED :do "a trap and an err returned from main exit 1 through rterr: the buffered text, including an unterminated print, is written before the error text and is not lost")
fn ! testFailure exe: String mode: String code: String -> Bool
  (let [(run (rc/sh (str exe " " mode " 2>&1")))
        (head (str "before " mode "\npartial"))
        (at (indexOf run.stdout head))
        (errAt (indexOf run.stdout code))]
    (do (assert (!= run.exitCode 0) (str mode " exits non-zero: " run.stdout))
        (assert (= at 0) (str mode " writes the buffered stdout first: " run.stdout))
        (assert (> errAt at) (str mode " writes " code " after the buffered stdout: " run.stdout))
        true))

; (:m :ref PRINT-BUFFERED :do "procExecv replaces the process: text printed before it is written first and not dropped with the old image")
fn ! testExec exe: String -> Bool
  (let [(run (rc/sh (str exe " exec")))]
    (do (assert (= run.exitCode 0) (str "exec exits 0: " run.stderr))
        (assert (= run.stdout "before exec child\n") (str "the text printed before exec comes first: " run.stdout))
        true))

; (:m :ref PRINT-BUFFERED :do "an unterminated prompt reaches a pipe before the program blocks reading stdin: the driver reads the 8 prompt bytes before it writes the answer, so without the flush both sides wait until the run bound kills the driver")
fn ! testPrompt exe: String dir: String -> Bool
  (let [(fin (rc/shellQuote (str dir "/in"))) (fout (rc/shellQuote (str dir "/out")))
        (script (str "mkfifo " fin " " fout "; " exe " prompt < " fin " > " fout " & exec 3>" fin " 4<" fout
                     "; p=$(dd bs=1 count=8 <&4 2>/dev/null); echo answer >&3; exec 3>&-; rest=$(cat <&4); wait; printf '%s|%s' \"$p\" \"$rest\""))
        (run (rc/sh script))]
    (do (assert (= run.stdout "prompt> |got answer") (str "the prompt is out before the read and the answer comes back: " run.stdout " " run.stderr))
        true))

; (:m :ref PRINT-BUFFERED :do "a print larger than the buffer goes out whole and in order with the text around it")
fn ! testBig exe: String -> Bool
  (let [(run (rc/sh (str exe " big 200000")))]
    (do (assert (= run.exitCode 0) (str "big exits 0: " run.stderr))
        (assert (= (stringLength run.stdout) 200002) (str "200000 bytes and the line end arrive: " (stringLength run.stdout)))
        (assert (stringEndsWith? run.stdout "x|\n") "the line end follows the large print")
        true))

; (:m :ref PRINT-BUFFERED :do "write(2) calls on fd 1, counted by a preloaded wrapper: 1e4 printlns to a file take one write per 64 KiB (2 for 98890 bytes; 10001 before the change, 2026-12-01), while on a terminal (a pty from script) each line still goes out as it ends")
fn ! testWrites exe: String lib: String dir: String -> Bool
  (let [(out (str dir "/lines.out"))
        (file (rc/sh (str (preload lib) " " exe " lines 10000 > " (rc/shellQuote out))))
        (fileWrites (rc/statOf file.stderr "writes1"))
        (size (match (fileSize out) ((ok s) s) ((err _) -1)))
        (ptyCmd (if (darwin?) (str "script -q /dev/null " (preload lib) " " exe " lines 3")
                              (str "script -qc " (rc/shellQuote (str (preload lib) " " exe " lines 3")) " /dev/null")))
        (pty (rc/sh ptyCmd))
        (ptyWrites (rc/statOf pty.stdout "writes1"))
        (maxWrites (rc/statOf (resultOr (fileReadString (lockPath)) "") "maxWrites1e4"))]
    (do (assert (= file.exitCode 0) (str "lines 1e4 exits 0: " file.stderr))
        (assert (= size 98890) (str "1e4 lines arrive whole: " size " bytes"))
        (assert (> maxWrites 0) "the lock row carries :maxWrites1e4")
        (assert (and (> fileWrites 0) (<= fileWrites maxWrites)) (str "1e4 printlns to a file take at most " maxWrites " writes on fd 1, took " fileWrites ": " file.stderr))
        (assert (stringContains? pty.stdout "line 2") (str "the pty run prints its lines: " pty.stdout))
        (assert (= ptyWrites 3) (str "on a terminal each of 3 lines is written as it ends, writes " ptyWrites ": " pty.stdout))
        true))

fn ! clean dir: String -> Bool
  (let [(names (resultOr (dirList dir) (list)))]
    (do (fold (fn [(acc Bool) (n String)] -> Bool (and (ok? (pathRemove (str dir "/" n))) acc)) true names)
        (ok? (pathRemove dir))))

fn ! runTests -> Bool
  (let [(dir (str (optionOr (envGet "TMPDIR") "/tmp") "/printBufferTest." (procSelf) "." (monotonicNs)))
        (made (dirCreate dir))]
    (do (assert (ok? made) "work directory created")
        (match (rc/runtimes!)
          ((err e) (assert false (str "runtimes: " e)))
          ((ok libs) (match (build! libs dir)
                       ((err e) (assert false e))
                       ((ok built) (let [(exe (str "env -u ASL_RC_STATS " (rc/shellQuote built)))]
                                     (do (assert (testOrder exe) "stdout and stderr interleave in call order")
                                         (assert (testFailure exe "trap" "E_FIXTURE") "a trap writes the buffered stdout first")
                                         (assert (testFailure exe "err" "fixture err") "an err from main writes the buffered stdout first")
                                         (assert (testExec exe) "exec writes the buffered stdout first")
                                         (assert (testPrompt exe dir) "a read of stdin writes the buffered stdout first")
                                         (assert (testBig exe) "a print over the buffer size arrives whole")
                                         (match (counter! dir)
                                           ((err e) (assert false e))
                                           ((ok lib) (assert (testWrites (rc/shellQuote built) lib dir) "stdout writes are batched off a terminal")))))))))
        (assert (clean dir) "work directory removed")
        true))
