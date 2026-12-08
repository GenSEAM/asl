(module asl-target-py/abi
  :x [abiBuiltins abiEntries abiRuntime]
  :i [(asl-target-py/runtime :a rt)])

fn abiBuiltins -> (List String)
  (rt/builtinNames)

fn abiEntries -> (List String)
  (rt/entryNames)

fn abiRuntime -> String
  (rt/runtimeText)
