(module asl-transpile/tests/asnlQuoteTest :x [testQuotedCommas testQuotedSpaces testDigitRuns testRoundTrip runTests] :i [(asl-transpile/asnl :a asnl)])

fn testQuotedCommas -> Bool
  (let [(r (asnl/asnlToJsonl "(:msg \"a, b, c\")"))] (do (assert r.success "to jsonl success") (assert (stringContains? r.output "\"a, b, c\"") "commas inside string preserved") true))

fn testQuotedSpaces -> Bool
  (let [(r (asnl/asnlToJsonl "(:msg \"x  y\")"))] (do (assert r.success "to jsonl success") (assert (stringContains? r.output "\"x  y\"") "double space inside string preserved") true))

fn testDigitRuns -> Bool
  (let [(r (asnl/asnlToJsonl "(:code \"12345\")"))] (do (assert r.success "to jsonl success") (assert (stringContains? r.output "\"12345\"") "digit run stays a string") true))

fn testRoundTrip -> Bool
  (let [(orig "{\"msg\": \"a, b, c\", \"n\": 12345, \"s\": \"x  y\"}") (asn (asnl/jsonlToAsnl orig)) (back (asnl/asnlToJsonl asn.output))] (do (assert asn.success "jsonl to asnl") (assert back.success "asnl to jsonl") (assert (stringContains? back.output "\"a, b, c\"") "commas round-trip") (assert (stringContains? back.output "12345") "digits round-trip") (assert (stringContains? back.output "\"x  y\"") "spaces round-trip") true))

fn runTests -> Bool
  (do (assert (testQuotedCommas) "quoted commas") (assert (testQuotedSpaces) "quoted spaces") (assert (testDigitRuns) "digit runs") (assert (testRoundTrip) "round trip") true)
