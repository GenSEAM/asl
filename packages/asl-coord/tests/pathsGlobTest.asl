(module asl-coord/tests/pathsGlobTest
  :x [runTests]
  :i [(asl-coord/paths :a pa)])

; (:m :ref PATHS-GLOB-TRIM :do "a glob owns entry ending in /** reads as its directory: trimPath cuts the /** so pathsOverlap? and pathWithin? compare the directory against files below it, while a different directory stays apart")
fn ! runTests -> Bool
  (do (assert (= (pa/trimPath "asl/packages/x/**") "asl/packages/x") "a trailing /** is cut to the directory")
      (assert (pa/pathsOverlap? "asl/packages/x/**" "asl/packages/x/src/a.asl") "a glob entry overlaps a file below its directory")
      (assert (not (pa/pathsOverlap? "asl/packages/y/**" "asl/packages/x/src/a.asl")) "a glob entry of another directory does not overlap")
      (assert (pa/pathWithin? "asl/packages/x/src/a.asl" "asl/packages/x/**") "a file below the directory is within the glob entry")
      (assert (not (pa/pathWithin? "asl/packages/y/src/a.asl" "asl/packages/x/**")) "a file of another directory is not within")
      true)
