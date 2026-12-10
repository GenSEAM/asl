(module asl-target-llvm/tests/windowsSysGateTest
  :x [runTests]
  :i [(asl-ir/link :a lk)
      (asl-ir/types :a irTy)
      (asl-target-llvm :a llvm)
      (asl-target-llvm/winSysIr :a winIr)
      (asl-tools/fleet/run :a fr)])

fn ! sh cmd: String -> fr/Done
  (fr/runOneLimited (fr/job (list "sh" "-c" cmd) "." (fr/childEnv (list))) (fr/limits 120 16))

fn ! clang -> String
  (let [(w (sh "command -v clang"))]
    (if (= w.exit 0) (stringTrim w.out) "clang"))

fn assertContains text: String needle: String label: String -> Bool
  (do (assert (stringContains? text needle) (str label ": expected " needle))
      true)

fn assertAbsent text: String needle: String label: String -> Bool
  (do (assert (not (stringContains? text needle)) (str label ": forbidden POSIX symbol " needle " leaked"))
      true)

fn ! compileCoffObj! work: String name: String ir: String -> Bool
  (let [(llPath (str work "/" name ".ll"))
        (objPath (str work "/" name ".obj"))]
    (assert (ok? (fileWrite llPath ir)) (str "write " name ".ll"))
    (let [(c (sh (str (clang) " -target x86_64-pc-windows-msvc -Wno-override-module -O2 -c " llPath " -o " objPath)))]
      (assert (= c.exit 0) (str "clang compiles " name ".ll to x86_64-pc-windows-msvc COFF .obj: " c.out))
      (match (fileReadBytes objPath)
        ((err e) (do (assert false (str "read " name ".obj: " e)) false))
        ((ok b)
          (do (assert (>= (bytesLength b) 20) (str name ".obj has >= 20 byte COFF header"))
              (assert (and (= (bytesGet b 0) 100) (= (bytesGet b 1) 134))
                (str name ".obj has IMAGE_FILE_MACHINE_AMD64 magic 0x64 0x86"))
              true)))))

