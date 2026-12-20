# agents/gateway.nix — where the local LLM gateway is, what it serves, and
# how pi talks to each model. Plain data: the gateway service, its checks and
# every jail import it; nothing copies it.
rec {
  runtimeDirectory = "llm-gateway"; # /run/<this>; the unit's RuntimeDirectory=
  socket = "/run/${runtimeDirectory}/api.sock";
  # User-owned client listener on the relay (DEC-075); shared by the system and
  # home evaluations (ADR-004 D4).
  clientRuntimeDirectory = "llm-gateway-client";
  clientSocket = "/run/${clientRuntimeDirectory}/api.sock";
  relayPort = 4000; # 4001 is taken on Sleipnir
  url = "http://127.0.0.1:${toString relayPort}/v1";
  keyDirectory = "$HOME/.config/llm-gateway/keys"; # expanded by the jail wrapper's shell

  # gateway model name (DEC-069: <gateway provider>/<upstream id>) -> LiteLLM
  # model id, the provider whose key it uses, and two optional entries:
  # `params`, merged into its LiteLLM params under the model and key
  # (DEC-070); and `pi`, pi's entry for it: without `pi` the model is served
  # but not offered to pi (DEC-066). The pi entry (DEC-063) is copied from
  # pi's built-in entry for the upstream model, checked through the gateway;
  # LiteLLM's price map has no compat or thinking levels.
  models = let
    # OpenRouter prices each request itself.
    openrouter = id: {
      model = "openrouter/${id}";
      provider = "openrouter";
    };
    # TypeSafe's Jev: a native LiteLLM provider on /v1/systemone, priced from
    # the packaged map (input tokens only). Not offered to pi: no chat.
    typesafe = id: {
      model = "typesafe/${id}";
      provider = "typesafe";
    };
    # OpenAI on the ChatGPT subscription (IMP-035): LiteLLM's chatgpt
    # provider, signed in with `llm-gateway chatgpt-login`, no key. `pi`
    # entries are pi-ai 1.4.0's built-in openai-responses entries, cut to the
    # completions route the gateway serves: their cost tiers start at 272k
    # input tokens, which the context window never reaches, so they are left
    # out. gpt-6.1-terra has no built-in entry: its prices are OpenAI's
    # standard tier (no batch, flex or fast use), the rest is gpt-6.1-sol's.
    openaiModels = let
      # off maps to "none" where the model can switch reasoning off
      levels = off: max: {
        inherit off max;
        minimal = null;
        low = "low";
        medium = "medium";
        high = "high";
        xhigh = "xhigh";
      };
      # USD per million tokens
      cost = input: output: cacheRead: cacheWrite: {inherit input output cacheRead cacheWrite;};
      model = name: contextWindow: cost: thinkingLevelMap: {
        inherit name contextWindow cost thinkingLevelMap;
        maxTokens = 128000;
      };
    in {
      gpt-6-luna.pi = model "GPT-6 Luna" 272000 (cost 0.1 0.5 0.01 0.125) (levels "none" "max");
      "gpt-6.1-sol".pi = model "GPT-6.1 Sol" 272000 (cost 2 10 0.1 2.5) (levels null "max");
      gpt-6-astra.pi = model "GPT-6 Astra" 272000 (cost 10 50 1 12.5) (levels null "max");
      "gpt-6.1-terra" = {
        pi = model "GPT-6.1 Terra" 272000 (cost 1 5 0.05 1.25) (levels null "max");
        # unmapped: LiteLLM refuses reasoning_effort unless allowed (DEC-074)
        params.allowed_openai_params = ["reasoning_effort"];
      };
    };
    # pi's completions compat for OpenAI behind the gateway: no `store` and no
    # 24h cache retention, neither on the gateway's chat field list.
    openaiCompat = {
      supportsStore = false;
      supportsDeveloperRole = true;
      supportsLongCacheRetention = false;
      supportsMidConvoSystemMessages = true;
      supportsStrictMode = true;
      maxTokensField = "max_completion_tokens";
      thinkingFormat = "openai";
    };
    # The backend serves only the Responses API. LiteLLM bridges a chat
    # completion to it for a model its map lists in responses mode, or one
    # named responses/<id>: the prefix, so an unlisted model goes there too.
    # The subscription bills nothing per request, and the map lists these
    # models at no price: each is charged at its API rates, pi's cost (USD
    # per million tokens), so a key's budget still bounds it.
    chatgpt = id: let
      m = openaiModels.${id};
    in {
      model = "chatgpt/responses/${id}";
      provider = "chatgpt";
      params = (m.params or {}) // pricedAt m.pi.cost;
      pi =
        m.pi
        // {
          reasoning = true;
          input = ["text" "image"];
          compat = openaiCompat;
        };
    };
    # LiteLLM params charging a model at pi's cost (USD per million tokens),
    # for one LiteLLM's packaged price map lacks or lists at no price
    # (DEC-064): both prices set, so the build's map check skips it.
    pricedAt = cost: let
      perToken = usd: usd / 1000000.0;
    in {
      input_cost_per_token = perToken cost.input;
      output_cost_per_token = perToken cost.output;
      cache_read_input_token_cost = perToken cost.cacheRead;
    };
    # The same prices for requests a service tier serves: LiteLLM's
    # <key>_<tier>, chosen by the tier the provider reports serving.
    pricedAtTier = tier: cost: let
      standard = pricedAt cost;
    in
      builtins.listToAttrs (map (key: {
        name = "${key}_${tier}";
        value = standard.${key};
      }) (builtins.attrNames standard));
    # Google AI Studio, LiteLLM's gemini provider. `pi` is pi 1.8.0's
    # built-in google entry for the model, with the compat of its
    # github-copilot completions entry for the same model. LiteLLM 1.108.0
    # maps reasoning_effort low/medium/high to Gemini 3+'s thinkingLevel and
    # refuses xhigh, so xhigh is not offered. Not in 1.108.0's price map:
    # priced at pi's cost.
    gemini = id: pi: {
      model = "gemini/${id}";
      provider = "gemini";
      params = pricedAt pi.cost;
      pi =
        pi
        // {
          reasoning = true;
          input = ["text" "image"];
          thinkingLevelMap = {
            off = null;
            minimal = null;
            low = "low";
            medium = "medium";
            high = "high";
            xhigh = null;
            max = null;
          };
          compat = {
            supportsStore = false;
            supportsDeveloperRole = false;
            supportsStrictMode = true;
            supportsReasoningEffort = true;
            maxTokensField = "max_tokens";
            thinkingFormat = "openai";
          };
        };
    };
    # The Flex tier of a gemini model, for unattended runs: half the price,
    # slower, and refused when Google lacks capacity. LiteLLM sends
    # serviceTier and charges by the tier Google reports serving
    # (x-gemini-service-tier), so a request served at standard is charged in
    # full. pi's cost stays at standard for the same reason: the
    # satan-runner's ceiling reads it, and must never under-count (DEC-057).
    geminiFlex = id: pi: let
      standard = gemini id pi;
    in
      standard
      // {
        params =
          standard.params
          // {service_tier = "flex";}
          // pricedAtTier "flex" (builtins.mapAttrs (_: usd: usd / 2.0) pi.cost);
        pi = standard.pi // {name = "${pi.name} Flex";};
      };
    neon = {
      name = "Gemini 4 Neon";
      contextWindow = 1048576;
      maxTokens = 65536;
      cost = {
        input = 3;
        output = 15;
        cacheRead = 0.15;
        cacheWrite = 0;
      };
    };
    # MiniMax's OpenAI-compatible API, LiteLLM's minimax provider. pi 1.8.0
    # has no built-in M4 entry (its MiniMax entries use the Anthropic API),
    # so `pi` is from MiniMax's docs (platform.minimax.io, 2026-12-09) with
    # the compat of pi's Kimi entries, which share the reasoning protocol:
    # reasoning_effort in; reasoning_content out, and sent back on assistant
    # messages, which MiniMax requires across tool calls. Thinking cannot be
    # switched off ("none" and thinking disabled are refused), and
    # reasoning_split must be true, so the reasoning is not inlined as
    # <think> tags. Not in LiteLLM 1.108.0's price map, which refuses
    # reasoning_effort for an unmapped model unless allowed (DEC-074).
    # A model's own `pi` wins, so it may bring its own thinkingLevelMap.
    minimax = id: pi: {
      model = "minimax/${id}";
      provider = "minimax";
      params =
        pricedAt pi.cost
        // {
          reasoning_split = true;
          allowed_openai_params = ["reasoning_effort"];
        };
      pi =
        {
          reasoning = true;
          input = ["text" "image"];
          thinkingLevelMap = {
            off = null;
            minimal = null;
            low = "low";
            medium = "medium";
            high = "high";
            xhigh = "xhigh";
            max = "max";
          };
          compat = {
            supportsStore = false;
            supportsDeveloperRole = false;
            supportsStrictMode = false;
            supportsReasoningEffort = true;
            maxTokensField = "max_completion_tokens";
            thinkingFormat = "openai";
            requiresReasoningContentOnAssistantMessages = true;
          };
        }
        // pi;
    };
    # named <provider>/<id> (DEC-069)
    named = provider: helper: ids:
      builtins.listToAttrs (map (id: {
          name = "${provider}/${id}";
          value = helper id;
        })
        ids);
    routed = named "openrouter" openrouter;
  in
    {
      deepseek-flash = {
        model = "deepseek/deepseek-flash";
        provider = "deepseek";
        pi = {
          name = "DeepSeek V4.1 Flash";
          reasoning = true;
          input = ["text" "image"];
          contextWindow = 1000000;
          maxTokens = 384000;
          # USD per million tokens. pi-ai 1.3.0's built-in deepseek-flash and
          # LiteLLM 1.108.0's price map (deepseek/deepseek-flash, what the
          # gateway bills against a key's budget) agree, 2026-11-08. The
          # satan-runner's cost ceiling reads it (DEC-057): never under-count.
          cost = {
            input = 0.3;
            output = 1.2;
            cacheRead = 0.006;
            cacheWrite = 0;
          };
          thinkingLevelMap = {
            minimal = null;
            low = "low";
            medium = null;
            high = "high";
            max = "max";
          };
          compat = {
            supportsStore = false;
            supportsDeveloperRole = false;
            maxTokensField = "max_tokens";
            requiresReasoningContentOnAssistantMessages = true;
            thinkingFormat = "deepseek";
            supportsStrictMode = true;
          };
        };
      };
      "gemini/gemini-4-neon" = gemini "gemini-4-neon" neon;
      "gemini/gemini-4-neon-flex" = geminiFlex "gemini-4-neon" neon;
      # MiniMax's docs: 1M context, at most 262144 output tokens (131072
      # recommended); no length tiers, no cache-write price
      "minimax/MiniMax-M4" = minimax "MiniMax-M4" {
        name = "MiniMax M4";
        contextWindow = 1000000;
        maxTokens = 262144;
        cost = {
          input = 0.8;
          output = 3.1;
          cacheRead = 0.05;
          cacheWrite = 0;
        };
      };
      # pi 1.10.0's built-in minimax entry, but for the context window:
      # input above 512000 tokens costs double, and pricedAt has no tiers, so
      # the window stops short of them (DEC-057: never under-count). M3
      # accepts reasoning_effort and ignores it, "none" too (probed
      # 2026-12-21): one level, as no other would differ.
      "minimax/MiniMax-M3" = minimax "MiniMax-M3" {
        name = "MiniMax M3";
        contextWindow = 512000;
        maxTokens = 524288; # MiniMax refuses more (probed 2026-12-21)
        thinkingLevelMap = {
          off = null;
          minimal = null;
          low = null;
          medium = null;
          high = "high";
          xhigh = null;
          max = null;
        };
        cost = {
          input = 0.3;
          output = 1.2;
          cacheRead = 0.06;
          cacheWrite = 0;
        };
      };
      # DeepSeek V4.1 Flash, served by MiniMax itself on the subscription.
      # Prices are MiniMax's peak rates (platform.minimax.io pricing), the
      # same as DeepSeek's own. Unlike M4, "none" switches thinking off
      # (probed 2026-12-21).
      "minimax/DeepSeek-Flash" = minimax "DeepSeek-Flash" {
        name = "DeepSeek V4.1 Flash (MiniMax)";
        contextWindow = 1000000;
        maxTokens = 393216; # MiniMax refuses more (probed 2026-12-21)
        thinkingLevelMap = {
          off = "none";
          minimal = null;
          low = "low";
          medium = "medium";
          high = "high";
          xhigh = "xhigh";
          max = "max";
        };
        cost = {
          input = 0.3;
          output = 1.2;
          cacheRead = 0.006;
          cacheWrite = 0;
        };
      };
      # in the packaged price map, flagged supports_reasoning: no params
      "fireworks/nemotron-lightning-3p5-30b-a3b" = {
        model = "fireworks_ai/accounts/fireworks/models/nemotron-lightning-3p5-30b-a3b";
        provider = "fireworks";
      };
      # `pi` is pi 1.8.0's built-in fireworks entry; thinking cannot be
      # switched off. In the packaged price map, but not flagged
      # supports_reasoning, so LiteLLM refuses reasoning_effort unless
      # allowed (DEC-074).
      "fireworks/glm-5p3-flash" = {
        model = "fireworks_ai/accounts/fireworks/models/glm-5p3-flash";
        provider = "fireworks";
        params.allowed_openai_params = ["reasoning_effort"];
        pi = {
          name = "GLM 5.3 Flash";
          reasoning = true;
          input = ["text" "image"];
          contextWindow = 1048573;
          maxTokens = 131072;
          cost = {
            input = 0.15;
            output = 0.5;
            cacheRead = 0.03;
            cacheWrite = 0;
          };
          thinkingLevelMap = {
            off = null;
            minimal = null;
            low = "low";
            medium = null;
            high = "high";
            xhigh = null;
            max = "max";
          };
          compat = {
            supportsStore = false;
            supportsDeveloperRole = false;
            supportsStrictMode = true;
            supportsReasoningEffort = true;
            supportsLongCacheRetention = false;
            maxTokensField = "max_tokens";
            thinkingFormat = "openai";
          };
        };
      };
    }
    // routed [
      "~deepseek/deepseek-flash-latest"
      "~deepseek/deepseek-pro-latest"
      "deepseek/deepseek-v4.1-flash"
      "deepseek/deepseek-v4-flash"
      "openrouter/auto"
      "openrouter/free"
      "openrouter/pareto-code"
      "qwen/qwen3.8-flash"
      "z-ai/glm-5.3-flash"
      "~z-ai/glm-flash-latest"
      "~z-ai/glm-latest"
      "google/gemini-3.8-flash"
      "google/gemini-3-flash-preview"
      "xiaomi/mimo-v2.6-pro"
      "xiaomi/mimo-v2.6-flash"
      # panopticon-digest (SL-009): strict json_schema output.
      "openai/gpt-4.1-mini"
    ]
    // named "typesafe" typesafe [
      "jev-latest"
      "jev-preview"
      "jev-1.14.0"
      "jev-1.13.0"
    ]
    // named "chatgpt" chatgpt (builtins.attrNames openaiModels);

  # A jail's `gateway` argument for one client. The client name is the key
  # file's name. The key in it is first issued under the same ledger alias;
  # a rotation re-issues it under a new alias into the same file (DEC-051).
  client = name: {
    keyFile = "${keyDirectory}/${name}";
    inherit url;
    runDirectory = "/run/${runtimeDirectory}";
  };
}
