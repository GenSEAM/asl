---
name: fleet
description: "Usage guide for the bounded process runner and the base-versus-head compare in asl/tools/fleet and tools/fleet. Use when a task must run a command with a timeout and a process limit, rerun suites against a base, or start any child process from ASL."
---

# fleet

## Use

Usage guide for the bounded process runner and the base-versus-head compare in asl/tools/fleet and tools/fleet. Use when a task must run a command with a timeout and a process limit, rerun suites against a base, or start any child process from ASL.

## Prefer

- Start every child process through asl/tools/fleet/run.asl, or through bounded.asl for a one-line rerun: bin/asl run asl/tools/fleet/bounded.asl SECS -- CMD ARGV. Instead of: A bare timeout, a perl alarm or a self-spawn of the running executable. Why: At SECS the whole process tree and its groups are killed and a timeout verdict is printed with exit 124; a bare timeout kills only the direct child and leaves bin/asl descendants running. (`asl/tools/fleet/bounded.asl#main`, `asl/tools/fleet/run.asl#killTree!`, `tools/tests/noSelfHostTest.asl`, `asl/tools/fleet/tests/boundedRunTest.asl`)
- Pass --receipt FILE to bounded.asl for any run that may be killed. Instead of: Reading the exit code alone. Why: Every stop, an exit, a timeout or a runaway kill, leaves one ASN line with the verdict, exit code, SECS and run time, even when the command wrote no receipt itself. (`asl/tools/fleet/bounded.asl#receiptLine`)
- Build a child environment with childEnv, and pass a temp HOME only together with the cache rows that cacheEnv! returns. Instead of: Setting HOME alone for a test child. Why: A child with another HOME reuses the shared compile and check caches only when it gets every cache row. (`asl/tools/fleet/run.asl#childEnv`, `asl/tools/fleet/run.asl#cacheEnv!`, `asl/tools/fleet/tests/cacheEnvTest.asl`)
- Rerun suites with compare.asl --closure, the default, and keep --jobs at its default of 2 unless the machine is idle. Instead of: Naming suites by hand with --suites. Why: The closure selects every suite whose import closure reaches a changed file, which --touched misses across packages, and each suite verdict is keyed by the closure digest plus the CLI digest so an unchanged suite is answered from the cache. (`tools/fleet/compare.asl#parseOpts`, `tools/fleet/compare.asl#cacheKeyFor`, `tools/tests/fleetCompareTest.asl`)
- Give a heavy child a machine-wide CPU token with heavy and a class name. Instead of: Starting parallel suites with no class. Why: The default class takes no token so short git and grep children never queue; a suite, build or bench child takes one before exec and frees it on exit. (`asl/tools/fleet/run.asl#heavy`, `asl/tools/fleet/run.asl#defaultLimits`)

## Fast

- Keep compare's verdict cache warm: an entry is a hit only when it ran something. Cost: unmeasured (`tools/fleet/compare.asl#usable?`, `tools/fleet/compare.asl#hitKey`)
- Give a test child the shared cache rows with its own HOME. Cost: a fresh-HOME run with ASL_CHECK_CACHE missing alone took 349894 ms against 4157 ms with the cache rows (node2, 2026-10-30, one vps.asl run each, recorded in the CACHE-HOME-LEAK note); a temp-HOME gateway serve took 36 to 39 s to start without the compile cache row (node2, 2026-10-31) (`asl/tools/fleet/run.asl#cacheEnv!`, `asl/tools/fleet/run.asl#childEnv`)

## Limits

- compare.asl takes --jobs 1..16 (default 2), --timeout in seconds (default 1800) and requires --base and --head worktrees; --closure and --touched exclude each other, and --suites excludes both. Fails with: an error text and exit 2 with the usage line (`tools/fleet/compare.asl#parseOpts`, `tools/fleet/compare.asl#usage`)
- A bounded run counts its own launch toward SECS: exec, a ps for its age and the sentinel fork took 1.1 to 2.2 s warm at load 96 and over 3 s under heavier load, so a SECS below 3 can leave the command no time. Fails with: a timeout verdict, exit 124, before the command finished (`asl/tools/fleet/bounded.asl#minSecs`, `asl/tools/fleet/bounded.asl#launchMs!`)
- The default limits are a 1800 s timeout and 64 descendants; a child that forks more is killed with its tree. Fails with: a runaway verdict and a killed process tree (`asl/tools/fleet/run.asl#defaultLimits`, `asl/tools/fleet/run.asl#limits`)

## Tools

- fleet-bounded-test: `./bin/asl test asl/tools/fleet/tests/boundedRunTest.asl` - Run the bounded runner suite
- fleet-cache-env-test: `./bin/asl test asl/tools/fleet/tests/cacheEnvTest.asl` - Run the child cache environment suite
- fleet-compare-test: `./bin/asl test tools/tests/fleetCompareTest.asl` - Run the compare suite
- no-self-host-test: `./bin/asl test tools/tests/noSelfHostTest.asl` - Run the spawn safety scan
