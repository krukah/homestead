# The M5 Mac mini: always-on home server, local LLMs, containers.
{ config, lib, ... }: {
  # macOS short username (`id -un`). bootstrap.sh offers to fix this if it's wrong.
  homestead.user = "krukah";

  homestead.profiles.server.enable = true;

  # Pulled automatically after `hs switch`; see what's there with `ollama list`.
  # Each fits on the GPU alone with room for context; ~315 GB on disk in all.
  # Too big for 64 GB: Inkling (smallest quant ~75 GB), GLM-4.6/4.7/5 and
  # GLM-4.5-Air, Llama 4 Scout (67 GB). Needs MLX, which
  # nixpkgs' Ollama is built without: qwen3.8, and the default tags of some others
  # (hence nemotron's explicit GGUF tag below).
  homestead.server.ollamaModels = [
    # generalists
    "qwen3:8b" # 5 GB, Alibaba: fast everyday chat
    "gemma3:27b" # 17 GB, Google: reads images
    "mistral-small3.2:24b" # 15 GB, Mistral: reads images
    "glm-4.7-flash" # 19 GB, Zhipu: quick (MoE, 3B active)
    "nemotron-3-nano:30b-a3b-q4_K_M" # 24 GB, NVIDIA: quick (MoE, 3B active), long context; the plain :30b tag is MLX-only

    # reasoning
    "gpt-oss:20b" # 14 GB, OpenAI: quick (MoE)
    "phi4-reasoning:14b" # 11 GB, Microsoft: math and logic
    "olmo-3:32b-think" # 20 GB, Ai2: fully open (weights, data and training code)

    # coding
    "qwen3-coder:30b" # 19 GB, Alibaba: coding and agents, quick (MoE, 3B active)
    "devstral-small-2:24b" # 15 GB, Mistral: agentic coding

    # bigger than the GPU's share: part runs on the CPU and the system swaps,
    # but it's MoE (5B active), so it still does ~14 tok/s (measured). Slow to
    # load (~20 s) and squeezes everything else while loaded; unload with
    # `ollama stop gpt-oss:120b`.
    "gpt-oss:120b" # 65 GB, OpenAI

    # abliterated: community versions (huihui_ai) with the refusal behaviour
    # removed. Expect slightly weaker reasoning and confident making things up
    # where the originals would decline.
    "huihui_ai/mistral-small-abliterated:24b" # 14 GB
    "huihui_ai/gpt-oss-abliterated:20b" # 14 GB
    "huihui_ai/qwen3-abliterated:30b" # 19 GB, quick (MoE)
    "huihui_ai/glm-4.7-flash-abliterated" # 19 GB, quick (MoE)

    # embeddings, for Open WebUI document search
    "qwen3-embedding" # 5 GB
  ];

  # 52 GB of the 64 for the GPU (Apple's default is 48 GB), so a chat model and
  # the embedding model can be loaded together; leaves 12 GB for macOS + OrbStack.
  homestead.server.gpuMemoryLimitMB = 53248;

  # The overnight coding loop (github:krukah/sisyphus): works through each
  # repo's TASKS.md around the clock. `sisyphus status`; failures in
  # ~/.local/state/sisyphus/FAILED.md; finished work on each checkout's `sisyphus` branch.
  services.sisyphus = {
    enable = true;
    inherit (config.homestead) user;
    # The sandbox gets the same default Rust as the Macs (modules/home/toolchains.nix).
    rustVersion = lib.head config.home-manager.users.${config.homestead.user}.homestead.rust.toolchains;
    repos = [
      { path = "/Users/krukah/Code/noether-labs"; }
      {
        path = "/Users/krukah/Code/mccfr";
        base = "master";
      }
    ];
  };

  # A fresh machine, so Homebrew holds exactly what the config lists:
  # `brew install`-ing something by hand is undone on the next `hs switch`.
  homebrew.onActivation.cleanup = "uninstall";

  # Apple's apps that came with the Mac, declared so `hs drift` stays quiet.
  homebrew.masApps = {
    GarageBand = 682658836;
    iMovie = 408981434;
    Keynote = 361285480;
    Numbers = 361304891;
    Pages = 361309726;
  };

  networking = {
    hostName = "mini";
    localHostName = "mini";
    computerName = "mini";
  };
}
