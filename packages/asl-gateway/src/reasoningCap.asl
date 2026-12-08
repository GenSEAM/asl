(module aslGateway/reasoningCap
  :x [reasoningAnswerHeadroom reasoningCapChars reasoningCapWarnings]
  :i [(config :a c)])

; (:m :ref EMPTYLEN-REASONING-CAP :do "the answer headroom a reasoning cap leaves below max_tokens: the provider has no reasoning-budget parameter, so the output bound is the cap on thinking plus room for the answer")
fn reasoningAnswerHeadroom -> Int64
  8192

; (:m :ref EMPTYLEN-REASONING-CAP :do "the streamed cut counts characters, 2.5 per token (2026-12-05: DeepSeek reasoning runs under 2.6 chars per token, so 3.5 never fired before the token limit); a smaller figure cuts earlier and is the safe side")
fn reasoningCapChars cap: Int64 -> Int64
  (/ (* cap 5) 2)

; (:m :ref EMPTYLEN-REASONING-CAP :do "one warning per streamed reasoning model whose row max_tokens is not above reasoningCap plus answer headroom: the first attempt then sends the row max_tokens unchanged and the cap binds only through the streamed cut, so a no-op cap is named at load instead of silently")
fn reasoningCapWarnings models: (Map String c/GatewayModel) providers: (Map String c/GatewayProvider) -> (List String)
  (fold (fn [(acc (List String)) (m c/GatewayModel)] -> (List String)
          (let [(pRetry (match (mapGet providers m.provider) ((some pv) pv.retry) ((none) (none))))
                (cap (optionOr m.params.reasoningCap (optionOr m.params.retry (optionOr pRetry (c/noRetryPolicy))).reasoningCap))
                (mt (optionOr m.params.maxTokens 0))]
            (if (and (optionOr m.params.reasoning false) (and (> cap 0) (and (> mt 0) (>= (+ cap (reasoningAnswerHeadroom)) mt))))
              (listAppend acc (list (str "model " m.id ": :reasoningCap " (stringFromInt64 cap) " plus " (stringFromInt64 (reasoningAnswerHeadroom)) " headroom is not below :maxTokens " (stringFromInt64 mt) ", the first attempt keeps max_tokens " (stringFromInt64 mt) " and the cap binds only by the streamed cut")))
              acc)))
        (list)
        (mapValues models))
