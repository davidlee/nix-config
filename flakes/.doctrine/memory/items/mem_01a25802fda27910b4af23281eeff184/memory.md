Verified 2026-12-09 against LiteLLM 1.108.0 with an offline probe and gateway-test MiniMaxTest.

- `minimax/` is an OpenAI-compatible subclass (default base `https://api.minimax.io/v1`, key `MINIMAX_API_KEY`). **`reasoning_effort` raises UnsupportedParamsError** for a model missing from the price map, as for chatgpt/gpt-6.1-terra. `allowed_openai_params: [reasoning_effort]` fixes it (DEC-074), and then every value passes through unchanged: low, medium, high, xhigh and max.
- `reasoning_split` set in litellm_params reaches the wire. `max_completion_tokens` passes through unchanged, and `max_tokens` is not converted to it.
- `reasoning_content` comes back on the message and on stream deltas, and goes back on assistant messages untouched. MiniMax needs it there across tool calls, which is pi's `requiresReasoningContentOnAssistantMessages`.
- Custom params pricing charges `prompt_tokens_details.cached_tokens` at `cache_read_input_token_cost` and the remaining prompt tokens at the input price.
- MiniMax-M4 (released ~2026-12-03) is neither in 1.108.0's price map nor among pi 1.8.0's built-ins. pi's built-in MiniMax entries use `anthropic-messages`, so the gateway's pi entry borrows the compat of pi's Kimi entries. Model facts come from platform.minimax.io docs (fetched 2026-12-09). Some of them (max output 262144, `thinking` cannot be disabled, `reasoning_split=false` refused) were read from a summary of a truncated page and are unconfirmed.

Re-check after a LiteLLM or pi bump. A later pi may ship a built-in M4 entry, which per DEC-063 would replace the hand-written one.