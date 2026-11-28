---
name: asl-pack
description: "Usage guide for the package client in asl/packages/asl-pack (asl pkg list, info, install, remove, update, verify): where its settings live, what it checks before anything is unpacked, and what a failed step leaves behind."
---

# asl-pack

## Use

Usage guide for the package client in asl/packages/asl-pack (asl pkg list, info, install, remove, update, verify): where its settings live, what it checks before anything is unpacked, and what a failed step leaves behind.

## Prefer

- Name the package index in ~/.asl/pkg.asn as (:pkgConfig :index URL). Instead of: An environment variable. Why: The client reads the index only from that file; there is no environment setting. (`asl/packages/asl-pack/src/pkgCli.asl#configIndex`)
- Run asl pkg verify after an install or an interrupted run. Instead of: Trusting the unpacked directory. Why: verify recomputes the tree digest of every locked package against its lock row; recovery at the next begin also restores a link that disagrees with the lock. (`asl/packages/asl-pack/src/pkgStore.asl#verify!`, `asl/packages/asl-pack/src/pkgStore.asl#treeDigest!`, `asl/packages/asl-pack/src/pkgStore.asl#begin!`)
- Install several packages in one asl pkg install call. Instead of: One call per package. Why: The plan checks every installed package's constraints against the versions current after the plan, and commit flips all links and writes the lock once; a conflict is ERR_PKG_CONFLICT and nothing changes. (`asl/packages/asl-pack/src/pkgStore.asl#planInstall`, `asl/packages/asl-pack/src/pkgStore.asl#commit!`)
- Use asl pkg update with no names to move every installed package to its highest satisfying version. Instead of: Removing and installing again. Why: update re-resolves each requested name and keeps an installed dependency version that still satisfies its constraint. (`asl/packages/asl-pack/src/pkgStore.asl#update!`)

## Fast

- Install with the tree digest in mind: file digests are taken over 1 MiB chunk digests, so nothing is read whole. Cost: unmeasured (`asl/packages/asl-pack/src/pkgStore.asl#treeDigest!`)

## Limits

- An artefact is capped at 256 MiB unpacked and 10000 entries by default; tar entries must be regular files or directories with relative names and no .. segment. Fails with: the install is refused before anything is unpacked and the installed state is unchanged (`asl/packages/asl-pack/src/pkgStore.asl#withCaps`, `asl/packages/asl-pack/src/pkgStore.asl#checkTar!`)
- Removing a package takes the dependency cycle it sits in with it; any other installed package that depends on it blocks the removal. Fails with: ERR_PKG_REQUIRED: NAME is required by the dependents it names (`asl/packages/asl-pack/src/pkgStore.asl#removeLocked!`, `asl/packages/asl-pack/src/pkgStore.asl#remove!`)
- A package is never executed by the client: v0 unpacks files and flips a link, it runs nothing shipped inside a package. Fails with: no error; a package that needs a build step is not usable through asl pkg (`asl/packages/asl-pack/src/pkgStore.asl#stageArtefact!`)
- The artefact name follows the release plan targets (asl-VERSION-TARGET.tar.gz); a host outside that list is unknown, not guessed. Fails with: the host triple reads as unknown and no artefact matches it (`asl/packages/asl-pack/src/pkgStore.asl#hostTriple`)

## Tools

- pkg-test: `./bin/asl test asl/packages/asl-pack/tests/pkgTest.asl` - Run the package client suite
- version-range-test: `./bin/asl test asl/packages/asl-pack/tests/versionRangeTest.asl` - Run the caret and range rules suite
