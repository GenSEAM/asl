(module asl-target-py/tests/pyAbiTest
  :x [runTests]
  :i [(asl-target-py/abi :a abi) (asl-target-py/runtime :a rt)])

fn ! runTests -> Bool
  (do
    (assert (listContains? (abi/abiBuiltins) "print") "abi exposes the print builtin")
    (assert (listContains? (abi/abiEntries) "+") "abi exposes the + entry")
    (assert (not (stringEmpty? (abi/abiRuntime))) "abi runtime text is non-empty")
    (assert (= (abi/abiBuiltins) (rt/builtinNames)) "abi builtins match the runtime")
    true)
