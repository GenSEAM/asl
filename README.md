<div align="center">

<img src="assets/logo.svg" alt="AgentSlang Chameleon Logo" width="100" height="100" />

# AgentSlang (ASL)
### *A harness, a toolbelt and a language for software written by models.*

[Website](https://aslang.dev) · [LLM entry (llms.txt)](llms.txt)

</div>

---

AgentSlang is three things, in the order the evidence supports them:

- **A harness doctrine.** Constraints are enforced by the environment (ownership, checkers, gates that were red before they were green, a grader that is not the writer), not listed in the prompt. See [`MANIFESTO.md`](MANIFESTO.md).
- **`asl`, the toolbelt.** `asl '<form> <form> ...'` reads, searches and edits files in any git repository; the forms of one call run as one batch, and edits are staged, inspected with `(:diff)`, then flushed or discarded.
- **ASL, the language.** Source (`.asl`) and data (`.asn`) files are S-expressions with balanced delimiters. Whether models write it as reliably as a mainstream language is untested (see below).

## Status by block (2026-12-10)

Maturity levels, one label per block: **active development** = changing most days, interfaces move; **alpha** = works on the maintainers' own runs, gaps known, not for outside use; **beta** = works and is gated, rough edges for outside users; **preview** = demonstrated, not gated against regressions; **prototype** = emits or runs on fixtures only; **frozen** = deliberately not worked; **absent** = not built. No block is labelled stable: nothing here has a recorded clean-machine install or a release receipt. There are no prebuilt binaries, and a plain clone of this repository did not build its CLI when last checked (2026-11-13, see Quickstart). The toolchain builds and runs inside the development workspace.

| Block | Status | Note |
|---|---|---|
| Compiler (`asl1`, self-hosted, LLVM native) | active development | Written in ASL, compiles itself through `asl-target-llvm`; the C host interpreter is gone (deleted 2026-10-13), `host/` holds a build script and tests, no C. |
| WebAssembly (`wasm32-unknown-unknown`) | preview | Same LLVM backend, script-driven; `foreign` is rejected on wasm. Builds the aslang.dev `site.wasm`. |
| Runtime and memory (RC modes, GC) | alpha | `libaslrt.a` is ASL lowered to LLVM IR; reference counting and a GC runtime seed exist, with few recent commits and known gaps. |
| `asl` CLI toolbelt (read, query, edit, flush batch forms) | beta | `(:query)`, `(:edit)`, `(:diff)`, `(:flush)`, `(:discard)` and batches are marked works in `grammar/capabilities.asn`; several other forms there are absent or lie. |
| Checker and diagnostics | alpha | `asl check` covers balance, names, arity, enums and types; the error catalogue [`docs/errors.md`](docs/errors.md) explains each code and its fix (coverage still growing). |
| Standard packages | alpha | Many packages, mostly in active use by the workspace itself; interfaces still change, SQL rendering is an unsafe prototype and nothing executes it. |
| Leon agent and harness | active development | The agent that writes and grades units in this workspace; runs on the maintainers' server, not packaged for outside installs. |
| Gateway (model routing) | active development | Routing, profiles and provider health for Leon; configured per deployment, not packaged. |
| Fleet tooling (train, queue, deploy) | active development | Parallel units, integration batches and deploys; the checks and trains now run on a Linux x86_64 server. |
| Other targets: JS, Python, Go | prototype | Work on their fixtures; foreign functions are rejected on all three, except a JS glue form. |
| Other targets: Swift, shell | prototype | `capabilities.asn` marks both as lying (bodies are not lowered); not usable. |
| Other targets: C, WAT | frozen | Not worked on; C output is syntax-checked only. |
| Foreign functions | alpha | In-process C calls on a native LLVM build (`foreign`, `:linkLibraries`); the declared signature is trusted, not checked. |
| Editor support and LSP | absent | No LSP yet; a minimal one over check and query is a planned row. |
| Packaging, releases, install | prototype | Tags `v0.0.1` to `v0.0.9` are snapshots with no receipt, tarball or npm package; local path dependencies only; the install script is in `dist/`, not proven on a clean machine. |
| Platforms: macOS arm64 | beta | Seed tracked; the main development and release machine. |
| Platforms: Linux x86_64, aarch64 | alpha | Seeds tracked; x86_64 is where checks and trains run, no clean-machine install or fixpoint receipt recorded. aarch64 is a seed only. |
| Platforms: Windows | frozen | `x86_64-pc-windows-msvc` seed is kept valid and regenerated; no support. |
| aslang.dev site | preview | Built from [`web/`](web/) with ASL compiled to wasm; changes occasionally. |

What works, is partial, is absent or lies is listed per capability in [`grammar/capabilities.asn`](grammar/capabilities.asn); the plan is in [`ROADMAP.md`](ROADMAP.md).

## What is measured and what is not

Every figure below is listed with its method, scope, date and status in [`bench/publishedClaims.asn`](bench/publishedClaims.asn): `:standards` holds the older published figures, `:recounts` the ones on this page. Rows marked `measuredUntracked` rest on a record that is not in this repository.

**Generation correctness: untested.** No experiment has compared models writing ASL with models writing Python or TypeScript. The only data has no comparator arm: on one family of one-line arithmetic tasks, 145 of 462 raw generations passed (31%) and 420 after a mechanical heal pass (`packages/asl-forms`, heal), 2026-10-15. The protocol that would settle it is [`EXPERIMENT.md`](EXPERIMENT.md); it has not been run.

**Tokens: the saving is against pretty-printed JSON.** One tool call, five encodings:

```json
{
  "action": "execute_command",
  "payload": {
    "binary": "git",
    "arguments": ["status", "--short"],
    "working_dir": "/app",
    "timeout_ms": 5000
  }
}
```

```agp
(! cmd "git" ["status" "--short"] "/app" 5000)
```

| Encoding | `cl100k_base` | `o200k_base` |
|---|---|---|
| JSON, keyed, pretty-printed (above) | 51 | 51 |
| JSON, keyed, minified | 30 | 32 |
| ASN, keyed frame | 28 | 28 |
| ASL positional frame (above) | 18 | 18 |
| JSON positional array `["cmd","git",["status","--short"],"/app",5000]` | 17 | 17 |

The 51 to 18 drop comes from removing whitespace and keys, which JSON can do too; it is one example, not a benchmark. On data, keyed ASN was 9% to 17% larger than minified JSON on a 100-record fixture and 0.46% smaller on 7190 real receipts; on tables, columnar JSON and CSV are cheaper than ASN rows. On code, ASL costs about 1.3 to 1.8 times the tokens of typed Python (1.84 over 9 module pairs, `o200k_base`, 2026-10-09) and is cheaper only on sum types with pattern matching (0.88 on the example below). The Python sides were not executed against the ASL tests.

The `(! ...)` sigil frame is the target wire of [`docs/agenticProtocol.md`](docs/agenticProtocol.md); what runs today is described there.

## The language in one example

```asl
(module demo/shapes :x [area runTests])

enum Shape (circle r: Int64) (square side: Int64)

fn area s: Shape -> Int64
  (match s ((circle r) (* 3 (* r r))) ((square a) (* a a)))

fn runTests -> Bool
  (do (assert (= (area (square 3)) 9) "square") (assert (= (area (circle 1)) 3) "circle") true)
```

A function header is a bare column-0 line with its body indented below: the one place where layout matters, and the most common generation failure in the data above (all 38 programs the heal pass could not repair lacked it). Whether to accept a parenthesised `(fn ...)` form is an arm of [`EXPERIMENT.md`](EXPERIMENT.md). Inside a form whitespace carries no meaning. There is no nil, exception or `try`: fallible builtins return `(some v)`/`(none)` or `(err e)`, taken apart with `match`. User and builtin names are camelCase, predicates end in `?` (`listLength`, `stringContains?`). [`llms.txt`](llms.txt) is the entry for models; on 2026-11-13 it still names the deleted `asl-host` binary, so use `bin/asl check` and `bin/asl test` where it says otherwise.

## Quickstart

There are no prebuilt binaries, and **building from a plain clone does not work yet**: on 2026-11-13 `sh host/build.sh` in an export of this repository exits 1 at the native CLI step (`ERR_UNRESOLVED_IMPORT` in `packages/asl-forms/src/gate.asl`: `asl/packages/asl-gates/src/dyck` is not declared). The commands below are what the build is meant to be and what works inside the development workspace, with clang:

```sh
CC=$(command -v clang) sh host/build.sh   # builds host/out/libaslrt.a and the native CLI from seed/<triple>
bin/asl version                           # put bin/ on PATH
bin/asl check file.asl                    # balance, then names, arity, enums, types
bin/asl test fileTest.asl                 # run a suite; it fails when an assertion fails
bin/asl build file.asl -o out             # native binary
bin/asl '(:tools)'                        # the agent-plane operation catalogue; also bin/asl -f FILE and bin/asl - (forms on stdin)
```

`bin/asl` is a launcher that execs the native CLI and rebuilds it when its sources change. `(...)` forms, `-f FILE` and `-` go to the toolbelt (`packages/asl-forms`), `asl intel ...` to `packages/asl-intel`, everything else to the CLI (`packages/asl-cli`). Inside the development workspace the same paths resolve under `asl/`. `asl human help` lists the CLI commands; `asl gate`, `asl lint`, `asl mem` and `asl tool` are retired and answer ERR_RETIRED.

## Packages

`packages/` holds 69 directories (`ls packages | wc -l`, 2026-11-13). They are not equal: the core below carries the self-hosted toolchain and the harness; most of the rest are experiments or declarations with little code, and no tier manifest exists yet.

| Core package | Description |
| :--- | :--- |
| [`asl-parser`](packages/asl-parser/) | Lexer, reader and AST parser |
| [`asl-checker`](packages/asl-checker/) | Semantic type checker |
| [`asl-ir`](packages/asl-ir/) | Typed intermediate representation |
| [`asl-target-llvm`](packages/asl-target-llvm/) | LLVM IR backend: native code and wasm |
| [`asl-cli`](packages/asl-cli/), [`asl-forms`](packages/asl-forms/), [`asl-intel`](packages/asl-intel/) | CLI, agent-plane toolbelt, code intelligence |
| [`asl-gates`](packages/asl-gates/) | Gate runners and audit engine |
| [`asl-gateway`](packages/asl-gateway/) | Model gateway: routing, limits, usage ledger |
| [`asl-agent`](packages/asl-agent/) | Leon, the agent loop |

Every package has a `manifest.asn`.

## License

Dual-licensed under [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE).
