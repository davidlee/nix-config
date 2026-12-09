Verified 2026-12-09 against LiteLLM 1.108.0 source and the gateway-test fake (GeminiTest).

- **Gemini 3+ detection is by name**: any `gemini-*` id not matching 1.x/2.x/pro/flash/exp is treated as Gemini 3+ (`_is_gemini_3_or_newer`), so an unmapped new model still gets `reasoning_effort` -> `thinkingConfig.thinkingLevel`. Only minimal/low/medium/high/none map; **`xhigh` raises UnsupportedParamsError**, so pi's thinkingLevelMap must not offer it.
- **Flex tier**: `service_tier: flex` in litellm_params becomes `serviceTier: "flex"`. Cost is computed at the tier Google reports in `x-gemini-service-tier` (streamed and not), using `<price>_flex` keys, which custom pricing in litellm_params accepts. A Flex request served at standard is charged at standard.
- **Price map**: 1.108.0 has no `gemini/gemini-4-neon`, so the gateway prices it in params (`pricedAt`). Nix `/` on two ints truncates: halve prices with `/ 2.0`.
- **Thought signatures**: a response's `thoughtSignature` is embedded in the tool-call id (`<id>__thought__<sig>`) and restored on the next request. This only works if the client returns tool-call ids unchanged.
- **Wire shape**: LiteLLM sends prior calls as snake_case `function_call` / `function_response` parts (Gemini accepts both cases). A test that looks only for `functionCall` finds nothing.

Re-check after a LiteLLM bump; the gateway-test GeminiTest covers the first four points.