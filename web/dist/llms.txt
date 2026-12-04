# AgentSlang (ASL)

> Generated from asl/grammar/llmsEntry.md and asl/grammar/tools.asn by asl/packages/asl-target-sh/src/rules.asl, the installer's --render-rules mode; its --check-rules mode fails when this file differs from that render.

Status: not released yet; the installer is under development. Install from source: `curl -fsSL https://aslang.dev/install.sh | sh` (clones the repository and builds the native `asl` CLI from the committed seed; needs git, clang, perl and bash), or `git clone https://github.com/GenSEAM/asl.git` and run `./bin/asl`.

ASL is a language of S-expressions for code (.asl) and data (.asn), and `asl` is a toolbelt that runs file operations on a repository. Verify a file with `asl check FILE` then `asl test FILE`; exit 0 and the executed assert count are the evidence.

## One complete module

Save as stack.asl:

```asl
(module demo/stack
  :x [push top runTests]
  :i [])

fn push xs: (List Int64) x: Int64 -> (List Int64)
  (cons x xs)

fn top xs: (List Int64) -> Int64
  (optionOr (listHead xs) 0)

fn ! runTests -> Bool
  (let [(xs (push (push (list) 1) 2))]
    (do
      (assert (= (top xs) 2) "last push is on top")
      true))
```

Verify it: `asl check stack.asl` then `asl test stack.asl`.

## Package guides

- Per-package usage guides (what works best, what is fast, what the limits are, each claim pointing at code, a test or a measured row) are listed in asl/grammar/packageGuides.md; each guide is a SKILL.md beside its skill.asn.

## Rules

- Each bracket kind pairs exactly: ( ) forms, [ ] lists, { } records.
- A library starts with `(module ws/name :x [exports] :i [(other/mod :a alias)])`; imports name modules, not paths.
- A function is a bare line, `fn name a: Int64 -> Bool`, with its body indented below.
- `(let [(a 1) (b (+ a 1))] body)` binds in sequence; `(with r :k v)` copies record r with field k set; fields read as `r.k`.
- No nil, exception or try: `listHead`, `listGet`, `mapGet`, `stringSlice` return `(some v)` or `(none)`; failures are `(err e)`; unwrap with `match`, `optionOr` or `resultOr`.
- Int and Float never mix; overflow and division by zero trap; conditions take only true or false.
- Names are camelCase whole words; predicates end in `?` (`listEmpty?`, `stringContains?`). `len` and `head` do not exist.
- A test exports `runTests`, returning true after at least one `(assert cond "msg")`.

## Toolbelt

- `asl '<form> <form> ...'` runs file operations as one batch on the repository holding the working directory.
- `(:read :file "src/app.asl" :symbol "push")` reads a symbol; `(:edit)` and `(:write)` stage changes, `(:diff)` shows them, `(:flush)` writes them; `(:txn :owns (path) ...)` stages, gates and flushes in one call.
- Every form answers with an ASN receipt; asl exits 0 on success, 1 on rejected forms, 2 on syntax errors.
- `asl '(:tools)'` lists the operations; `asl '(:help :op read)'` explains one.

## Links

- Docs: https://aslang.dev/docs/
- Repository: https://github.com/GenSEAM/asl
- Site: https://aslang.dev/
