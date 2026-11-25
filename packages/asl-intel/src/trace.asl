(module asl-intel/trace
  :x [traceAbsentAsn runTrace!]
  :i [(asl-intel/host :a h)])

; (:m :ref INTEL-COST-OP :do "trace used to fake calls from branch-word counts and a hardcoded name list; capabilities.asn marks trace absent, so the op answers ERR_CAPABILITY_ABSENT with the fallback and prints no numbers")
fn traceAbsentAsn -> String
  "(:err :code ERR_CAPABILITY_ABSENT :op trace :message \"no runtime call counters exist yet; trace reports none rather than estimate them\" :fallback \"measure with /usr/bin/sample on the running binary; runtime counters are planned as PERF-COUNTERS; source-level hints come from (:intel :op cost)\")"

fn runTrace! ctx: h/Ctx fmt: String target: String -> h/Outcome
  (h/outcome (str (traceAbsentAsn) "\n") "" 1)