fn fullFixtureSource -> String
  (stringJoin (list
    "(module winFullFixture :x [main] :i [])"
    "fn ! main -> Int64"
    "  (let [(t0 (nowNs))"
    "        (m0 (monotonicNs))"
    "        (_ (sleepMs 0))"
    "        (parts (stringSplit \"a,b,c\" \",\"))"
    "        (mapped (parMap (fn [(x Int64)] -> Int64 (+ x 1)) (list 1 2 3) 2))"
    "        (folded (parFold (fn [(a Int64) (x Int64)] -> Int64 (+ a x)) (fn [(a Int64) (b Int64)] -> Int64 (+ a b)) 0 mapped 2))"
    "        (w1 (fileWrite \"a.txt\" \"hi\"))"
    "        (w2 (fileCreateExclusive \"b.txt\" \"hi\"))"
    "        (w3 (fileAppend \"a.txt\" (stringToBytes \"!\")))"
    "        (r1 (fileReadString \"a.txt\"))"
    "        (r2 (fileReadBytes \"a.txt\"))"
    "        (r3 (fileReadRange \"a.txt\" 0 2))"
    "        (st1 (fileStat \"a.txt\"))"
    "        (st2 (fileLstat \"a.txt\"))"
    "        (dl (dirList \".\"))"
    "        (dc (dirCreate \"sub/dir\"))"
    "        (rn (pathRename \"a.txt\" \"c.txt\"))"
    "        (rm (pathRemove \"c.txt\"))"
    "        (rp (realPath \".\"))"
    "        (ut (fileUtime \"b.txt\" t0))"
    "        (ch (fileChmod \"b.txt\" 420))"
    "        (fs (fileFsync \"b.txt\"))"
    "        (lk (fileLock \"b.txt\" true))"
    "        (lw1 (fileLockWait \"b.txt\"))"
    "        (lw2 (fileLockWait \"b.txt\" 10))"
    "        (lw3 (fileLockWait \"b.txt\" true 10))"
    "        (la (fileLockAt \".\" \"b.txt\" true))"
    "        (ra (fileReadAt \".\" \"b.txt\"))"
    "        (wa (fileWriteAt \".\" \"b.txt\" \"ok\"))"
    "        (rl (fileReadlink \"b.txt\"))"
    "        (sl (pathSymlink \"b.txt\" \"l.txt\"))"
    "        (eg (envGet \"PATH\"))"
    "        (el (envList))"
    "        (hd (getHomeDir))"
    "        (fr (fdRead 0 16))"
    "        (fw (fdWrite 1 \"x\"))"
    "        (fc (fdClose 3))"
    "        (fn1 (fdNonBlocking 3 true))"
    "        (fp (fdPoll (list (pair 0 1)) 0))"
    "        (cc (cpuCount))"
    "        (pi (platformInfo))"
    "        (ld (localDate))"
    "        (ps (procSelf))"
    "        (pa (procAlive? ps))"
    "        (pk (procKill ps \"TERM\"))"
    "        (pe (procExePath))"
    "        (pr (processRun \"echo hi\"))"
    "        (sp (processSpawn \"echo hi\"))"
    "        (pw (processWait 1 100))"
    "        (sv (procSpawnv (list \"cmd.exe\" \"/c\" \"echo hi\") (some \".\") (some (list \"A=1\"))))"
    "        (wp (procWaitPid ps true))"
    "        (wa2 (procWaitAny (list ps) 0))"
    "        (pp (procPoll (list (pair 0 1)) (list ps) 0))"
    "        (ru (procRusage))"
    "        (px (procExecv (list \"cmd.exe\") (none)))"
    "        (tl (tcpListen 0))"
    "        (tc (tcpConnect 80))"
    "        (sa (sockAccept 1))"
    "        (sp2 (sockLocalPort 1))"
    "        (ul (unixListen \"s\"))"
    "        (uc (unixConnect \"s\"))"
    "        (up (unixSocketPair))"
    "        (sf (sockSendFd 1 2))"
    "        (rf (sockRecvFd 1))]"
    "    (do (println (str \"ok \" (+ folded (- m0 m0))))"
    "        (assert (> (listLength parts) 0) \"split\")"
    "        0))"
  ) "\n")

fn minimalFileFixtureSource -> String
  (stringJoin (list
    "(module winMinFixture :x [main] :i [])"
    "fn ! main -> Int64"
    "  (match (fileReadString \"a.txt\")"
    "    ((ok s) (do (println s) 0))"
    "    ((err _) 1))"
  ) "\n")

fn forbiddenPosixDecls -> (List String)
  (list
    "@mmap(" "@munmap(" "@fork(" "@pipe(" "@waitpid(" "@posix_spawn"
    "@kqueue(" "@signalfd(" "@openat(" "@fstatat(" "@opendir(" "@readdir("
    "@clock_gettime(" "@nanosleep(" "@usleep(" "@sysconf(" "@uname("
    "@localtime_r(" "@realpath(" "@kill(" "@getpid(" "@flock(" "@fcntl("
    "@poll(" "@accept4(" "@socketpair(" "@sendmsg(" "@recvmsg("
    "declare i64 @write(" "declare i32 @isatty(" "declare i32 @unsetenv("
    "declare ptr @memmem(" "declare ptr @getcwd(" "declare i32 @dprintf("
    "call i32 @setjmp(")

fn assertNoPosixLeaks ir: String label: String -> Bool
  (fold (fn [(acc Bool) (needle String)] -> Bool (and acc (assertAbsent ir needle label)))
        true (forbiddenPosixDecls))

