# asl-target-js

JavaScript backend for ASL. It lowers the same linked, verified `asl-ir` SSA module that
`asl-target-llvm` lowers for native code and wasm32, and emits one self-contained ES module:
the runtime, the string pool, one function per SSA function, and an export for every function
of the entry module under its ASL name.

```sh
# from the directory that holds the asl checkout
asl/host/out/asl-host run <driver.asl>   # a driver calls (asl-target-js/main compileEntry! "asl/path/entry.asl")
```

## Semantics

- `Int` is `BigInt`; `+ - *` trap with `ERR_INT_OVERFLOW` outside int64, `/` and `mod` floor and
  trap with `ERR_DIV_ZERO`, as on the host.
- Strings keep ASL's UTF-8 byte semantics (`stringLength`, `stringSlice`, `stringIndexOf` count
  bytes). A slice that is not valid UTF-8 is kept as raw bytes; printing it decodes with U+FFFD,
  where the host writes the raw bytes.
- `str` and `print` format values exactly like the host.
- Self tail calls (directly or through join blocks) run as loops, so the prelude's recursive
  loops do not grow the stack. Other deep non-tail recursion is bounded by the JS stack.
- Clocks work (`nowNs`, `monotonicNs`); files, processes, sockets and the environment are
  `ERR_CAPABILITY_ABSENT` at compile time.

## TypeScript

`compileWithTypes!` returns the module and its declarations (`.d.mts`), generated from the entry
module's signatures: `Int` is `bigint`, a schema a readonly interface, an enum a union tagged by
variant name, type variables generics, and `List`/`Option`/`Result`/`Pair`/`Map` the runtime's
shapes (`AslList`, `AslOption`, ...). The module also exports `asl`, typed constructors for values a
TypeScript caller passes in (`asl.list`, `asl.some`, `asl.record`, `asl.variant`, ...), and
`counts`, the assertions run so far, so ASL test suites can run under node.

```sh
ENTRY=asl/path/entry.asl OUT=/tmp/entry.mjs asl/host/out/asl-host run asl/web/tools/jsc.asl   # writes entry.mjs and entry.d.mts
```

## Calling JS in node

A fn whose whole body is `(foreign "js" module export "kinds -> kind")` imports a JS export:

```asl
fn ! renderMedia opts: j/Json onProgress: (fn [j/Json] -> Unit) -> (Result j/Json String)
  (foreign "js" "@remotion/renderer" "renderMedia" "json fn:onProgress -> json")
```

It lowers to `import { renderMedia as $j0 } from "@remotion/renderer"` and an async call. Every
function that reaches such a call becomes `async` and awaits it; functions that only call closures
(`map`, `fold`) stay synchronous and get an async twin where async code calls them, so a `fn`
callback runs before the JS call returns. A callback that itself reaches a JS import must be
`afn` (the JS side awaits its Promise). A module without JS imports is emitted exactly as before. A throw or
rejection is `(err "Name: message")`. Kinds: `json` (asl-json Json), `str`, `int` (BigInt to number
when safe), `f64`, `bool`, `handle` (an opaque JS object passed back unchanged), `fn` (an ASL lambda
as a synchronous JS callback taking one Json), `afn` (one whose Promise JS awaits), and `fn:Field` or `afn:Field` (the same callback set as a field of the first,
json, argument). `asl-target-js/node` `buildNode!` writes `main.mjs`, `package.json` and `run.mjs`
into an out dir linked to the project `node_modules`; `runNode!` runs it under the fleet runner
with a timeout. A relative module resolves against the project dir; `.ts` needs node 22.6+.

## Exports

`src/main.asl`: `compileEntry!`, `compileWithTypes!`, `diagText`. `src/dts.asl`: `emitDts`, `tsType`. `src/emit.asl`: `emitJsModule`, `jsIdent`,
`jsString`, `supportedBuiltins`. `src/runtime.asl`: `runtimeText`, `builtinNames`, `entryNames`.

## Tests

- `tests/emitJsTest.asl` (asl-host, needs node): 12 fixtures compiled to JS and run under node
  print the same bytes, exit with the same code and trap with the same error code as
  `asl-host run`; asl-html's three suites pass under node with the host's assertion counts. 85
  assertions pass (2026-10-14).
- `tests/jsForeignTest.asl` (asl-host, needs node; no network): JS imports check, lower and run
  under node, including callbacks, handles, thrown errors and a call killed at its timeout.
- `tests/dtsTest.asl` (asl-host; the TypeScript half needs tsc): declarations for a typed fixture;
  a consumer passes `tsc --strict` and runs, a misuse fails `tsc`. 14 assertions pass.
