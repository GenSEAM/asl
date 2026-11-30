(module asl-target-js/tests/fixtures/browserHostOnly :x [load])

fn ! load p: String -> Int64
  (match (fileReadString p) ((ok t) (stringLength t)) ((err _) 0))