fn ! runTests -> Bool
  (let [(made (sh "mktemp -d"))]
    (assert (= made.exit 0) "mktemp -d creates Windows sys gate workspace")
    (let [(work (stringTrim made.out))
          (fullPath (str work "/full.asl"))
          (minPath (str work "/min.asl"))]
      (assert (ok? (fileWrite fullPath (fullFixtureSource))) "write full Windows fixture")
      (assert (ok? (fileWrite minPath (minimalFileFixtureSource))) "write minimal file Windows fixture")
      (compileCoffObj! work "winSysIrAll" (winIr/allHelperLlvm))
      (match (lk/linkEntry! fullPath)
        ((err ds) (do (assert false (str "link full fixture failed: " (listLength ds))) false))
        ((ok fullMod)
          (let [(r0 (llvm/emitLlvmProgramNativeFor! fullMod (str fullMod.name ".main") "0" "windows-x86_64"))
                (rNt (llvm/emitLlvmProgramNativeFor! fullMod (str fullMod.name ".main") "notrace" "windows-x86_64"))]
            (let [(errMsg (fn [(r (Result String (List irTy/IrDiag)))] -> String
                            (match r
                              ((ok _) "")
                              ((err ds) (stringJoin (map (fn [(d irTy/IrDiag)] -> String (str d.code ": " d.message)) ds) " | ")))))]
              (assert (ok? r0) (str "emit full fixture windows-x86_64 mode 0: " (errMsg r0)))
              (assert (ok? rNt) (str "emit full fixture windows-x86_64 mode notrace: " (errMsg rNt))))
            (let [(ir0 (resultOr r0 ""))
                  (irNt (resultOr rNt ""))]
              (assertNoPosixLeaks ir0 "full mode 0")
              (assertNoPosixLeaks irNt "full mode notrace")
              (assertContains ir0 "@_open(" "full mode 0")
              (assertContains ir0 "@_read(" "full mode 0")
              (assertContains ir0 "@_write(" "full mode 0")
              (assertContains ir0 "@_stat64(" "full mode 0")
              (assertContains ir0 "@FindFirstFileA(" "full mode 0")
              (assertContains ir0 "@MoveFileExA(" "full mode 0")
              (assertContains ir0 "@CreateProcessA(" "full mode 0")
              (assertContains ir0 "@WaitForSingleObject(" "full mode 0")
              (assertContains ir0 "@GetSystemTimePreciseAsFileTime(" "full mode 0")
              (assertContains ir0 "@QueryPerformanceCounter(" "full mode 0")
              (assertContains ir0 "@GetSystemInfo(" "full mode 0")
              (assertContains ir0 "@WSAStartup(" "full mode 0")
              (assertContains ir0 "@recv(" "full mode 0")
              (assertContains ir0 "@send(" "full mode 0")
              (assertContains ir0 "4611686018427387904" "full mode 0 bit-62 Winsock fd tag")
              (assertContains ir0 "9223372036854775807" "full mode 0 sockAccept/sockLocalPort accepts tagged socket")
              (assertContains ir0 "@_setjmp(" "full mode 0")
              (assertContains ir0 "define internal ptr @memmem(" "full mode 0")
              (assertContains ir0 "define internal i64 @write(" "full mode 0")
              (assertContains ir0 "define internal i32 @isatty(" "full mode 0")
              (assertContains ir0 "define internal i32 @unsetenv(" "full mode 0")
              (compileCoffObj! work "fullMode0" ir0)
              (compileCoffObj! work "fullNotrace" irNt)
              (match (lk/linkEntry! minPath)
                ((err ds2) (do (assert false (str "link minimal fixture failed: " (listLength ds2))) false))
                ((ok minMod)
                  (let [(rMin (llvm/emitLlvmProgramNativeFor! minMod (str minMod.name ".main") "notrace" "windows-x86_64"))]
                    (assert (ok? rMin) "emit minimal file fixture windows-x86_64")
                    (let [(irMin (resultOr rMin ""))]
                      (assertNoPosixLeaks irMin "minimal file")
                      (assertContains irMin "@_open(" "minimal file")
                      (assertAbsent irMin "@WSAStartup(" "minimal file prunes unused Winsock2")
                      (assertAbsent irMin "@recv(" "minimal file prunes unused recv")
                      (assertAbsent irMin "@send(" "minimal file prunes unused send")
                      (assertAbsent irMin "@CreateProcessA(" "minimal file prunes unused CreateProcessA")
                      (compileCoffObj! work "minFile" irMin)
                      (assert (= (sh (str "rm -rf " work)).exit 0) "cleanup temp workspace")
                      true))))))))))
