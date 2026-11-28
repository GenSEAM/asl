---
name: asl-foreign
description: "Usage guide for asl/packages/asl-foreign: typed inline foreign blocks (js py sh sql html css llvm c) and the escapers that put an ASL value into each language safely. Use when embedding another language's text in an .asl file."
---

# asl-foreign

## Use

Usage guide for asl/packages/asl-foreign: typed inline foreign blocks (js py sh sql html css llvm c) and the escapers that put an ASL value into each language safely. Use when embedding another language's text in an .asl file.

## Prefer

- Wrap foreign code in the block tags imported from asl-foreign/block, such as (js ...) or (sh ...). Instead of: A bare string passed to a runner. Why: asl check finds blocks by their import alias and checks the js, css and html ones in process, so a syntax error is reported before the code runs. (`asl/packages/asl-forms/src/foreignBlock.asl#foreignAliases`, `asl/packages/asl-forms/src/foreignBlock.asl#checkForeignBlocks`, `asl/packages/asl-forms/tests/foreignBlockCheckTest.asl`)
- Pass every interpolated value through the escaper of its context: jsStr, shArg, pyStr, sqlStr, htmlText, htmlAttr or cssStr. Instead of: Joining the value into the block text with str. Why: Each escaper handles the characters that end its context; shArg single-quotes a value for a shell word and sqlStr doubles single quotes. (`asl/packages/asl-foreign/src/block.asl#shArg`, `asl/packages/asl-foreign/src/block.asl#sqlStr`, `asl/packages/asl-foreign/src/block.asl#htmlAttr`, `asl/packages/asl-foreign/tests/blockTest.asl`)
- Use htmlAttr for an attribute value and htmlText for element text. Instead of: htmlText inside a quoted attribute. Why: htmlAttr also escapes both quote characters; htmlText does not. (`asl/packages/asl-foreign/src/block.asl#htmlAttr`, `asl/packages/asl-foreign/src/block.asl#htmlText`)

## Fast

- Use the block tags freely: each is the identity function on its text. Cost: unmeasured (`asl/packages/asl-foreign/src/block.asl#js`)

## Limits

- Only js, css and html block literals have a local syntax checker; py, sh, sql, llvm and c blocks are not checked. Fails with: a skipped verdict reading no local checker for LANGUAGE, never an error (`asl/packages/asl-forms/src/foreignBlock.asl#skippedVerdict`, `asl/packages/asl-forms/src/foreignBlock.asl#checkerPath`)
- jsStr escapes a value for a quoted JS string literal (backslash, both quotes, line breaks and the closing script tag); it does not escape a backtick or a template placeholder. Fails with: no error; a value with a backtick or a placeholder changes meaning inside a JS template literal (`asl/packages/asl-foreign/src/block.asl#jsStr`, `asl/packages/asl-foreign/tests/blockTest.asl`)
- jsNum takes an Int64 only; a float or a string is a type error. Fails with: a type error from asl check (`asl/packages/asl-foreign/src/block.asl#jsNum`)

## Tools

- foreign-block-test: `./bin/asl test asl/packages/asl-foreign/tests/blockTest.asl` - Run the escaper suite
- foreign-check-test: `./bin/asl test asl/packages/asl-forms/tests/foreignBlockCheckTest.asl` - Run the foreign block check suite
