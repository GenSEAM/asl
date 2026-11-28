---
name: asl-forms
description: "Usage guide for asl/packages/asl-forms, the kernel behind the asl '(:edit ...) (:flush)' forms: how to stage, check and flush file edits so a batch lands once and a broken file never reaches disk. Use when writing or repairing .asl and .asn files through forms."
---

# asl-forms

## Use

Usage guide for asl/packages/asl-forms, the kernel behind the asl '(:edit ...) (:flush)' forms: how to stage, check and flush file edits so a batch lands once and a broken file never reaches disk. Use when writing or repairing .asl and .asn files through forms.

## Prefer

- Stage changes with (:edit) or (:write) and end the same call with (:flush); the flush type-checks every staged .asl first and writes nothing when one check fails. Instead of: Writing files outside the forms between staging and flush. Why: One ERR_CHECK refuses the whole flush, so a half-checked file never reaches disk. (`asl/packages/asl-forms/src/edit.asl#flushCheckedStep!`, `asl/packages/asl-forms/tests/flushCheckTest.asl`)
- Split a change that is unbalanced on its own across two (:edit) forms of one call. Instead of: Padding one edit with extra closers to make it balance. Why: An unbalanced edit with no repair inside its span is staged with a warning, and the flush checks the combined file. (`asl/packages/asl-forms/src/edit.asl#editPending!`, `asl/packages/asl-forms/tests/editJointBalanceTest.asl`)
- After a rejected flush, match :old against the staged text, or send (:discard :file F) first. Instead of: Re-sending :old text copied from the disk file. Why: A rejected flush keeps the stage, so an :old that only matches the disk answers ERR_NO_MATCH and names the staged text it searched. (`asl/packages/asl-forms/src/edit.asl#stageKeptTail`, `asl/packages/asl-forms/tests/editStaleStageTest.asl`)
- Give intermediate steps of a multi-file change :deferCheck true and let the last step carry the type check. Instead of: Forcing each step with :force true. Why: Delimiter balance and foreign syntax are still checked at every step; only the type check waits for the end of the batch. (`asl/packages/asl-forms/src/edit.asl#chFor`)
- Write ASL bodies indented and let the closers be inferred, then read the (:fix :by indent) edit list before the flush. Instead of: Counting closing parentheses by hand. Why: An unbalanced ASL write first takes the closers its indentation implies. (`asl/packages/asl-forms/src/edit.asl#indentable?`, `asl/packages/asl-forms/tests/fixApplyStagesTest.asl`)

## Fast

- Put every form of a task into one asl call. Cost: unmeasured (`asl/grammar/llmsEntry.md#forms of one call run as one batch`)
- Expect the first bin/asl call after a source change in a worktree to rebuild the native CLI, and make that call something useful. Cost: 131 s wall for the first bin/asl call in a new worktree (time of one asl test call, including the wait on another worktree's cold build lock), 2026-11-28; a warm asl audit guides call took 4.6 s wall the same day (`asl/packages/asl-cli/src/nativeRefresh.asl#staleFail`, `asl/packages/asl-cli/src/nativeCli.asl#awaitStaleRebuild!`)

## Limits

- A native CLI older than its sources is rebuilt before any form runs, so a half-edited pair of CLI source files blocks every form. Fails with: ERR_NATIVE_STALE on stdout, exit 2, progress and the build log path on stderr (`asl/packages/asl-cli/src/nativeRefresh.asl#staleFail`, `asl/packages/asl-cli/src/nativeCli.asl#awaitStaleRebuild!`)
- The type check of one staged .asl at flush has a deadline of 30000 ms; a caller :checkMs may lower it and never raise it, and an overrun is refused as unchecked. Fails with: ERR_CHECK at flush, nothing written (`asl/packages/asl-forms/src/edit.asl#flushCheckDeadlineMs`, `asl/packages/asl-forms/src/edit.asl#flushLimit`, `asl/packages/asl-forms/tests/flushCheckTest.asl`)
- Indentation decides closers only for ASL and for ASN that spans several lines; a single-line ASN text has no indentation to read. Fails with: ERR_UNBALANCED or ERR_UNREPAIRABLE with the line, column and the delete or insert options (`asl/packages/asl-forms/src/edit.asl#indentable?`)
- An indentation fix can close a (fn [..] -> T) lambda early when its body sits on the next line; the file stays balanced and the checker later reports unbound names. Fails with: ERR_UNKNOWN_SYMBOL or ERR_UNKNOWN_TYPE at flush, seen 2026-11-28; define a named helper function instead of a multi-line lambda (`asl/packages/asl-forms/tests/fixApplyStagesTest.asl`)
- A (:m ...) comment may use only the keys :ref :do :tags :effect :adopted :gate :note; a :why key, even quoted inside the comment text as a key, is rejected. Fails with: ERR_READ_COMMENT at the column of the key (`asl/packages/asl-parser/src/ast.asl#commentReason`, `asl/packages/asl-parser/tests/commentEradicationTest.asl`)

## Tools

- forms-flush-check-test: `./bin/asl test asl/packages/asl-forms/tests/flushCheckTest.asl` - Run the flush gate suite
- forms-joint-balance-test: `./bin/asl test asl/packages/asl-forms/tests/editJointBalanceTest.asl` - Run the joint-balance edit suite
- forms-stale-stage-test: `./bin/asl test asl/packages/asl-forms/tests/editStaleStageTest.asl` - Run the stale-stage suite
